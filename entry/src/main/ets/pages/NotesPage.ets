// NotesPage.ets
// 环节 2：逐条核对与修正。
// 主界面只保留确认 / 修正 / 找疑点等核心操作；说明性文字统一收进「功能说明」。

import { t } from '../model/I18nService';
import { StudySession, NoteItem, NoteSource, VerifyState, SceneUtil, MediaType } from '../model/DataModels';
import { AIService } from '../model/AIService';
import { StorageService } from '../model/StorageService';
import { ConfirmedNoteStore, ConfirmedRecord } from '../model/ConfirmedNoteStore';
import { MaterialStore, MaterialBackup } from '../model/MaterialStore';
import { ProfileSnapshotStore } from '../model/ProfileSnapshotStore';
import { TtsReader, TtsState, AudioFilePlayer } from '../model/AICapabilityService';
import { DeviceService } from '../model/DeviceService';
import { DeviceTypeService } from '../model/DeviceTypeService';
import { LLMConfigService, LLMConfig } from '../model/LLMConfigService';
import { CloudLLMService } from '../model/CloudLLMService';
import { DoubtDiscoveryService, DoubtItem, DoubtResult } from '../model/DoubtDiscoveryService';
import { Theme } from '../components/Theme';
import { NoteCard } from '../components/CommonComponents';
import { DoubtPanel } from '../components/DoubtPanel';
import { showToast, hostAbilityContext } from '../components/SafeUi';


@Component
export struct NotesPage {
  @StorageProp('flownote_lang') language: string = 'zh-CN';
  @StorageLink('flownote_sessions') sessions: StudySession[] = [];
  @StorageLink('flownote_active_id') activeId: string = '';
  // 全屏沉浸式布局：页面内容需要避开悬浮顶栏与底部胶囊 Tab 栏
  @StorageLink('flownote_avoid_top_px') avoidTopPx: number = 0;
  @StorageLink('flownote_avoid_bottom_px') avoidBottomPx: number = 0;
  @State confirmedIds: string[] = [];
  @State correctionTarget: string = '';
  @State correctionText: string = '';
  @State showCorrection: boolean = false;
  @State previewUri: string = '';
  @State showPreview: boolean = false;
  @State showDoubt: boolean = false;
  @State doubtResult: DoubtResult = {
    ok: false, items: [], source: '', citation: '', usedDimensions: [],
    degraded: false, error: ''
  };
  @State doubtBusy: boolean = false;
  @State confirmBusy: boolean = false;
  @State correctionBusy: boolean = false;
  // 笔记确认/修正/撤销/删除共用互斥，避免并发交错破坏事务
  private noteMutationBusy: boolean = false;
  @State bilingualOnly: boolean = false;   // 原文-译文对照阅读模式
  // 会话管理面板（新建 / 重命名 / 删除会话）
  @State showSessionSheet: boolean = false;
  @State newSessionTitle: string = '';
  @State newSessionCourse: string = '';
  @State renamingId: string = '';
  @State renameTitle: string = '';
  @State renameCourse: string = '';
  @State sessionBusy: boolean = false;
  // 接力恢复时下发的目标滚动位置，变化后自动滚动
  @StorageLink('flownote_pending_scroll') @Watch('onPendingScroll') pendingScroll: number = 0;
  // 设置页执行清除后自增，用于重新读取已确认入库记录
  @StorageLink('flownote_data_rev') @Watch('onDataReset') dataRev: number = 0;
  onGoLibrary?: () => void;   // 跳到「资料」页（需求 2 入口）

  private tts: TtsReader = new TtsReader();
  private audioPlayer: AudioFilePlayer = new AudioFilePlayer();
  private scroller: Scroller = new Scroller();
  private scrollTimer: number = -1;

  aboutToAppear(): void {
    this.loadConfirmed();
    // 页面挂载前若已下发恢复的阅读位置，@Watch 不会触发首次赋值，这里主动消费一次
    if (this.pendingScroll > 0) {
      this.onPendingScroll();
    }
  }

  aboutToDisappear(): void {
    this.tts.shutdown();
    this.audioPlayer.stop();
    CloudLLMService.cancel('doubt-discover');
    if (this.scrollTimer !== -1) {
      clearTimeout(this.scrollTimer);
      this.scrollTimer = -1;
    }
  }

  // 读取已入库 id，供卡片显示「已入库」状态
  private async loadConfirmed(): Promise<void> {
    const list = await ConfirmedNoteStore.all();
    const ids: string[] = [];
    for (const r of list) {
      ids.push(r.noteId);
    }
    this.confirmedIds = ids;
  }

  // 设置页清除数据后，重新读取已确认入库记录
  onDataReset(): void {
    this.loadConfirmed();
  }

  // 接续/接力恢复后，滚动到源端的阅读位置
  onPendingScroll(): void {
    if (this.pendingScroll <= 0) {
      return;
    }
    const target: number = this.pendingScroll;
    if (this.scrollTimer !== -1) {
      clearTimeout(this.scrollTimer);
      this.scrollTimer = -1;
    }
    this.scrollTimer = setTimeout(() => {
      this.scrollTimer = -1;
      this.scroller.scrollTo({ xOffset: 0, yOffset: target, animation: { duration: 200 } });
      AppStorage.setOrCreate('flownote_pending_scroll', 0);
    }, 120);
  }

  private currentSession(): StudySession {
    for (const session of this.sessions) {
      if (session.id === this.activeId) {
        return session;
      }
    }
    if (this.sessions.length === 0) {
      // 清除数据后会话为空：返回空占位，避免界面读取 undefined
      return new StudySession('', t("本机暂无笔记"), '', 0, '');
    }
    return this.sessions[0];
  }

  private isConfirmed(id: string): boolean {
    return this.confirmedIds.indexOf(id) >= 0;
  }

  // 事务回滚：按操作前快照恢复确认库与资料库，避免误删既有入库记录或丢失资料字段
  private async restoreConfirmedAndMaterial(noteId: string, prevConfirmed: ConfirmedRecord | null,
                                            prevMaterial: MaterialBackup): Promise<void> {
    try {
      if (prevConfirmed !== null) {
        await ConfirmedNoteStore.restore(prevConfirmed);
      } else {
        await ConfirmedNoteStore.remove(noteId);
      }
    } catch (rollbackError) {
      console.warn('[FlowNote] confirmed note rollback failed');
    }
    try {
      await MaterialStore.restoreSnapshot(noteId, prevMaterial);
    } catch (rollbackError) {
      console.warn('[FlowNote] material rollback failed');
    }
  }

  // 【需求 5 核心】确认后写入「已确认记录数据库」，并重算画像快照
  private async confirmNote(note: NoteItem): Promise<void> {
    if (this.confirmBusy || this.noteMutationBusy) {
      return;
    }
    this.confirmBusy = true;
    this.noteMutationBusy = true;
    const prevVerify: VerifyState = note.verify;
    const prevTags: string = note.tags;
    let stored: boolean = false;
    let prevConfirmed: ConfirmedRecord | null = null;
    let prevMaterial: MaterialBackup = { item: null, categories: [] };
    try {
      // 已入库的笔记忽略重复确认，避免刷新入库时间与画像反馈
      if (this.isConfirmed(note.id) || await ConfirmedNoteStore.has(note.id)) {
        await this.loadConfirmed();
        return;
      }
      const session: StudySession = this.currentSession();
      // 静默补齐术语标签（仅在入库时做，服务画像的知识点维度）
      if (!note.hasTags()) {
        await AIService.enrichTags([note], session.createdAt + note.timestamp);
      }
      prevConfirmed = await ConfirmedNoteStore.get(note.id);
      prevMaterial = await MaterialStore.snapshot(note.id);
      // 先保持原校验状态写入记录库（便于记录曾为疑点证据），全部成功后再切换为已核对
      const putOk: boolean = await ConfirmedNoteStore.put(note, session.id, session.course,
        session.scene, session.createdAt);
      if (!putOk) {
        throw new Error('confirmed store put failed');
      }
      stored = true;
      note.verify = VerifyState.CONFIRMED;
      const matOk: boolean = await MaterialStore.ensureFromNote(note, session.course, session.scene);
      if (!matOk) {
        throw new Error('material ensure failed');
      }
      const saved: boolean = await StorageService.saveSessionsChecked(this.sessions);
      if (!saved) {
        throw new Error('save sessions failed');
      }
      this.sessions = [...this.sessions];
      await this.loadConfirmed();
      // 画像数据源变化 → 重算并落盘，下次云端调用读取的就是更新后的画像
      await ProfileSnapshotStore.refresh(this.sessions);
      showToast(this.getUIContext(), { message: t("已确认并入库，画像已更新"), duration: 2000 });
    } catch (error) {
      // 失败回滚内存状态并恢复操作前的入库/资料记录，避免误删既有入库记录
      note.verify = prevVerify;
      note.tags = prevTags;
      if (stored) {
        await this.restoreConfirmedAndMaterial(note.id, prevConfirmed, prevMaterial);
      }
      this.sessions = [...this.sessions];
      await this.loadConfirmed();
      showToast(this.getUIContext(), { message: t("入库失败，请重试"), duration: 2000 });
    } finally {
      this.confirmBusy = false;
      this.noteMutationBusy = false;
    }
  }

  private openCorrection(note: NoteItem): void {
    this.correctionTarget = note.id;
    this.correctionText = note.text;
    this.showCorrection = true;
  }

  // 修正同样是「用户确认后的内容」，也要入库
  private async submitCorrection(): Promise<void> {
    if (this.correctionBusy || this.noteMutationBusy) {
      return;
    }
    const trimmed: string = this.correctionText.trim();
    if (trimmed.length === 0) {
      showToast(this.getUIContext(), { message: t("修正内容不能为空"), duration: 2000 });
      return;
    }
    this.correctionBusy = true;
    this.noteMutationBusy = true;
    let target: NoteItem | null = null;
    let prevText: string = '';
    let prevOriginal: string = '';
    let prevVerify: VerifyState = VerifyState.UNCHECKED;
    let prevHistory: string = '';
    let prevConfidence: number = 1;
    let prevTags: string = '';
    let stored: boolean = false;
    let prevConfirmed: ConfirmedRecord | null = null;
    let prevMaterial: MaterialBackup = { item: null, categories: [] };
    try {
      const session: StudySession = this.currentSession();
      for (const note of session.notes) {
        if (note.id === this.correctionTarget) {
          target = note;
          prevText = note.text;
          prevOriginal = note.originalText;
          prevVerify = note.verify;
          prevHistory = note.editHistory;
          prevConfidence = note.confidence;
          prevTags = note.tags;
          const keepVerify: VerifyState = note.verify;
          const wasDoubt: boolean = keepVerify === VerifyState.DOUBT;
          note.applyCorrection(trimmed);
          // 内容未变时 applyCorrection 不会改状态，这里补成已核对，避免"已入库但未核对"
          if (note.verify !== VerifyState.CORRECTED) {
            note.verify = VerifyState.CONFIRMED;
          }
          note.confidence = 1;
          if (!note.hasTags()) {
            await AIService.enrichTags([note], session.createdAt + note.timestamp);
          }
          // 若原为疑点，保留疑点证据供入库记录使用
          if (wasDoubt) {
            note.verify = VerifyState.DOUBT;
          }
          prevConfirmed = await ConfirmedNoteStore.get(note.id);
          prevMaterial = await MaterialStore.snapshot(note.id);
          const putOk: boolean = await ConfirmedNoteStore.put(note, session.id, session.course,
            session.scene, session.createdAt);
          if (!putOk) {
            throw new Error('confirmed store put failed');
          }
          stored = true;
          // 仅在文本确实发生变化时标记为已修正；未改动内容保持已核对，避免虚假修正状态
          note.verify = trimmed !== prevText ? VerifyState.CORRECTED : VerifyState.CONFIRMED;
          const matOk: boolean =
            await MaterialStore.ensureFromNote(note, session.course, session.scene);
          if (!matOk) {
            throw new Error('material ensure failed');
          }
          break;
        }
      }
      const saved: boolean = await StorageService.saveSessionsChecked(this.sessions);
      if (!saved) {
        throw new Error('save sessions failed');
      }
      this.showCorrection = false;
      this.sessions = [...this.sessions];
      await this.loadConfirmed();
      await ProfileSnapshotStore.refresh(this.sessions);
      showToast(this.getUIContext(), { message: t("修正已保存并入库，画像已更新"), duration: 2000 });
    } catch (error) {
      if (target !== null) {
        target.text = prevText;
        target.originalText = prevOriginal;
        target.verify = prevVerify;
        target.editHistory = prevHistory;
        target.confidence = prevConfidence;
        target.tags = prevTags;
        if (stored) {
          await this.restoreConfirmedAndMaterial(target.id, prevConfirmed, prevMaterial);
        }
      }
      this.sessions = [...this.sessions];
      await this.loadConfirmed();
      showToast(this.getUIContext(), { message: t("保存修正失败，请重试"), duration: 2200 });
    } finally {
      this.correctionBusy = false;
      this.noteMutationBusy = false;
    }
  }

  // 撤销入库（用户可控）：从数据库移除并重算画像
  private async revokeNote(note: NoteItem): Promise<void> {
    if (this.noteMutationBusy) {
      return;
    }
    this.noteMutationBusy = true;
    try {
      const prevVerify: VerifyState = note.verify;
      const prevConfirmed: ConfirmedRecord | null = await ConfirmedNoteStore.get(note.id);
      const prevMaterial: MaterialBackup = await MaterialStore.snapshot(note.id);
      const removed: boolean = await ConfirmedNoteStore.remove(note.id);
      // 入库时镜像进资料库的条目同步移除，保证「入库状态」与资料库/画像资料维度一致
      const matRemoved: boolean = removed ? await MaterialStore.remove(note.id) : false;
      if (!removed || !matRemoved) {
        // 任一步失败时把已删除的确认记录与资料条目按原样恢复，保证原子性
        await this.restoreConfirmedAndMaterial(note.id, prevConfirmed, prevMaterial);
        this.sessions = [...this.sessions];
        await this.loadConfirmed();
        showToast(this.getUIContext(), { message: t("操作失败，请重试"), duration: 2000 });
        return;
      }
      note.verify = VerifyState.UNCHECKED;
      this.sessions = [...this.sessions];
      const saved: boolean = await StorageService.saveSessionsChecked(this.sessions);
      if (!saved) {
        note.verify = prevVerify;
        this.sessions = [...this.sessions];
        // 会话未保存成功：恢复内存状态并回滚确认库与资料库，避免界面与持久化状态不一致
        await this.restoreConfirmedAndMaterial(note.id, prevConfirmed, prevMaterial);
        await this.loadConfirmed();
        showToast(this.getUIContext(), { message: t("操作失败，请重试"), duration: 2000 });
        return;
      }
      await this.loadConfirmed();
      await ProfileSnapshotStore.refresh(this.sessions);
      showToast(this.getUIContext(), { message: t("已撤销入库，画像已更新"), duration: 1800 });
    } finally {
      this.noteMutationBusy = false;
    }
  }

  // 删除笔记（需用户确认），同步移除入库记录与资料库对应条目
  private confirmDeleteNote(note: NoteItem): void {
    if (this.isConfirmed(note.id)) {
      showToast(this.getUIContext(), { message: t("已入库笔记请先撤销入库后再删除"), duration: 2000 });
      return;
    }
    this.getUIContext().showAlertDialog({
      title: t("删除笔记"),
      message: t("删除后这条笔记及资料库中的对应记录将一并移除，确定删除吗？"),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: t("取消"),
        action: () => {}
      },
      secondaryButton: {
        value: t("删除"),
        fontColor: Theme.DANGER,
        action: () => { this.deleteNote(note); }
      }
    });
  }

  // 判断某个沙箱媒体路径是否仍被其他笔记引用（同一份音频可能同时挂在媒体信息与转写两条笔记上）
  private isMediaUsedByOthers(uri: string, excludeNoteId: string): boolean {
    for (const session of this.sessions) {
      for (const n of session.notes) {
        if (n.id !== excludeNoteId && n.mediaUri === uri) {
          return true;
        }
      }
    }
    return false;
  }

  private async deleteNote(note: NoteItem): Promise<void> {
    if (this.noteMutationBusy) {
      return;
    }
    this.noteMutationBusy = true;
    try {
      const session: StudySession = this.currentSession();
      const prevNotes: NoteItem[] = session.notes;
      const next: NoteItem[] = [];
      for (const n of session.notes) {
        if (n.id !== note.id) {
          next.push(n);
        }
      }
      const prevConfirmed: ConfirmedRecord | null = await ConfirmedNoteStore.get(note.id);
      const prevMaterial: MaterialBackup = await MaterialStore.snapshot(note.id);
      const removedConfirmed: boolean = await ConfirmedNoteStore.remove(note.id);
      const removedMat: boolean = removedConfirmed ? await MaterialStore.remove(note.id) : false;
      if (!removedConfirmed || !removedMat) {
        await this.restoreConfirmedAndMaterial(note.id, prevConfirmed, prevMaterial);
        this.sessions = [...this.sessions];
        await this.loadConfirmed();
        showToast(this.getUIContext(), { message: t("操作失败，请重试"), duration: 2000 });
        return;
      }
      session.notes = next;
      this.sessions = [...this.sessions];
      const saved: boolean = await StorageService.saveSessionsChecked(this.sessions);
      if (!saved) {
        session.notes = prevNotes;
        this.sessions = [...this.sessions];
        // 按快照精确恢复原资料条目与确认记录，避免 ensureFromNote 重建丢失分类/摘要/媒体路径
        await this.restoreConfirmedAndMaterial(note.id, prevConfirmed, prevMaterial);
        await this.loadConfirmed();
        showToast(this.getUIContext(), { message: t("操作失败，请重试"), duration: 2000 });
        return;
      }
      // 仅当没有其他笔记共享该媒体路径时，才回收沙箱文件，避免误删共享音频导致另一条笔记失效
      if (note.mediaUri.length > 0 && note.mediaType !== MediaType.NONE &&
        !this.isMediaUsedByOthers(note.mediaUri, note.id)) {
        const context = hostAbilityContext(this.getUIContext());
        if (context !== null) {
          DeviceService.removeSandboxMedia(note.mediaUri, context.filesDir);
        } else {
          console.warn('[FlowNote] host context unavailable, skip media cleanup');
        }
      }
      await this.loadConfirmed();
      await ProfileSnapshotStore.refresh(this.sessions);
      showToast(this.getUIContext(), { message: t("笔记已删除"), duration: 1800 });
    } finally {
      this.noteMutationBusy = false;
    }
  }

  // 疑难点主动发现：结合本地画像由云端提出疑点，用户确认
  private async discoverDoubts(note: NoteItem): Promise<void> {
    if (this.doubtBusy) {
      return;
    }
    this.doubtBusy = true;
    showToast(this.getUIContext(), { message: t("正在结合画像分析疑点…"), duration: 1500 });
    try {
      const config: LLMConfig = await LLMConfigService.load();
      CloudLLMService.resetCancel('doubt-discover');
      const result: DoubtResult = await DoubtDiscoveryService.discover(note, this.sessions, config,
        'doubt-discover');
      if (result.cancelled === true) {
        return;
      }
      this.doubtResult = result;
      this.showDoubt = true;
    } catch (error) {
      showToast(this.getUIContext(), { message: t("疑点分析失败，请重试"), duration: 2000 });
    } finally {
      this.doubtBusy = false;
    }
  }

  // 用户采纳 / 忽略：回流校准画像，并把采纳结果写入笔记状态
  private async decideDoubt(item: DoubtItem, adopt: boolean): Promise<void> {
    const changed: boolean = await DoubtDiscoveryService.apply(item, adopt, this.sessions);
    this.sessions = [...this.sessions];
    if (!changed) {
      await this.loadConfirmed();
      showToast(this.getUIContext(), { message: t("操作失败，请重试"), duration: 1800 });
      return;
    }
    await this.loadConfirmed();
    // 反馈回流后重算画像，形成「画像 → 疑点 → 确认 → 画像」循环
    await ProfileSnapshotStore.refresh(this.sessions);
    showToast(this.getUIContext(), {
      message: adopt ? t("已标记待确认，复习页将生成错题卡") : t("已忽略，画像权重已调整"),
      duration: 1800
    });
  }

  private confirmedInSession(): number {
    let n: number = 0;
    for (const note of this.currentSession().notes) {
      if (this.isConfirmed(note.id)) {
        n++;
      }
    }
    return n;
  }

  // 当前会话中带原文的译文笔记（用于原文-译文对照阅读）
  private bilingualNotes(): NoteItem[] {
    const result: NoteItem[] = [];
    for (const note of this.currentSession().notes) {
      if (note.source === NoteSource.TRANSLATION && note.originalText.length > 0 &&
        note.originalText !== note.text) {
        result.push(note);
      }
    }
    return result;
  }

  private previewImage(uri: string): void {
    if (uri.length > 0) {
      this.previewUri = uri;
      this.showPreview = true;
    }
  }

  private async speakNote(note: NoteItem): Promise<void> {
    const ok = await this.tts.speak(note.text, (state: string, message: string) => {
      if (state === TtsState.COMPLETED) {
        showToast(this.getUIContext(), { message: t("朗读完成"), duration: 1500 });
      } else if (state === TtsState.ERROR) {
        showToast(this.getUIContext(), { message: message.length > 0 ? message : t("语音朗读失败"), duration: 2400 });
      } else if (state === TtsState.STOPPED) {
        showToast(this.getUIContext(), { message: t("已停止朗读"), duration: 1500 });
      }
    });
    if (ok) {
      showToast(this.getUIContext(), { message: t("正在朗读这条笔记"), duration: 1600 });
    } else {
      showToast(this.getUIContext(), { message: t("当前设备不支持语音朗读"), duration: 1800 });
    }
  }

  // 播放笔记附带的音频文件（再次点击停止）；不可播放时如实提示
  private async playAudio(note: NoteItem): Promise<void> {
    if (this.audioPlayer.isPlaying()) {
      this.audioPlayer.stop();
      return;
    }
    if (this.tts.isSpeaking()) {
      this.tts.stop();
    }
    showToast(this.getUIContext(), { message: t("正在播放音频…"), duration: 1200 });
    await this.audioPlayer.play(note.mediaUri, (state: string, message: string) => {
      if (state === 'completed') {
        showToast(this.getUIContext(), { message: t("音频播放完成"), duration: 1500 });
      } else if (state === 'error') {
        showToast(this.getUIContext(), { message: message.length > 0 ? message : t("音频播放失败"), duration: 2400 });
      } else if (state === 'stopped') {
        showToast(this.getUIContext(), { message: t("已停止播放"), duration: 1400 });
      }
    });
  }

  // ===== 会话管理：新建 / 重命名 / 删除 =====
  private openSessionSheet(): void {
    this.renamingId = '';
    this.newSessionTitle = '';
    this.newSessionCourse = '';
    this.showSessionSheet = true;
  }

  private async createSession(): Promise<void> {
    if (this.sessionBusy) {
      return;
    }
    const title: string = this.newSessionTitle.trim();
    if (title.length === 0) {
      showToast(this.getUIContext(), { message: t("请填写会话名称"), duration: 1800 });
      return;
    }
    this.sessionBusy = true;
    try {
      const now: number = Date.now();
      const category: string = AppStorage.get<string>('flownote_device_category') ?? 'phone';
      const device: string = DeviceTypeService.categoryLabel(DeviceTypeService.parseCategory(category));
      const session = new StudySession(
        's_' + now.toString() + '_' + Math.floor(Math.random() * 1000).toString(),
        title, this.newSessionCourse.trim(), now, device
      );
      const prevSessions: StudySession[] = this.sessions;
      const prevActive: string = this.activeId;
      this.sessions = [session, ...this.sessions];
      this.activeId = session.id;
      const saved: boolean = await StorageService.saveSessionsChecked(this.sessions);
      if (!saved) {
        this.sessions = prevSessions;
        this.activeId = prevActive;
        showToast(this.getUIContext(), { message: t("操作失败，请重试"), duration: 1800 });
        return;
      }
      await ProfileSnapshotStore.refresh(this.sessions);
      this.newSessionTitle = '';
      this.newSessionCourse = '';
      this.showSessionSheet = false;
      showToast(this.getUIContext(), { message: t("已新建会话并切换"), duration: 1800 });
    } finally {
      this.sessionBusy = false;
    }
  }

  private beginRename(session: StudySession): void {
    this.renamingId = session.id;
    this.renameTitle = session.title;
    this.renameCourse = session.course;
  }

  private async saveRename(): Promise<void> {
    if (this.sessionBusy) {
      return;
    }
    const title: string = this.renameTitle.trim();
    if (title.length === 0) {
      showToast(this.getUIContext(), { message: t("会话名称不能为空"), duration: 1800 });
      return;
    }
    this.sessionBusy = true;
    try {
      let target: StudySession | null = null;
      let prevTitle: string = '';
      let prevCourse: string = '';
      for (const s of this.sessions) {
        if (s.id === this.renamingId) {
          target = s;
          prevTitle = s.title;
          prevCourse = s.course;
          s.title = title;
          s.course = this.renameCourse.trim();
          break;
        }
      }
      this.sessions = [...this.sessions];
      const saved: boolean = await StorageService.saveSessionsChecked(this.sessions);
      if (!saved) {
        if (target !== null) {
          target.title = prevTitle;
          target.course = prevCourse;
        }
        this.sessions = [...this.sessions];
        showToast(this.getUIContext(), { message: t("操作失败，请重试"), duration: 1800 });
        return;
      }
      this.renamingId = '';
      await ProfileSnapshotStore.refresh(this.sessions);
      showToast(this.getUIContext(), { message: t("会话信息已更新"), duration: 1800 });
    } finally {
      this.sessionBusy = false;
    }
  }

  private confirmRemoveSession(session: StudySession): void {
    this.getUIContext().showAlertDialog({
      title: t("删除会话"),
      message: t("将删除「") + session.title + t("」及其中 ") + session.notes.length.toString() +
        t(" 条笔记，并同步移除入库记录与资料库镜像，不可恢复。确定删除吗？"),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: t("取消"),
        action: () => {}
      },
      secondaryButton: {
        value: t("删除"),
        fontColor: Theme.DANGER,
        action: () => { this.removeSession(session); }
      }
    });
  }

  private async removeSession(target: StudySession): Promise<void> {
    if (this.sessionBusy) {
      return;
    }
    this.sessionBusy = true;
    try {
      const noteIds: string[] = [];
      const mediaUris: string[] = [];
      for (const n of target.notes) {
        noteIds.push(n.id);
        if (n.mediaUri.length > 0 && n.mediaType !== MediaType.NONE) {
          mediaUris.push(n.mediaUri);
        }
      }
      const prevSessions: StudySession[] = this.sessions;
      const prevActive: string = this.activeId;
      const next: StudySession[] = [];
      for (const s of this.sessions) {
        if (s.id !== target.id) {
          next.push(s);
        }
      }
      this.sessions = next;
      if (this.activeId === target.id) {
        this.activeId = next.length > 0 ? next[0].id : '';
      }
      let allOk: boolean = await StorageService.saveSessionsChecked(this.sessions);
      for (const id of noteIds) {
        const removed: boolean = await ConfirmedNoteStore.remove(id);
        if (!removed) {
          allOk = false;
        }
      }
      const matRemoved: boolean = await MaterialStore.removeMany(noteIds);
      if (!matRemoved) {
        allOk = false;
      }
      if (!allOk) {
        this.sessions = prevSessions;
        this.activeId = prevActive;
        await this.loadConfirmed();
        showToast(this.getUIContext(), { message: t("操作失败，请重试"), duration: 1800 });
        return;
      }
      const context = hostAbilityContext(this.getUIContext());
      if (context !== null) {
        for (const uri of mediaUris) {
          if (!this.isMediaUsedByOthers(uri, '')) {
            DeviceService.removeSandboxMedia(uri, context.filesDir);
          }
        }
      } else {
        console.warn('[FlowNote] host context unavailable, skip media cleanup');
      }
      if (this.renamingId === target.id) {
        this.renamingId = '';
      }
      await this.loadConfirmed();
      await ProfileSnapshotStore.refresh(this.sessions);
      showToast(this.getUIContext(), { message: t("会话已删除"), duration: 1800 });
    } finally {
      this.sessionBusy = false;
    }
  }

  // 会话切换按钮文案：去掉前缀「】」；缺少或结尾为「】」时回退完整标题，避免按钮空白
  private sessionButtonTitle(title: string): string {
    const idx: number = title.indexOf('】');
    if (idx < 0) {
      return title;
    }
    const rest: string = title.substring(idx + 1).trim();
    return rest.length > 0 ? rest : title;
  }

  build() {
    Stack() {
      Scroll(this.scroller) {
        Column() {
          // 会话切换条：多会话可切换；末尾提供新建/管理入口（新建、重命名、删除会话）
          if (this.sessions.length > 0) {
            Scroll() {
              Row() {
                ForEach(this.sessions, (s: StudySession) => {
                  Button(this.sessionButtonTitle(s.title))
                    .fontSize(Theme.FS_SMALL)
                    .fontColor(s.id === this.activeId ? Theme.ON_PRIMARY : Theme.TEXT_SECONDARY)
                    .backgroundColor(s.id === this.activeId ? Theme.PRIMARY : Theme.CARD)
                    .height(32)
                    .padding({ left: 12, right: 12 })
                    .borderRadius(Theme.RADIUS_SM)
                    .margin({ right: 8 })
                    .animation({ duration: 200, curve: Curve.EaseOut })
                    .onClick(() => {
                      if (this.activeId !== s.id) {
                        this.activeId = s.id;
                        // 阅读位置按会话记录，切换会话时归零，避免把上一个会话的偏移带入接力包
                        AppStorage.setOrCreate('flownote_notes_offset', 0);
                      }
                    })
                }, (s: StudySession) => s.id)
                Button(t("＋ 新建"))
                  .fontSize(Theme.FS_SMALL)
                  .fontColor(Theme.PRIMARY)
                  .backgroundColor(Theme.PRIMARY_LIGHT)
                  .height(32)
                  .padding({ left: 12, right: 12 })
                  .borderRadius(Theme.RADIUS_SM)
                  .margin({ right: 8 })
                  .onClick(() => { this.openSessionSheet(); })
                Button(t("管理"))
                  .fontSize(Theme.FS_SMALL)
                  .fontColor(Theme.ACCENT)
                  .backgroundColor(Theme.ACCENT_LIGHT)
                  .height(32)
                  .padding({ left: 12, right: 12 })
                  .borderRadius(Theme.RADIUS_SM)
                  .margin({ right: 8 })
                  .onClick(() => { this.openSessionSheet(); })
              }
            }
            .scrollable(ScrollDirection.Horizontal)
            .scrollBar(BarState.Off)
            // 横向会话条同样使用官方原生弹簧边缘效果
            .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
            .width('100%')
            .margin({ bottom: Theme.SP_MD })
          }

          // 入库进度 + 场景 + 资料整理入口
          Row() {
            Column() {
              Row() {
                Text(t("已入库 ") + this.confirmedInSession().toString() + ' / ' +
                  this.currentSession().noteCount().toString())
                  .fontSize(Theme.FS_BODY)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(Theme.TEXT)
                Text(SceneUtil.label(this.currentSession().scene))
                  .fontSize(Theme.FS_TINY)
                  .fontColor(Theme.ACCENT)
                  .backgroundColor(Theme.ACCENT_LIGHT)
                  .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                  .borderRadius(Theme.RADIUS_SM)
                  .margin({ left: 8 })
              }
              .alignItems(VerticalAlign.Center)
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
            Button(t("资料整理"))
              .fontSize(Theme.FS_SMALL)
              .height(32)
              .fontColor(Theme.PRIMARY)
              .backgroundColor(Theme.PRIMARY_LIGHT)
              .borderRadius(Theme.RADIUS_MD)
              .onClick(() => { if (this.onGoLibrary) { this.onGoLibrary(); } })
          }
          .width('100%')
          .padding(Theme.SP_LG)
          .backgroundColor(Theme.CARD)
          .borderRadius(Theme.RADIUS_LG)
          .margin({ bottom: Theme.SP_MD })

          // 跨语言：原文-译文对照阅读模式
          Row() {
            Column() {
              Text(t("原文-译文对照阅读"))
                .fontSize(Theme.FS_BODY)
                .fontColor(Theme.TEXT)
              Text(t("共 ") + this.bilingualNotes().length.toString() + t(" 组"))
                .fontSize(Theme.FS_TINY)
                .fontColor(Theme.TEXT_HINT)
                .margin({ top: 2 })
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
            Toggle({ type: ToggleType.Switch, isOn: this.bilingualOnly })
              .onChange((isOn: boolean) => { this.bilingualOnly = isOn; })
          }
          .width('100%')
          .padding(Theme.SP_LG)
          .backgroundColor(Theme.CARD)
          .borderRadius(Theme.RADIUS_LG)
          .margin({ bottom: Theme.SP_MD })

          if (this.bilingualOnly) {
            if (this.bilingualNotes().length === 0) {
              Text(t("当前会话暂无译文笔记"))
                .fontSize(Theme.FS_SMALL)
                .fontColor(Theme.TEXT_HINT)
                .width('100%')
                .textAlign(TextAlign.Center)
                .margin({ top: Theme.SP_LG, bottom: Theme.SP_LG })
            }
            ForEach(this.bilingualNotes(), (note: NoteItem, index: number) => {
              Column() {
                Row() {
                  Text(t("对照 #") + (index + 1).toString() + ' · ' + SceneUtil.label(this.currentSession().scene))
                    .fontSize(Theme.FS_TINY)
                    .fontColor(Theme.PRIMARY)
                    .fontWeight(FontWeight.Medium)
                  Blank()
                  Text(note.verifyLabel())
                    .fontSize(Theme.FS_TINY)
                    .fontColor(Theme.WARNING)
                }
                .width('100%')
                .margin({ bottom: Theme.SP_SM })

                Row() {
                  Column() {
                    Text(t("原文"))
                      .fontSize(Theme.FS_TINY)
                      .fontColor(Theme.TEXT_HINT)
                    Text(note.originalText)
                      .fontSize(Theme.FS_SMALL)
                      .fontColor(Theme.TEXT)
                      .width('100%')
                      .margin({ top: 4 })
                  }
                  .layoutWeight(1)
                  .alignItems(HorizontalAlign.Start)
                  .padding(Theme.SP_SM)
                  .backgroundColor(Theme.BG)
                  .borderRadius(Theme.RADIUS_MD)

                  Blank().width(8)

                  Column() {
                    Text(t("译文（云端生成 · 待核对）"))
                      .fontSize(Theme.FS_TINY)
                      .fontColor(Theme.TEXT_HINT)
                    Text(note.text)
                      .fontSize(Theme.FS_SMALL)
                      .fontColor(Theme.TEXT)
                      .width('100%')
                      .margin({ top: 4 })
                  }
                  .layoutWeight(1)
                  .alignItems(HorizontalAlign.Start)
                  .padding(Theme.SP_SM)
                  .backgroundColor(Theme.PRIMARY_LIGHT)
                  .borderRadius(Theme.RADIUS_MD)
                }
                .width('100%')
                .alignItems(VerticalAlign.Top)

                Row() {
                  Text(t("来源：") + note.sourceRef)
                    .fontSize(Theme.FS_TINY)
                    .fontColor(Theme.TEXT_HINT)
                    .layoutWeight(1)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(t("置信度 ") + note.confidencePercent().toString() + '%')
                    .fontSize(Theme.FS_TINY)
                    .fontColor(Theme.WARNING)
                }
                .width('100%')
                .margin({ top: Theme.SP_SM })

                Row() {
                  Button(this.isConfirmed(note.id) ? t("已入库") : t("确认无误并入库"))
                    .fontSize(Theme.FS_SMALL)
                    .height(34)
                    .layoutWeight(1)
                    .fontColor(this.isConfirmed(note.id) ? Theme.TEXT_HINT : Theme.ON_PRIMARY)
                    .backgroundColor(this.isConfirmed(note.id) ? Theme.BG : Theme.SUCCESS)
                    .borderRadius(Theme.RADIUS_MD)
                    .onClick(() => { this.confirmNote(note); })
                  Blank().width(8)
                  Button(t("修订译文"))
                    .fontSize(Theme.FS_SMALL)
                    .height(34)
                    .layoutWeight(1)
                    .fontColor(Theme.WARNING)
                    .backgroundColor(Theme.WARNING_LIGHT)
                    .borderRadius(Theme.RADIUS_MD)
                    .onClick(() => { this.openCorrection(note); })
                }
                .width('100%')
                .margin({ top: Theme.SP_MD })
              }
              .width('100%')
              .padding(Theme.SP_LG)
              .backgroundColor(Theme.CARD)
              .borderRadius(Theme.RADIUS_LG)
              .margin({ bottom: Theme.SP_MD })
            }, (note: NoteItem) => note.id + '_bilingual')
          } else {
            // 笔记列表
            ForEach(this.currentSession().notes, (note: NoteItem, index: number) => {
              NoteCard({
                note: note,
                index: index,
                inDb: this.isConfirmed(note.id),
                sceneLabel: SceneUtil.label(this.currentSession().scene),
                onConfirm: () => { this.confirmNote(note); },
                onCorrect: () => this.openCorrection(note),
                onRevoke: () => { this.revokeNote(note); },
                onOpenImage: () => this.previewImage(note.mediaUri),
                onSpeak: () => { this.speakNote(note); },
                onPlayAudio: () => { this.playAudio(note); },
                onDoubt: () => { this.discoverDoubts(note); },
                onDelete: () => { this.confirmDeleteNote(note); }
              })
            }, (note: NoteItem) => note.id)
          }

          if (!this.bilingualOnly && this.currentSession().noteCount() === 0) {
            Column() {
              SymbolGlyph($r('sys.symbol.doc_text'))
                .fontSize(40)
                .fontColor([Theme.DIVIDER])
              Text(t("暂无笔记"))
                .fontSize(Theme.FS_BODY)
                .fontColor(Theme.TEXT_SECONDARY)
                .margin({ top: Theme.SP_MD })
              Text(t("请先到「采集」页添加内容"))
                .fontSize(Theme.FS_SMALL)
                .fontColor(Theme.TEXT_HINT)
                .margin({ top: 4 })
              Button(t("新建会话"))
                .fontSize(Theme.FS_SMALL)
                .height(36)
                .fontColor(Theme.PRIMARY)
                .backgroundColor(Theme.PRIMARY_LIGHT)
                .borderRadius(Theme.RADIUS_MD)
                .margin({ top: Theme.SP_MD })
                .onClick(() => { this.openSessionSheet(); })
            }
            .width('100%')
            .margin({ top: 56 })
          }
        }
        .width('100%')
        .padding({
          left: Theme.SP_LG, right: Theme.SP_LG,
          top: this.getUIContext().px2vp(this.avoidTopPx) + Theme.HEADER_HEIGHT + Theme.HEADER_FADE + Theme.SP_MD,
          bottom: this.getUIContext().px2vp(this.avoidBottomPx) + Theme.TAB_BAR_HEIGHT + Theme.TAB_BAR_MARGIN + Theme.SP_MD
        })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(Theme.BG)
      // 官方原生弹簧边缘效果：上下滑到尽头时内容拉伸并回弹
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      .onDidScroll((xOffset: number, yOffset: number) => {
        // onDidScroll 回调的是单帧增量，接力包需要当前绝对滚动位置
        const offset: number = this.scroller.currentOffset().yOffset;
        if (offset >= 0) {
          AppStorage.setOrCreate('flownote_notes_offset', offset);
        }
      })
      .bindSheet($$this.showCorrection, this.correctionSheet(), {
        height: SheetSize.MEDIUM,
        showClose: true,
        dragBar: true,
        preferType: SheetType.BOTTOM,
        backgroundColor: Theme.CARD
      })

      // 全屏图片预览：直接用条件覆盖层，避免内容覆盖绑定不触发的问题
      if (this.showPreview) {
        this.previewCover()
      }
    }
    .opacity(this.language.length >= 0 ? 1 : 1)
    .width('100%')
    .height('100%')
    .bindSheet($$this.showDoubt, this.doubtSheet(), {
      height: SheetSize.LARGE,
      showClose: true,
      dragBar: true,
      preferType: SheetType.BOTTOM,
      backgroundColor: Theme.CARD
    })
    .bindSheet($$this.showSessionSheet, this.sessionSheet(), {
      height: SheetSize.LARGE,
      showClose: true,
      dragBar: true,
      preferType: SheetType.BOTTOM,
      backgroundColor: Theme.CARD
    })
  }

  // 会话管理面板：新建会话 + 已有会话的重命名/删除
  @Builder
  sessionSheet() {
    Scroll() {
      Column() {
        Text(t("会话管理"))
          .fontSize(Theme.FS_H2)
          .fontWeight(FontWeight.Bold)
          .fontColor(Theme.TEXT)
          .width('100%')
          .margin({ bottom: Theme.SP_MD })

        Text(t("新建会话"))
          .fontSize(Theme.FS_SMALL)
          .fontWeight(FontWeight.Medium)
          .fontColor(Theme.TEXT_SECONDARY)
          .width('100%')
          .margin({ bottom: 6 })
        TextInput({ placeholder: t("会话名称，如：高等数学·第3讲"), text: this.newSessionTitle })
          .width('100%')
          .height(40)
          .fontSize(Theme.FS_SMALL)
          .backgroundColor(Theme.INPUT_BG)
          .borderRadius(Theme.RADIUS_MD)
          .onChange((v: string) => { this.newSessionTitle = v; })
        TextInput({ placeholder: t("课程（可选）"), text: this.newSessionCourse })
          .width('100%')
          .height(40)
          .fontSize(Theme.FS_SMALL)
          .backgroundColor(Theme.INPUT_BG)
          .borderRadius(Theme.RADIUS_MD)
          .margin({ top: 8 })
          .onChange((v: string) => { this.newSessionCourse = v; })
        Button(this.sessionBusy ? t("处理中…") : t("创建并切换"))
          .width('100%')
          .height(40)
          .fontSize(Theme.FS_SMALL)
          .fontWeight(FontWeight.Medium)
          .fontColor(Theme.ON_PRIMARY)
          .backgroundColor(Theme.PRIMARY)
          .borderRadius(Theme.RADIUS_MD)
          .enabled(!this.sessionBusy)
          .margin({ top: Theme.SP_MD })
          .onClick(() => { this.createSession(); })

        Divider().color(Theme.DIVIDER).margin({ top: Theme.SP_LG, bottom: Theme.SP_LG })

        Text(t("已有会话（") + this.sessions.length.toString() + '）')
          .fontSize(Theme.FS_SMALL)
          .fontWeight(FontWeight.Medium)
          .fontColor(Theme.TEXT_SECONDARY)
          .width('100%')
          .margin({ bottom: Theme.SP_SM })

        ForEach(this.sessions, (s: StudySession) => {
          Column() {
            if (this.renamingId === s.id) {
              TextInput({ placeholder: t("会话名称"), text: this.renameTitle })
                .width('100%')
                .height(40)
                .fontSize(Theme.FS_SMALL)
                .backgroundColor(Theme.INPUT_BG)
                .borderRadius(Theme.RADIUS_MD)
                .onChange((v: string) => { this.renameTitle = v; })
              TextInput({ placeholder: t("课程（可选）"), text: this.renameCourse })
                .width('100%')
                .height(40)
                .fontSize(Theme.FS_SMALL)
                .backgroundColor(Theme.INPUT_BG)
                .borderRadius(Theme.RADIUS_MD)
                .margin({ top: 8 })
                .onChange((v: string) => { this.renameCourse = v; })
              Row() {
                Button(t("取消"))
                  .layoutWeight(1)
                  .height(34)
                  .fontSize(Theme.FS_SMALL)
                  .fontColor(Theme.TEXT_SECONDARY)
                  .backgroundColor(Theme.BG)
                  .borderRadius(Theme.RADIUS_MD)
                  .onClick(() => { this.renamingId = ''; })
                Blank().width(8)
                Button(t("保存"))
                  .layoutWeight(1)
                  .height(34)
                  .fontSize(Theme.FS_SMALL)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(Theme.ON_PRIMARY)
                  .backgroundColor(Theme.PRIMARY)
                  .borderRadius(Theme.RADIUS_MD)
                  .onClick(() => { this.saveRename(); })
              }
              .width('100%')
              .margin({ top: Theme.SP_SM })
            } else {
              Row() {
                Column() {
                  Text(s.title)
                    .fontSize(Theme.FS_SMALL)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(Theme.TEXT)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text((s.course.length > 0 ? s.course + ' · ' : '') + s.notes.length.toString() + t(" 条笔记") +
                    (s.id === this.activeId ? t(" · 当前") : ''))
                    .fontSize(Theme.FS_TINY)
                    .fontColor(Theme.TEXT_HINT)
                    .margin({ top: 2 })
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)

                Button(t("重命名"))
                  .fontSize(Theme.FS_TINY)
                  .fontColor(Theme.PRIMARY)
                  .backgroundColor(Theme.PRIMARY_LIGHT)
                  .height(28)
                  .padding({ left: 10, right: 10 })
                  .borderRadius(Theme.RADIUS_SM)
                  .onClick(() => { this.beginRename(s); })
                Blank().width(6)
                Button(t("删除"))
                  .fontSize(Theme.FS_TINY)
                  .fontColor(Theme.DANGER)
                  .backgroundColor(Theme.DANGER_LIGHT)
                  .height(28)
                  .padding({ left: 10, right: 10 })
                  .borderRadius(Theme.RADIUS_SM)
                  .onClick(() => { this.confirmRemoveSession(s); })
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)
            }
          }
          .width('100%')
          .padding(Theme.SP_MD)
          .backgroundColor(Theme.BG)
          .borderRadius(Theme.RADIUS_MD)
          .margin({ bottom: Theme.SP_SM })
        }, (s: StudySession, i: number) => s.id + '_' + i.toString() + '_' + s.title + '_' + s.course +
          '_' + s.notes.length.toString() + '_' + (this.renamingId === s.id ? 'edit' : 'view') +
          '_' + (this.activeId === s.id ? 'active' : ''))
      }
      .width('100%')
      .padding({ left: Theme.SP_LG, right: Theme.SP_LG, top: Theme.SP_MD, bottom: Theme.SP_LG })
    }
    .width('100%')
    .height('100%')
  }

  // 修正弹层（原生半模态）
  @Builder
  correctionSheet() {
    Column() {
      Text(t("修正笔记"))
        .fontSize(Theme.FS_H2)
        .fontWeight(FontWeight.Bold)
        .fontColor(Theme.TEXT)
        .width('100%')
        .margin({ bottom: Theme.SP_MD })
      TextArea({ placeholder: t("输入正确内容"), text: this.correctionText })
        .width('100%')
        .height(140)
        .fontSize(Theme.FS_BODY)
        .backgroundColor(Theme.INPUT_BG)
        .borderRadius(Theme.RADIUS_MD)
        .onChange((value: string) => { this.correctionText = value; })
        .margin({ bottom: Theme.SP_MD })
      Row() {
        Button(t("取消"))
          .layoutWeight(1)
          .height(42)
          .fontSize(Theme.FS_BODY)
          .fontColor(Theme.TEXT_SECONDARY)
          .backgroundColor(Theme.BG)
          .borderRadius(Theme.RADIUS_MD)
          .onClick(() => { this.showCorrection = false; })
        Blank().width(12)
        Button(t("保存修正并入库"))
          .layoutWeight(1)
          .height(42)
          .fontSize(Theme.FS_BODY)
          .fontWeight(FontWeight.Medium)
          .backgroundColor(Theme.PRIMARY)
          .borderRadius(Theme.RADIUS_MD)
          .onClick(() => { this.submitCorrection(); })
      }
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .padding({ left: Theme.SP_LG, right: Theme.SP_LG, top: Theme.SP_MD, bottom: Theme.SP_LG })
  }

  // 疑点确认面板（原生半模态）
  @Builder
  doubtSheet() {
    DoubtPanel({
      result: this.doubtResult,
      onDecide: (item: DoubtItem, adopt: boolean) => { this.decideDoubt(item, adopt); },
      onClose: () => { this.showDoubt = false; }
    })
  }

  // 图片全屏预览（原生内容覆盖过渡）
  @Builder
  previewCover() {
    Stack({ alignContent: Alignment.TopEnd }) {
      Image(this.previewUri)
        .width('100%')
        .height('100%')
        .objectFit(ImageFit.Contain)
      Button({ type: ButtonType.Circle }) {
        SymbolGlyph($r('sys.symbol.xmark'))
          .fontSize(20)
          .fontColor([Color.White])
      }
      .width(40)
      .height(40)
      .padding(0)
      .backgroundColor(Theme.OVERLAY)
      .margin({ top: this.getUIContext().px2vp(this.avoidTopPx) + 16, right: 16 })
      .onClick(() => { this.showPreview = false; })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Color.Black)
    .onClick(() => { this.showPreview = false; })
  }
}
