// NotesPage.ets
// 环节 2：逐条核对与修正。
// 主界面只保留确认 / 修正 / 找疑点等核心操作；说明性文字统一收进「功能说明」。

import { StudySession, NoteItem, NoteSource, VerifyState, SceneUtil, MediaType } from '../model/DataModels';
import { AIService } from '../model/AIService';
import { StorageService } from '../model/StorageService';
import { ConfirmedNoteStore } from '../model/ConfirmedNoteStore';
import { MaterialStore } from '../model/MaterialStore';
import { ProfileSnapshotStore } from '../model/ProfileSnapshotStore';
import { TtsReader, TtsState } from '../model/AICapabilityService';
import { DeviceService } from '../model/DeviceService';
import { common } from '@kit.AbilityKit';
import { LLMConfigService, LLMConfig } from '../model/LLMConfigService';
import { CloudLLMService } from '../model/CloudLLMService';
import { DoubtDiscoveryService, DoubtItem, DoubtResult } from '../model/DoubtDiscoveryService';
import { Theme } from '../components/Theme';
import { NoteCard } from '../components/CommonComponents';
import { DoubtPanel } from '../components/DoubtPanel';
import { promptAction } from '@kit.ArkUI';

@Component
export struct NotesPage {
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
  @State bilingualOnly: boolean = false;   // 原文-译文对照阅读模式
  // 接力恢复时下发的目标滚动位置，变化后自动滚动
  @StorageLink('flownote_pending_scroll') @Watch('onPendingScroll') pendingScroll: number = 0;
  // 设置页执行清除后自增，用于重新读取已确认入库记录
  @StorageLink('flownote_data_rev') @Watch('onDataReset') dataRev: number = 0;
  onGoLibrary?: () => void;   // 跳到「资料」页（需求 2 入口）

  private tts: TtsReader = new TtsReader();
  private scroller: Scroller = new Scroller();

  aboutToAppear(): void {
    this.loadConfirmed();
    // 页面挂载前若已下发恢复的阅读位置，@Watch 不会触发首次赋值，这里主动消费一次
    if (this.pendingScroll > 0) {
      this.onPendingScroll();
    }
  }

  aboutToDisappear(): void {
    this.tts.shutdown();
    CloudLLMService.cancel('doubt-discover');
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
    setTimeout(() => {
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
      return new StudySession('', '本机暂无笔记', '', 0, '');
    }
    return this.sessions[0];
  }

  private isConfirmed(id: string): boolean {
    return this.confirmedIds.indexOf(id) >= 0;
  }

  // 【需求 5 核心】确认后写入「已确认记录数据库」，并重算画像快照
  private async confirmNote(note: NoteItem): Promise<void> {
    if (this.confirmBusy) {
      return;
    }
    this.confirmBusy = true;
    try {
      const session: StudySession = this.currentSession();
      // 静默补齐术语标签（仅在入库时做，服务画像的知识点维度）
      if (!note.hasTags()) {
        await AIService.enrichTags([note], session.createdAt + note.timestamp);
      }
      note.verify = VerifyState.CONFIRMED;
      await ConfirmedNoteStore.put(note, session.id, session.course,
        session.scene, session.createdAt);
      await MaterialStore.ensureFromNote(note, session.course, session.scene);
      this.sessions = [...this.sessions];
      await StorageService.saveSessions(this.sessions);
      await this.loadConfirmed();
      // 画像数据源变化 → 重算并落盘，下次云端调用读取的就是更新后的画像
      await ProfileSnapshotStore.refresh(this.sessions);
      promptAction.showToast({ message: '已确认并入库，画像已更新', duration: 2000 });
    } catch (error) {
      promptAction.showToast({ message: '入库失败，请重试', duration: 2000 });
    } finally {
      this.confirmBusy = false;
    }
  }

  private openCorrection(note: NoteItem): void {
    this.correctionTarget = note.id;
    this.correctionText = note.text;
    this.showCorrection = true;
  }

  // 修正同样是「用户确认后的内容」，也要入库
  private async submitCorrection(): Promise<void> {
    if (this.correctionBusy) {
      return;
    }
    const trimmed: string = this.correctionText.trim();
    if (trimmed.length === 0) {
      promptAction.showToast({ message: '修正内容不能为空', duration: 2000 });
      return;
    }
    this.correctionBusy = true;
    try {
      const session: StudySession = this.currentSession();
      for (const note of session.notes) {
        if (note.id === this.correctionTarget) {
          note.applyCorrection(trimmed);
          // 内容未变时 applyCorrection 不会改状态，这里补成已核对，避免"已入库但未核对"
          if (note.verify !== VerifyState.CORRECTED) {
            note.verify = VerifyState.CONFIRMED;
          }
          note.confidence = 1;
          if (!note.hasTags()) {
            await AIService.enrichTags([note], session.createdAt + note.timestamp);
          }
          await ConfirmedNoteStore.put(note, session.id, session.course,
            session.scene, session.createdAt);
          await MaterialStore.ensureFromNote(note, session.course, session.scene);
          break;
        }
      }
      this.showCorrection = false;
      this.sessions = [...this.sessions];
      await StorageService.saveSessions(this.sessions);
      await this.loadConfirmed();
      await ProfileSnapshotStore.refresh(this.sessions);
      promptAction.showToast({ message: '修正已保存并入库，画像已更新', duration: 2000 });
    } finally {
      this.correctionBusy = false;
    }
  }

  // 撤销入库（用户可控）：从数据库移除并重算画像
  private async revokeNote(note: NoteItem): Promise<void> {
    await ConfirmedNoteStore.remove(note.id);
    // 入库时镜像进资料库的条目同步移除，保证「入库状态」与资料库/画像资料维度一致
    await MaterialStore.remove(note.id);
    note.verify = VerifyState.UNCHECKED;
    this.sessions = [...this.sessions];
    await StorageService.saveSessions(this.sessions);
    await this.loadConfirmed();
    await ProfileSnapshotStore.refresh(this.sessions);
    promptAction.showToast({ message: '已撤销入库，画像已更新', duration: 1800 });
  }

  // 删除笔记（需用户确认），同步移除入库记录与资料库对应条目
  private confirmDeleteNote(note: NoteItem): void {
    if (this.isConfirmed(note.id)) {
      promptAction.showToast({ message: '已入库笔记请先撤销入库后再删除', duration: 2000 });
      return;
    }
    AlertDialog.show({
      title: '删除笔记',
      message: '删除后这条笔记及资料库中的对应记录将一并移除，确定删除吗？',
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: '取消',
        action: () => {}
      },
      secondaryButton: {
        value: '删除',
        fontColor: Theme.DANGER,
        action: () => { this.deleteNote(note); }
      }
    });
  }

  private async deleteNote(note: NoteItem): Promise<void> {
    const session: StudySession = this.currentSession();
    const next: NoteItem[] = [];
    for (const n of session.notes) {
      if (n.id !== note.id) {
        next.push(n);
      }
    }
    session.notes = next;
    await ConfirmedNoteStore.remove(note.id);
    await MaterialStore.remove(note.id);
    // 回收该笔记独占的沙箱媒体文件（拍照/相册副本/录音/导入文档），避免残留占用空间
    if (note.mediaUri.length > 0 && note.mediaType !== MediaType.NONE) {
      const context = getContext(this) as common.UIAbilityContext;
      DeviceService.removeSandboxMedia(note.mediaUri, context.filesDir);
    }
    this.sessions = [...this.sessions];
    await StorageService.saveSessions(this.sessions);
    await this.loadConfirmed();
    await ProfileSnapshotStore.refresh(this.sessions);
    promptAction.showToast({ message: '笔记已删除', duration: 1800 });
  }

  // 疑难点主动发现：结合本地画像由云端提出疑点，用户确认
  private async discoverDoubts(note: NoteItem): Promise<void> {
    if (this.doubtBusy) {
      return;
    }
    this.doubtBusy = true;
    promptAction.showToast({ message: '正在结合画像分析疑点…', duration: 1500 });
    try {
      const config: LLMConfig = await LLMConfigService.load();
      CloudLLMService.resetCancel('doubt-discover');
      const result: DoubtResult = await DoubtDiscoveryService.discover(note, this.sessions, config,
        'doubt-discover');
      if (result.error === '请求已取消') {
        return;
      }
      this.doubtResult = result;
      this.showDoubt = true;
    } catch (error) {
      promptAction.showToast({ message: '疑点分析失败，请重试', duration: 2000 });
    } finally {
      this.doubtBusy = false;
    }
  }

  // 用户采纳 / 忽略：回流校准画像，并把采纳结果写入笔记状态
  private async decideDoubt(item: DoubtItem, adopt: boolean): Promise<void> {
    const changed: boolean = await DoubtDiscoveryService.apply(item, adopt, this.sessions);
    if (changed) {
      if (adopt) {
        // 采纳为疑点后笔记不再处于已入库状态，资料库镜像条目同步移除，避免状态不一致
        await MaterialStore.remove(item.noteId);
      }
      this.sessions = [...this.sessions];
      await StorageService.saveSessions(this.sessions);
      await this.loadConfirmed();
    }
    // 反馈回流后重算画像，形成「画像 → 疑点 → 确认 → 画像」循环
    await ProfileSnapshotStore.refresh(this.sessions);
    promptAction.showToast({
      message: adopt ? '已标记待确认，复习页将生成错题卡' : '已忽略，画像权重已调整',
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
        promptAction.showToast({ message: '朗读完成', duration: 1500 });
      } else if (state === TtsState.ERROR) {
        promptAction.showToast({ message: message.length > 0 ? message : '语音朗读失败', duration: 2400 });
      } else if (state === TtsState.STOPPED) {
        promptAction.showToast({ message: '已停止朗读', duration: 1500 });
      }
    });
    if (ok) {
      promptAction.showToast({ message: '正在朗读这条笔记', duration: 1600 });
    } else {
      promptAction.showToast({ message: '当前设备不支持语音朗读', duration: 1800 });
    }
  }

  build() {
    Stack() {
      Scroll(this.scroller) {
        Column() {
          // 会话切换条：多会话测试集必须能切到指定会话逐条确认
          if (this.sessions.length > 1) {
            Scroll() {
              Row() {
                ForEach(this.sessions, (s: StudySession) => {
                  Text(s.title.substring(s.title.indexOf('】') + 1))
                    .fontSize(Theme.FS_SMALL)
                    .fontColor(s.id === this.activeId ? Theme.ON_PRIMARY : Theme.TEXT_SECONDARY)
                    .backgroundColor(s.id === this.activeId ? Theme.PRIMARY : Theme.CARD)
                    .padding({ left: 12, right: 12, top: 7, bottom: 7 })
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
                Text('已入库 ' + this.confirmedInSession().toString() + ' / ' +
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
            Button('资料整理')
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
              Text('原文-译文对照阅读')
                .fontSize(Theme.FS_BODY)
                .fontColor(Theme.TEXT)
              Text('共 ' + this.bilingualNotes().length.toString() + ' 组')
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
              Text('当前会话暂无译文笔记')
                .fontSize(Theme.FS_SMALL)
                .fontColor(Theme.TEXT_HINT)
                .width('100%')
                .textAlign(TextAlign.Center)
                .margin({ top: Theme.SP_LG, bottom: Theme.SP_LG })
            }
            ForEach(this.bilingualNotes(), (note: NoteItem, index: number) => {
              Column() {
                Row() {
                  Text('对照 #' + (index + 1).toString() + ' · ' + SceneUtil.label(this.currentSession().scene))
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
                    Text('原文')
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
                    Text('译文（云端生成 · 待核对）')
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
                  Text('来源：' + note.sourceRef)
                    .fontSize(Theme.FS_TINY)
                    .fontColor(Theme.TEXT_HINT)
                    .layoutWeight(1)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text('置信度 ' + note.confidencePercent().toString() + '%')
                    .fontSize(Theme.FS_TINY)
                    .fontColor(Theme.WARNING)
                }
                .width('100%')
                .margin({ top: Theme.SP_SM })

                Row() {
                  Button(this.isConfirmed(note.id) ? '已入库' : '确认无误并入库')
                    .fontSize(Theme.FS_SMALL)
                    .height(34)
                    .layoutWeight(1)
                    .fontColor(this.isConfirmed(note.id) ? Theme.TEXT_HINT : Theme.ON_PRIMARY)
                    .backgroundColor(this.isConfirmed(note.id) ? Theme.BG : Theme.SUCCESS)
                    .borderRadius(Theme.RADIUS_MD)
                    .onClick(() => { this.confirmNote(note); })
                  Blank().width(8)
                  Button('修订译文')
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
              Text('暂无笔记')
                .fontSize(Theme.FS_BODY)
                .fontColor(Theme.TEXT_SECONDARY)
                .margin({ top: Theme.SP_MD })
              Text('请先到「采集」页添加内容')
                .fontSize(Theme.FS_SMALL)
                .fontColor(Theme.TEXT_HINT)
                .margin({ top: 4 })
            }
            .width('100%')
            .margin({ top: 56 })
          }
        }
        .width('100%')
        .padding({
          left: Theme.SP_LG, right: Theme.SP_LG,
          top: px2vp(this.avoidTopPx) + Theme.HEADER_HEIGHT + Theme.HEADER_FADE + Theme.SP_MD,
          bottom: Theme.TAB_BAR_HEIGHT + Theme.TAB_BAR_MARGIN + Theme.SP_MD
        })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(Theme.BG)
      // 官方原生弹簧边缘效果：上下滑到尽头时内容拉伸并回弹
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      .onScroll((xOffset: number, yOffset: number) => {
        AppStorage.setOrCreate('flownote_notes_offset', yOffset);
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
    .width('100%')
    .height('100%')
    .bindSheet($$this.showDoubt, this.doubtSheet(), {
      height: SheetSize.LARGE,
      showClose: true,
      dragBar: true,
      preferType: SheetType.BOTTOM,
      backgroundColor: Theme.CARD
    })
  }

  // 修正弹层（原生半模态）
  @Builder
  correctionSheet() {
    Column() {
      Text('修正笔记')
        .fontSize(Theme.FS_H2)
        .fontWeight(FontWeight.Bold)
        .fontColor(Theme.TEXT)
        .width('100%')
        .margin({ bottom: Theme.SP_MD })
      TextArea({ placeholder: '输入正确内容', text: this.correctionText })
        .width('100%')
        .height(140)
        .fontSize(Theme.FS_BODY)
        .backgroundColor(Theme.INPUT_BG)
        .borderRadius(Theme.RADIUS_MD)
        .onChange((value: string) => { this.correctionText = value; })
        .margin({ bottom: Theme.SP_MD })
      Row() {
        Button('取消')
          .layoutWeight(1)
          .height(42)
          .fontSize(Theme.FS_BODY)
          .fontColor(Theme.TEXT_SECONDARY)
          .backgroundColor(Theme.BG)
          .borderRadius(Theme.RADIUS_MD)
          .onClick(() => { this.showCorrection = false; })
        Blank().width(12)
        Button('保存修正并入库')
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
      SymbolGlyph($r('sys.symbol.xmark'))
        .fontSize(22)
        .fontColor([Color.White])
        .width(40)
        .height(40)
        .padding(8)
        .margin({ top: px2vp(this.avoidTopPx) + 16, right: 16 })
        .backgroundColor(Theme.OVERLAY)
        .borderRadius(20)
        .onClick(() => { this.showPreview = false; })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Color.Black)
    .onClick(() => { this.showPreview = false; })
  }
}
