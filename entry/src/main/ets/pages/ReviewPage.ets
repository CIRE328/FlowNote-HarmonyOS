// ReviewPage.ets
// 环节 4：复习闭环
//  - 从已核对/已修正的笔记生成复习卡（带来源引用）
//  - 用户标记掌握度 -> 回流校准
//  - 推送开关（用户可控：可关闭）

import { StudySession, ReviewCard, CardKind } from '../model/DataModels';
// AppStorage 键使用字符串字面量，避免常量表达式在装饰器中的兼容问题
import { AIService } from '../model/AIService';
import { StorageService } from '../model/StorageService';
import { NotificationService } from '../model/NotificationService';
import { ReviewScheduler, ReviewSchedule } from '../model/ReviewScheduler';
import { Theme } from '../components/Theme';
import { SectionTitle } from '../components/CommonComponents';
import { promptAction } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';

@Component
export struct ReviewPage {
  @StorageLink('flownote_sessions') sessions: StudySession[] = [];
  @StorageLink('flownote_active_id') activeId: string = '';
  // 设置页执行清除后自增，触发复习卡按剩余数据重新生成
  @StorageLink('flownote_data_rev') @Watch('onDataReset') dataRev: number = 0;
  @State cards: ReviewCard[] = [];
  @State schedules: Record<string, ReviewSchedule> = {};   // 间隔重复排程（按 cardId）
  @State pushEnabled: boolean = true;
  @State showAnswer: Record<string, boolean> = {};
  @State refreshKey: number = 0;
  @State dueOnly: boolean = false;           // 只看今日到期/已到期卡片
  onGoNotes?: () => void;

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

  aboutToAppear(): void {
    this.generateCards();
    this.loadState();
  }

  // 设置页清除数据后，按剩余笔记重新生成复习卡并重新读取掌握度
  onDataReset(): void {
    this.generateCards();
    this.loadState();
  }

  private generateCards(): void {
    const session = this.currentSession();
    this.cards = AIService.generateReviewCards(session.notes);
  }

  // 加载持久化的掌握度、排程与推送开关（重启后保留，体现反馈闭环）
  private async loadState(): Promise<void> {
    const pushStr = await StorageService.getString('review_push_enabled', 'true');
    this.pushEnabled = pushStr !== 'false';

    const json = await StorageService.getString('review_mastery', '{}');
    let map: Record<string, number> = {};
    try {
      map = JSON.parse(json) as Record<string, number>;
    } catch (error) {
      map = {};
    }
    for (const card of this.cards) {
      const level: number = map[card.id] ?? 0;
      if (level > 0) {
        card.mastery = level;
      }
    }
    this.schedules = await ReviewScheduler.loadAll();
    this.cards = [...this.cards];
    this.syncWidgetCount();
  }

  // 把今日到期待复习数写入 Preferences，供桌面卡片展示
  private async syncWidgetCount(): Promise<void> {
    await StorageService.putString('widget_pending_count', this.dueCount().toString());
  }

  // 保存掌握度（掌握度回流：下次生成卡片时恢复）
  private async saveMastery(): Promise<void> {
    const map: Record<string, number> = {};
    for (const card of this.cards) {
      if (card.mastery > 0) {
        map[card.id] = card.mastery;
      }
    }
    await StorageService.putString('review_mastery', JSON.stringify(map));
  }

  private scheduleOf(card: ReviewCard): ReviewSchedule | null {
    const s: ReviewSchedule | undefined = this.schedules[card.id];
    return s !== undefined && s !== null ? s : null;
  }

  private dueAt(card: ReviewCard): number {
    const s: ReviewSchedule | null = this.scheduleOf(card);
    return s !== null ? s.dueAt : 0;
  }

  private isDue(card: ReviewCard): boolean {
    return ReviewScheduler.isDue(this.dueAt(card), Date.now());
  }

  private dueCount(): number {
    let count: number = 0;
    for (const card of this.cards) {
      if (this.isDue(card)) {
        count++;
      }
    }
    return count;
  }

  private dueLabel(card: ReviewCard): string {
    return ReviewScheduler.dueText(this.dueAt(card), Date.now());
  }

  private filterDue(list: ReviewCard[]): ReviewCard[] {
    if (!this.dueOnly) {
      return list;
    }
    const result: ReviewCard[] = [];
    for (const card of list) {
      if (this.isDue(card)) {
        result.push(card);
      }
    }
    return result;
  }

  // 用户反馈掌握度：按间隔重复算法自动排程，并回流到卡片与画像
  private async markMastery(card: ReviewCard, level: number): Promise<void> {
    const now: number = Date.now();
    const quality: number = level >= 3 ? 4 : 2;
    const next: ReviewSchedule =
      ReviewScheduler.grade(card.id, this.scheduleOf(card), quality, now);
    const nextMap: Record<string, ReviewSchedule> = {};
    for (const key of Object.keys(this.schedules)) {
      nextMap[key] = this.schedules[key];
    }
    nextMap[card.id] = next;
    this.schedules = nextMap;
    card.mastery = level;
    card.reviewCount = card.reviewCount + 1;
    this.cards = [...this.cards];
    await this.saveMastery();
    await ReviewScheduler.saveAll(this.schedules);
    await this.syncWidgetCount();
    promptAction.showToast({
      message: level >= 3
        ? '已掌握 · 排程：下次复习 ' + ReviewScheduler.dueText(next.dueAt, now)
        : '需巩固 · 排程：' + ReviewScheduler.dueText(next.dueAt, now) + '再复习',
      duration: 2200
    });
  }

  private async togglePush(): Promise<void> {
    this.pushEnabled = !this.pushEnabled;
    await StorageService.putString('review_push_enabled', this.pushEnabled ? 'true' : 'false');
    promptAction.showToast({
      message: this.pushEnabled ? '已开启复习提醒' : '已关闭复习提醒',
      duration: 1600
    });
  }

  // 发送一次复习提醒（系统通知）；关闭开关后不再发送
  private async sendReminder(): Promise<void> {
    if (!this.pushEnabled) {
      promptAction.showToast({ message: '复习提醒已关闭，可在上方开启', duration: 2000 });
      return;
    }
    const context = getContext(this) as common.UIAbilityContext;
    const granted = await NotificationService.ensureEnabled(context);
    if (!granted) {
      promptAction.showToast({ message: '未获得通知权限', duration: 2000 });
      return;
    }
    const pending: number = this.dueCount();
    if (pending <= 0) {
      promptAction.showToast({ message: '当前没有到期需复习的内容', duration: 1800 });
      return;
    }
    const sent = await NotificationService.publishReviewReminder(pending);
    promptAction.showToast({
      message: sent ? '已发送复习提醒（' + pending + ' 张待巩固）' : '通知发送失败',
      duration: 2000
    });
  }

  build() {
    Scroll() {
      Column() {
        SectionTitle({
          title: '复习闭环',
          subtitle: '基于你的核对与修正生成，掌握度反馈持续校准'
        })

        // 复习概览：今日到期 / 复习 / 错题 / 已掌握
        Row() {
          this.stat('今日到期', this.dueCount(), Theme.WARNING)
          this.stat('复习', this.reviewCards().length, Theme.PRIMARY)
          this.stat('错题', this.wrongCards().length, Theme.DANGER)
          this.stat('已掌握', this.masteredCount(), Theme.SUCCESS)
        }
        .width('100%')
        .padding(Theme.SP_LG)
        .backgroundColor(Theme.CARD)
        .borderRadius(12)
        .margin({ bottom: Theme.SP_MD })

        // 间隔重复自动排程说明 + 只看今日到期
        Column() {
          Row() {
            Column() {
              Text('间隔重复 · 自动排程')
                .fontSize(Theme.FS_BODY)
                .fontColor(Theme.TEXT)
              Text('已掌握：1 天 → 3 天 → 间隔 × 难度因子递增；需巩固：1 小时后重排')
                .fontSize(Theme.FS_TINY)
                .fontColor(Theme.TEXT_HINT)
                .margin({ top: 2 })
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
            Toggle({ type: ToggleType.Switch, isOn: this.dueOnly })
              .onChange((isOn: boolean) => { this.dueOnly = isOn; })
          }
          .width('100%')
          Text(this.dueOnly
            ? '当前只显示今日到期 / 已到期的卡片（共 ' + this.filterDue(this.cards).length.toString() + ' 张）'
            : '当前显示全部卡片；打开右侧开关可只看今日到期（' + this.dueCount().toString() + ' 张）')
            .fontSize(Theme.FS_TINY)
            .fontColor(Theme.TEXT_SECONDARY)
            .width('100%')
            .margin({ top: 6 })
        }
        .width('100%')
        .padding(Theme.SP_MD)
        .backgroundColor(Theme.CARD)
        .borderRadius(12)
        .margin({ bottom: Theme.SP_MD })

        // 复习提醒：用户可控（可关闭），并支持立即发送系统通知
        Column() {
          Row() {
            Column() {
              Text('复习提醒')
                .fontSize(Theme.FS_BODY)
                .fontColor(Theme.TEXT)
              Text('关闭后不再发送复习通知与桌面提醒')
                .fontSize(Theme.FS_TINY)
                .fontColor(Theme.TEXT_HINT)
                .margin({ top: 2 })
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
            Toggle({ type: ToggleType.Switch, isOn: this.pushEnabled })
              .onChange((isOn: boolean) => {
                this.pushEnabled = isOn;
                StorageService.putString('review_push_enabled', isOn ? 'true' : 'false');
              })
          }
          .width('100%')

          Button('立即发送复习提醒')
            .width('100%')
            .height(36)
            .fontSize(Theme.FS_SMALL)
            .backgroundColor(Theme.PRIMARY_LIGHT)
            .fontColor(Theme.PRIMARY)
            .enabled(this.pushEnabled)
            .onClick(() => { this.sendReminder(); })
            .margin({ top: Theme.SP_SM })
        }
        .width('100%')
        .padding(Theme.SP_MD)
        .backgroundColor(Theme.CARD)
        .borderRadius(12)
        .margin({ bottom: Theme.SP_LG })

        Button('重新生成复习卡')
          .width('100%')
          .height(40)
          .fontSize(Theme.FS_SMALL)
          .backgroundColor(Theme.PRIMARY_LIGHT)
          .fontColor(Theme.PRIMARY)
          .onClick(() => {
            this.generateCards();
            this.loadState();
            promptAction.showToast({ message: '已根据最新核对结果重新生成', duration: 2000 });
          })
          .margin({ bottom: Theme.SP_LG })

        // 错题卡（易错点优先，按到期时间排序）
        if (this.filterDue(this.wrongCards()).length > 0) {
          this.groupTitle('错题卡', '来自存疑、低置信度或被修正的内容')
          ForEach(this.filterDue(this.wrongCards()), (card: ReviewCard) => {
            this.cardItem(card, true)
          }, (card: ReviewCard) => card.id)
        }

        // 复习卡
        if (this.filterDue(this.reviewCards()).length > 0) {
          this.groupTitle('复习卡', '来自已核对 / 已修正的笔记')
          ForEach(this.filterDue(this.reviewCards()), (card: ReviewCard) => {
            this.cardItem(card, false)
          }, (card: ReviewCard) => card.id)
        }

        if (this.cards.length > 0 && this.filterDue(this.cards).length === 0) {
          Text('今日暂无到期卡片，可关闭「只看今日到期」查看全部卡片。')
            .fontSize(Theme.FS_SMALL)
            .fontColor(Theme.TEXT_HINT)
            .width('100%')
            .textAlign(TextAlign.Center)
            .margin({ top: Theme.SP_LG, bottom: Theme.SP_LG })
        }

        if (this.cards.length === 0) {
          Column() {
            Text('★')
              .fontSize(40)
              .fontColor(Theme.DIVIDER)
            Text('暂无复习卡')
              .fontSize(Theme.FS_BODY)
              .fontColor(Theme.TEXT_SECONDARY)
              .margin({ top: Theme.SP_MD })
            Text('先确认或修正至少一条笔记，即可生成复习卡')
              .fontSize(Theme.FS_SMALL)
              .fontColor(Theme.TEXT_HINT)
              .margin({ top: 6, bottom: Theme.SP_LG })
            Button('去笔记页核对')
              .fontSize(Theme.FS_SMALL)
              .height(38)
              .width(160)
              .backgroundColor(Theme.PRIMARY)
              .onClick(() => { if (this.onGoNotes) { this.onGoNotes(); } })
          }
          .width('100%')
          .padding({ top: 48, bottom: 48 })
        }
      }
      .width('100%')
      .padding(Theme.SP_LG)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Theme.BG)
  }

  private masteredCount(): number {
    let count = 0;
    for (const card of this.cards) {
      if (card.mastery >= 3) {
        count++;
      }
    }
    return count;
  }

  private pendingCount(): number {
    let count = 0;
    for (const card of this.cards) {
      if (card.mastery < 3) {
        count++;
      }
    }
    return count;
  }

  // 普通复习卡（按到期时间先后排序：到期/新卡在前）
  private reviewCards(): ReviewCard[] {
    const result: ReviewCard[] = [];
    for (const card of this.cards) {
      if (card.kind !== CardKind.WRONG) {
        result.push(card);
      }
    }
    result.sort((a: ReviewCard, b: ReviewCard) => this.dueAt(a) - this.dueAt(b));
    return result;
  }

  // 错题卡（来自存疑/低置信度/曾修正的笔记）
  private wrongCards(): ReviewCard[] {
    const result: ReviewCard[] = [];
    for (const card of this.cards) {
      if (card.kind === CardKind.WRONG) {
        result.push(card);
      }
    }
    result.sort((a: ReviewCard, b: ReviewCard) => this.dueAt(a) - this.dueAt(b));
    return result;
  }

  @Builder
  stat(label: string, value: number, color: string) {
    Column() {
      Text(value.toString())
        .fontSize(26)
        .fontWeight(FontWeight.Bold)
        .fontColor(color)
      Text(label)
        .fontSize(Theme.FS_TINY)
        .fontColor(Theme.TEXT_SECONDARY)
        .margin({ top: 2 })
    }
    .layoutWeight(1)
  }

  @Builder
  groupTitle(title: string, desc: string) {
    Row() {
      Text(title)
        .fontSize(Theme.FS_BODY)
        .fontWeight(FontWeight.Medium)
        .fontColor(Theme.TEXT)
      Text(desc)
        .fontSize(Theme.FS_TINY)
        .fontColor(Theme.TEXT_HINT)
        .margin({ left: 6 })
        .layoutWeight(1)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .margin({ bottom: Theme.SP_SM })
  }

  @Builder
  cardItem(card: ReviewCard, isWrong: boolean) {
    Column() {
      Row() {
        Text(isWrong ? '错题' : '考点')
          .fontSize(Theme.FS_TINY)
          .fontColor(Color.White)
          .backgroundColor(isWrong ? Theme.DANGER : Theme.PRIMARY)
          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
          .borderRadius(6)
        Blank()
        Text(this.dueLabel(card))
          .fontSize(Theme.FS_TINY)
          .fontColor(this.isDue(card) ? Theme.PRIMARY : Theme.TEXT_HINT)
          .margin({ right: 8 })
        Text(card.masteryLabel())
          .fontSize(Theme.FS_TINY)
          .fontColor(card.mastery >= 3 ? Theme.SUCCESS : Theme.WARNING)
      }
      .width('100%')
      .margin({ bottom: Theme.SP_SM })

      Text(card.question)
        .fontSize(Theme.FS_BODY)
        .fontWeight(FontWeight.Medium)
        .fontColor(Theme.TEXT)
        .width('100%')
        .textAlign(TextAlign.Start)

      if (this.showAnswer[card.id] === true) {
        Text(card.answer)
          .fontSize(Theme.FS_SMALL)
          .fontColor(Theme.TEXT_SECONDARY)
          .width('100%')
          .textAlign(TextAlign.Start)
          .margin({ top: Theme.SP_SM })
        Text('来源：' + card.sourceRef)
          .fontSize(Theme.FS_TINY)
          .fontColor(Theme.TEXT_HINT)
          .width('100%')
          .textAlign(TextAlign.Start)
          .margin({ top: 6 })
      }

      Row() {
        Button(this.showAnswer[card.id] === true ? '收起答案' : '查看答案')
          .fontSize(Theme.FS_TINY)
          .height(30)
          .backgroundColor(Theme.PRIMARY_LIGHT)
          .fontColor(Theme.PRIMARY)
          .onClick(() => {
            this.showAnswer[card.id] = !(this.showAnswer[card.id] === true);
            this.refreshKey = this.refreshKey + 1;
          })
        Blank()
        Button('需巩固')
          .fontSize(Theme.FS_TINY)
          .height(30)
          .backgroundColor(Theme.WARNING)
          .onClick(() => this.markMastery(card, 1))
        Blank().width(6)
        Button('已掌握')
          .fontSize(Theme.FS_TINY)
          .height(30)
          .backgroundColor(Theme.SUCCESS)
          .onClick(() => this.markMastery(card, 3))
      }
      .width('100%')
      .margin({ top: Theme.SP_MD })
    }
    .width('100%')
    .padding(Theme.SP_MD)
    .backgroundColor(Theme.CARD)
    .borderRadius(12)
    .border({ width: 1, color: isWrong ? '#FFCDD2' : Theme.DIVIDER })
    .margin({ bottom: Theme.SP_MD })
  }

}
