// CapturePage.ets
// 环节 1：课堂采集（全部使用真实设备与端侧 AI 能力，无文字模拟）
// 主界面只保留核心操作；说明性文字统一收进左上角菜单「功能说明」。

import { t } from '../model/I18nService';
import { StudySession, NoteItem, NoteSource, VerifyState, MediaType,
         StudyScene, SceneUtil, formatElapsedMinutes } from '../model/DataModels';
import { StorageService } from '../model/StorageService';
import { MaterialStore, MaterialOrigin, MaterialLang } from '../model/MaterialStore';
import { ProfileSnapshotStore } from '../model/ProfileSnapshotStore';
import { CaptureResult, DeviceService } from '../model/DeviceService';
import { DeviceTypeService } from '../model/DeviceTypeService';
import { AICapabilityService, SpeechSession, OfflineTranscribeOptions,
         OfflineTranscribeResult } from '../model/AICapabilityService';
import { DocumentParseService } from '../model/DocumentParseService';
import { MediaImportService } from '../model/MediaImportService';
import { CloudLLMService } from '../model/CloudLLMService';
import { LLMConfigService } from '../model/LLMConfigService';
import { Theme } from '../components/Theme';
import { HandwritingBoard } from '../components/HandwritingBoard';
import { CameraCapturePanel } from '../components/CameraCapturePanel';
import { formatTime } from '../model/DataModels';

import { showToast, hostAbilityContext } from '../components/SafeUi';

@Component
export struct CapturePage {
  @StorageProp('flownote_lang') language: string = 'zh-CN';
  @StorageLink('flownote_sessions') @Watch('onSessionChanged') sessions: StudySession[] = [];
  @StorageLink('flownote_active_id') @Watch('onSessionChanged') activeId: string = '';
  // 全屏沉浸式布局：页面内容需要避开悬浮顶栏与底部胶囊 Tab 栏
  @StorageLink('flownote_avoid_top_px') avoidTopPx: number = 0;
  @StorageLink('flownote_avoid_bottom_px') avoidBottomPx: number = 0;
  @State busy: boolean = false;          // 拍照/选图识别中
  @State busyText: string = '';
  @State voiceActive: boolean = false;   // 语音识别进行中
  @State voiceText: string = '';         // 实时转写文本
  @State lastImageUri: string = '';
  @State doubtText: string = '';
  @State elapsedMs: number = 0;
  // 统一的全屏内容覆盖层：handwriting=手写批注，camera=拍照取景
  @State showCover: boolean = false;
  @State coverType: string = '';
  @State translateEnabled: boolean = false;   // 采集后自动翻译（走云端大模型）
  @State targetLang: string = 'en';           // 'en'=中→英, 'zh'=英→中
  @State importBusy: boolean = false;         // 文档/音视频解析中
  @State importBusyText: string = '';
  @State offlineTranscribing: boolean = false; // 导入音频端侧离线转写中
  private offlineCancel: boolean = false;      // 用户点击取消离线转写
  @State transcribeOpen: boolean = true;      // 当前所接大模型是否支持内容转写（不支持则暂不开放）
  @State transcribeHint: string = '';         // 不支持/未配置时的界面提示
  @State pressedTile: number = -1;            // 快捷入口按压反馈
  onGoNotes?: () => void;

  private speech: SpeechSession | null = null;
  // 语音启动/停止互斥标记与发起时锁定的目标会话，避免连点重入与写错会话
  private voiceStarting: boolean = false;
  private voiceStopping: boolean = false;
  private voiceTargetSessionId: string = '';
  private timerId: number = -1;
  private idSeq: number = 0;
  // 会话列表被清空时的占位会话：用户此时采集会先把它落盘成真实会话
  private emptySession: StudySession | null = null;
  // 组件是否已销毁：销毁后异步结果不再写回界面（普通切换 Tab 不会置位，任务可继续完成）
  private destroyed: boolean = false;
  // 每个翻译/转写请求使用独立取消键，避免并发请求互相覆盖取消标记
  private translateSeq: number = 0;
  private activeTranslateKeys: string[] = [];
  private transcribeSeq: number = 0;
  private transcribeCancelKey: string = '';
  // 云端转写能力改为按需探测：仅在用户触发「导入音视频」时检查，避免一进采集页就发出云端请求
  private capChecked: boolean = false;
  // 选图进行中互斥，避免连点重复打开选择器
  private imagePicking: boolean = false;

  // 同一毫秒内连续生成也不会冲突的本地 id
  private nextId(prefix: string): string {
    this.idSeq++;
    return prefix + Date.now().toString() + '-' + this.idSeq.toString();
  }

  // 课堂计时：以会话创建时间为起点，作为所有笔记的时间轴基准
  aboutToAppear(): void {
    this.destroyed = false;
    this.offlineCancel = false;
    this.scheduleElapsedTick();
  }

  // 会话切换或会话列表变化时重置计时基准，避免顶部「距创建」滞后最长 60 秒
  onSessionChanged(): void {
    if (this.destroyed) {
      return;
    }
    if (this.timerId !== -1) {
      clearTimeout(this.timerId);
      this.timerId = -1;
    }
    this.scheduleElapsedTick();
  }

  // 距创建时长精确到分钟：对齐到下一个整分钟再刷新，避免每秒无效重渲染
  private scheduleElapsedTick(): void {
    this.elapsedMs = Math.max(0, Date.now() - this.currentSession().createdAt);
    const remainMs: number = 60000 - (this.elapsedMs % 60000);
    this.timerId = setTimeout(() => {
      if (this.destroyed) {
        return;
      }
      this.scheduleElapsedTick();
    }, remainMs);
  }

  // 把「距会话创建」的时长格式化（统一精确到分钟），具体格式见 formatElapsedMinutes
  private elapsedText(): string {
    return formatElapsedMinutes(this.elapsedMs);
  }

  aboutToDisappear(): void {
    this.destroyed = true;
    if (this.timerId !== -1) {
      clearTimeout(this.timerId);
      this.timerId = -1;
    }
    if (this.speech !== null) {
      // 组件销毁时才放弃采集：普通切换 Tab 不会触发，避免误触打断任务
      this.speech.cancel();
      this.speech = null;
    }
    // 取消仍在进行的云端转写/翻译与端侧离线转写，避免销毁后继续占用资源
    this.offlineCancel = true;
    if (this.transcribeCancelKey.length > 0) {
      CloudLLMService.cancel(this.transcribeCancelKey);
      this.transcribeCancelKey = '';
    }
    for (const key of this.activeTranslateKeys) {
      CloudLLMService.cancel(key);
    }
    this.activeTranslateKeys = [];
  }

  private currentSession(): StudySession {
    for (const session of this.sessions) {
      if (session.id === this.activeId) {
        return session;
      }
    }
    if (this.sessions.length === 0) {
      // 清除数据后会话为空：复用同一个占位会话，避免界面读取 undefined，
      // 也保证用户在采集页切换的「课堂内/课下」场景能带到新会话里。
      if (this.emptySession === null) {
        this.emptySession = new StudySession(
          's_' + Date.now().toString() + '_' + Math.floor(Math.random() * 1000).toString(),
          t("新学习会话"), '', Date.now(),
          DeviceTypeService.categoryLabel(DeviceTypeService.detect().autoCategory));
      }
      return this.emptySession;
    }
    return this.sessions[0];
  }

  // 写入前确保存在真实会话：会话列表为空时把占位会话落盘
  private ensureSession(): StudySession {
    const session: StudySession = this.currentSession();
    if (this.sessions.length === 0) {
      this.emptySession = null;
      this.sessions = [session];
      this.activeId = session.id;
      StorageService.saveSessionsChecked(this.sessions);
    }
    return session;
  }

  // 按会话 ID 查找目标会话；targetSessionId 为空表示写入当前会话，找不到时返回 null（不再错写到别的会话）
  private sessionForCommit(targetSessionId: string): StudySession | null {
    if (targetSessionId.length === 0) {
      return this.ensureSession();
    }
    for (const session of this.sessions) {
      if (session.id === targetSessionId) {
        return session;
      }
    }
    return null;
  }

  // 统一把一条笔记写入指定会话（异步采集在发起时就锁定会话 ID）并持久化，返回是否写入成功
  private async commitNote(note: NoteItem, targetSessionId: string = ''): Promise<boolean> {
    if (this.destroyed) {
      return false;
    }
    const session: StudySession | null = this.sessionForCommit(targetSessionId);
    if (session === null) {
      // 发起时所在的会话已被删除/清空：丢弃结果，避免写进无关会话
      return false;
    }
    // 相对会话开始的时间戳：多模态时间轴对齐的基准
    const offset: number = Math.max(0, Date.now() - session.createdAt);
    note.timestamp = offset;
    // 来源标注追加时间码，便于在笔记页按时间轴定位
    note.sourceRef = note.sourceRef + ' · ' + formatTime(offset);
    session.notes.push(note);
    const saved: boolean = await StorageService.saveSessionsChecked(this.sessions);
    if (!saved) {
      const idx: number = session.notes.indexOf(note);
      if (idx >= 0) {
        session.notes.splice(idx, 1);
      }
      this.sessions = [...this.sessions];
      return false;
    }
    this.sessions = [...this.sessions];   // 触发响应式刷新
    // 采集结果同步进入总资料库（手写图片笔记在 saveHandwriting 中单独写入）
    this.mirrorNoteToMaterial(note, session, offset);
    // 开启翻译时，对非译文笔记异步生成译文（fire-and-forget，译文不会再次触发翻译）
    if (this.translateEnabled && note.source !== NoteSource.TRANSLATION &&
      note.text.trim().length > 0 && !this.isOcrPlaceholder(note.text)) {
      this.translateText(note.text, session.id, this.targetLangLabel());
    }
    return true;
  }

  private isOcrPlaceholder(text: string): boolean {
    return text.trim().startsWith(t("（未识别到文字"));
  }

  // 把采集得到的笔记同步为资料库条目，供资料库查看、整理与编辑
  private materialOriginFor(note: NoteItem): string {
    if (note.source === NoteSource.OCR) {
      return MaterialOrigin.OCR;
    }
    if (note.source === NoteSource.AUDIO || note.source === NoteSource.RECORDING) {
      return MaterialOrigin.ASR;
    }
    if (note.source === NoteSource.DOCUMENT || note.source === NoteSource.MEDIA) {
      return MaterialOrigin.IMPORT;
    }
    return MaterialOrigin.PASTE;
  }

  // 简单语种判定：拉丁字母占比明显高于汉字时视为外文资料
  private detectMaterialLang(text: string): string {
    let cjk: number = 0;
    let latin: number = 0;
    const n: number = Math.min(text.length, 600);
    for (let i = 0; i < n; i++) {
      const c: number = text.charCodeAt(i);
      if (c >= 0x4E00 && c <= 0x9FFF) {
        cjk++;
      } else if ((c >= 65 && c <= 90) || (c >= 97 && c <= 122)) {
        latin++;
      }
    }
    if (latin > 20 && cjk < latin * 0.3) {
      return MaterialLang.EN;
    }
    return MaterialLang.ZH;
  }

  private async mirrorNoteToMaterial(note: NoteItem, session: StudySession, offset: number): Promise<void> {
    if (note.source === NoteSource.TRANSLATION) {
      return;
    }
    // 手写图片笔记已在 saveHandwriting 中写入资料库，避免重复
    if (note.source === NoteSource.HANDWRITING && note.mediaType === MediaType.IMAGE) {
      return;
    }
    const content: string = note.text.trim();
    // 空内容与 OCR 失败占位文案不进入资料库，避免污染资料统计与画像
    if (content.length === 0 || this.isOcrPlaceholder(content)) {
      return;
    }
    try {
      const added: boolean = await MaterialStore.add({
        id: note.id,
        title: note.sourceLabel() + ' · ' + formatTime(offset),
        content: content,
        course: session.course,
        scene: session.scene,
        lang: this.detectMaterialLang(content),
        origin: this.materialOriginFor(note),
        category: '',
        summary: '',
        mediaUri: note.mediaType === MediaType.IMAGE ? note.mediaUri : '',
        createdAt: Date.now()
      });
      if (!added) {
        showToast(this.getUIContext(), { message: t("资料库同步失败，笔记已保存"), duration: 2400 });
        return;
      }
      await ProfileSnapshotStore.refresh(this.sessions);
    } catch (error) {
      console.warn('[FlowNote] mirror note to materials error: ' + JSON.stringify(error));
    }
  }

  // 用云端大模型翻译一段文本，结果写入发起时锁定会话，作为一条「待核对」译文笔记
  private async translateText(text: string, targetSessionId: string, langLabel: string): Promise<void> {
    const cancelKey: string = 'capture-translate-' + (++this.translateSeq).toString();
    this.activeTranslateKeys.push(cancelKey);
    try {
      const config = await LLMConfigService.load();
      if (this.destroyed) {
        return;
      }
      if (!LLMConfigService.isFeatureEnabled(config, 'captureTranslate')) {
        showToast(this.getUIContext(), {
          message: t("采集后自动翻译未开启（总开关或详细功能设置关闭），未生成译文"),
          duration: 2400
        });
        return;
      }
      const target: string = langLabel === t("中→英") ? t("英语") : t("中文");
      const result = await CloudLLMService.translate(text, target, config, cancelKey);
      if (this.destroyed) {
        return;
      }
      if (result.ok && result.content.trim().length > 0) {
        const translated: string = result.content.trim();
        const note = new NoteItem(
          this.nextId('trans-'),
          translated,
          NoteSource.TRANSLATION,
          t("云端翻译 · ") + langLabel,
          0,
          0.7
        );
        note.originalText = text;
        note.verify = VerifyState.DOUBT;   // 云端生成，需核对
        if (await this.commitNote(note, targetSessionId)) {
          showToast(this.getUIContext(), { message: t("已生成译文笔记"), duration: 1800 });
        }
      } else if (result.cancelled !== true) {
        showToast(this.getUIContext(), { message: t("翻译失败：") + result.error, duration: 2600 });
      }
    } catch (error) {
      console.warn('[FlowNote] translate error: ' + JSON.stringify(error));
    } finally {
      const idx: number = this.activeTranslateKeys.indexOf(cancelKey);
      if (idx >= 0) {
        this.activeTranslateKeys.splice(idx, 1);
      }
    }
  }

  private targetLangLabel(): string {
    return this.targetLang === 'en' ? t("中→英") : t("英→中");
  }

  // ===== 课下采集：导入文档（PDF / DOCX / PPTX），端侧解析文字 =====
  private async importDocument(): Promise<void> {
    if (this.importBusy) {
      return;
    }
    this.importBusy = true;
    this.importBusyText = t("正在选择文档…");
    try {
      const context = hostAbilityContext(this.getUIContext());
      if (context === null) {
        showToast(this.getUIContext(), { message: t("文档解析失败，请重试"), duration: 2400 });
        return;
      }
      const picked = await DeviceService.pickDocument(context, [
        'PDF|.pdf', 'Word|.docx', 'PPT|.pptx'
      ]);
      if (!picked.success) {
        showToast(this.getUIContext(), { message: picked.message, duration: 2200 });
        return;
      }
      const suffix: string = DeviceService.fileSuffix(picked.fileName);
      if (suffix !== 'pdf' && suffix !== 'docx' && suffix !== 'pptx') {
        showToast(this.getUIContext(), { message: t("仅支持 PDF / Word / PPT 文档"), duration: 2200 });
        return;
      }
      // 解析前锁定目标会话，避免等待期间切换会话导致结果写错地方
      const targetSessionId: string = this.ensureSession().id;
      this.importBusyText = t("正在解析文档…");
      let sandboxPath: string = '';
      try {
        sandboxPath = DeviceService.copyUriToSandbox(context, picked.uri, '.' + suffix);
      } catch (error) {
        showToast(this.getUIContext(), { message: t("读取文件失败"), duration: 2200 });
        return;
      }
      const result = await DocumentParseService.parse(sandboxPath, suffix);
      if (this.destroyed) {
        DeviceService.removeSandboxFile(sandboxPath);
        return;
      }

      if (result.success && result.text.trim().length > 0) {
        let text: string = result.text.trim();
        if (text.length > 3000) {
          text = text.substring(0, 3000) + t("\n…（内容过长已截断，完整内容见原始文件）");
        }
        const note = new NoteItem(
          this.nextId('doc-'),
          text,
          NoteSource.DOCUMENT,
          t("导入文档 · ") + picked.fileName + t(" · 端侧解析"),
          0,
          0.85
        );
        // 保存沙箱副本路径，避免系统选择器临时授权过期后无法再次打开
        note.mediaUri = sandboxPath;
        note.mediaType = MediaType.DOCUMENT;
        if (!(await this.commitNote(note, targetSessionId))) {
          // 目标会话已不存在或保存失败：回收沙箱副本
          DeviceService.removeSandboxFile(sandboxPath);
          return;
        }
        showToast(this.getUIContext(), { message: result.message + t("，已加入笔记"), duration: 2200 });
      } else if (suffix === 'pdf') {
        DeviceService.removeSandboxFile(sandboxPath);
        // 扫描件/图片型 PDF 自动 OCR 后仍识别不出：弹窗提示
        this.getUIContext().showAlertDialog({
          title: t("PDF 识别失败"),
          message: result.message,
          autoCancel: true,
          alignment: DialogAlignment.Center,
          confirm: {
            value: t("知道了"),
            action: () => {}
          }
        });
      } else {
        DeviceService.removeSandboxFile(sandboxPath);
        showToast(this.getUIContext(), { message: result.message, duration: 2600 });
      }
    } catch (error) {
      showToast(this.getUIContext(), { message: t("文档解析失败，请重试"), duration: 2400 });
    } finally {
      this.importBusy = false;
      this.importBusyText = '';
    }
  }

  // ===== 课下采集：导入音视频，提取元数据；音频可走云端转写 =====
  private async importMedia(): Promise<void> {
    if (this.importBusy) {
      return;
    }
    this.importBusy = true;
    this.importBusyText = t("正在选择音视频…");
    try {
      await this.doImportMedia();
    } catch (error) {
      showToast(this.getUIContext(), { message: t("导入音视频失败，请重试"), duration: 2400 });
    } finally {
      this.importBusy = false;
      this.importBusyText = '';
    }
  }

  // 统一更新导入进度文案与复位导入状态，避免在长流程中反复直接赋值状态变量
  private setImportProgress(text: string): void {
    this.importBusyText = text;
  }

  private finishImport(): void {
    this.importBusy = false;
    this.importBusyText = '';
  }

  private async doImportMedia(): Promise<void> {
    // 用户首次触发音视频导入时再探测云端转写能力（只探测一次，不阻塞导入流程）
    if (!this.capChecked) {
      this.capChecked = true;
      this.checkTranscribeCapability();
    }
    const context = hostAbilityContext(this.getUIContext());
    if (context === null) {
      showToast(this.getUIContext(), { message: t("导入音视频失败，请重试"), duration: 2400 });
      return;
    }
    const picked = await DeviceService.pickDocument(context, [
      t("音频|.mp3,.m4a,.wav,.aac,.flac"), t("视频|.mp4,.mov,.mkv")
    ]);
    if (!picked.success) {
      showToast(this.getUIContext(), { message: picked.message, duration: 2200 });
      return;
    }
    const suffix: string = DeviceService.fileSuffix(picked.fileName);
    const isAudio: boolean = suffix === 'mp3' || suffix === 'm4a' || suffix === 'wav' ||
      suffix === 'aac' || suffix === 'flac';
    // 导入前锁定目标会话，避免异步转写结果写入切换后的其他会话
    const targetSessionId: string = this.ensureSession().id;
    this.setImportProgress(t("正在读取媒体信息…"));
    let sandboxPath: string = '';
    try {
      sandboxPath = DeviceService.copyUriToSandbox(context, picked.uri, '.' + suffix);
    } catch (error) {
      this.finishImport();
      showToast(this.getUIContext(), { message: t("读取文件失败"), duration: 2200 });
      return;
    }

    const meta = await MediaImportService.extractMetadata(sandboxPath);
    if (this.destroyed) {
      DeviceService.removeSandboxFile(sandboxPath);
      this.finishImport();
      return;
    }
    if (!meta.success) {
      DeviceService.removeSandboxFile(sandboxPath);
      this.finishImport();
      showToast(this.getUIContext(), { message: meta.message, duration: 2600 });
      return;
    }

    // 先生成一条「媒体信息」笔记
    const summary: string = MediaImportService.summarize(meta, picked.fileName);
    const note = new NoteItem(
      this.nextId('media-'),
      summary,
      NoteSource.MEDIA,
      t("导入音视频 · ") + picked.fileName,
      0,
      0.9
    );
    // 使用沙箱副本路径，确保重启后仍可访问
    note.mediaUri = sandboxPath;
    note.mediaType = isAudio ? MediaType.AUDIO : MediaType.VIDEO;
    if (!(await this.commitNote(note, targetSessionId))) {
      DeviceService.removeSandboxFile(sandboxPath);
      this.finishImport();
      showToast(this.getUIContext(), { message: t("操作失败，请重试"), duration: 2200 });
      return;
    }

    // 音频优先走端侧离线转写（WAV 直读 → 16kHz 单声道 PCM → 56s 切片喂流）
    let offlineReason: string = '';
    if (isAudio) {
      this.offlineCancel = false;
      this.offlineTranscribing = true;
      this.setImportProgress(t("端侧离线转写中…"));
      const options: OfflineTranscribeOptions = {
        onProgress: (done: number, total: number): void => {
          this.setImportProgress(t("端侧离线转写 ") + done.toString() + '/' + total.toString() + t(" 段"));
        },
        isCancelled: (): boolean => {
          return this.offlineCancel;
        }
      };
      let offline: OfflineTranscribeResult = {
        ok: false, text: '', source: t("导入音频 · 端侧离线转写"), error: '',
        slices: 0, durationMs: 0, cancelled: false
      };
      try {
        offline = await MediaImportService.offlineTranscribe(sandboxPath, picked.fileName, options);
      } catch (error) {
        offline.error = t("端侧离线转写异常，已保留媒体信息");
      } finally {
        this.offlineTranscribing = false;
      }
      if (this.destroyed) {
        return;
      }
      if (offline.cancelled) {
        this.finishImport();
        showToast(this.getUIContext(), { message: t("已取消转写（已保留媒体信息）"), duration: 2400 });
        return;
      }
      if (offline.ok && offline.text.trim().length > 0) {
        const text: string = offline.text.trim();
        const offNote = new NoteItem(
          this.nextId('media-offline-'),
          text,
          NoteSource.AUDIO,
          offline.source + ' · ' + picked.fileName,
          0,
          0.85
        );
        offNote.mediaUri = sandboxPath;
        offNote.mediaType = MediaType.AUDIO;
        offNote.verify = VerifyState.DOUBT;
        const offCommitted: boolean = await this.commitNote(offNote, targetSessionId);
        this.finishImport();
        if (!offCommitted) {
          showToast(this.getUIContext(), { message: t("操作失败，请重试"), duration: 2200 });
          return;
        }
        showToast(this.getUIContext(), {
          message: t("端侧离线转写完成（") + offline.slices.toString() + t(" 段）并加入笔记"),
          duration: 2200
        });
        return;
      }
      offlineReason = offline.error;
    }

    // 音视频内容转写：先由程序探测所接大模型是否支持 /audio/transcriptions
    this.setImportProgress(t("正在检测云端转写能力…"));
    const transKey: string = 'capture-transcribe-' + (++this.transcribeSeq).toString();
    this.transcribeCancelKey = transKey;
    const config = await LLMConfigService.load();
    if (this.destroyed) {
      this.transcribeCancelKey = '';
      return;
    }
    if (!LLMConfigService.isFeatureEnabled(config, 'audioTranscribe')) {
      this.transcribeCancelKey = '';
      this.finishImport();
      let featureReason: string = t("已在「详细功能设置」中关闭");
      if (!config.enabled) {
        featureReason = t("云端大模型总开关未开启");
      } else if (!LLMConfigService.ready(config)) {
        featureReason = t("云端配置不完整");
      }
      let hint: string = '';
      if (isAudio) {
        hint = t("云端转写") + featureReason + t("，仅使用端侧离线转写");
        if (offlineReason.length > 0) {
          hint = hint + t("（端侧离线转写不可用：") + offlineReason + '）';
        }
      } else {
        hint = t("云端视频内容转写") + featureReason + t("，仅保留媒体信息");
      }
      showToast(this.getUIContext(), { message: hint, duration: 3000 });
      return;
    }
    const cap = await CloudLLMService.probeAudioSupport(config, transKey);
    if (this.destroyed) {
      this.transcribeCancelKey = '';
      return;
    }
    if (cap.status === 'unconfigured' || cap.status === 'unsupported') {
      this.transcribeCancelKey = '';
      this.finishImport();
      this.markTranscribeClosed(cap.status);
      const kindLabel: string = isAudio ? t("音频") : t("视频");
      const reason: string = cap.status === 'unconfigured'
        ? t("尚未开启或未完整配置云端大模型（") + cap.detail + '）。'
        : t("当前接入的大模型服务不支持音频转写接口（") + cap.detail + '）。';
      const localHint: string = offlineReason.length > 0
        ? t("端侧离线转写不可用：") + offlineReason + '。' : '';
      this.showTranscribeDialog(t("内容转写暂不开放"),
        localHint + reason + t("暂不开放") + kindLabel + t("内容转写，已仅保留媒体信息。"));
      return;
    }
    if (cap.status === 'auth_error') {
      this.transcribeCancelKey = '';
      this.finishImport();
      showToast(this.getUIContext(), { message: cap.detail + t("，无法转写（已保留媒体信息）"), duration: 3000 });
      return;
    }

    // supported：正常转写；unknown：按真实请求结果再判定
    this.transcribeOpen = true;
    this.transcribeHint = '';
    this.setImportProgress(isAudio ? t("正在云端转写音频…") : t("正在云端转写视频内容…"));
    const trans = await CloudLLMService.transcribeAudio(sandboxPath, config, transKey);
    this.transcribeCancelKey = '';
    if (this.destroyed) {
      return;
    }
    if (trans.ok && trans.content.trim().length > 0) {
      const transNote = new NoteItem(
        this.nextId('media-asr-'),
        trans.content.trim(),
        isAudio ? NoteSource.AUDIO : NoteSource.MEDIA,
        (isAudio ? t("音频转写 · 云端生成 · ") : t("视频内容转写 · 云端生成 · ")) + picked.fileName,
        0,
        0.7
      );
      transNote.mediaUri = sandboxPath;
      transNote.mediaType = isAudio ? MediaType.AUDIO : MediaType.VIDEO;
      transNote.verify = VerifyState.DOUBT;
      const transCommitted: boolean = await this.commitNote(transNote, targetSessionId);
      if (transCommitted) {
        showToast(this.getUIContext(), { message: (isAudio ? t("音频") : t("视频")) + t("内容已转写并加入笔记"), duration: 2200 });
      } else {
        showToast(this.getUIContext(), { message: t("操作失败，请重试"), duration: 2200 });
      }
    } else if (trans.statusCode === 400 || trans.statusCode === 404 ||
      trans.statusCode === 405 || trans.statusCode === 415 || trans.statusCode === 501) {
      // 真实请求证实接口不存在/不支持：记为不支持并弹窗，暂不开放该功能
      CloudLLMService.markAudioUnsupported(config, trans.error);
      this.markTranscribeClosed('unsupported');
      this.showTranscribeDialog(t("内容转写暂不开放"),
        t("当前接入的大模型服务不支持音频转写接口（") + trans.error + '）。' +
        t("暂不开放内容转写，已仅保留媒体信息。"));
    } else if (trans.cancelled !== true) {
      showToast(this.getUIContext(), {
        message: (isAudio ? t("音频") : t("视频")) + t("转写失败：") + trans.error + t("（已保留媒体信息）"),
        duration: 3000
      });
    }
    this.finishImport();
  }

  // 探测当前所接大模型是否支持内容转写；不支持/未配置时界面提示并暂不开放
  private async checkTranscribeCapability(): Promise<void> {
    try {
      const config = await LLMConfigService.load();
      if (!LLMConfigService.isFeatureEnabled(config, 'audioTranscribe')) {
        let reason: string = t("云端转写已在「详细功能设置」中关闭");
        if (!config.enabled) {
          reason = t("云端大模型总开关未开启");
        } else if (!LLMConfigService.ready(config)) {
          reason = t("云端配置不完整");
        }
        this.transcribeOpen = false;
        this.transcribeHint = t("内容转写：") + reason + t("，仅使用端侧离线转写");
        return;
      }
      const cap = await CloudLLMService.probeAudioSupport(config);
      if (cap.status === 'unconfigured' || cap.status === 'unsupported') {
        this.markTranscribeClosed(cap.status);
      } else {
        this.transcribeOpen = true;
        this.transcribeHint = '';
      }
    } catch (error) {
      this.transcribeOpen = true;
      this.transcribeHint = '';
    }
  }

  private markTranscribeClosed(status: string): void {
    this.transcribeOpen = false;
    this.transcribeHint = status === 'unconfigured'
      ? t("内容转写：未配置云端大模型，暂不开放")
      : t("内容转写：当前模型不支持，暂不开放");
  }

  private showTranscribeDialog(title: string, message: string): void {
    this.getUIContext().showAlertDialog({
      title: title,
      message: message,
      autoCancel: true,
      alignment: DialogAlignment.Center,
      confirm: {
        value: t("知道了"),
        action: () => {}
      }
    });
  }

  // ===== 采集 1：拍照 + OCR（先进入取景预览，用户点「确定拍照」后再识别） =====
  private capturePhoto(): void {
    this.coverType = 'camera';
    this.showCover = true;
  }

  private async onCameraCaptured(result: CaptureResult): Promise<void> {
    this.showCover = false;
    if (!result.success) {
      showToast(this.getUIContext(), { message: result.message, duration: 2200 });
      return;
    }
    this.lastImageUri = result.uri;
    await this.recognizeIntoNote(result.uri, t("拍照"));
  }

  // ===== 采集 2：相册选图 + OCR =====
  private async pickAndRecognize(): Promise<void> {
    if (this.imagePicking || this.busy) {
      return;
    }
    this.imagePicking = true;
    this.busy = true;
    this.busyText = t("正在选择图片…");
    let uri: string = '';
    try {
      const context = hostAbilityContext(this.getUIContext());
      if (context === null) {
        showToast(this.getUIContext(), { message: t("选图失败，请重试"), duration: 2200 });
        return;
      }
      const result = await DeviceService.pickFromGallery(context);
      if (!result.success) {
        showToast(this.getUIContext(), { message: result.message, duration: 2200 });
        return;
      }
      // 相册返回的是临时授权 URI，必须复制到应用沙箱后再持久化，否则重启或授权过期后图片失效
      try {
        const rawSuffix: string = DeviceService.fileSuffix(DeviceService.fileNameFromUri(result.uri));
        const suffix: string = rawSuffix.length > 0 ? '.' + rawSuffix : '.jpg';
        const sandboxPath: string = DeviceService.copyUriToSandbox(context, result.uri, suffix);
        uri = 'file://' + sandboxPath;
      } catch (error) {
        // 复制失败时不再回退为临时授权 URI（重启后会失效），直接如实提示失败
        showToast(this.getUIContext(), { message: t("图片保存失败，请重试"), duration: 2200 });
        return;
      }
    } catch (error) {
      showToast(this.getUIContext(), { message: t("选图失败，请重试"), duration: 2200 });
      return;
    } finally {
      this.imagePicking = false;
      this.busy = false;
      this.busyText = '';
    }
    if (uri.length > 0) {
      this.lastImageUri = uri;
      await this.recognizeIntoNote(uri, t("相册选图"));
    }
  }

  // 安全回收沙箱媒体副本：宿主上下文缺失时跳过，不中断原流程
  private cleanupSandboxMedia(uri: string): void {
    const context = hostAbilityContext(this.getUIContext());
    if (context === null) {
      console.warn('[FlowNote] host context unavailable, skip media cleanup');
      return;
    }
    DeviceService.removeSandboxMedia(uri, context.filesDir);
  }

  // 图片 -> 端侧 OCR -> 笔记（写入识别开始前锁定的会话）
  private async recognizeIntoNote(uri: string, origin: string): Promise<void> {
    if (this.busy) {
      // 已有识别任务在执行：回收本次多余的沙箱副本
      this.cleanupSandboxMedia(uri);
      showToast(this.getUIContext(), { message: t("正在识别中，请稍候"), duration: 1600 });
      return;
    }
    const targetSessionId: string = this.ensureSession().id;
    this.busy = true;
    this.busyText = t("正在识别文字…");
    try {
      const ocr = await AICapabilityService.recognizeImage(uri);
      if (this.destroyed) {
        // 组件已销毁：回收已复制到沙箱的图片副本，避免孤儿文件
        this.cleanupSandboxMedia(uri);
        return;
      }
      const recognized = ocr.success && ocr.text.trim().length > 0;
      const text = recognized ? ocr.text.trim() : t("（未识别到文字，可稍后在笔记中手动补充）");
      const note = new NoteItem(
        this.nextId('ocr-'),
        text,
        NoteSource.OCR,
        origin + t(" · 端侧OCR"),
        0,
        recognized ? 0.9 : 0.4
      );
      note.mediaUri = uri;
      note.mediaType = MediaType.IMAGE;
      if (!recognized) {
        note.verify = VerifyState.DOUBT;   // 未识别到文字即标为待确认
      }
      if (!(await this.commitNote(note, targetSessionId))) {
        // 目标会话已不存在或保存失败：丢弃结果并回收沙箱图片副本
        this.cleanupSandboxMedia(uri);
        return;
      }
      showToast(this.getUIContext(), {
        message: recognized ? t("已识别并加入笔记") : (ocr.success ? t("未识别到文字，已加入待补充") : ocr.message),
        duration: 2400
      });
    } catch (error) {
      this.cleanupSandboxMedia(uri);
      showToast(this.getUIContext(), { message: t("图片识别失败，请重试"), duration: 2400 });
    } finally {
      this.busy = false;
      this.busyText = '';
    }
  }

  // ===== 采集 3：语音 + 端侧实时转写 =====
  private async toggleVoice(): Promise<void> {
    if (this.voiceStarting || this.voiceStopping) {
      return;
    }
    if (!this.voiceActive) {
      this.voiceStarting = true;
      try {
        // 需要麦克风权限
        const context = hostAbilityContext(this.getUIContext());
        if (context === null) {
          showToast(this.getUIContext(), { message: t("语音识别启动失败，请重试"), duration: 2400 });
          return;
        }
        const granted = await DeviceService.ensureMicPermission(context);
        if (this.destroyed) {
          return;
        }
        if (!granted) {
          showToast(this.getUIContext(), { message: t("未获得麦克风权限"), duration: 2200 });
          return;
        }
        const targetSessionId: string = this.ensureSession().id;
        const session = new SpeechSession();
        const ok = await session.start((text: string) => {
          if (this.speech === session) {
            this.voiceText = text;
          }
        }, (message: string) => {
          // 识别异常：重置录音状态并提示用户（仅处理当前语音会话）
          if (this.speech === null || this.speech === session) {
            this.speech = null;
            this.voiceActive = false;
          }
          showToast(this.getUIContext(), { message: message, duration: 2600 });
        });
        if (!ok) {
          session.cancel();
          showToast(this.getUIContext(), { message: t("当前设备不支持端侧语音识别，请用拍照或选图采集"), duration: 2800 });
          return;
        }
        if (this.destroyed) {
          await session.cancel();
          return;
        }
        this.voiceTargetSessionId = targetSessionId;
        this.speech = session;
        this.voiceActive = true;
        this.voiceText = '';
      } catch (error) {
        showToast(this.getUIContext(), { message: t("语音识别启动失败，请重试"), duration: 2400 });
      } finally {
        this.voiceStarting = false;
      }
    } else {
      await this.stopVoice();
    }
  }

  private async stopVoice(): Promise<void> {
    if (this.voiceStopping) {
      return;
    }
    const session = this.speech;
    if (session === null) {
      return;
    }
    this.voiceStopping = true;
    try {
      const targetSessionId: string = this.voiceTargetSessionId;
      this.voiceTargetSessionId = '';
      const text = await session.stop();
      if (this.speech === session) {
        this.speech = null;
      }
      this.voiceActive = false;

      if (text.trim().length === 0) {
        showToast(this.getUIContext(), { message: t("未识别到语音内容"), duration: 2200 });
        this.voiceText = '';
        return;
      }
      const note = new NoteItem(
        this.nextId('asr-'),
        text.trim(),
        NoteSource.AUDIO,
        t("语音 · 端侧识别"),
        0,
        0.92
      );
      const committed: boolean = await this.commitNote(note, targetSessionId);
      this.voiceText = '';
      if (committed) {
        showToast(this.getUIContext(), { message: t("语音已转写并加入笔记"), duration: 2200 });
      } else {
        showToast(this.getUIContext(), { message: t("目标会话已删除，语音结果未保存"), duration: 2400 });
      }
    } catch (error) {
      if (this.speech === session) {
        this.speech = null;
      }
      this.voiceActive = false;
      showToast(this.getUIContext(), { message: t("停止语音识别失败，请重试"), duration: 2400 });
    } finally {
      this.voiceStopping = false;
    }
  }

  // ===== 采集 4：手动记录存疑点（随时标记"没听懂"） =====
  private async addDoubtNote(): Promise<void> {
    const text: string = this.doubtText.trim();
    if (text.length === 0) {
      showToast(this.getUIContext(), { message: t("请先写下没听懂的地方"), duration: 1800 });
      return;
    }
    const targetSessionId: string = this.ensureSession().id;
    const note = new NoteItem(
      this.nextId('doubt-'),
      text,
      NoteSource.MANUAL,
      t("手动存疑"),
      0,
      0.5
    );
    note.verify = VerifyState.DOUBT;
    const committed: boolean = await this.commitNote(note, targetSessionId);
    if (!committed) {
      showToast(this.getUIContext(), { message: t("操作失败，请重试"), duration: 1800 });
      return;
    }
    this.doubtText = '';
    showToast(this.getUIContext(), { message: t("已标记存疑，将在笔记中高亮"), duration: 1800 });
  }

  // 保存手写批注为图片笔记，并同步进入总资料库
  private async saveHandwriting(uri: string): Promise<void> {
    this.showCover = false;
    this.lastImageUri = uri;
    const session: StudySession = this.ensureSession();
    const offset: number = Math.max(0, Date.now() - session.createdAt);
    const noteId: string = this.nextId('hw-');
    const timeText: string = formatTime(offset);
    const note = new NoteItem(
      noteId,
      t("手写笔记 ") + timeText,
      NoteSource.HANDWRITING,
      t("手写批注"),
      0,
      0.95
    );
    note.mediaUri = uri;
    note.mediaType = MediaType.IMAGE;
    const committed: boolean = await this.commitNote(note);
    if (!committed) {
      const failContext = hostAbilityContext(this.getUIContext());
      if (failContext !== null) {
        DeviceService.removeSandboxMedia(uri, failContext.filesDir);
      }
      showToast(this.getUIContext(), { message: t("操作失败，请重试"), duration: 1800 });
      return;
    }
    let materialOk: boolean = false;
    try {
      materialOk = await MaterialStore.add({
        id: noteId,
        title: t("手写笔记 ") + timeText,
        content: t("手写批注"),
        course: session.course,
        scene: session.scene,
        lang: this.detectMaterialLang(t("手写批注")),
        origin: MaterialOrigin.HANDWRITING,
        category: '',
        summary: '',
        mediaUri: uri,
        createdAt: Date.now()
      });
      if (materialOk) {
        await ProfileSnapshotStore.refresh(this.sessions);
      }
    } catch (error) {
      console.warn('[FlowNote] save handwriting to materials error: ' + JSON.stringify(error));
      materialOk = false;
    }
    if (materialOk) {
      showToast(this.getUIContext(), { message: t("手写笔记已加入采集与资料库"), duration: 1800 });
    } else {
      showToast(this.getUIContext(), { message: t("资料库同步失败，笔记已保存"), duration: 2400 });
    }
  }

  // 最近 3 条采集（倒序），用于即时回显
  private recentNotes(): NoteItem[] {
    const notes = this.currentSession().notes;
    const total = notes.length;
    const result: NoteItem[] = [];
    const start = total > 3 ? total - 3 : 0;
    for (let i = total - 1; i >= start; i--) {
      result.push(notes[i]);
    }
    return result;
  }

  // 本会话中图片类笔记数量
  private imageCount(): number {
    let count = 0;
    for (const note of this.currentSession().notes) {
      if (note.mediaType === MediaType.IMAGE) {
        count++;
      }
    }
    return count;
  }

  // 待确认（存疑/未核对）数量
  private pendingCount(): number {
    return this.currentSession().doubtCount();
  }

  build() {
    Scroll() {
      Column() {
        // 本节场景：原生风格分段切换
        Row() {
          this.sceneSegment(t("课堂"), StudyScene.IN_CLASS)
          this.sceneSegment(t("课下"), StudyScene.AFTER_CLASS)
        }
        .width('100%')
        .padding(4)
        .backgroundColor(Theme.CARD)
        .borderRadius(Theme.RADIUS_MD)
        .margin({ bottom: Theme.SP_MD })

        // 本节概览（含课堂时长，作为时间轴基准）；时长文案较长，略缩小字号并加宽占比，避免换行
        Row() {
          this.statItem(t("距创建"), this.elapsedText(), Theme.PRIMARY, 46, 16)
          this.statItem(t("采集"), this.currentSession().noteCount().toString(), Theme.TEXT, 18, 20)
          this.statItem(t("待确认"), this.pendingCount().toString(), Theme.WARNING, 18, 20)
          this.statItem(t("图片"), this.imageCount().toString(), Theme.ACCENT, 18, 20)
        }
        .width('100%')
        .padding({ top: Theme.SP_LG, bottom: Theme.SP_LG })
        .backgroundColor(Theme.CARD)
        .borderRadius(Theme.RADIUS_LG)
        .margin({ bottom: Theme.SP_MD })

        // 核心采集：拍照主按钮 + 三个快捷入口
        Button() {
          Row() {
            if (this.busy) {
              LoadingProgress()
                .width(18)
                .height(18)
                .color(Theme.ON_PRIMARY)
            } else {
              SymbolGlyph($r('sys.symbol.camera_fill'))
                .fontSize(20)
                .fontColor([Theme.ON_PRIMARY])
            }
            Text(this.busy ? this.busyText : t("拍照识别"))
              .fontSize(Theme.FS_H2)
              .fontWeight(FontWeight.Medium)
              .fontColor(Theme.ON_PRIMARY)
              .margin({ left: 8 })
          }
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
        .height(54)
        .backgroundColor(Theme.PRIMARY)
        .borderRadius(Theme.RADIUS_MD)
        .enabled(!this.busy && !this.voiceActive)
        .onClick(() => { this.capturePhoto(); })
        .margin({ bottom: Theme.SP_SM })

        Row() {
          this.actionTile(0, t("相册选图"), $r('sys.symbol.picture'), false, !this.busy && !this.voiceActive)
          Blank().width(Theme.SP_SM)
          this.actionTile(1, this.voiceActive ? t("结束语音") : t("语音转写"), $r('sys.symbol.mic'), this.voiceActive, !this.busy)
          Blank().width(Theme.SP_SM)
          this.actionTile(2, t("手写批注"), $r('sys.symbol.pencil_tip'), false, !this.busy && !this.voiceActive)
        }
        .width('100%')
        .margin({ bottom: Theme.SP_MD })

        if (this.voiceActive) {
          Row() {
            LoadingProgress().width(16).height(16).color(Theme.ACCENT)
            Text(this.voiceText.length > 0 ? this.voiceText : t("正在聆听…"))
              .fontSize(Theme.FS_SMALL)
              .fontColor(Theme.TEXT)
              .layoutWeight(1)
              .margin({ left: 8 })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
          .padding(Theme.SP_MD)
          .backgroundColor(Theme.PRIMARY_LIGHT)
          .borderRadius(Theme.RADIUS_MD)
          .margin({ bottom: Theme.SP_MD })
        }

        // 最近采集图片预览
        if (this.lastImageUri.length > 0 && !this.voiceActive) {
          Image(this.lastImageUri)
            .width('100%')
            .height(160)
            .objectFit(ImageFit.Cover)
            .borderRadius(Theme.RADIUS_LG)
            .margin({ bottom: Theme.SP_MD })
        }

        // 采集后翻译（可选，走云端大模型）
        Column() {
          Row() {
            Text(t("采集后翻译"))
              .fontSize(Theme.FS_BODY)
              .fontWeight(FontWeight.Medium)
              .fontColor(Theme.TEXT)
            Blank()
            Toggle({ type: ToggleType.Switch, isOn: this.translateEnabled })
              .onChange((value: boolean) => { this.translateEnabled = value; })
          }
          .width('100%')
          if (this.translateEnabled) {
            Row() {
              this.langPill(t("中→英"), 'en')
              Blank().width(8)
              this.langPill(t("英→中"), 'zh')
            }
            .width('100%')
            .margin({ top: Theme.SP_MD })
          }
        }
        .width('100%')
        .padding(Theme.SP_LG)
        .backgroundColor(Theme.CARD)
        .borderRadius(Theme.RADIUS_LG)
        .margin({ bottom: Theme.SP_MD })

        // 课下导入：文档解析 + 音视频（仅课下场景）
        if (this.currentSession().scene === StudyScene.AFTER_CLASS) {
          Column() {
            Row() {
              Text(t("课下导入"))
                .fontSize(Theme.FS_BODY)
                .fontWeight(FontWeight.Medium)
                .fontColor(Theme.TEXT)
              Blank()
              if (this.importBusy) {
                Text(this.importBusyText)
                  .fontSize(Theme.FS_TINY)
                  .fontColor(Theme.PRIMARY)
              }
              if (this.importBusy && this.offlineTranscribing) {
                Button(t("取消转写"))
                  .fontSize(Theme.FS_TINY)
                  .fontColor(Theme.DANGER)
                  .height(26)
                  .padding({ left: 10, right: 10 })
                  .backgroundColor(Theme.DANGER_LIGHT)
                  .borderRadius(Theme.RADIUS_SM)
                  .onClick(() => { this.offlineCancel = true; })
              }
            }
            .width('100%')
            .margin({ bottom: Theme.SP_MD })

            Row() {
              Button(t("导入文档"))
                .fontSize(Theme.FS_SMALL)
                .layoutWeight(1)
                .height(40)
                .fontColor(Theme.PRIMARY)
                .backgroundColor(Theme.PRIMARY_LIGHT)
                .borderRadius(Theme.RADIUS_MD)
                .enabled(!this.importBusy && !this.busy && !this.voiceActive)
                .onClick(() => { this.importDocument(); })
              Blank().width(10)
              Button(t("导入音视频"))
                .fontSize(Theme.FS_SMALL)
                .layoutWeight(1)
                .height(40)
                .fontColor(Theme.PRIMARY)
                .backgroundColor(Theme.PRIMARY_LIGHT)
                .borderRadius(Theme.RADIUS_MD)
                .enabled(!this.importBusy && !this.busy && !this.voiceActive)
                .onClick(() => { this.importMedia(); })
            }
            .width('100%')

            if (this.transcribeHint.length > 0) {
              Row() {
                SymbolGlyph($r('sys.symbol.exclamationmark_triangle'))
                  .fontSize(13)
                  .fontColor([Theme.WARNING])
                Text(this.transcribeHint)
                  .fontSize(Theme.FS_TINY)
                  .fontColor(Theme.WARNING)
                  .margin({ left: 6 })
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)
              .margin({ top: Theme.SP_SM })
            }
          }
          .width('100%')
          .padding(Theme.SP_LG)
          .backgroundColor(Theme.CARD)
          .borderRadius(Theme.RADIUS_LG)
          .margin({ bottom: Theme.SP_MD })
        }

        // 存疑点：随时记下没听懂的地方
        Column() {
          Row() {
            Text(t("记下没听懂的点"))
              .fontSize(Theme.FS_BODY)
              .fontWeight(FontWeight.Medium)
              .fontColor(Theme.TEXT)
            Blank()
            Text(this.pendingCount().toString() + t(" 条待确认"))
              .fontSize(Theme.FS_TINY)
              .fontColor(Theme.WARNING)
          }
          .width('100%')
          .margin({ bottom: Theme.SP_MD })

          Row() {
            TextInput({ placeholder: t("例如：为什么这里要取极限？"), text: this.doubtText })
              .layoutWeight(1)
              .height(40)
              .fontSize(Theme.FS_SMALL)
              .backgroundColor(Theme.INPUT_BG)
              .borderRadius(Theme.RADIUS_MD)
              .onChange((value: string) => { this.doubtText = value; })
            Button(t("标记存疑"))
              .fontSize(Theme.FS_SMALL)
              .height(40)
              .fontColor(Theme.ON_PRIMARY)
              .backgroundColor(Theme.WARNING)
              .borderRadius(Theme.RADIUS_MD)
              .margin({ left: Theme.SP_SM })
              .onClick(() => { this.addDoubtNote(); })
          }
          .width('100%')
        }
        .width('100%')
        .padding(Theme.SP_LG)
        .backgroundColor(Theme.CARD)
        .borderRadius(Theme.RADIUS_LG)
        .margin({ bottom: Theme.SP_MD })

        // 最近采集回显
        if (this.currentSession().noteCount() > 0) {
          Column() {
            Row() {
              Text(t("最近采集"))
                .fontSize(Theme.FS_BODY)
                .fontWeight(FontWeight.Medium)
                .fontColor(Theme.TEXT)
                .layoutWeight(1)
              Button(t("全部 →"))
                .fontSize(Theme.FS_SMALL)
                .fontColor(Theme.PRIMARY)
                .backgroundColor(Theme.PRIMARY_LIGHT)
                .height(28)
                .padding({ left: 10, right: 10 })
                .borderRadius(Theme.RADIUS_SM)
                .onClick(() => { if (this.onGoNotes) { this.onGoNotes(); } })
            }
            .width('100%')
            .margin({ bottom: Theme.SP_SM })

            ForEach(this.recentNotes(), (note: NoteItem, index: number) => {
              Row() {
                Text(note.sourceLabel())
                  .fontSize(Theme.FS_TINY)
                  .fontColor(note.verify === VerifyState.DOUBT ? Theme.WARNING : Theme.PRIMARY)
                  .backgroundColor(note.verify === VerifyState.DOUBT ? Theme.WARNING_LIGHT : Theme.PRIMARY_LIGHT)
                  .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                  .borderRadius(Theme.RADIUS_SM)
                Text(note.text)
                  .fontSize(Theme.FS_SMALL)
                  .fontColor(Theme.TEXT_SECONDARY)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .layoutWeight(1)
                  .margin({ left: 8 })
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)
              .padding({ top: 8, bottom: 8 })
              .border({ width: { bottom: 0.5 }, color: Theme.DIVIDER })
            }, (note: NoteItem, index: number) => note.id)
          }
          .width('100%')
          .padding(Theme.SP_LG)
          .backgroundColor(Theme.CARD)
          .borderRadius(Theme.RADIUS_LG)
          .margin({ bottom: Theme.SP_MD })
        }
      }
      .width('100%')
      .padding({
        left: Theme.SP_LG, right: Theme.SP_LG,
        top: this.getUIContext().px2vp(this.avoidTopPx) + Theme.HEADER_HEIGHT + Theme.HEADER_FADE + Theme.SP_MD,
        bottom: this.getUIContext().px2vp(this.avoidBottomPx) + Theme.TAB_BAR_HEIGHT + Theme.TAB_BAR_MARGIN + Theme.SP_MD
      })
    }
    .opacity(this.language.length >= 0 ? 1 : 1)
    .width('100%')
    .height('100%')
    .backgroundColor(Theme.BG)
    // 官方原生弹簧边缘效果：上下滑到尽头时内容拉伸并回弹
    .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
    .bindContentCover($$this.showCover, this.coverBuilder())
  }

  @Builder
  coverBuilder() {
    if (this.coverType === 'handwriting') {
      HandwritingBoard({
        onSave: (uri: string) => { this.saveHandwriting(uri); },
        onCancel: () => { this.showCover = false; }
      })
    } else if (this.coverType === 'camera') {
      CameraCapturePanel({
        onCapture: (result: CaptureResult) => { this.onCameraCaptured(result); },
        onCancel: () => { this.showCover = false; }
      })
    }
  }

  // 切换场景并持久化（需求 4）
  private async setScene(scene: string): Promise<void> {
    // 空会话时先创建真实会话再落盘，避免切换的场景只留在内存占位对象中
    const session: StudySession = this.sessions.length === 0 ? this.ensureSession() : this.currentSession();
    const prevScene: string = session.scene;
    session.scene = scene;
    this.sessions = [...this.sessions];
    const saved: boolean = await StorageService.saveSessionsChecked(this.sessions);
    if (!saved) {
      session.scene = prevScene;
      this.sessions = [...this.sessions];
      showToast(this.getUIContext(), { message: t("操作失败，请重试"), duration: 1800 });
      return;
    }
    // 场景变化会影响画像的场景维度，刷新快照
    await ProfileSnapshotStore.refresh(this.sessions);
    showToast(this.getUIContext(), { message: t("本节已标记为：") + SceneUtil.label(scene), duration: 1600 });
  }

  @Builder
  sceneSegment(label: string, value: string) {
    Button(label)
      .fontSize(Theme.FS_SMALL)
      .fontWeight(this.currentSession().scene === value ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(this.currentSession().scene === value ? Theme.ON_PRIMARY : Theme.TEXT_SECONDARY)
      .layoutWeight(1)
      .height(36)
      .padding(0)
      .backgroundColor(this.currentSession().scene === value ? Theme.PRIMARY : Color.Transparent)
      .borderRadius(Theme.RADIUS_SM)
      .animation({ duration: 220, curve: Curve.EaseOut })
      .onClick(() => { this.setScene(value); })
  }

  @Builder
  langPill(label: string, value: string) {
    Button(label)
      .fontSize(Theme.FS_SMALL)
      .fontColor(this.targetLang === value ? Theme.ON_PRIMARY : Theme.TEXT_SECONDARY)
      .backgroundColor(this.targetLang === value ? Theme.PRIMARY : Theme.BG)
      .height(32)
      .layoutWeight(1)
      .padding(0)
      .borderRadius(Theme.RADIUS_SM)
      .animation({ duration: 200, curve: Curve.EaseOut })
      .onClick(() => { this.targetLang = value; })
  }

  // 快捷采集入口：0 相册选图 / 1 语音转写 / 2 手写批注
  @Builder
  actionTile(index: number, label: string, icon: Resource, active: boolean, enabled: boolean) {
    Button() {
      Column() {
        SymbolGlyph(icon)
          .fontSize(24)
          .fontColor([active ? Theme.ON_PRIMARY : Theme.PRIMARY])
        Text(label)
          .fontSize(Theme.FS_SMALL)
          .fontColor(active ? Theme.ON_PRIMARY : Theme.TEXT)
          .margin({ top: 8 })
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
    }
    .layoutWeight(1)
    .height(76)
    .padding(0)
    .backgroundColor(active ? Theme.DANGER : Theme.CARD)
    .borderRadius(Theme.RADIUS_MD)
    .opacity(enabled ? 1 : 0.45)
    .scale({ x: this.pressedTile === index ? 0.96 : 1, y: this.pressedTile === index ? 0.96 : 1 })
    .animation({ duration: 180, curve: Curve.EaseOut })
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) {
        this.pressedTile = index;
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.pressedTile = -1;
      }
    })
    .onClick(() => {
      if (!enabled) {
        return;
      }
      if (index === 0) {
        this.pickAndRecognize();
      } else if (index === 1) {
        this.toggleVoice();
      } else {
        this.coverType = 'handwriting';
        this.showCover = true;
      }
    })
  }

  @Builder
  statItem(label: string, value: string, color: ResourceColor, weight: number, valueSize: number) {
    Column() {
      Text(value)
        .fontSize(valueSize)
        .fontWeight(FontWeight.Bold)
        .fontColor(color)
        .maxLines(1)
      Text(label)
        .fontSize(Theme.FS_TINY)
        .fontColor(Theme.TEXT_SECONDARY)
        .margin({ top: 4 })
    }
    .layoutWeight(weight)
  }
}
