// NotesPage.ets
// 环节 2：逐条核对与修正（需求 5 重构）。
//
// 【需求 5】去掉「端侧整理」按钮与「核对提示」面板，保留每条记录的「确认无误 / 我要修正」。
//   用户确认或修正后，这条记录才进入本机「已确认记录数据库」(ConfirmedNoteStore)，
//   只有入库数据参与画像统计；画像快照随即重算落盘，形成需求 1 的闭环起点。
// 【需求 4】每条笔记显示所属场景（课堂 / 课下），可在采集页切换。
// 【需求 2 入口】页面提供「资料整理」按钮，跳转到「资料」页。
// 【数据诚实】疑点建议仍标注「云端生成 / 端侧规则降级」；入库状态可见、可撤销。

import { StudySession, NoteItem, NoteSource, VerifyState, SceneUtil } from '../model/DataModels';
import { AIService } from '../model/AIService';
import { StorageService } from '../model/StorageService';
import { ConfirmedNoteStore } from '../model/ConfirmedNoteStore';
import { ProfileSnapshotStore } from '../model/ProfileSnapshotStore';
import { TtsReader } from '../model/AICapabilityService';
import { LLMConfigService, LLMConfig } from '../model/LLMConfigService';
import { DoubtDiscoveryService, DoubtItem, DoubtResult } from '../model/DoubtDiscoveryService';
import { Theme } from '../components/Theme';
import { SectionTitle, NoteCard } from '../components/CommonComponents';
import { DoubtPanel } from '../components/DoubtPanel';
import { promptAction } from '@kit.ArkUI';

@Component
export struct NotesPage {
  @StorageLink('flownote_sessions') sessions: StudySession[] = [];
  @StorageLink('flownote_active_id') activeId: string = '';
  @State confirmedIds: string[] = [];
  @State correctionTarget: string = '';
  @State correctionText: string = '';
  @State showCorrection: boolean = false;
  @State previewUri: string = '';
  @State showDoubt: boolean = false;
  @State doubtResult: DoubtResult = {
    ok: false, items: [], source: '', citation: '', usedDimensions: [],
    degraded: false, error: ''
  };
  @State doubtBusy: boolean = false;
  @State confirmBusy: boolean = false;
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
  }

  aboutToDisappear(): void {
    this.tts.shutdown();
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
      // 静默补齐术语标签（仅在入库时做，服务画像的知识点维度；不再是页面级「端侧整理」）
      if (!note.hasTags()) {
        await AIService.enrichTags([note]);
      }
      note.verify = VerifyState.CONFIRMED;
      await ConfirmedNoteStore.put(note, session.id, session.course,
        session.scene, session.createdAt);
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
    if (this.correctionText.trim().length === 0) {
      promptAction.showToast({ message: '修正内容不能为空', duration: 2000 });
      return;
    }
    const session: StudySession = this.currentSession();
    for (const note of session.notes) {
      if (note.id === this.correctionTarget) {
        note.applyCorrection(this.correctionText.trim());
        note.confidence = 1;
        if (!note.hasTags()) {
          await AIService.enrichTags([note]);
        }
        await ConfirmedNoteStore.put(note, session.id, session.course,
          session.scene, session.createdAt);
        break;
      }
    }
    this.showCorrection = false;
    this.sessions = [...this.sessions];
    await StorageService.saveSessions(this.sessions);
    await this.loadConfirmed();
    await ProfileSnapshotStore.refresh(this.sessions);
    promptAction.showToast({ message: '修正已留痕并入库，画像已更新', duration: 2000 });
  }

  // 撤销入库（用户可控）：从数据库移除并重算画像
  private async revokeNote(note: NoteItem): Promise<void> {
    await ConfirmedNoteStore.remove(note.id);
    note.verify = VerifyState.UNCHECKED;
    this.sessions = [...this.sessions];
    await StorageService.saveSessions(this.sessions);
    await this.loadConfirmed();
    await ProfileSnapshotStore.refresh(this.sessions);
    promptAction.showToast({ message: '已撤销入库，画像已更新', duration: 1800 });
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
      const result: DoubtResult = await DoubtDiscoveryService.discover(note, this.sessions, config);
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
      this.sessions = [...this.sessions];
      await StorageService.saveSessions(this.sessions);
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
    }
  }

  private async speakNote(note: NoteItem): Promise<void> {
    const ok = await this.tts.speak(note.text);
    promptAction.showToast({
      message: ok ? '正在朗读这条笔记' : '当前设备不支持语音朗读',
      duration: 1800
    });
  }

  build() {
    Stack() {
      Scroll(this.scroller) {
        Column() {
          SectionTitle({
            title: '结构化笔记',
            subtitle: '逐条确认或修正 · 确认后入库并参与用户画像'
          })

          // 会话切换条：多会话测试集必须能切到指定会话逐条确认。
          // 此前 activeId 只在首次启动 / 接力恢复时设置，sessions[0] 之外的记录无法入库。
          if (this.sessions.length > 1) {
            Scroll() {
              Row() {
                ForEach(this.sessions, (s: StudySession) => {
                  Button(s.title.substring(s.title.indexOf('】') + 1))
                    .fontSize(Theme.FS_TINY)
                    .height(30)
                    .backgroundColor(s.id === this.activeId ? Theme.PRIMARY : Theme.CARD)
                    .fontColor(s.id === this.activeId ? Color.White : Theme.TEXT_SECONDARY)
                    .border({ width: 1, color: s.id === this.activeId ? Theme.PRIMARY : Theme.DIVIDER })
                    .margin({ right: 6 })
                    .onClick(() => { this.activeId = s.id; })
                }, (s: StudySession) => s.id)
              }
            }
            .scrollable(ScrollDirection.Horizontal)
            .width('100%')
            .margin({ bottom: Theme.SP_MD })
          }

          // 需求 2 入口 + 入库概览
          Row() {
            Column() {
              Text('本节已入库 ' + this.confirmedInSession().toString() + ' / ' +
                this.currentSession().noteCount().toString() + ' 条')
                .fontSize(Theme.FS_SMALL)
                .fontColor(Theme.TEXT)
              Text('场景：' + SceneUtil.label(this.currentSession().scene) +
                '（可在采集页切换）')
                .fontSize(Theme.FS_TINY)
                .fontColor(Theme.TEXT_HINT)
                .margin({ top: 2 })
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
            Button('资料整理 →')
              .fontSize(Theme.FS_TINY)
              .height(32)
              .backgroundColor(Theme.PRIMARY_LIGHT)
              .fontColor(Theme.PRIMARY)
              .onClick(() => { if (this.onGoLibrary) { this.onGoLibrary(); } })
          }
          .width('100%')
          .padding(Theme.SP_MD)
          .backgroundColor(Theme.CARD)
          .borderRadius(10)
          .border({ width: 1, color: Theme.DIVIDER })
          .margin({ bottom: Theme.SP_LG })

          Text('只有「已入库」的记录会参与画像统计；未确认、待确认的记录不会影响画像。' +
            '点「结合画像找疑点」可由云端提出疑点，采纳后回流校准画像。')
            .fontSize(Theme.FS_TINY)
            .fontColor(Theme.TEXT_SECONDARY)
            .width('100%')
            .margin({ bottom: Theme.SP_MD })

          // 跨语言：原文-译文对照阅读模式
          Row() {
            Column() {
              Text('原文-译文对照阅读')
                .fontSize(Theme.FS_SMALL)
                .fontColor(Theme.TEXT)
              Text('将译文与对应原文并排对照（共 ' + this.bilingualNotes().length.toString() + ' 组）')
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
          .padding(Theme.SP_MD)
          .backgroundColor(Theme.CARD)
          .borderRadius(10)
          .border({ width: 1, color: Theme.DIVIDER })
          .margin({ bottom: Theme.SP_MD })

          if (this.bilingualOnly) {
            if (this.bilingualNotes().length === 0) {
              Text('当前会话暂无译文笔记。可在「采集」页开启「采集后翻译」，或导入外文文档后开启翻译生成对照笔记。')
                .fontSize(Theme.FS_SMALL)
                .fontColor(Theme.TEXT_HINT)
                .width('100%')
                .margin({ top: Theme.SP_MD, bottom: Theme.SP_MD })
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
                  .borderRadius(8)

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
                  .borderRadius(8)
                }
                .width('100%')
                .alignItems(VerticalAlign.Top)

                Row() {
                  Text('来源：' + note.sourceRef)
                    .fontSize(Theme.FS_TINY)
                    .fontColor(Theme.TEXT_SECONDARY)
                    .layoutWeight(1)
                  Text('置信度 ' + note.confidencePercent().toString() + '%')
                    .fontSize(Theme.FS_TINY)
                    .fontColor(Theme.WARNING)
                }
                .width('100%')
                .margin({ top: Theme.SP_SM })

                Row() {
                  Button(this.isConfirmed(note.id) ? '确认无误（已入库）' : '确认无误并入库')
                    .fontSize(Theme.FS_TINY)
                    .height(28)
                    .layoutWeight(1)
                    .backgroundColor(this.isConfirmed(note.id) ? Theme.TEXT_HINT : Theme.SUCCESS)
                    .onClick(() => { this.confirmNote(note); })
                  Blank().width(8)
                  Button('修订译文')
                    .fontSize(Theme.FS_TINY)
                    .height(28)
                    .layoutWeight(1)
                    .backgroundColor(Theme.WARNING)
                    .onClick(() => { this.openCorrection(note); })
                }
                .width('100%')
                .margin({ top: Theme.SP_SM })
              }
              .width('100%')
              .padding(Theme.SP_MD)
              .backgroundColor(Theme.CARD)
              .borderRadius(12)
              .border({ width: 1, color: Theme.DIVIDER })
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
                onDoubt: () => { this.discoverDoubts(note); }
              })
            }, (note: NoteItem) => note.id)
          }

          if (!this.bilingualOnly && this.currentSession().noteCount() === 0) {
            Text('暂无笔记，请先到「采集」页添加内容。')
              .fontSize(Theme.FS_BODY)
              .fontColor(Theme.TEXT_HINT)
              .width('100%')
              .textAlign(TextAlign.Center)
              .margin({ top: 60 })
          }
        }
        .width('100%')
        .padding(Theme.SP_LG)
      }
      .width('100%')
      .height('100%')
      .backgroundColor(Theme.BG)
      .onScroll((xOffset: number, yOffset: number) => {
        AppStorage.setOrCreate('flownote_notes_offset', yOffset);
      })

      // 修正弹层
      if (this.showCorrection) {
        Column() {
          Column() {
            Text('修正笔记')
              .fontSize(Theme.FS_H2)
              .fontWeight(FontWeight.Bold)
              .fontColor(Theme.TEXT)
              .margin({ bottom: Theme.SP_MD })
            TextArea({ placeholder: '输入正确内容', text: this.correctionText })
              .width('100%')
              .height(120)
              .fontSize(Theme.FS_BODY)
              .backgroundColor(Theme.BG)
              .onChange((value: string) => { this.correctionText = value; })
              .margin({ bottom: Theme.SP_MD })
            Row() {
              Button('取消')
                .layoutWeight(1)
                .height(40)
                .backgroundColor(Theme.CARD)
                .fontColor(Theme.TEXT_SECONDARY)
                .onClick(() => { this.showCorrection = false; })
              Blank().width(12)
              Button('保存修正并入库')
                .layoutWeight(1)
                .height(40)
                .backgroundColor(Theme.PRIMARY)
                .onClick(() => { this.submitCorrection(); })
            }
            .width('100%')
          }
          .width('86%')
          .padding(Theme.SP_XL)
          .backgroundColor(Theme.CARD)
          .borderRadius(16)
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor('#99000000')
      }

      // 图片大图预览
      if (this.previewUri.length > 0) {
        Column() {
          Image(this.previewUri)
            .width('100%')
            .objectFit(ImageFit.Contain)
            .layoutWeight(1)
          Text('点击任意处关闭')
            .fontSize(Theme.FS_SMALL)
            .fontColor('#CCFFFFFF')
            .margin({ top: Theme.SP_MD, bottom: Theme.SP_XL })
        }
        .width('100%')
        .height('100%')
        .backgroundColor('#000000')
        .justifyContent(FlexAlign.Center)
        .onClick(() => { this.previewUri = ''; })
      }

      // 疑难点确认面板
      if (this.showDoubt) {
        Column() {
          DoubtPanel({
            result: this.doubtResult,
            onDecide: (item: DoubtItem, adopt: boolean) => { this.decideDoubt(item, adopt); },
            onClose: () => { this.showDoubt = false; }
          })
        }
        .width('100%')
        .height('100%')
      }
    }
    .width('100%')
    .height('100%')
  }
}
