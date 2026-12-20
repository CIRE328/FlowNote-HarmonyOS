// MediaImportService.ets
// 音视频导入：用系统 AVMetadataExtractor 提取元数据（时长/标题/格式/采样率等）。
//
// 【能力来源（已对照本机 HarmonyOS API 26 SDK 核实）】
//  - media.createAVMetadataExtractor() + fdSrc + fetchMetadata()（@kit.MediaKit）
//    端侧提取，数据不出设备。
// 【数据诚实】AVMetadataExtractor 只能取「元数据」，不能把音视频内容转成文字——
//    因此「内容转写」走云端 /audio/transcriptions（见 CloudLLMService.transcribeAudio）。
//    OpenAI 兼容转写接口通常同时接受音频与 mp4 等容器，故视频文件直接上传转写；
//    程序先用 CloudLLMService.probeAudioSupport 探测所接服务是否提供该接口，
//    支持则正常转写，不支持则弹窗提示并暂不开放内容转写（仍可导入媒体信息）。

import { t } from './I18nService';
import { media } from '@kit.MediaKit';
import { fileIo } from '@kit.CoreFileKit';
import { BusinessError, SuppressWarnings, SuppressWarningsType } from '@kit.BasicServicesKit';
import { OfflineAudioTranscriber, OfflineTranscribeOptions,
         OfflineTranscribeResult } from './AICapabilityService';

export interface MediaMetadataResult {
  success: boolean;
  title: string;
  duration: string;    // 已格式化为 mm:ss（若可解析）
  mimeType: string;
  sampleRate: string;
  trackCount: string;
  hasAudio: string;
  hasVideo: string;
  message: string;
}

@SuppressWarnings({ rules: [SuppressWarningsType.SYSCAP] })
export class MediaImportService {

  static async extractMetadata(sandboxPath: string): Promise<MediaMetadataResult> {
    let file: fileIo.File | null = null;
    try {
      file = fileIo.openSync(sandboxPath, fileIo.OpenMode.READ_ONLY);
      const stat: fileIo.Stat = fileIo.statSync(file.fd);
      const extractor: media.AVMetadataExtractor = await media.createAVMetadataExtractor();
      try {
        extractor.fdSrc = { fd: file.fd, offset: 0, length: stat.size };
        const meta: media.AVMetadata = await extractor.fetchMetadata();
        return {
          success: true,
          title: meta.title !== undefined ? meta.title : '',
          duration: MediaImportService.formatDuration(meta.duration !== undefined ? meta.duration : ''),
          mimeType: meta.mimeType !== undefined ? meta.mimeType : '',
          sampleRate: meta.sampleRate !== undefined ? meta.sampleRate : '',
          trackCount: meta.trackCount !== undefined ? meta.trackCount : '',
          hasAudio: meta.hasAudio !== undefined ? meta.hasAudio : '',
          hasVideo: meta.hasVideo !== undefined ? meta.hasVideo : '',
          message: t("元数据提取成功")
        };
      } finally {
        await extractor.release();
      }
    } catch (error) {
      const e: BusinessError = error as BusinessError;
      return {
        success: false,
        title: '', duration: '', mimeType: '', sampleRate: '', trackCount: '',
        hasAudio: '', hasVideo: '',
        message: t("元数据提取失败：") + e.message
      };
    } finally {
      if (file !== null) {
        try { fileIo.closeSync(file); } catch (e) { /* 忽略 */ }
      }
    }
  }

  // 导入音频 · 端侧离线转写：
  //   - .wav：直读 PCM 16-bit，转 16kHz 单声道后 56s 切片 writeAudio 喂流并拼接
  //   - 其他格式：如实提示不支持直接解码，可改为 WAV 或使用云端转写
  static async offlineTranscribe(sandboxPath: string, fileName: string,
                                 options?: OfflineTranscribeOptions): Promise<OfflineTranscribeResult> {
    const started: number = Date.now();
    const dot: number = fileName.lastIndexOf('.');
    const suffix: string = dot >= 0 ? fileName.substring(dot + 1).toLowerCase() : '';
    if (suffix !== 'wav') {
      return {
        ok: false,
        text: '',
        source: t("导入音频 · 端侧离线转写"),
        error: t("端侧离线转写目前仅直接支持 WAV（PCM 16-bit）；.") + suffix +
          t(" 需先转为 WAV，或开启云端转写"),
        slices: 0,
        durationMs: Date.now() - started,
        cancelled: false
      };
    }
    return await OfflineAudioTranscriber.transcribeFile(sandboxPath, options);
  }

  // 把元数据拼成一段可读摘要，作为音视频笔记的正文
  static summarize(m: MediaMetadataResult, fileName: string): string {
    const lines: string[] = [t("已导入音视频：") + fileName];
    if (m.title.length > 0) {
      lines.push(t("标题：") + m.title);
    }
    if (m.duration.length > 0) {
      lines.push(t("时长：") + m.duration);
    }
    if (m.mimeType.length > 0) {
      lines.push(t("格式：") + m.mimeType);
    }
    if (m.sampleRate.length > 0) {
      lines.push(t("采样率：") + m.sampleRate + ' Hz');
    }
    if (m.trackCount.length > 0) {
      lines.push(t("轨道数：") + m.trackCount);
    }
    return lines.join('\n');
  }

  // 时长字符串格式化：AVMetadata.duration 通常是毫秒字符串，转成 mm:ss；无法解析时原样返回
  private static formatDuration(raw: string): string {
    if (raw.length === 0) {
      return '';
    }
    const ms: number = parseInt(raw, 10);
    if (!isNaN(ms) && ms > 0) {
      const totalSec: number = Math.floor(ms / 1000);
      const m: number = Math.floor(totalSec / 60);
      const s: number = totalSec % 60;
      const mm: string = m < 10 ? '0' + m.toString() : m.toString();
      const ss: string = s < 10 ? '0' + s.toString() : s.toString();
      return mm + ':' + ss;
    }
    return raw;
  }
}
