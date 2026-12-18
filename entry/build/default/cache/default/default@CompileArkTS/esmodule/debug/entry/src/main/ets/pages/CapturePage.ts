if (!("finalizeConstruction" in ViewPU.prototype)) {
    Reflect.set(ViewPU.prototype, "finalizeConstruction", () => { });
}
interface CapturePage_Params {
    sessions?: StudySession[];
    activeId?: string;
    busy?: boolean;
    busyText?: string;
    voiceActive?: boolean;
    voiceText?: string;
    lastImageUri?: string;
    doubtText?: string;
    elapsedMs?: number;
    showHandwriting?: boolean;
    translateEnabled?: boolean;
    targetLang?: string;
    importBusy?: boolean;
    importBusyText?: string;
    transcribeOpen?: boolean;
    transcribeHint?: string;
    onGoNotes?: () => void;
    speech?: SpeechSession | null;
    timerId?: number;
    emptySession?: StudySession | null;
}
import { StudySession, NoteItem, NoteSource, VerifyState, MediaType, StudyScene, SceneUtil } from "@bundle:com.flownote.learning/entry/ets/model/DataModels";
import { StorageService } from "@bundle:com.flownote.learning/entry/ets/model/StorageService";
import { ProfileSnapshotStore } from "@bundle:com.flownote.learning/entry/ets/model/ProfileSnapshotStore";
import { DeviceService } from "@bundle:com.flownote.learning/entry/ets/model/DeviceService";
import { DeviceTypeService } from "@bundle:com.flownote.learning/entry/ets/model/DeviceTypeService";
import { AICapabilityService, SpeechSession } from "@bundle:com.flownote.learning/entry/ets/model/AICapabilityService";
import { DocumentParseService } from "@bundle:com.flownote.learning/entry/ets/model/DocumentParseService";
import { MediaImportService } from "@bundle:com.flownote.learning/entry/ets/model/MediaImportService";
import { CloudLLMService } from "@bundle:com.flownote.learning/entry/ets/model/CloudLLMService";
import { LLMConfigService } from "@bundle:com.flownote.learning/entry/ets/model/LLMConfigService";
import { Theme } from "@bundle:com.flownote.learning/entry/ets/components/Theme";
import { SectionTitle } from "@bundle:com.flownote.learning/entry/ets/components/CommonComponents";
import { HandwritingBoard } from "@bundle:com.flownote.learning/entry/ets/components/HandwritingBoard";
import { formatTime } from "@bundle:com.flownote.learning/entry/ets/model/DataModels";
import promptAction from "@ohos:promptAction";
export class CapturePage extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.__sessions = this.createStorageLink('flownote_sessions', [], "sessions");
        this.__activeId = this.createStorageLink('flownote_active_id', '', "activeId");
        this.__busy = new ObservedPropertySimplePU(false, this, "busy");
        this.__busyText = new ObservedPropertySimplePU('', this, "busyText");
        this.__voiceActive = new ObservedPropertySimplePU(false, this, "voiceActive");
        this.__voiceText = new ObservedPropertySimplePU('', this, "voiceText");
        this.__lastImageUri = new ObservedPropertySimplePU('', this, "lastImageUri");
        this.__doubtText = new ObservedPropertySimplePU('', this, "doubtText");
        this.__elapsedMs = new ObservedPropertySimplePU(0, this, "elapsedMs");
        this.__showHandwriting = new ObservedPropertySimplePU(false, this, "showHandwriting");
        this.__translateEnabled = new ObservedPropertySimplePU(false, this, "translateEnabled");
        this.__targetLang = new ObservedPropertySimplePU('en', this, "targetLang");
        this.__importBusy = new ObservedPropertySimplePU(false, this, "importBusy");
        this.__importBusyText = new ObservedPropertySimplePU('', this, "importBusyText");
        this.__transcribeOpen = new ObservedPropertySimplePU(true, this, "transcribeOpen");
        this.__transcribeHint = new ObservedPropertySimplePU('', this, "transcribeHint");
        this.onGoNotes = undefined;
        this.speech = null;
        this.timerId = -1;
        this.emptySession = null;
        this.setInitiallyProvidedValue(params);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: CapturePage_Params) {
        if (params.busy !== undefined) {
            this.busy = params.busy;
        }
        if (params.busyText !== undefined) {
            this.busyText = params.busyText;
        }
        if (params.voiceActive !== undefined) {
            this.voiceActive = params.voiceActive;
        }
        if (params.voiceText !== undefined) {
            this.voiceText = params.voiceText;
        }
        if (params.lastImageUri !== undefined) {
            this.lastImageUri = params.lastImageUri;
        }
        if (params.doubtText !== undefined) {
            this.doubtText = params.doubtText;
        }
        if (params.elapsedMs !== undefined) {
            this.elapsedMs = params.elapsedMs;
        }
        if (params.showHandwriting !== undefined) {
            this.showHandwriting = params.showHandwriting;
        }
        if (params.translateEnabled !== undefined) {
            this.translateEnabled = params.translateEnabled;
        }
        if (params.targetLang !== undefined) {
            this.targetLang = params.targetLang;
        }
        if (params.importBusy !== undefined) {
            this.importBusy = params.importBusy;
        }
        if (params.importBusyText !== undefined) {
            this.importBusyText = params.importBusyText;
        }
        if (params.transcribeOpen !== undefined) {
            this.transcribeOpen = params.transcribeOpen;
        }
        if (params.transcribeHint !== undefined) {
            this.transcribeHint = params.transcribeHint;
        }
        if (params.onGoNotes !== undefined) {
            this.onGoNotes = params.onGoNotes;
        }
        if (params.speech !== undefined) {
            this.speech = params.speech;
        }
        if (params.timerId !== undefined) {
            this.timerId = params.timerId;
        }
        if (params.emptySession !== undefined) {
            this.emptySession = params.emptySession;
        }
    }
    updateStateVars(params: CapturePage_Params) {
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
        this.__sessions.purgeDependencyOnElmtId(rmElmtId);
        this.__activeId.purgeDependencyOnElmtId(rmElmtId);
        this.__busy.purgeDependencyOnElmtId(rmElmtId);
        this.__busyText.purgeDependencyOnElmtId(rmElmtId);
        this.__voiceActive.purgeDependencyOnElmtId(rmElmtId);
        this.__voiceText.purgeDependencyOnElmtId(rmElmtId);
        this.__lastImageUri.purgeDependencyOnElmtId(rmElmtId);
        this.__doubtText.purgeDependencyOnElmtId(rmElmtId);
        this.__elapsedMs.purgeDependencyOnElmtId(rmElmtId);
        this.__showHandwriting.purgeDependencyOnElmtId(rmElmtId);
        this.__translateEnabled.purgeDependencyOnElmtId(rmElmtId);
        this.__targetLang.purgeDependencyOnElmtId(rmElmtId);
        this.__importBusy.purgeDependencyOnElmtId(rmElmtId);
        this.__importBusyText.purgeDependencyOnElmtId(rmElmtId);
        this.__transcribeOpen.purgeDependencyOnElmtId(rmElmtId);
        this.__transcribeHint.purgeDependencyOnElmtId(rmElmtId);
    }
    aboutToBeDeleted() {
        this.__sessions.aboutToBeDeleted();
        this.__activeId.aboutToBeDeleted();
        this.__busy.aboutToBeDeleted();
        this.__busyText.aboutToBeDeleted();
        this.__voiceActive.aboutToBeDeleted();
        this.__voiceText.aboutToBeDeleted();
        this.__lastImageUri.aboutToBeDeleted();
        this.__doubtText.aboutToBeDeleted();
        this.__elapsedMs.aboutToBeDeleted();
        this.__showHandwriting.aboutToBeDeleted();
        this.__translateEnabled.aboutToBeDeleted();
        this.__targetLang.aboutToBeDeleted();
        this.__importBusy.aboutToBeDeleted();
        this.__importBusyText.aboutToBeDeleted();
        this.__transcribeOpen.aboutToBeDeleted();
        this.__transcribeHint.aboutToBeDeleted();
        SubscriberManager.Get().delete(this.id__());
        this.aboutToBeDeletedInternal();
    }
    private __sessions: ObservedPropertyAbstractPU<StudySession[]>;
    get sessions() {
        return this.__sessions.get();
    }
    set sessions(newValue: StudySession[]) {
        this.__sessions.set(newValue);
    }
    private __activeId: ObservedPropertyAbstractPU<string>;
    get activeId() {
        return this.__activeId.get();
    }
    set activeId(newValue: string) {
        this.__activeId.set(newValue);
    }
    private __busy: ObservedPropertySimplePU<boolean>; // 拍照/选图识别中
    get busy() {
        return this.__busy.get();
    }
    set busy(newValue: boolean) {
        this.__busy.set(newValue);
    }
    private __busyText: ObservedPropertySimplePU<string>;
    get busyText() {
        return this.__busyText.get();
    }
    set busyText(newValue: string) {
        this.__busyText.set(newValue);
    }
    private __voiceActive: ObservedPropertySimplePU<boolean>; // 语音识别进行中
    get voiceActive() {
        return this.__voiceActive.get();
    }
    set voiceActive(newValue: boolean) {
        this.__voiceActive.set(newValue);
    }
    private __voiceText: ObservedPropertySimplePU<string>; // 实时转写文本
    get voiceText() {
        return this.__voiceText.get();
    }
    set voiceText(newValue: string) {
        this.__voiceText.set(newValue);
    }
    private __lastImageUri: ObservedPropertySimplePU<string>;
    get lastImageUri() {
        return this.__lastImageUri.get();
    }
    set lastImageUri(newValue: string) {
        this.__lastImageUri.set(newValue);
    }
    private __doubtText: ObservedPropertySimplePU<string>;
    get doubtText() {
        return this.__doubtText.get();
    }
    set doubtText(newValue: string) {
        this.__doubtText.set(newValue);
    }
    private __elapsedMs: ObservedPropertySimplePU<number>;
    get elapsedMs() {
        return this.__elapsedMs.get();
    }
    set elapsedMs(newValue: number) {
        this.__elapsedMs.set(newValue);
    }
    private __showHandwriting: ObservedPropertySimplePU<boolean>;
    get showHandwriting() {
        return this.__showHandwriting.get();
    }
    set showHandwriting(newValue: boolean) {
        this.__showHandwriting.set(newValue);
    }
    private __translateEnabled: ObservedPropertySimplePU<boolean>; // 采集后自动翻译（走云端大模型）
    get translateEnabled() {
        return this.__translateEnabled.get();
    }
    set translateEnabled(newValue: boolean) {
        this.__translateEnabled.set(newValue);
    }
    private __targetLang: ObservedPropertySimplePU<string>; // 'en'=中→英, 'zh'=英→中
    get targetLang() {
        return this.__targetLang.get();
    }
    set targetLang(newValue: string) {
        this.__targetLang.set(newValue);
    }
    private __importBusy: ObservedPropertySimplePU<boolean>; // 文档/音视频解析中
    get importBusy() {
        return this.__importBusy.get();
    }
    set importBusy(newValue: boolean) {
        this.__importBusy.set(newValue);
    }
    private __importBusyText: ObservedPropertySimplePU<string>;
    get importBusyText() {
        return this.__importBusyText.get();
    }
    set importBusyText(newValue: string) {
        this.__importBusyText.set(newValue);
    }
    private __transcribeOpen: ObservedPropertySimplePU<boolean>; // 当前所接大模型是否支持内容转写（不支持则暂不开放）
    get transcribeOpen() {
        return this.__transcribeOpen.get();
    }
    set transcribeOpen(newValue: boolean) {
        this.__transcribeOpen.set(newValue);
    }
    private __transcribeHint: ObservedPropertySimplePU<string>; // 不支持/未配置时的界面提示
    get transcribeHint() {
        return this.__transcribeHint.get();
    }
    set transcribeHint(newValue: string) {
        this.__transcribeHint.set(newValue);
    }
    private onGoNotes?: () => void;
    private speech: SpeechSession | null;
    private timerId: number;
    // 会话列表被清空时的占位会话：用户此时采集会先把它落盘成真实会话
    private emptySession: StudySession | null;
    // 课堂计时：以会话创建时间为起点，作为所有笔记的时间轴基准
    aboutToAppear(): void {
        this.elapsedMs = Math.max(0, Date.now() - this.currentSession().createdAt);
        this.timerId = setInterval(() => {
            this.elapsedMs = Math.max(0, Date.now() - this.currentSession().createdAt);
        }, 1000);
        this.checkTranscribeCapability();
    }
    aboutToDisappear(): void {
        if (this.timerId !== -1) {
            clearInterval(this.timerId);
            this.timerId = -1;
        }
        if (this.speech !== null) {
            this.speech.stop();
            this.speech = null;
        }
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
                this.emptySession = new StudySession('s_' + Date.now().toString(), '新学习会话', '', Date.now(), DeviceTypeService.categoryLabel(DeviceTypeService.detect().autoCategory));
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
            StorageService.saveSessions(this.sessions);
        }
        return session;
    }
    // 统一把一条笔记写入当前会话并持久化
    private commitNote(note: NoteItem): void {
        const session: StudySession = this.ensureSession();
        // 相对会话开始的时间戳：多模态时间轴对齐的基准
        const offset: number = Math.max(0, Date.now() - session.createdAt);
        note.timestamp = offset;
        // 来源标注追加时间码，便于在笔记页按时间轴定位
        note.sourceRef = note.sourceRef + ' · ' + formatTime(offset);
        session.notes.push(note);
        this.sessions = [...this.sessions]; // 触发响应式刷新
        StorageService.saveSessions(this.sessions);
        // 开启翻译时，对非译文笔记异步生成译文（fire-and-forget，译文不会再次触发翻译）
        if (this.translateEnabled && note.source !== NoteSource.TRANSLATION && note.text.trim().length > 0) {
            this.translateText(note.text);
        }
    }
    // 用云端大模型翻译一段文本，结果作为一条「待核对」译文笔记
    private async translateText(text: string): Promise<void> {
        try {
            const config = await LLMConfigService.load();
            const target: string = this.targetLang === 'en' ? '英语' : '中文';
            const result = await CloudLLMService.translate(text, target, config);
            if (result.ok && result.content.trim().length > 0) {
                const translated: string = result.content.trim();
                const note = new NoteItem('trans-' + Date.now().toString(), translated, NoteSource.TRANSLATION, '云端翻译 · ' + this.targetLangLabel(), 0, 0.7);
                note.originalText = text;
                note.verify = VerifyState.DOUBT; // 云端生成，需核对
                this.commitNote(note);
                promptAction.showToast({ message: '已生成译文笔记', duration: 1800 });
            }
            else {
                promptAction.showToast({ message: '翻译失败：' + result.error, duration: 2600 });
            }
        }
        catch (error) {
            console.warn('[FlowNote] translate error: ' + JSON.stringify(error));
        }
    }
    private targetLangLabel(): string {
        return this.targetLang === 'en' ? '中→英' : '英→中';
    }
    // ===== 课下采集：导入文档（PDF / DOCX / PPTX），端侧解析文字 =====
    private async importDocument(): Promise<void> {
        const picked = await DeviceService.pickDocument(getContext(this), [
            'PDF|.pdf', 'Word|.docx', 'PPT|.pptx'
        ]);
        if (!picked.success) {
            promptAction.showToast({ message: picked.message, duration: 2200 });
            return;
        }
        const suffix: string = DeviceService.fileSuffix(picked.fileName);
        if (suffix !== 'pdf' && suffix !== 'docx' && suffix !== 'pptx') {
            promptAction.showToast({ message: '仅支持 PDF / Word / PPT 文档', duration: 2200 });
            return;
        }
        this.importBusy = true;
        this.importBusyText = '正在解析文档…';
        let sandboxPath: string = '';
        try {
            sandboxPath = DeviceService.copyUriToSandbox(getContext(this), picked.uri, '.' + suffix);
        }
        catch (error) {
            this.importBusy = false;
            this.importBusyText = '';
            promptAction.showToast({ message: '读取文件失败', duration: 2200 });
            return;
        }
        const result = await DocumentParseService.parse(sandboxPath, suffix);
        this.importBusy = false;
        this.importBusyText = '';
        if (result.success && result.text.trim().length > 0) {
            let text: string = result.text.trim();
            if (text.length > 3000) {
                text = text.substring(0, 3000) + '\n…（内容过长已截断，完整内容见原始文件）';
            }
            const note = new NoteItem('doc-' + Date.now().toString(), text, NoteSource.DOCUMENT, '导入文档 · ' + picked.fileName + ' · 端侧解析', 0, 0.85);
            note.mediaUri = picked.uri;
            note.mediaType = MediaType.DOCUMENT;
            this.commitNote(note);
            promptAction.showToast({ message: result.message + '，已加入笔记', duration: 2200 });
        }
        else if (suffix === 'pdf') {
            // 扫描件/图片型 PDF 自动 OCR 后仍识别不出：弹窗提示
            AlertDialog.show({
                title: 'PDF 识别失败',
                message: result.message,
                autoCancel: true,
                alignment: DialogAlignment.Center,
                confirm: {
                    value: '知道了',
                    action: () => { }
                }
            });
        }
        else {
            promptAction.showToast({ message: result.message, duration: 2600 });
        }
    }
    // ===== 课下采集：导入音视频，提取元数据；音频可走云端转写 =====
    private async importMedia(): Promise<void> {
        const picked = await DeviceService.pickDocument(getContext(this), [
            '音频|.mp3,.m4a,.wav,.aac,.flac', '视频|.mp4,.mov,.mkv'
        ]);
        if (!picked.success) {
            promptAction.showToast({ message: picked.message, duration: 2200 });
            return;
        }
        const suffix: string = DeviceService.fileSuffix(picked.fileName);
        const isAudio: boolean = suffix === 'mp3' || suffix === 'm4a' || suffix === 'wav' ||
            suffix === 'aac' || suffix === 'flac';
        this.importBusy = true;
        this.importBusyText = '正在读取媒体信息…';
        let sandboxPath: string = '';
        try {
            sandboxPath = DeviceService.copyUriToSandbox(getContext(this), picked.uri, '.' + suffix);
        }
        catch (error) {
            this.importBusy = false;
            this.importBusyText = '';
            promptAction.showToast({ message: '读取文件失败', duration: 2200 });
            return;
        }
        const meta = await MediaImportService.extractMetadata(sandboxPath);
        if (!meta.success) {
            this.importBusy = false;
            this.importBusyText = '';
            promptAction.showToast({ message: meta.message, duration: 2600 });
            return;
        }
        // 先生成一条「媒体信息」笔记
        const summary: string = MediaImportService.summarize(meta, picked.fileName);
        const note = new NoteItem('media-' + Date.now().toString(), summary, NoteSource.MEDIA, '导入音视频 · ' + picked.fileName, 0, 0.9);
        note.mediaUri = picked.uri;
        note.mediaType = isAudio ? MediaType.AUDIO : MediaType.VIDEO;
        this.commitNote(note);
        // 音视频内容转写：先由程序探测所接大模型是否支持 /audio/transcriptions
        this.importBusyText = '正在检测云端转写能力…';
        const config = await LLMConfigService.load();
        const cap = await CloudLLMService.probeAudioSupport(config);
        if (cap.status === 'unconfigured' || cap.status === 'unsupported') {
            this.importBusy = false;
            this.importBusyText = '';
            this.markTranscribeClosed(cap.status);
            const kindLabel: string = isAudio ? '音频' : '视频';
            const reason: string = cap.status === 'unconfigured'
                ? '尚未开启或未完整配置云端大模型（' + cap.detail + '）。'
                : '当前接入的大模型服务不支持音频转写接口（' + cap.detail + '）。';
            this.showTranscribeDialog('内容转写暂不开放', reason + '暂不开放' + kindLabel + '内容转写，已仅保留媒体信息。');
            return;
        }
        if (cap.status === 'auth_error') {
            this.importBusy = false;
            this.importBusyText = '';
            promptAction.showToast({ message: cap.detail + '，无法转写（已保留媒体信息）', duration: 3000 });
            return;
        }
        // supported：正常转写；unknown：按真实请求结果再判定
        this.transcribeOpen = true;
        this.transcribeHint = '';
        this.importBusyText = isAudio ? '正在云端转写音频…' : '正在云端转写视频内容…';
        const trans = await CloudLLMService.transcribeAudio(sandboxPath, config);
        if (trans.ok && trans.content.trim().length > 0) {
            const transNote = new NoteItem('media-asr-' + Date.now().toString(), trans.content.trim(), isAudio ? NoteSource.AUDIO : NoteSource.MEDIA, (isAudio ? '音频转写 · 云端生成 · ' : '视频内容转写 · 云端生成 · ') + picked.fileName, 0, 0.7);
            transNote.mediaUri = picked.uri;
            transNote.mediaType = isAudio ? MediaType.AUDIO : MediaType.VIDEO;
            transNote.verify = VerifyState.DOUBT;
            this.commitNote(transNote);
            promptAction.showToast({ message: (isAudio ? '音频' : '视频') + '内容已转写并加入笔记', duration: 2200 });
        }
        else if (trans.statusCode === 400 || trans.statusCode === 404 ||
            trans.statusCode === 405 || trans.statusCode === 415 || trans.statusCode === 501) {
            // 真实请求证实接口不存在/不支持：记为不支持并弹窗，暂不开放该功能
            CloudLLMService.markAudioUnsupported(config, trans.error);
            this.markTranscribeClosed('unsupported');
            this.showTranscribeDialog('内容转写暂不开放', '当前接入的大模型服务不支持音频转写接口（' + trans.error + '）。' +
                '暂不开放内容转写，已仅保留媒体信息。');
        }
        else {
            promptAction.showToast({
                message: (isAudio ? '音频' : '视频') + '转写失败：' + trans.error + '（已保留媒体信息）',
                duration: 3000
            });
        }
        this.importBusy = false;
        this.importBusyText = '';
    }
    // 探测当前所接大模型是否支持内容转写；不支持/未配置时界面提示并暂不开放
    private async checkTranscribeCapability(): Promise<void> {
        try {
            const config = await LLMConfigService.load();
            const cap = await CloudLLMService.probeAudioSupport(config);
            if (cap.status === 'unconfigured' || cap.status === 'unsupported') {
                this.markTranscribeClosed(cap.status);
            }
            else {
                this.transcribeOpen = true;
                this.transcribeHint = '';
            }
        }
        catch (error) {
            this.transcribeOpen = true;
            this.transcribeHint = '';
        }
    }
    private markTranscribeClosed(status: string): void {
        this.transcribeOpen = false;
        this.transcribeHint = status === 'unconfigured'
            ? '内容转写：未配置云端大模型，暂不开放'
            : '内容转写：当前模型不支持，暂不开放';
    }
    private showTranscribeDialog(title: string, message: string): void {
        AlertDialog.show({
            title: title,
            message: message,
            autoCancel: true,
            alignment: DialogAlignment.Center,
            confirm: {
                value: '知道了',
                action: () => { }
            }
        });
    }
    // ===== 采集 1：拍照 + OCR =====
    private async capturePhoto(): Promise<void> {
        const result = await DeviceService.takePhoto(getContext(this));
        if (!result.success) {
            promptAction.showToast({ message: result.message, duration: 2200 });
            return;
        }
        this.lastImageUri = result.uri;
        await this.recognizeIntoNote(result.uri, '拍照');
    }
    // ===== 采集 2：相册选图 + OCR =====
    private async pickAndRecognize(): Promise<void> {
        const result = await DeviceService.pickFromGallery(getContext(this));
        if (!result.success) {
            promptAction.showToast({ message: result.message, duration: 2200 });
            return;
        }
        this.lastImageUri = result.uri;
        await this.recognizeIntoNote(result.uri, '相册选图');
    }
    // 图片 -> 端侧 OCR -> 笔记
    private async recognizeIntoNote(uri: string, origin: string): Promise<void> {
        this.busy = true;
        this.busyText = '正在识别文字…';
        const ocr = await AICapabilityService.recognizeImage(uri);
        this.busy = false;
        this.busyText = '';
        const recognized = ocr.success && ocr.text.trim().length > 0;
        const text = recognized ? ocr.text.trim() : '（未识别到文字，可稍后在笔记中手动补充）';
        const note = new NoteItem('ocr-' + Date.now().toString(), text, NoteSource.OCR, origin + ' · 端侧OCR', 0, recognized ? 0.9 : 0.4);
        note.mediaUri = uri;
        note.mediaType = MediaType.IMAGE;
        if (!recognized) {
            note.verify = VerifyState.DOUBT; // 未识别到文字即标为待确认
        }
        this.commitNote(note);
        promptAction.showToast({
            message: recognized ? '已识别并加入笔记' : (ocr.success ? '未识别到文字，已加入待补充' : ocr.message),
            duration: 2400
        });
    }
    // ===== 采集 3：语音 + 端侧实时转写 =====
    private async toggleVoice(): Promise<void> {
        if (!this.voiceActive) {
            // 需要麦克风权限
            const granted = await DeviceService.ensureMicPermission(getContext(this));
            if (!granted) {
                promptAction.showToast({ message: '未获得麦克风权限', duration: 2200 });
                return;
            }
            const session = new SpeechSession();
            const ok = await session.start((text: string) => {
                this.voiceText = text;
            });
            if (!ok) {
                promptAction.showToast({ message: '当前设备不支持端侧语音识别，请用拍照或选图采集', duration: 2800 });
                return;
            }
            this.speech = session;
            this.voiceActive = true;
            this.voiceText = '';
        }
        else {
            await this.stopVoice();
        }
    }
    private async stopVoice(): Promise<void> {
        if (this.speech === null) {
            return;
        }
        const text = await this.speech.stop();
        this.speech = null;
        this.voiceActive = false;
        if (text.trim().length === 0) {
            promptAction.showToast({ message: '未识别到语音内容', duration: 2200 });
            this.voiceText = '';
            return;
        }
        const note = new NoteItem('asr-' + Date.now().toString(), text.trim(), NoteSource.AUDIO, '语音 · 端侧识别', 0, 0.92);
        this.commitNote(note);
        this.voiceText = '';
        promptAction.showToast({ message: '语音已转写并加入笔记', duration: 2200 });
    }
    // ===== 采集 4：手动记录存疑点（随时标记"没听懂"） =====
    private addDoubtNote(): void {
        const text = this.doubtText.trim();
        if (text.length === 0) {
            promptAction.showToast({ message: '请先写下没听懂的地方', duration: 1800 });
            return;
        }
        const note = new NoteItem('doubt-' + Date.now().toString(), text, NoteSource.HANDWRITING, '手动存疑', 0, 0.5);
        note.verify = VerifyState.DOUBT;
        this.commitNote(note);
        this.doubtText = '';
        promptAction.showToast({ message: '已标记存疑，将在笔记中高亮', duration: 1800 });
    }
    // 保存手写批注为图片笔记
    private saveHandwriting(uri: string): void {
        this.showHandwriting = false;
        this.lastImageUri = uri;
        const note = new NoteItem('hw-' + Date.now().toString(), '手写批注', NoteSource.HANDWRITING, '手写批注', 0, 0.95);
        note.mediaUri = uri;
        note.mediaType = MediaType.IMAGE;
        this.commitNote(note);
        promptAction.showToast({ message: '手写批注已加入笔记', duration: 1800 });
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
    initialRender() {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Scroll.create();
            Scroll.width('100%');
            Scroll.height('100%');
            Scroll.backgroundColor(Theme.BG);
            Scroll.bindContentCover({ value: this.showHandwriting, changeEvent: newValue => { this.showHandwriting = newValue; } }, { builder: () => {
                    this.handwritingCover.call(this);
                } });
        }, Scroll);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.width('100%');
            Column.padding(Theme.SP_LG);
        }, Column);
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new SectionTitle(this, {
                        title: '学习采集',
                        subtitle: '拍照/语音/文档/音视频采集 · 可选云端翻译 · 区分课堂与课下'
                    }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/pages/CapturePage.ets", line: 529, col: 9 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {
                            title: '学习采集',
                            subtitle: '拍照/语音/文档/音视频采集 · 可选云端翻译 · 区分课堂与课下'
                        };
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {
                        title: '学习采集',
                        subtitle: '拍照/语音/文档/音视频采集 · 可选云端翻译 · 区分课堂与课下'
                    });
                }
            }, { name: "SectionTitle" });
        }
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 【需求 4】场景标记：整节会话统一为课堂 / 课下，笔记继承该场景
            Column.create();
            // 【需求 4】场景标记：整节会话统一为课堂 / 课下，笔记继承该场景
            Column.width('100%');
            // 【需求 4】场景标记：整节会话统一为课堂 / 课下，笔记继承该场景
            Column.padding(Theme.SP_MD);
            // 【需求 4】场景标记：整节会话统一为课堂 / 课下，笔记继承该场景
            Column.backgroundColor(Theme.CARD);
            // 【需求 4】场景标记：整节会话统一为课堂 / 课下，笔记继承该场景
            Column.borderRadius(10);
            // 【需求 4】场景标记：整节会话统一为课堂 / 课下，笔记继承该场景
            Column.border({ width: 1, color: Theme.DIVIDER });
            // 【需求 4】场景标记：整节会话统一为课堂 / 课下，笔记继承该场景
            Column.margin({ bottom: Theme.SP_MD });
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width('100%');
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('本节场景');
            Text.fontSize(Theme.FS_BODY);
            Text.fontWeight(FontWeight.Medium);
            Text.fontColor(Theme.TEXT);
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Blank.create();
        }, Blank);
        Blank.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('影响画像与学习计划的课堂内外建议');
            Text.fontSize(Theme.FS_TINY);
            Text.fontColor(Theme.TEXT_HINT);
        }, Text);
        Text.pop();
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width('100%');
            Row.margin({ top: Theme.SP_SM });
        }, Row);
        this.sceneButton.bind(this)('课堂内', StudyScene.IN_CLASS);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Blank.create();
            Blank.width(10);
        }, Blank);
        Blank.pop();
        this.sceneButton.bind(this)('课下', StudyScene.AFTER_CLASS);
        Row.pop();
        // 【需求 4】场景标记：整节会话统一为课堂 / 课下，笔记继承该场景
        Column.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 采集后翻译（可选，走云端大模型，课上/课下均可用）
            Column.create();
            // 采集后翻译（可选，走云端大模型，课上/课下均可用）
            Column.width('100%');
            // 采集后翻译（可选，走云端大模型，课上/课下均可用）
            Column.padding(Theme.SP_MD);
            // 采集后翻译（可选，走云端大模型，课上/课下均可用）
            Column.backgroundColor(Theme.CARD);
            // 采集后翻译（可选，走云端大模型，课上/课下均可用）
            Column.borderRadius(10);
            // 采集后翻译（可选，走云端大模型，课上/课下均可用）
            Column.border({ width: 1, color: Theme.DIVIDER });
            // 采集后翻译（可选，走云端大模型，课上/课下均可用）
            Column.margin({ bottom: Theme.SP_MD });
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width('100%');
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('采集后翻译');
            Text.fontSize(Theme.FS_BODY);
            Text.fontWeight(FontWeight.Medium);
            Text.fontColor(Theme.TEXT);
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Blank.create();
        }, Blank);
        Blank.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Toggle.create({ type: ToggleType.Switch, isOn: this.translateEnabled });
            Toggle.onChange((value: boolean) => { this.translateEnabled = value; });
        }, Toggle);
        Toggle.pop();
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.translateEnabled) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Row.create();
                        Row.width('100%');
                        Row.margin({ top: Theme.SP_SM });
                    }, Row);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('目标语言');
                        Text.fontSize(Theme.FS_SMALL);
                        Text.fontColor(Theme.TEXT_SECONDARY);
                    }, Text);
                    Text.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Blank.create();
                        Blank.width(10);
                    }, Blank);
                    Blank.pop();
                    this.langButton.bind(this)('中→英', 'en');
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Blank.create();
                        Blank.width(8);
                    }, Blank);
                    Blank.pop();
                    this.langButton.bind(this)('英→中', 'zh');
                    Row.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('翻译由云端大模型生成，译文单独记为「待核对」笔记');
                        Text.fontSize(Theme.FS_TINY);
                        Text.fontColor(Theme.TEXT_HINT);
                        Text.margin({ top: Theme.SP_SM });
                    }, Text);
                    Text.pop();
                });
            }
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                });
            }
        }, If);
        If.pop();
        // 采集后翻译（可选，走云端大模型，课上/课下均可用）
        Column.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            // 课下导入：文档解析 + 音视频（仅课下场景）
            if (this.currentSession().scene === StudyScene.AFTER_CLASS) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Column.create();
                        Column.width('100%');
                        Column.padding(Theme.SP_LG);
                        Column.backgroundColor(Theme.CARD);
                        Column.borderRadius(12);
                        Column.margin({ bottom: Theme.SP_MD });
                    }, Column);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Row.create();
                        Row.width('100%');
                    }, Row);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('课下导入');
                        Text.fontSize(Theme.FS_BODY);
                        Text.fontWeight(FontWeight.Medium);
                        Text.fontColor(Theme.TEXT);
                    }, Text);
                    Text.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Blank.create();
                    }, Blank);
                    Blank.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        If.create();
                        if (this.importBusy) {
                            this.ifElseBranchUpdateFunction(0, () => {
                                this.observeComponentCreation2((elmtId, isInitialRender) => {
                                    Text.create(this.importBusyText);
                                    Text.fontSize(Theme.FS_TINY);
                                    Text.fontColor(Theme.PRIMARY);
                                }, Text);
                                Text.pop();
                            });
                        }
                        else {
                            this.ifElseBranchUpdateFunction(1, () => {
                            });
                        }
                    }, If);
                    If.pop();
                    Row.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Row.create();
                        Row.width('100%');
                        Row.margin({ top: Theme.SP_SM });
                    }, Row);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Button.createWithLabel('导入文档');
                        Button.fontSize(Theme.FS_SMALL);
                        Button.layoutWeight(1);
                        Button.height(42);
                        Button.backgroundColor(Theme.CARD);
                        Button.fontColor(Theme.PRIMARY);
                        Button.border({ width: 1, color: Theme.PRIMARY });
                        Button.enabled(!this.importBusy && !this.busy && !this.voiceActive);
                        Button.onClick(() => { this.importDocument(); });
                    }, Button);
                    Button.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Blank.create();
                        Blank.width(10);
                    }, Blank);
                    Blank.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Button.createWithLabel('导入音视频');
                        Button.fontSize(Theme.FS_SMALL);
                        Button.layoutWeight(1);
                        Button.height(42);
                        Button.backgroundColor(Theme.CARD);
                        Button.fontColor(Theme.PRIMARY);
                        Button.border({ width: 1, color: Theme.PRIMARY });
                        Button.enabled(!this.importBusy && !this.busy && !this.voiceActive);
                        Button.onClick(() => { this.importMedia(); });
                    }, Button);
                    Button.pop();
                    Row.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create(this.transcribeHint.length > 0
                            ? this.transcribeHint + '（文档解析不受影响）'
                            : '文档（PDF/Word/PPT）端侧解析文字；音频/视频内容由云端大模型转写（当前模型支持时）');
                        Text.fontSize(Theme.FS_TINY);
                        Text.fontColor(Theme.TEXT_HINT);
                        Text.margin({ top: Theme.SP_SM });
                    }, Text);
                    Text.pop();
                    Column.pop();
                });
            }
            // 本节概览（含课堂时长，作为时间轴基准）
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                });
            }
        }, If);
        If.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 本节概览（含课堂时长，作为时间轴基准）
            Row.create();
            // 本节概览（含课堂时长，作为时间轴基准）
            Row.width('100%');
            // 本节概览（含课堂时长，作为时间轴基准）
            Row.padding({ top: Theme.SP_MD, bottom: Theme.SP_MD });
            // 本节概览（含课堂时长，作为时间轴基准）
            Row.backgroundColor(Theme.CARD);
            // 本节概览（含课堂时长，作为时间轴基准）
            Row.borderRadius(10);
            // 本节概览（含课堂时长，作为时间轴基准）
            Row.margin({ bottom: Theme.SP_MD });
        }, Row);
        this.statItem.bind(this)('课堂时长', formatTime(this.elapsedMs), Theme.PRIMARY);
        this.statItem.bind(this)('采集', this.currentSession().noteCount().toString(), Theme.TEXT);
        this.statItem.bind(this)('待确认', this.pendingCount().toString(), Theme.WARNING);
        this.statItem.bind(this)('图片', this.imageCount().toString(), Theme.ACCENT);
        // 本节概览（含课堂时长，作为时间轴基准）
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 采集操作
            Column.create();
            // 采集操作
            Column.width('100%');
            // 采集操作
            Column.padding(Theme.SP_LG);
            // 采集操作
            Column.backgroundColor(Theme.CARD);
            // 采集操作
            Column.borderRadius(12);
            // 采集操作
            Column.margin({ bottom: Theme.SP_MD });
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Button.createWithLabel(this.busy ? this.busyText : '拍照识别板书');
            Button.width('100%');
            Button.height(46);
            Button.fontSize(Theme.FS_BODY);
            Button.backgroundColor(Theme.PRIMARY);
            Button.enabled(!this.busy && !this.voiceActive);
            Button.onClick(() => { this.capturePhoto(); });
            Button.margin({ bottom: Theme.SP_MD });
        }, Button);
        Button.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width('100%');
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Button.createWithLabel('相册选图');
            Button.fontSize(Theme.FS_SMALL);
            Button.layoutWeight(1);
            Button.height(42);
            Button.backgroundColor(Theme.CARD);
            Button.fontColor(Theme.PRIMARY);
            Button.border({ width: 1, color: Theme.PRIMARY });
            Button.enabled(!this.busy && !this.voiceActive);
            Button.onClick(() => { this.pickAndRecognize(); });
        }, Button);
        Button.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Blank.create();
            Blank.width(10);
        }, Blank);
        Blank.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Button.createWithLabel(this.voiceActive ? '结束语音' : '语音转写');
            Button.fontSize(Theme.FS_SMALL);
            Button.layoutWeight(1);
            Button.height(42);
            Button.backgroundColor(this.voiceActive ? Theme.DANGER : Theme.ACCENT);
            Button.enabled(!this.busy);
            Button.onClick(() => { this.toggleVoice(); });
        }, Button);
        Button.pop();
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Button.createWithLabel('手写批注');
            Button.width('100%');
            Button.height(42);
            Button.fontSize(Theme.FS_SMALL);
            Button.backgroundColor(Theme.CARD);
            Button.fontColor(Theme.PRIMARY);
            Button.border({ width: 1, color: Theme.PRIMARY });
            Button.enabled(!this.busy && !this.voiceActive);
            Button.onClick(() => { this.showHandwriting = true; });
            Button.margin({ top: Theme.SP_SM });
        }, Button);
        Button.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.voiceActive) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Row.create();
                        Row.width('100%');
                        Row.alignItems(VerticalAlign.Center);
                        Row.padding(Theme.SP_MD);
                        Row.backgroundColor(Theme.PRIMARY_LIGHT);
                        Row.borderRadius(8);
                        Row.margin({ top: Theme.SP_MD });
                    }, Row);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        LoadingProgress.create();
                        LoadingProgress.width(16);
                        LoadingProgress.height(16);
                        LoadingProgress.color(Theme.ACCENT);
                    }, LoadingProgress);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create(this.voiceText.length > 0 ? this.voiceText : '正在聆听…');
                        Text.fontSize(Theme.FS_SMALL);
                        Text.fontColor(Theme.TEXT);
                        Text.layoutWeight(1);
                        Text.margin({ left: 8 });
                    }, Text);
                    Text.pop();
                    Row.pop();
                });
            }
            // 识别中的加载态
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                });
            }
        }, If);
        If.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            // 识别中的加载态
            if (this.busy) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Row.create();
                        Row.width('100%');
                        Row.padding({ top: Theme.SP_SM });
                    }, Row);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        LoadingProgress.create();
                        LoadingProgress.width(16);
                        LoadingProgress.height(16);
                        LoadingProgress.color(Theme.PRIMARY);
                    }, LoadingProgress);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('端侧 AI 识别中…');
                        Text.fontSize(Theme.FS_SMALL);
                        Text.fontColor(Theme.TEXT_SECONDARY);
                        Text.margin({ left: 8 });
                    }, Text);
                    Text.pop();
                    Row.pop();
                });
            }
            // 最近采集图片预览
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                });
            }
        }, If);
        If.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            // 最近采集图片预览
            if (this.lastImageUri.length > 0 && !this.voiceActive) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Image.create(this.lastImageUri);
                        Image.width('100%');
                        Image.height(150);
                        Image.objectFit(ImageFit.Cover);
                        Image.borderRadius(8);
                        Image.margin({ top: Theme.SP_MD });
                    }, Image);
                });
            }
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                });
            }
        }, If);
        If.pop();
        // 采集操作
        Column.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 存疑点：随时记下没听懂的地方
            Column.create();
            // 存疑点：随时记下没听懂的地方
            Column.width('100%');
            // 存疑点：随时记下没听懂的地方
            Column.padding(Theme.SP_LG);
            // 存疑点：随时记下没听懂的地方
            Column.backgroundColor(Theme.CARD);
            // 存疑点：随时记下没听懂的地方
            Column.borderRadius(12);
            // 存疑点：随时记下没听懂的地方
            Column.margin({ bottom: Theme.SP_MD });
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width('100%');
            Row.margin({ bottom: Theme.SP_SM });
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('记下没听懂的点');
            Text.fontSize(Theme.FS_BODY);
            Text.fontWeight(FontWeight.Medium);
            Text.fontColor(Theme.TEXT);
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Blank.create();
        }, Blank);
        Blank.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.pendingCount().toString() + ' 条待确认');
            Text.fontSize(Theme.FS_TINY);
            Text.fontColor(Theme.WARNING);
        }, Text);
        Text.pop();
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width('100%');
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            TextInput.create({ placeholder: '例如：为什么这里要取极限？', text: this.doubtText });
            TextInput.layoutWeight(1);
            TextInput.height(40);
            TextInput.fontSize(Theme.FS_SMALL);
            TextInput.backgroundColor(Theme.BG);
            TextInput.onChange((value: string) => { this.doubtText = value; });
        }, TextInput);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Button.createWithLabel('标记存疑');
            Button.fontSize(Theme.FS_SMALL);
            Button.height(40);
            Button.backgroundColor(Theme.WARNING);
            Button.margin({ left: Theme.SP_SM });
            Button.onClick(() => { this.addDoubtNote(); });
        }, Button);
        Button.pop();
        Row.pop();
        // 存疑点：随时记下没听懂的地方
        Column.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            // 最近采集回显
            if (this.currentSession().noteCount() > 0) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Column.create();
                        Column.width('100%');
                        Column.padding(Theme.SP_LG);
                        Column.backgroundColor(Theme.CARD);
                        Column.borderRadius(12);
                        Column.margin({ bottom: Theme.SP_MD });
                    }, Column);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Row.create();
                        Row.width('100%');
                        Row.margin({ bottom: Theme.SP_SM });
                    }, Row);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('最近采集');
                        Text.fontSize(Theme.FS_BODY);
                        Text.fontWeight(FontWeight.Medium);
                        Text.fontColor(Theme.TEXT);
                    }, Text);
                    Text.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Blank.create();
                    }, Blank);
                    Blank.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('全部 →');
                        Text.fontSize(Theme.FS_SMALL);
                        Text.fontColor(Theme.PRIMARY);
                        Text.onClick(() => { if (this.onGoNotes) {
                            this.onGoNotes();
                        } });
                    }, Text);
                    Text.pop();
                    Row.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        ForEach.create();
                        const forEachItemGenFunction = (_item, index: number) => {
                            const note = _item;
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Row.create();
                                Row.width('100%');
                                Row.padding({ top: 6, bottom: 6 });
                                Row.border({ width: { bottom: 0.5 }, color: Theme.DIVIDER });
                            }, Row);
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Text.create(note.sourceLabel());
                                Text.fontSize(Theme.FS_TINY);
                                Text.fontColor(note.verify === VerifyState.DOUBT ? Theme.WARNING : Theme.PRIMARY);
                                Text.backgroundColor(note.verify === VerifyState.DOUBT ? '#FFF3E0' : Theme.PRIMARY_LIGHT);
                                Text.padding({ left: 6, right: 6, top: 2, bottom: 2 });
                                Text.borderRadius(6);
                            }, Text);
                            Text.pop();
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Text.create(note.text);
                                Text.fontSize(Theme.FS_SMALL);
                                Text.fontColor(Theme.TEXT_SECONDARY);
                                Text.maxLines(1);
                                Text.textOverflow({ overflow: TextOverflow.Ellipsis });
                                Text.layoutWeight(1);
                                Text.margin({ left: 8 });
                            }, Text);
                            Text.pop();
                            Row.pop();
                        };
                        this.forEachUpdateFunction(elmtId, this.recentNotes(), forEachItemGenFunction, (note: NoteItem, index: number) => note.id, true, true);
                    }, ForEach);
                    ForEach.pop();
                    Column.pop();
                });
            }
            // 采集进度与下一步
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                });
            }
        }, If);
        If.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 采集进度与下一步
            Row.create();
            // 采集进度与下一步
            Row.width('100%');
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(`本节已采集 ${this.currentSession().noteCount()} 条`);
            Text.fontSize(Theme.FS_BODY);
            Text.fontWeight(FontWeight.Medium);
            Text.fontColor(Theme.TEXT);
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Blank.create();
        }, Blank);
        Blank.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('下一步：逐条确认入库 →');
            Text.fontSize(Theme.FS_SMALL);
            Text.fontColor(Theme.PRIMARY);
            Text.onClick(() => { if (this.onGoNotes) {
                this.onGoNotes();
            } });
        }, Text);
        Text.pop();
        // 采集进度与下一步
        Row.pop();
        Column.pop();
        Scroll.pop();
    }
    handwritingCover(parent = null) {
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new HandwritingBoard(this, {
                        onSave: (uri: string) => { this.saveHandwriting(uri); },
                        onCancel: () => { this.showHandwriting = false; }
                    }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/pages/CapturePage.ets", line: 860, col: 5 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {
                            onSave: (uri: string) => { this.saveHandwriting(uri); },
                            onCancel: () => { this.showHandwriting = false; }
                        };
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {});
                }
            }, { name: "HandwritingBoard" });
        }
    }
    // 切换场景并持久化（需求 4）
    private setScene(scene: string): void {
        const session: StudySession = this.currentSession();
        session.scene = scene;
        this.sessions = [...this.sessions];
        StorageService.saveSessions(this.sessions);
        // 场景变化会影响画像的场景维度，刷新快照
        ProfileSnapshotStore.refresh(this.sessions);
        promptAction.showToast({ message: '本节已标记为：' + SceneUtil.label(scene), duration: 1600 });
    }
    sceneButton(label: string, value: string, parent = null) {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Button.createWithLabel(label);
            Button.fontSize(Theme.FS_SMALL);
            Button.height(36);
            Button.layoutWeight(1);
            Button.backgroundColor(this.currentSession().scene === value ? Theme.PRIMARY : Theme.CARD);
            Button.fontColor(this.currentSession().scene === value ? Color.White : Theme.TEXT_SECONDARY);
            Button.border({ width: 1, color: this.currentSession().scene === value ? Theme.PRIMARY : Theme.DIVIDER });
            Button.onClick(() => { this.setScene(value); });
        }, Button);
        Button.pop();
    }
    langButton(label: string, value: string, parent = null) {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Button.createWithLabel(label);
            Button.fontSize(Theme.FS_SMALL);
            Button.height(32);
            Button.layoutWeight(1);
            Button.backgroundColor(this.targetLang === value ? Theme.PRIMARY : Theme.CARD);
            Button.fontColor(this.targetLang === value ? Color.White : Theme.TEXT_SECONDARY);
            Button.border({ width: 1, color: this.targetLang === value ? Theme.PRIMARY : Theme.DIVIDER });
            Button.onClick(() => { this.targetLang = value; });
        }, Button);
        Button.pop();
    }
    statItem(label: string, value: string, color: string, parent = null) {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.layoutWeight(1);
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(value);
            Text.fontSize(22);
            Text.fontWeight(FontWeight.Bold);
            Text.fontColor(color);
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(label);
            Text.fontSize(Theme.FS_TINY);
            Text.fontColor(Theme.TEXT_SECONDARY);
            Text.margin({ top: 2 });
        }, Text);
        Text.pop();
        Column.pop();
    }
    rerender() {
        this.updateDirtyElements();
    }
    public __resetStateVarsOnReuse__Internal(params: Object): void {
    }
}
