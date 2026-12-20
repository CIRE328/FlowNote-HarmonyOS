// AICapabilityService.ets
// 华为端侧 AI 能力封装：文字识别（OCR）+ 语音识别（ASR）。
//
// 【为什么用它 / 与小艺的关系】
// Core Vision Kit 与 Core Speech Kit 是 HarmonyOS 系统级端侧 AI 能力，
// 与小艺共用同一套端侧推理引擎。特点是：离线运行、数据不出设备、无需 API Key，
// 直接回应赛题"数据诚实 / 隐私可控 / AI 贡献清晰"的要求。
// 若要让"对小艺说一句话就唤起本应用"，需要另走意图框架（Intents Kit），
// 且仅支持预置意图并需在 AGC 提交审核——本工程在"关于"页如实说明这一边界。
//
// 【API 依据】均已对照本机 HMS SDK（API 26）的 .d.ts 核实：
//   @kit.CoreVisionKit : textRecognition.init() / recognizeText(visionInfo, config?)
//                        VisionInfo{ pixelMap }、TextRecognitionResult{ value, blocks }
//   @kit.CoreSpeechKit : speechRecognizer.createEngine({ language:'zh-CN', online:1 })
//                        engine.setListener(RecognitionListener) / startListening(StartParams)
//                        engine.cancel(sessionId) / shutdown()
//                        注意 online: 1 表示「离线模式」（当前仅支持离线，端侧识别）
//
// 【可用性】端侧模型依赖真机；模拟器可能不支持，调用失败时返回失败态由 UI 提示。

import { t } from './I18nService';
import { textRecognition } from '@kit.CoreVisionKit';
import { speechRecognizer, textToSpeech } from '@kit.CoreSpeechKit';
import { image } from '@kit.ImageKit';
import { media } from '@kit.MediaKit';
import { fileIo } from '@kit.CoreFileKit';
import { BusinessError, SuppressWarnings, SuppressWarningsType } from '@kit.BasicServicesKit';

export interface OcrResult {
  success: boolean;
  text: string;
  message: string;
}

@SuppressWarnings({ rules: [SuppressWarningsType.SYSCAP] })
export class AICapabilityService {
  private static ocrReady: boolean = false;
  private static ocrAvailable: boolean = true;
  private static ocrInitPromise: Promise<boolean> | null = null;
  // 大图解码上限：超过时长边等比缩小，降低 OCR 阶段内存峰值
  private static readonly MAX_OCR_DIMENSION: number = 2048;

  // OCR 服务初始化：并发调用复用同一个 initPromise，避免多页 PDF 重复初始化
  private static async ensureOcr(): Promise<boolean> {
    if (AICapabilityService.ocrReady) {
      return true;
    }
    if (!AICapabilityService.ocrAvailable) {
      return false;
    }
    if (AICapabilityService.ocrInitPromise !== null) {
      return AICapabilityService.ocrInitPromise;
    }
    AICapabilityService.ocrInitPromise = AICapabilityService.doOcrInit();
    return AICapabilityService.ocrInitPromise;
  }

  // OCR 引擎初始化失败（通常为设备/模拟器不支持端侧 OCR）时为 false
  static isOcrAvailable(): boolean {
    return AICapabilityService.ocrAvailable && AICapabilityService.ocrReady;
  }

  private static async doOcrInit(): Promise<boolean> {
    try {
      await textRecognition.init();
      AICapabilityService.ocrReady = true;
      AICapabilityService.ocrAvailable = true;
      return true;
    } catch (error) {
      const e = error as BusinessError;
      console.warn(`[FlowNote] OCR init failed: ${e.code}`);
      AICapabilityService.ocrAvailable = false;
      return false;
    }
  }

  private static localPath(uri: string): string {
    return uri.startsWith('file://') ? uri.substring('file://'.length) : uri;
  }

  // 直接识别一个 PixelMap 中的文字（供扫描件/图片型 PDF 逐页渲染 OCR 使用）。
  // directionDetection 可配置；首次识别为空时自动开启方向检测重试一次（兼容旋转/斜拍板书）。
  // 注意：不释放传入的 pixelMap，由调用方负责释放。
  static async recognizePixelMap(pixelMap: image.PixelMap,
                                 directionDetection: boolean = false): Promise<OcrResult> {
    const ready: boolean = await AICapabilityService.ensureOcr();
    if (!ready) {
      return { success: false, text: '', message: t("端侧 OCR 不可用：") + t("当前设备不支持端侧文字识别") };
    }
    try {
      const visionInfo: textRecognition.VisionInfo = { pixelMap: pixelMap };
      const config: textRecognition.TextRecognitionConfiguration = {
        isDirectionDetectionSupported: directionDetection
      };
      const result: textRecognition.TextRecognitionResult =
        await textRecognition.recognizeText(visionInfo, config);
      const text: string = result.value !== undefined ? result.value : '';
      if (text.trim().length === 0 && !directionDetection) {
        // 首次为空：开启方向检测重试一次
        return await AICapabilityService.recognizePixelMap(pixelMap, true);
      }
      return {
        success: true,
        text: text,
        message: directionDetection && text.trim().length > 0 ? t("识别成功（已开启方向检测）") : t("识别成功")
      };
    } catch (error) {
      const e: BusinessError = error as BusinessError;
      return { success: false, text: '', message: t("端侧 OCR 不可用：") + e.message };
    }
  }

  // 识别图片（uri 来自底层相机拍照 / PhotoViewPicker）中的文字
  static async recognizeImage(uri: string,
                              directionDetection: boolean = false): Promise<OcrResult> {
    const ready: boolean = await AICapabilityService.ensureOcr();
    if (!ready) {
      return { success: false, text: '', message: t("端侧 OCR 不可用：") + t("当前设备不支持端侧文字识别") };
    }
    let file: fileIo.File | null = null;
    let source: image.ImageSource | null = null;
    let pixelMap: image.PixelMap | null = null;
    try {
      // 本地图片以 file:// 形式传入时，打开文件前去掉协议前缀
      const openPath: string = AICapabilityService.localPath(uri);
      file = fileIo.openSync(openPath, fileIo.OpenMode.READ_ONLY);
      source = image.createImageSource(file.fd);
      // 根据原图尺寸计算 desiredSize 上限，避免超大图一次性解码造成内存峰值过高
      let options: image.DecodingOptions | null = null;
      try {
        const info: image.ImageInfo = await source.getImageInfo();
        const width: number = info.size.width;
        const height: number = info.size.height;
        const maxSide: number = Math.max(width, height);
        if (maxSide > AICapabilityService.MAX_OCR_DIMENSION) {
          const scale: number = AICapabilityService.MAX_OCR_DIMENSION / maxSide;
          options = {
            desiredSize: {
              width: Math.max(1, Math.round(width * scale)),
              height: Math.max(1, Math.round(height * scale))
            }
          };
        }
      } catch (infoError) {
        // 获取原图尺寸失败时按原尺寸解码
      }
      pixelMap = options !== null
        ? await source.createPixelMap(options)
        : await source.createPixelMap();
      // 复用 recognizePixelMap：自带方向检测可配置与空结果重试
      return await AICapabilityService.recognizePixelMap(pixelMap, directionDetection);
    } catch (error) {
      const e = error as BusinessError;
      return { success: false, text: '', message: t("端侧 OCR 不可用：") + e.message };
    } finally {
      if (pixelMap !== null) {
        try { await pixelMap.release(); } catch (e) { /* 忽略释放异常 */ }
      }
      if (source !== null) {
        try { await source.release(); } catch (e) { /* 忽略释放异常 */ }
      }
      if (file !== null) {
        try { fileIo.closeSync(file); } catch (e) { /* 忽略释放异常 */ }
      }
    }
  }
}

// ===== 导入音频 · 端侧离线转写（writeAudio 喂流） =====
// 依据本机 API 26 SDK：speechRecognizer 仅 zh-CN、offline(online:1)、
// 16kHz 单声道 16-bit PCM；writeAudio 每片仅接受 640/1280 字节；
// 单会话最长 60s，因此按 56s 切片逐段识别后拼接。

export interface OfflineTranscribeOptions {
  onProgress?: (done: number, total: number) => void;
  isCancelled?: () => boolean;
}

export interface OfflineTranscribeResult {
  ok: boolean;
  text: string;
  source: string;
  error: string;
  slices: number;
  durationMs: number;
  cancelled: boolean;
}

interface Pcm16Data {
  pcm: Uint8Array;      // PCM 16-bit little-endian
  sampleRate: number;
  channels: number;
}

interface SliceResult {
  text: string;
  cancelled: boolean;
  error: string;
}

const OFFLINE_SOURCE_KEY: string = "导入音频 · 端侧离线转写";
const OFFLINE_SAMPLE_RATE: number = 16000;
const OFFLINE_SLICE_SECONDS: number = 56;
const OFFLINE_SLICE_BYTES: number = OFFLINE_SLICE_SECONDS * OFFLINE_SAMPLE_RATE * 2;
const WRITE_CHUNK_BYTES: number = 1280;
const WRITE_INTERVAL_MS: number = 40;

@SuppressWarnings({ rules: [SuppressWarningsType.SYSCAP] })
export class OfflineAudioTranscriber {

  // 读取文件字节
  private static readFileBytes(path: string): Uint8Array | null {
    let file: fileIo.File | null = null;
    try {
      const openPath: string = path.startsWith('file://')
        ? path.substring('file://'.length) : path;
      file = fileIo.openSync(openPath, fileIo.OpenMode.READ_ONLY);
      const stat: fileIo.Stat = fileIo.statSync(file.fd);
      if (stat.size <= 0 || stat.size > 120 * 1024 * 1024) {
        return null;
      }
      const buf: ArrayBuffer = new ArrayBuffer(stat.size);
      fileIo.readSync(file.fd, buf);
      return new Uint8Array(buf);
    } catch (error) {
      const e = error as BusinessError;
      console.warn(`[FlowNote] offline read failed: ${e.code}, ${e.message}`);
      return null;
    } finally {
      if (file !== null) {
        try { fileIo.closeSync(file); } catch (e) { /* 忽略 */ }
      }
    }
  }

  private static readTag(bytes: Uint8Array, offset: number): string {
    if (offset + 4 > bytes.length) {
      return '';
    }
    return String.fromCharCode(bytes[offset], bytes[offset + 1], bytes[offset + 2], bytes[offset + 3]);
  }

  // 解析 WAV（RIFF）中的 PCM 16-bit 数据；非 PCM 或不支持的位深返回 null
  static parseWav(bytes: Uint8Array): Pcm16Data | null {
    if (bytes.length < 44) {
      return null;
    }
    if (OfflineAudioTranscriber.readTag(bytes, 0) !== 'RIFF' ||
      OfflineAudioTranscriber.readTag(bytes, 8) !== 'WAVE') {
      return null;
    }
    const view: DataView = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
    let offset: number = 12;
    let audioFormat: number = 0;
    let channels: number = 0;
    let sampleRate: number = 0;
    let bits: number = 0;
    let dataOffset: number = -1;
    let dataSize: number = 0;
    while (offset + 8 <= bytes.length) {
      const id: string = OfflineAudioTranscriber.readTag(bytes, offset);
      const size: number = view.getUint32(offset + 4, true);
      const body: number = offset + 8;
      if (id === 'fmt ' && body + 16 <= bytes.length) {
        audioFormat = view.getUint16(body, true);
        channels = view.getUint16(body + 2, true);
        sampleRate = view.getUint32(body + 4, true);
        bits = view.getUint16(body + 14, true);
      } else if (id === 'data') {
        dataOffset = body;
        dataSize = size;
        break;
      }
      // 块大小为奇数时补齐 1 字节，防止错位
      offset = body + size + (size % 2);
    }
    if (audioFormat !== 1 || bits !== 16 || channels < 1 || channels > 2 || sampleRate <= 0) {
      return null;
    }
    if (dataOffset < 0 || dataOffset >= bytes.length) {
      return null;
    }
    let end: number = dataOffset + dataSize;
    if (dataSize <= 0 || end > bytes.length) {
      end = bytes.length;
    }
    end = end - ((end - dataOffset) % (2 * channels));
    if (end <= dataOffset) {
      return null;
    }
    const pcm: Uint8Array = bytes.subarray(dataOffset, end);
    return { pcm: pcm, sampleRate: sampleRate, channels: channels };
  }

  // 转为 16kHz 单声道 16-bit PCM
  static toPcm16kMono(data: Pcm16Data): Uint8Array {
    if (data.sampleRate === OFFLINE_SAMPLE_RATE && data.channels === 1) {
      return data.pcm;
    }
    const srcView: DataView = new DataView(data.pcm.buffer, data.pcm.byteOffset, data.pcm.byteLength);
    const frameCount: number = Math.floor(data.pcm.length / (2 * data.channels));
    if (frameCount <= 0) {
      return new Uint8Array(0);
    }
    const outFrames: number = Math.max(1, Math.floor(frameCount * OFFLINE_SAMPLE_RATE / data.sampleRate));
    const out: Uint8Array = new Uint8Array(outFrames * 2);
    const outView: DataView = new DataView(out.buffer);
    const ratio: number = data.sampleRate / OFFLINE_SAMPLE_RATE;
    for (let i = 0; i < outFrames; i++) {
      const pos: number = i * ratio;
      let i0: number = Math.floor(pos);
      if (i0 >= frameCount) {
        i0 = frameCount - 1;
      }
      let i1: number = i0 + 1;
      if (i1 >= frameCount) {
        i1 = frameCount - 1;
      }
      const frac: number = pos - i0;
      let s0: number = 0;
      let s1: number = 0;
      for (let ch = 0; ch < data.channels; ch++) {
        s0 += srcView.getInt16((i0 * data.channels + ch) * 2, true);
        s1 += srcView.getInt16((i1 * data.channels + ch) * 2, true);
      }
      s0 = s0 / data.channels;
      s1 = s1 / data.channels;
      let v: number = Math.round(s0 + (s1 - s0) * frac);
      if (v > 32767) {
        v = 32767;
      }
      if (v < -32768) {
        v = -32768;
      }
      outView.setInt16(i * 2, v, true);
    }
    return out;
  }

  private static sleep(ms: number): Promise<void> {
    return new Promise<void>((resolve) => {
      setTimeout(() => { resolve(); }, ms);
    });
  }

  // 单个 ≤56s 切片：createEngine → startListening → writeAudio 喂流 → finish
  private static async recognizeSlice(pcm: Uint8Array, sliceIndex: number,
                                      isCancelled: () => boolean): Promise<SliceResult> {
    let engine: speechRecognizer.SpeechRecognitionEngine | null = null;
    try {
      engine = await speechRecognizer.createEngine({ language: 'zh-CN', online: 1 });
    } catch (error) {
      const e = error as BusinessError;
      return {
        text: '', cancelled: false,
        error: t("端侧离线语音引擎不可用（模拟器可能不支持）：") + (e.message !== undefined ? e.message : e.code.toString())
      };
    }
    const activeEngine: speechRecognizer.SpeechRecognitionEngine = engine;
    const sessionId: string = 'flownote_off_' + Date.now().toString() + '_' + sliceIndex.toString();

    const slice: SliceResult = await new Promise<SliceResult>((resolve) => {
      let finals: string = '';
      let partial: string = '';
      let settled: boolean = false;
      let timeoutId: number = -1;
      const finish = (r: SliceResult): void => {
        if (settled) {
          return;
        }
        settled = true;
        if (timeoutId !== -1) {
          clearTimeout(timeoutId);
          timeoutId = -1;
        }
        resolve(r);
      };

      const listener: speechRecognizer.RecognitionListener = {
        onStart: (sid: string, msg: string): void => {
          // 会话已开始
        },
        onEvent: (sid: string, code: number, msg: string): void => {
          // 事件通知
        },
        onResult: (sid: string, result: speechRecognizer.SpeechRecognitionResult): void => {
          if (result.isFinal) {
            finals = finals + result.result;
          } else {
            partial = result.result;
          }
        },
        onComplete: (sid: string, msg: string): void => {
          finish({ text: finals.length > 0 ? finals : partial, cancelled: false, error: '' });
        },
        onError: (sid: string, errorCode: number, errorMessage: string): void => {
          finish({ text: '', cancelled: false, error: t("识别错误（") + errorCode.toString() + '）：' + errorMessage });
        }
      };
      activeEngine.setListener(listener);

      const startParams: speechRecognizer.StartParams = {
        sessionId: sessionId,
        audioInfo: {
          audioType: 'pcm',
          sampleRate: OFFLINE_SAMPLE_RATE,
          soundChannel: 1,
          sampleBit: 16
        }
      };
      try {
        activeEngine.startListening(startParams);
      } catch (error) {
        const e = error as BusinessError;
        finish({ text: '', cancelled: false, error: t("启动端侧识别失败：") + (e.message !== undefined ? e.message : e.code.toString()) });
        return;
      }

      // 异步喂流：每片 1280 字节 / 40ms，末片补齐到 640 或 1280 字节
      const pump = async (): Promise<void> => {
        for (let offset = 0; offset < pcm.length; offset += WRITE_CHUNK_BYTES) {
          if (settled) {
            return;
          }
          if (isCancelled()) {
            try { activeEngine.cancel(sessionId); } catch (e) { /* 忽略 */ }
            finish({ text: '', cancelled: true, error: '' });
            return;
          }
          const remain: number = pcm.length - offset;
          let chunk: Uint8Array;
          if (remain >= WRITE_CHUNK_BYTES) {
            chunk = pcm.subarray(offset, offset + WRITE_CHUNK_BYTES);
          } else if (remain <= 640) {
            chunk = new Uint8Array(640);
            chunk.set(pcm.subarray(offset, offset + remain), 0);
          } else {
            chunk = new Uint8Array(WRITE_CHUNK_BYTES);
            chunk.set(pcm.subarray(offset, offset + remain), 0);
          }
          try {
            activeEngine.writeAudio(sessionId, chunk);
          } catch (error) {
            const e = error as BusinessError;
            finish({ text: '', cancelled: false, error: t("音频喂流失败：") + (e.message !== undefined ? e.message : e.code.toString()) });
            return;
          }
          await OfflineAudioTranscriber.sleep(WRITE_INTERVAL_MS);
        }
        if (settled) {
          return;
        }
        if (isCancelled()) {
          try { activeEngine.cancel(sessionId); } catch (e) { /* 忽略 */ }
          finish({ text: '', cancelled: true, error: '' });
          return;
        }
        try {
          activeEngine.finish(sessionId);
        } catch (error) {
          const e = error as BusinessError;
          finish({ text: '', cancelled: false, error: t("结束识别失败：") + (e.message !== undefined ? e.message : e.code.toString()) });
          return;
        }
        if (!settled) {
          timeoutId = setTimeout(() => {
            finish({
              text: finals.length > 0 ? finals : partial,
              cancelled: false,
              error: finals.length > 0 || partial.length > 0 ? '' : t("识别超时且未返回文本")
            });
          }, 8000);
        }
      };
      pump();
    });

    try {
      activeEngine.shutdown();
    } catch (error) {
      // 忽略释放异常
    }
    return slice;
  }

  // 主入口：WAV → 16k 单声道 PCM → 56s 切片喂流 → 拼接文本
  static async transcribeFile(path: string,
                              options?: OfflineTranscribeOptions): Promise<OfflineTranscribeResult> {
    const started: number = Date.now();
    const base: OfflineTranscribeResult = {
      ok: false, text: '', source: t(OFFLINE_SOURCE_KEY), error: '',
      slices: 0, durationMs: 0, cancelled: false
    };
    if (!canIUse('SystemCapability.AI.SpeechRecognizer')) {
      base.error = t("当前设备/模拟器不支持端侧离线语音识别，请改用真机或开启云端转写");
      base.durationMs = Date.now() - started;
      return base;
    }
    const bytes: Uint8Array | null = OfflineAudioTranscriber.readFileBytes(path);
    if (bytes === null) {
      base.error = t("读取音频文件失败或文件过大");
      base.durationMs = Date.now() - started;
      return base;
    }
    const parsed: Pcm16Data | null = OfflineAudioTranscriber.parseWav(bytes);
    if (parsed === null) {
      base.error = t("端侧离线转写目前仅直接支持 PCM 16-bit WAV；mp3/m4a 等格式请先转为 WAV，或开启云端转写");
      base.durationMs = Date.now() - started;
      return base;
    }
    const pcm: Uint8Array = OfflineAudioTranscriber.toPcm16kMono(parsed);
    if (pcm.length < 2) {
      base.error = t("音频无有效 PCM 数据");
      base.durationMs = Date.now() - started;
      return base;
    }
    const totalSlices: number = Math.ceil(pcm.length / OFFLINE_SLICE_BYTES);
    const isCancelled = (): boolean => {
      return options !== undefined && options.isCancelled !== undefined && options.isCancelled();
    };
    if (options !== undefined && options.onProgress !== undefined) {
      options.onProgress(0, totalSlices);
    }
    let collected: string = '';
    for (let s = 0; s < totalSlices; s++) {
      if (isCancelled()) {
        base.cancelled = true;
        base.error = t("已取消转写");
        base.durationMs = Date.now() - started;
        return base;
      }
      const from: number = s * OFFLINE_SLICE_BYTES;
      const to: number = Math.min(pcm.length, from + OFFLINE_SLICE_BYTES);
      const piece: Uint8Array = pcm.subarray(from, to);
      const r: SliceResult = await OfflineAudioTranscriber.recognizeSlice(piece, s, isCancelled);
      if (r.cancelled) {
        base.cancelled = true;
        base.error = t("已取消转写");
        base.slices = s;
        base.durationMs = Date.now() - started;
        return base;
      }
      if (r.error.length > 0) {
        base.error = r.error;
        base.slices = s;
        base.durationMs = Date.now() - started;
        return base;
      }
      if (r.text.length > 0) {
        collected = collected + r.text;
      }
      if (options !== undefined && options.onProgress !== undefined) {
        options.onProgress(s + 1, totalSlices);
      }
    }
    base.ok = collected.trim().length > 0;
    base.text = collected.trim();
    base.slices = totalSlices;
    base.durationMs = Date.now() - started;
    if (!base.ok) {
      base.error = t("端侧离线识别未返回文本（可能为纯静音或引擎未就绪）");
    }
    return base;
  }
}

// 一次语音识别会话：封装引擎生命周期与实时转写文本
// 单会话上限约 60s：每 55s 自动 finish 当前会话并续接新会话，避免长录音被截断。
const ASR_ROTATE_MS: number = 55 * 1000;
const ASR_COMPLETE_TIMEOUT_MS: number = 4000;

@SuppressWarnings({ rules: [SuppressWarningsType.SYSCAP] })
export class SpeechSession {
  private engine: speechRecognizer.SpeechRecognitionEngine | null = null;
  private sessionId: string = '';
  private collected: string = '';
  private partial: string = '';
  private updater: (text: string) => void = (text: string): void => {};
  private errorHandler: ((message: string) => void) | null = null;
  private stopping: boolean = false;
  private rotating: boolean = false;
  private startToken: number = 0;
  private sessionSeq: number = 0;
  private rotateTimer: number = -1;
  private completeResolver: (() => void) | null = null;

  isActive(): boolean {
    return this.engine !== null && !this.stopping;
  }

  private currentText(): string {
    return this.collected + this.partial;
  }

  private clearRotateTimer(): void {
    if (this.rotateTimer !== -1) {
      clearInterval(this.rotateTimer);
      this.rotateTimer = -1;
    }
  }

  private scheduleRotate(): void {
    this.clearRotateTimer();
    if (this.stopping || this.engine === null) {
      return;
    }
    this.rotateTimer = setInterval(() => {
      this.rotateSession();
    }, ASR_ROTATE_MS);
  }

  private resolveComplete(): void {
    if (this.completeResolver !== null) {
      const resolver = this.completeResolver;
      this.completeResolver = null;
      resolver();
    }
  }

  private waitComplete(timeoutMs: number): Promise<void> {
    if (this.engine === null) {
      return Promise.resolve();
    }
    return new Promise<void>((resolve) => {
      let done: boolean = false;
      const finish = (): void => {
        if (done) {
          return;
        }
        done = true;
        if (this.completeResolver === finish) {
          this.completeResolver = null;
        }
        resolve();
      };
      this.completeResolver = finish;
      setTimeout(() => {
        finish();
      }, timeoutMs);
    });
  }

  private startNewSession(engine: speechRecognizer.SpeechRecognitionEngine): boolean {
    this.sessionSeq++;
    this.sessionId = 'flownote_' + Date.now().toString() + '_' + this.sessionSeq.toString();
    this.partial = '';
    const params: speechRecognizer.StartParams = {
      sessionId: this.sessionId,
      audioInfo: {
        audioType: 'pcm',
        sampleRate: 16000,
        soundChannel: 1,
        sampleBit: 16
      }
    };
    try {
      engine.startListening(params);
      return true;
    } catch (error) {
      const e = error as BusinessError;
      console.warn(`[FlowNote] ASR startListening failed: ${e.code}, ${e.message}`);
      return false;
    }
  }

  private cleanupEngine(): void {
    this.clearRotateTimer();
    this.resolveComplete();
    const engine = this.engine;
    this.engine = null;
    if (engine !== null) {
      try {
        engine.shutdown();
      } catch (error) {
        // 忽略释放异常
      }
    }
  }

  private notifyError(message: string): void {
    this.cleanupEngine();
    if (this.errorHandler !== null) {
      const handler = this.errorHandler;
      this.errorHandler = null;
      handler(message);
    }
  }

  // 单会话到 55s 自动续接：finish 当前会话并等待 onComplete，再开启新会话
  private async rotateSession(): Promise<void> {
    if (this.engine === null || this.stopping || this.rotating) {
      return;
    }
    this.rotating = true;
    const engine = this.engine;
    try {
      engine.finish(this.sessionId);
    } catch (error) {
      const e = error as BusinessError;
      console.warn(`[FlowNote] ASR rotate finish failed: ${e.code}`);
    }
    await this.waitComplete(ASR_COMPLETE_TIMEOUT_MS);
    if (this.engine === null || this.stopping || this.engine !== engine) {
      this.rotating = false;
      return;
    }
    const ok: boolean = this.startNewSession(engine);
    this.rotating = false;
    if (!ok) {
      this.notifyError(t("语音识别自动续接失败，请重新开始录音"));
      return;
    }
    this.scheduleRotate();
  }

  // 开始识别。onUpdate 会在每次识别结果更新时回调（含中间结果）；
  // onError 可选，识别异常时通知 UI 重置录音状态。
  async start(onUpdate: (text: string) => void,
              onError?: (message: string) => void): Promise<boolean> {
    const token: number = ++this.startToken;
    try {
      // 重复启动前先释放已有识别引擎与定时器，避免引擎与麦克风资源泄漏
      if (this.engine !== null) {
        this.cleanupEngine();
      }
      // online: 1 = 离线（端侧）模式，当前仅支持离线
      const engine = await speechRecognizer.createEngine({ language: 'zh-CN', online: 1 });
      // 创建期间若 stop()/cancel()/新一轮 start() 已发生，立即释放新引擎并放弃启动
      if (token !== this.startToken) {
        try {
          engine.shutdown();
        } catch (shutdownError) {
          // 忽略释放异常
        }
        return false;
      }
      this.engine = engine;
      this.collected = '';
      this.partial = '';
      this.updater = onUpdate;
      this.errorHandler = onError !== undefined ? onError : null;
      this.stopping = false;
      this.rotating = false;
      this.sessionSeq = 0;

      const listener: speechRecognizer.RecognitionListener = {
        onStart: (sessionId: string, eventMessage: string): void => {
          // 识别已开始
        },
        onEvent: (sessionId: string, eventCode: number, eventMessage: string): void => {
          // 事件通知，此处无需处理
        },
        onResult: (sessionId: string, result: speechRecognizer.SpeechRecognitionResult): void => {
          if (result.isFinal) {
            this.collected = this.collected + result.result;
            this.partial = '';
            this.updater(this.collected);
          } else {
            // 中间结果：叠加在已确认文本之后实时展示
            this.partial = result.result;
            this.updater(this.currentText());
          }
        },
        onComplete: (sessionId: string, eventMessage: string): void => {
          // 兜底保留最后半句：未转 final 的中间结果并入已确认文本
          if (this.partial.length > 0) {
            this.collected = this.collected + this.partial;
            this.partial = '';
            this.updater(this.collected);
          }
          this.resolveComplete();
        },
        onError: (sessionId: string, errorCode: number, errorMessage: string): void => {
          console.warn(`[FlowNote] ASR error: ${errorCode}, ${errorMessage}`);
          this.resolveComplete();
          if (this.stopping) {
            return;
          }
          this.notifyError(t("语音识别出错（") + errorCode.toString() + '）：' + errorMessage);
        }
      };
      engine.setListener(listener);

      if (token !== this.startToken) {
        this.cleanupEngine();
        return false;
      }
      if (!this.startNewSession(engine)) {
        this.engine = null;
        try { engine.shutdown(); } catch (e) { /* 忽略 */ }
        return false;
      }
      this.scheduleRotate();
      return true;
    } catch (error) {
      const e = error as BusinessError;
      console.warn(`[FlowNote] ASR start failed: ${e.code}, ${e.message}`);
      if (token === this.startToken) {
        this.engine = null;
      }
      return false;
    }
  }

  // 正常结束：优先 finish() 等待 onComplete 回收最后半句，再 shutdown()
  async stop(): Promise<string> {
    if (this.stopping) {
      return this.collected;
    }
    this.startToken++;
    this.stopping = true;
    this.clearRotateTimer();
    const engine = this.engine;
    if (engine !== null) {
      try {
        engine.finish(this.sessionId);
      } catch (error) {
        const e = error as BusinessError;
        console.warn(`[FlowNote] ASR finish failed: ${e.code}`);
      }
      await this.waitComplete(ASR_COMPLETE_TIMEOUT_MS);
      try {
        engine.shutdown();
      } catch (error) {
        const e = error as BusinessError;
        console.warn(`[FlowNote] ASR shutdown failed: ${e.code}`);
      }
    }
    this.engine = null;
    this.errorHandler = null;
    return this.currentText();
  }

  // 取消放弃：直接 cancel() 并释放，不等待 onComplete，不保留未完成的中间结果
  async cancel(): Promise<string> {
    this.startToken++;
    this.stopping = true;
    this.clearRotateTimer();
    const engine = this.engine;
    if (engine !== null) {
      try {
        engine.cancel(this.sessionId);
      } catch (error) {
        const e = error as BusinessError;
        console.warn(`[FlowNote] ASR cancel failed: ${e.code}`);
      }
      try {
        engine.shutdown();
      } catch (error) {
        // 忽略释放异常
      }
    }
    this.engine = null;
    this.partial = '';
    this.errorHandler = null;
    this.resolveComplete();
    return this.collected;
  }
}

// 文本朗读：把笔记内容读出来（端侧 TTS，离线）
// 长文本按句号/换行分段顺序朗读，避免单次超出引擎字数限制；支持 stop() 打断与状态回调。
export class TtsState {
  static readonly IDLE: string = 'idle';
  static readonly SPEAKING: string = 'speaking';
  static readonly COMPLETED: string = 'completed';
  static readonly STOPPED: string = 'stopped';
  static readonly ERROR: string = 'error';
}

const TTS_MAX_CHUNK: number = 180;
const TTS_CHUNK_TIMEOUT_MS: number = 120000;

interface ChunkOutcome {
  state: string;
  message: string;
}

@SuppressWarnings({ rules: [SuppressWarningsType.SYSCAP] })
export class TtsReader {
  private engine: textToSpeech.TextToSpeechEngine | null = null;
  private stateListener: ((state: string, message: string) => void) | null = null;
  private pendingResolver: ((outcome: ChunkOutcome) => void) | null = null;
  private pendingTimer: number = -1;
  private currentRequestId: string = '';
  private cancelled: boolean = false;
  private speaking: boolean = false;
  private generation: number = 0;
  private requestSeq: number = 0;
  // 引擎初始化代次与并发创建复用：shutdown 时自增代次，使在途创建完成后立即释放，避免泄漏
  private initToken: number = 0;
  // 朗读会话代次：stop()/shutdown() 自增，使初始化期间的 speak/speakAll 在完成后放弃启动
  private sessionToken: number = 0;
  private enginePromise: Promise<textToSpeech.TextToSpeechEngine | null> | null = null;

  isSpeaking(): boolean {
    return this.speaking;
  }

  private emit(state: string, message: string): void {
    if (this.stateListener !== null) {
      this.stateListener(state, message);
    }
  }

  private clearPendingTimer(): void {
    if (this.pendingTimer !== -1) {
      clearTimeout(this.pendingTimer);
      this.pendingTimer = -1;
    }
  }

  private resolvePending(state: string, message: string): void {
    this.clearPendingTimer();
    if (this.pendingResolver !== null) {
      const resolver = this.pendingResolver;
      this.pendingResolver = null;
      resolver({ state: state, message: message });
    }
  }

  private async createEngineInstance(token: number): Promise<textToSpeech.TextToSpeechEngine | null> {
    let engine: textToSpeech.TextToSpeechEngine | null = null;
    try {
      engine = await textToSpeech.createEngine({ language: 'zh-CN', person: 0, online: 1 });
      // 创建期间若已调用 shutdown（或开始新一轮初始化），立即释放新引擎，避免在途创建泄漏
      if (token !== this.initToken) {
        try {
          engine.shutdown();
        } catch (shutdownError) {
          // 忽略释放异常
        }
        return null;
      }
      const listener: textToSpeech.SpeakListener = {
        onStart: (requestId: string, response: textToSpeech.StartResponse): void => {
          // 开始播报
        },
        onComplete: (requestId: string, response: textToSpeech.CompleteResponse): void => {
          if (requestId === this.currentRequestId) {
            this.resolvePending(TtsState.COMPLETED, '');
          }
        },
        onStop: (requestId: string, response: textToSpeech.StopResponse): void => {
          if (requestId === this.currentRequestId) {
            this.resolvePending(TtsState.STOPPED, '');
          }
        },
        onError: (requestId: string, errorCode: number, errorMessage: string): void => {
          console.warn(`[FlowNote] TTS error: ${errorCode}, ${errorMessage}`);
          if (requestId === this.currentRequestId) {
            this.resolvePending(TtsState.ERROR,
              t("语音朗读出错（") + errorCode.toString() + '）：' + errorMessage);
          }
        }
      };
      engine.setListener(listener);
      this.engine = engine;
      return engine;
    } catch (error) {
      const e = error as BusinessError;
      console.warn(`[FlowNote] TTS init failed: ${e.code}, ${e.message}`);
      return null;
    }
  }

  private async ensureEngine(): Promise<textToSpeech.TextToSpeechEngine | null> {
    if (this.engine !== null) {
      return this.engine;
    }
    // 并发调用复用同一次在途创建，避免重复创建多个引擎
    if (this.enginePromise !== null) {
      return await this.enginePromise;
    }
    this.initToken++;
    const token: number = this.initToken;
    const promise: Promise<textToSpeech.TextToSpeechEngine | null> =
      this.createEngineInstance(token);
    this.enginePromise = promise;
    try {
      const engine: textToSpeech.TextToSpeechEngine | null = await promise;
      if (this.enginePromise === promise) {
        this.enginePromise = null;
      }
      return engine;
    } catch (error) {
      if (this.enginePromise === promise) {
        this.enginePromise = null;
      }
      return null;
    }
  }

  // 按句号/问号/感叹号/分号/换行切分，并按最大长度合并为若干段
  private static splitChunks(text: string): string[] {
    const chunks: string[] = [];
    const cleaned: string = text.replace(/\r/g, '\n').trim();
    if (cleaned.length === 0) {
      return chunks;
    }
    const sentences: string[] = [];
    const boundaries: string = '。！？!?；;\n';
    let start: number = 0;
    for (let i = 0; i < cleaned.length; i++) {
      if (boundaries.indexOf(cleaned.charAt(i)) >= 0) {
        const seg: string = cleaned.substring(start, i + 1).trim();
        if (seg.length > 0) {
          sentences.push(seg);
        }
        start = i + 1;
      }
    }
    const tail: string = cleaned.substring(start).trim();
    if (tail.length > 0) {
      sentences.push(tail);
    }
    let current: string = '';
    for (const s of sentences) {
      if (s.length > TTS_MAX_CHUNK) {
        if (current.length > 0) {
          chunks.push(current);
          current = '';
        }
        for (let p = 0; p < s.length; p += TTS_MAX_CHUNK) {
          const piece: string = s.substring(p, p + TTS_MAX_CHUNK);
          if (piece.trim().length > 0) {
            chunks.push(piece);
          }
        }
      } else if (current.length + s.length > TTS_MAX_CHUNK) {
        chunks.push(current);
        current = s;
      } else {
        current = current + s;
      }
    }
    if (current.length > 0) {
      chunks.push(current);
    }
    return chunks;
  }

  private runChunk(engine: textToSpeech.TextToSpeechEngine,
                   text: string): Promise<ChunkOutcome> {
    return new Promise<ChunkOutcome>((resolve) => {
      this.requestSeq++;
      const requestId: string = 'tts_' + Date.now().toString() + '_' + this.requestSeq.toString();
      this.currentRequestId = requestId;
      this.pendingResolver = (outcome: ChunkOutcome): void => {
        resolve(outcome);
      };
      this.pendingTimer = setTimeout(() => {
        this.resolvePending(TtsState.ERROR, t("语音朗读超时"));
      }, TTS_CHUNK_TIMEOUT_MS);
      try {
        engine.speak(text, { requestId: requestId });
      } catch (error) {
        const e = error as BusinessError;
        this.resolvePending(TtsState.ERROR,
          t("语音朗读启动失败：") + (e.message !== undefined ? e.message : e.code.toString()));
      }
    });
  }

  private async runQueue(engine: textToSpeech.TextToSpeechEngine, chunks: string[],
                         gen: number): Promise<boolean> {
    for (const chunk of chunks) {
      if (this.generation !== gen) {
        return false;
      }
      if (this.cancelled) {
        if (this.generation === gen) {
          this.speaking = false;
          this.emit(TtsState.STOPPED, '');
        }
        return false;
      }
      const outcome: ChunkOutcome = await this.runChunk(engine, chunk);
      if (this.generation !== gen) {
        return false;
      }
      if (outcome.state === TtsState.ERROR) {
        this.speaking = false;
        this.emit(TtsState.ERROR, outcome.message);
        return false;
      }
      if (outcome.state === TtsState.STOPPED || this.cancelled) {
        this.speaking = false;
        this.emit(TtsState.STOPPED, '');
        return false;
      }
    }
    if (this.generation !== gen) {
      return false;
    }
    this.speaking = false;
    this.emit(TtsState.COMPLETED, '');
    return true;
  }

  // 朗读一段文本（长文本自动分段顺序播报）；返回是否成功开始。
  // onState 可选：朗读中 / 已完成 / 已停止 / 出错，便于 UI 展示与手动打断。
  async speak(text: string, onState?: (state: string, message: string) => void): Promise<boolean> {
    if (text.trim().length === 0) {
      return false;
    }
    // 先停止旧播报再绑定新监听器，避免旧请求的 STOPPED 事件误报给新调用方
    if (this.speaking) {
      this.stop();
    }
    const token: number = ++this.sessionToken;
    this.stateListener = onState !== undefined ? onState : null;
    const engine = await this.ensureEngine();
    if (token !== this.sessionToken) {
      return false;
    }
    if (engine === null) {
      this.emit(TtsState.ERROR, t("当前设备不支持端侧语音朗读"));
      return false;
    }
    const chunks: string[] = TtsReader.splitChunks(text);
    if (chunks.length === 0) {
      return false;
    }
    this.cancelled = false;
    this.speaking = true;
    this.generation++;
    const gen: number = this.generation;
    this.emit(TtsState.SPEAKING, '');
    // 后台顺序播放，不阻塞调用方；状态通过回调上报
    this.runQueue(engine, chunks, gen);
    return true;
  }

  // 朗读并等待全部段落播完（供需要等待结果的场景，如端侧技能执行）
  async speakAll(text: string, onState?: (state: string, message: string) => void): Promise<boolean> {
    if (text.trim().length === 0) {
      return false;
    }
    if (this.speaking) {
      this.stop();
    }
    const token: number = ++this.sessionToken;
    this.stateListener = onState !== undefined ? onState : null;
    const engine = await this.ensureEngine();
    if (token !== this.sessionToken) {
      return false;
    }
    if (engine === null) {
      this.emit(TtsState.ERROR, t("当前设备不支持端侧语音朗读"));
      return false;
    }
    const chunks: string[] = TtsReader.splitChunks(text);
    if (chunks.length === 0) {
      return false;
    }
    this.cancelled = false;
    this.speaking = true;
    this.generation++;
    const gen: number = this.generation;
    this.emit(TtsState.SPEAKING, '');
    return await this.runQueue(engine, chunks, gen);
  }

  // 手动打断：停止当前播报并丢弃剩余分段
  stop(): void {
    const wasSpeaking: boolean = this.speaking;
    this.sessionToken++;
    this.cancelled = true;
    this.generation++;
    this.speaking = false;
    this.clearPendingTimer();
    if (this.pendingResolver !== null) {
      const resolver = this.pendingResolver;
      this.pendingResolver = null;
      resolver({ state: TtsState.STOPPED, message: '' });
    }
    if (this.engine !== null) {
      try {
        this.engine.stop();
      } catch (error) {
        const e = error as BusinessError;
        console.warn(`[FlowNote] TTS stop failed: ${e.code}`);
      }
    }
    if (wasSpeaking) {
      this.emit(TtsState.STOPPED, '');
    }
  }

  async shutdown(): Promise<void> {
    // 释放时不再向页面回调状态，避免页面销毁后仍弹提示
    this.stateListener = null;
    this.stop();
    // 使在途创建失效；若引擎正在创建，创建完成后会自行释放
    this.initToken++;
    this.enginePromise = null;
    if (this.engine !== null) {
      const engine = this.engine;
      this.engine = null;
      try {
        engine.shutdown();
      } catch (error) {
        // 忽略释放异常
      }
    }
  }
}

// 本地音频文件播放器：用于播放笔记附带的音频文件（如导入的讲座录音）
// 状态回调：completed 播放完成 / error 播放失败 / stopped 被停止
@SuppressWarnings({ rules: [SuppressWarningsType.SYSCAP] })
export class AudioFilePlayer {
  private player: media.AVPlayer | null = null;
  private file: fileIo.File | null = null;
  private playing: boolean = false;
  private generation: number = 0;
  private onState: ((state: string, message: string) => void) | null = null;

  isPlaying(): boolean {
    return this.playing;
  }

  private release(): void {
    const p: media.AVPlayer | null = this.player;
    this.player = null;
    if (p !== null) {
      try {
        p.release();
      } catch (error) {
        // 忽略释放异常
      }
    }
    if (this.file !== null) {
      try {
        fileIo.closeSync(this.file);
      } catch (error) {
        // 忽略关闭异常
      }
      this.file = null;
    }
  }

  stop(): void {
    this.generation++;
    const wasPlaying: boolean = this.playing;
    const cb = this.onState;
    this.onState = null;
    this.playing = false;
    this.release();
    if (wasPlaying && cb !== null) {
      cb('stopped', '');
    }
  }

  async play(uri: string, onState: (state: string, message: string) => void): Promise<boolean> {
    this.stop();
    this.onState = onState;
    const gen: number = this.generation;
    let path: string = uri;
    if (path.startsWith('file://')) {
      path = path.substring('file://'.length);
    }
    if (path.length === 0) {
      onState('error', t("音频文件不存在"));
      return false;
    }
    const fail = (message: string): void => {
      if (gen === this.generation) {
        this.playing = false;
        this.release();
        const cb = this.onState;
        this.onState = null;
        if (cb !== null) {
          cb('error', message);
        }
      }
    };
    try {
      const stat: fileIo.Stat = fileIo.statSync(path);
      if (stat.size <= 0) {
        fail(t("音频文件为空或已失效"));
        return false;
      }
      const file: fileIo.File = fileIo.openSync(path, fileIo.OpenMode.READ_ONLY);
      this.file = file;
      const player: media.AVPlayer = await media.createAVPlayer();
      if (gen !== this.generation) {
        try {
          player.release();
        } catch (error) {
          // 忽略释放异常
        }
        return false;
      }
      this.player = player;
      this.playing = true;
      player.on('stateChange', (state: media.AVPlayerState) => {
        if (gen !== this.generation || this.player !== player) {
          return;
        }
        if (state === 'initialized') {
          player.prepare().catch(() => {
            fail(t("音频准备失败"));
          });
        } else if (state === 'prepared') {
          player.play().catch(() => {
            fail(t("音频播放失败"));
          });
        } else if (state === 'completed') {
          this.playing = false;
          this.release();
          const cb = this.onState;
          this.onState = null;
          if (cb !== null) {
            cb('completed', '');
          }
        }
      });
      player.on('error', (err: BusinessError) => {
        console.warn(`[FlowNote] audio player error: ${err.code}`);
        fail(t("音频播放失败，文件可能已失效"));
      });
      player.fdSrc = { fd: file.fd, offset: 0, length: stat.size };
      return true;
    } catch (error) {
      const e = error as BusinessError;
      const msg: string = e.message !== undefined && e.message.length > 0 ? e.message : t("无法读取音频文件");
      fail(t("音频播放失败：") + msg);
      return false;
    }
  }
}
