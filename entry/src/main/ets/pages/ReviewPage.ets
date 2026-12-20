// ReviewPage.ets
// 环节 4：复习闭环
//  - 从已核对/已修正的笔记生成复习卡（带来源引用）
//  - 用户标记掌握度 -> 回流校准
//  - 推送开关（用户可控：可关闭）
// 说明性文字统一收进左上角菜单「功能说明」。

import { t } from '../model/I18nService';
import { StudySession, ReviewCard, CardKind } from '../model/DataModels';
// AppStorage 键使用字符串字面量，避免常量表达式在装饰器中的兼容问题
import { AIService } from '../model/AIService';
import { StorageService } from '../model/StorageService';
import { NotificationService } from '../model/NotificationService';
import { ReviewScheduler, ReviewSchedule } from '../model/ReviewScheduler';
import { Theme } from '../components/Theme';

import { showToast, hostAbilityContext } from '../components/SafeUi';

@Component
export struct ReviewPage {
  @StorageProp('flownote_lang') language: string = 'zh-CN';
  // 监听会话变化：笔记页确认/修正/删除后自动按最新笔记重建复习卡
  @StorageLink('flownote_sessions') @Watch('onSessionsChange') sessions: StudySession[] = [];
  @StorageLink('flownote_active_id') activeId: string = '';
  // 全屏沉浸式布局：页面内容需要避开悬浮顶栏与底部胶囊 Tab 栏
  @StorageLink('flownote_avoid_top_px') avoidTopPx: number = 0;
  @StorageLink('flownote_avoid_bottom_px') avoidBottomPx: number = 0;
  // 设置页执行清除后自增，触发复习卡按剩余数据重新生成
  @StorageLink('flownote_data_rev') @Watch('onDataReset') dataRev: number = 0;
  @State cards: ReviewCard[] = [];
  @State schedules: Record<string, ReviewSchedule> = {};   // 间隔重复排程（按 cardId）
  @State pushEnabled: boolean = true;
  @State showAnswer: Record<string, boolean> = {};
  @State dueOnly: boolean = false;           // 只看今日到期/已到期卡片
  @State masteryBusyIds: string[] = [];      // 正在保存掌握度的卡片，防止连点
  @State reminderBusy: boolean = false;      // 复习提醒发送互斥
  // 到期状态与倒计时刷新时钟：定时推动界面重算 Date.now() 相关展示
  @State clockTick: number = Date.now();
  onGoNotes?: () => void;
  // 掌握度与排程落盘串行队列：快速连续点击时避免读改写互相覆盖
  private saveChain: Promise<void> = Promise.resolve();
  // 异步加载状态序号：仅最新一次加载允许写回，避免竞态覆盖
  private loadSeq: number = 0;
  private clockTimer: number = -1;

  private currentNow(): number {
    return this.clockTick;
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

  aboutToAppear(): void {
    this.generateCards();
    this.loadState();
    this.clockTimer = setInterval(() => {
      this.clockTick = Date.now();
    }, 30000);
  }

  aboutToDisappear(): void {
    if (this.clockTimer !== -1) {
      clearInterval(this.clockTimer);
      this.clockTimer = -1;
    }
  }

  // 设置页清除数据后，按剩余笔记重新生成复习卡并重新读取掌握度
  onDataReset(): void {
    this.generateCards();
    this.loadState();
  }

  // 会话数据变化（如确认/修正/删除笔记）后同步重建卡片，无需手动点「重新生成」
  onSessionsChange(): void {
    this.generateCards();
    this.loadState();
  }

  private enqueueSave(task: () => Promise<void>): Promise<void> {
    const next: Promise<void> = this.saveChain.then(task, task);
    this.saveChain = next.then(() => {}, () => {});
    return next;
  }

  private generateCards(): void {
    // 覆盖全部会话，与目标计划对「今日到期卡」的统计口径保持一致
    const all: ReviewCard[] = [];
    for (const session of this.sessions) {
      const cards: ReviewCard[] = AIService.generateReviewCards(session.notes);
      for (const c of cards) {
        all.push(c);
      }
    }
    this.cards = all;
  }

  // 加载持久化的掌握度、排程与推送开关（重启后保留，体现反馈闭环）
  private async loadState(): Promise<void> {
    const seq: number = ++this.loadSeq;
    const pushStr = await StorageService.getString('review_push_enabled', 'true');
    if (seq !== this.loadSeq) {
      return;
    }
    this.pushEnabled = pushStr !== 'false';

    const json = await StorageService.getString('review_mastery', '{}');
    if (seq !== this.loadSeq) {
      return;
    }
    let map: Record<string, number> = {};
    try {
      const parsed: Record<string, number> | null = JSON.parse(json) as Record<string, number> | null;
      if (parsed !== null && typeof parsed === 'object' && !Array.isArray(parsed)) {
        map = parsed;
      }
    } catch (error) {
      map = {};
    }
    let countsMap: Record<string, number> = {};
    const countsJson: string = await StorageService.getString('review_counts_v1', '{}');
    try {
      const parsedCounts: Record<string, number> | null =
        JSON.parse(countsJson) as Record<string, number> | null;
      if (parsedCounts !== null && typeof parsedCounts === 'object' && !Array.isArray(parsedCounts)) {
        countsMap = parsedCounts;
      }
    } catch (error) {
      countsMap = {};
    }
    for (const card of this.cards) {
      const raw: number = map[card.id] ?? 0;
      // 仅接受合法整数掌握度，避免异常数据写入界面
      const level: number = typeof raw === 'number' && isFinite(raw) && Math.floor(raw) === raw
        && raw >= 0 && raw <= 3 ? raw : 0;
      if (level > 0) {
        card.mastery = level;
      }
      const rawCount: number = countsMap[card.id] ?? 0;
      card.reviewCount = typeof rawCount === 'number' && isFinite(rawCount) &&
        Math.floor(rawCount) === rawCount && rawCount > 0 ? rawCount : 0;
    }
    const schedules: Record<string, ReviewSchedule> = await ReviewScheduler.loadAll();
    if (seq !== this.loadSeq) {
      return;
    }
    this.schedules = schedules;
    this.clockTick = Date.now();
    this.cards = [...this.cards];
    this.syncWidgetCount();
  }

  // 把今日到期待复习数写入 Preferences，供桌面卡片展示
  private async syncWidgetCount(): Promise<void> {
    await StorageService.putStringChecked('widget_pending_count', this.dueCount().toString());
  }

  // 保存掌握度（掌握度回流：下次生成卡片时恢复）
  // 在已有记录基础上增量合并，只更新本次卡片，避免覆盖其他会话/已删除会话仍需要的记录
  private async persistMastery(masters: Record<string, number>): Promise<boolean> {
    const json: string = await StorageService.getString('review_mastery', '{}');
    let map: Record<string, number> = {};
    try {
      const parsed = JSON.parse(json) as Record<string, number>;
      if (parsed !== null && typeof parsed === 'object') {
        map = parsed;
      }
    } catch (error) {
      map = {};
    }
    // 重建 map：保留其他卡片记录，并写入本次快照中的掌握度
    const next: Record<string, number> = {};
    for (const key of Object.keys(map)) {
      if (map[key] > 0) {
        next[key] = map[key];
      }
    }
    for (const key of Object.keys(masters)) {
      if (masters[key] > 0) {
        next[key] = masters[key];
      }
    }
    return await StorageService.putStringChecked('review_mastery', JSON.stringify(next));
  }

  // 合并保存复习次数，避免重建卡片或重启后归零
  private async persistReviewCounts(counts: Record<string, number>): Promise<boolean> {
    const json: string = await StorageService.getString('review_counts_v1', '{}');
    let map: Record<string, number> = {};
    try {
      const parsed: Record<string, number> | null = JSON.parse(json) as Record<string, number> | null;
      if (parsed !== null && typeof parsed === 'object' && !Array.isArray(parsed)) {
        map = parsed;
      }
    } catch (error) {
      map = {};
    }
    const next: Record<string, number> = {};
    for (const key of Object.keys(map)) {
      if (typeof map[key] === 'number' && map[key] > 0) {
        next[key] = map[key];
      }
    }
    for (const key of Object.keys(counts)) {
      if (counts[key] > 0) {
        next[key] = counts[key];
      }
    }
    return await StorageService.putStringChecked('review_counts_v1', JSON.stringify(next));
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
    return ReviewScheduler.isDue(this.dueAt(card), this.currentNow());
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
    return ReviewScheduler.dueText(this.dueAt(card), this.currentNow());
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
    if (this.masteryBusyIds.indexOf(card.id) >= 0) {
      return;
    }
    this.masteryBusyIds = [...this.masteryBusyIds, card.id];
    const now: number = Date.now();
    const prevSchedule: ReviewSchedule | null = this.scheduleOf(card);
    const prevMastery: number = card.mastery;
    const prevReviewCount: number = card.reviewCount;
    try {
      const quality: number = level >= 3 ? 4 : 2;
      const next: ReviewSchedule =
        ReviewScheduler.grade(card.id, prevSchedule, quality, now);
      const nextMap: Record<string, ReviewSchedule> = {};
      for (const key of Object.keys(this.schedules)) {
        nextMap[key] = this.schedules[key];
      }
      nextMap[card.id] = next;
      this.schedules = nextMap;
      card.mastery = level;
      card.reviewCount = card.reviewCount + 1;
      this.cards = [...this.cards];
      // 掌握度、排程与复习次数在同一队列内顺序落盘，仅合并本卡片变更，避免旧快照覆盖其他卡片
      await this.enqueueSave(async () => {
        const masteryOnly: Record<string, number> = {};
        masteryOnly[card.id] = level;
        const countsOnly: Record<string, number> = {};
        countsOnly[card.id] = card.reviewCount;
        const masteryOk: boolean = await this.persistMastery(masteryOnly);
        const countsOk: boolean = await this.persistReviewCounts(countsOnly);
        const latest: Record<string, ReviewSchedule> = await ReviewScheduler.loadAll();
        latest[card.id] = next;
        const scheduleOk: boolean = await ReviewScheduler.saveAll(latest);
        if (!masteryOk || !countsOk || !scheduleOk) {
          throw new Error('save review state failed');
        }
      });
      await this.syncWidgetCount();
      showToast(this.getUIContext(), {
        message: level >= 3
          ? t("已掌握 · 排程：下次复习 ") + ReviewScheduler.dueText(next.dueAt, now)
          : t("需巩固 · 排程：") + ReviewScheduler.dueText(next.dueAt, now) + t("再复习"),
        duration: 2200
      });
    } catch (error) {
      // 保存失败仅回滚当前卡片，避免覆盖并发操作的其他卡片排程
      card.mastery = prevMastery;
      card.reviewCount = prevReviewCount;
      const rolledBack: Record<string, ReviewSchedule> = {};
      for (const key of Object.keys(this.schedules)) {
        if (key !== card.id) {
          rolledBack[key] = this.schedules[key];
        }
      }
      if (prevSchedule !== null) {
        rolledBack[card.id] = prevSchedule;
      }
      this.schedules = rolledBack;
      this.cards = [...this.cards];
      showToast(this.getUIContext(), { message: t("掌握度保存失败，请重试"), duration: 2200 });
    } finally {
      const idx: number = this.masteryBusyIds.indexOf(card.id);
      if (idx >= 0) {
        const nextBusy: string[] = [];
        for (const id of this.masteryBusyIds) {
          if (id !== card.id) {
            nextBusy.push(id);
          }
        }
        this.masteryBusyIds = nextBusy;
      }
    }
  }

  // 开关状态需要先确认落盘成功，再提示开启/关闭结果
  private async setPushEnabled(isOn: boolean): Promise<void> {
    // 值未变化时短路，避免异步加载回填触发 Toggle.onChange 造成多余写盘与虚假提示
    if (isOn === this.pushEnabled) {
      return;
    }
    this.pushEnabled = isOn;
    const saved: boolean =
      await StorageService.putStringChecked('review_push_enabled', isOn ? 'true' : 'false');
    if (!saved) {
      this.pushEnabled = !isOn;
      showToast(this.getUIContext(), { message: t("设置保存失败，请重试"), duration: 1800 });
      return;
    }
    showToast(this.getUIContext(), {
      message: isOn ? t("已开启复习提醒") : t("已关闭复习提醒"),
      duration: 1600
    });
  }

  // 发送一次复习提醒（系统通知）；关闭开关后不再发送
  private async sendReminder(): Promise<void> {
    if (this.reminderBusy) {
      return;
    }
    if (!this.pushEnabled) {
      showToast(this.getUIContext(), { message: t("复习提醒已关闭，请先开启开关"), duration: 2000 });
      return;
    }
    this.reminderBusy = true;
    try {
      const context = hostAbilityContext(this.getUIContext());
      if (context === null) {
        showToast(this.getUIContext(), { message: t("页面上下文不可用，请重试"), duration: 2000 });
        return;
      }
      const granted = await NotificationService.ensureEnabled(context);
      if (!granted) {
        showToast(this.getUIContext(), { message: t("未获得通知权限"), duration: 2000 });
        return;
      }
      const pending: number = this.dueCount();
      if (pending <= 0) {
        showToast(this.getUIContext(), { message: t("当前没有到期需复习的内容"), duration: 1800 });
        return;
      }
      const sent = await NotificationService.publishReviewReminder(pending);
      showToast(this.getUIContext(), {
        message: sent ? t("已发送复习提醒（") + pending + t(" 张待巩固）") : t("通知发送失败"),
        duration: 2000
      });
    } catch (error) {
      showToast(this.getUIContext(), { message: t("发送复习提醒失败，请重试"), duration: 2000 });
    } finally {
      this.reminderBusy = false;
    }
  }

  build() {
    Scroll() {
      Column() {
        // 复习概览：今日到期 / 复习 / 错题 / 已掌握
        Row() {
          this.stat(t("今日到期"), this.dueCount(), Theme.WARNING)
          this.stat(t("复习"), this.reviewCards().length, Theme.PRIMARY)
          this.stat(t("错题"), this.wrongCards().length, Theme.DANGER)
          this.stat(t("已掌握"), this.masteredCount(), Theme.SUCCESS)
        }
        .width('100%')
        .padding({ top: Theme.SP_LG, bottom: Theme.SP_LG })
        .backgroundColor(Theme.CARD)
        .borderRadius(Theme.RADIUS_LG)
        .margin({ bottom: Theme.SP_MD })

        // 紧凑控制区：只看到期 + 复习提醒
        Column() {
          Row() {
            Row() {
              Text(t("只看今日到期"))
                .fontSize(Theme.FS_BODY)
                .fontColor(Theme.TEXT)
              Text(this.dueCount().toString())
                .fontSize(Theme.FS_TINY)
                .fontColor(Theme.WARNING)
                .backgroundColor(Theme.WARNING_LIGHT)
                .padding({ left: 6, right: 6, top: 1, bottom: 1 })
                .borderRadius(Theme.RADIUS_SM)
                .margin({ left: 6 })
            }
            .alignItems(VerticalAlign.Center)
            .layoutWeight(1)
            Toggle({ type: ToggleType.Switch, isOn: this.dueOnly })
              .onChange((isOn: boolean) => { this.dueOnly = isOn; })
          }
          .width('100%')

          Divider().color(Theme.DIVIDER).margin({ top: Theme.SP_SM, bottom: Theme.SP_SM })

          Row() {
            Column() {
              Text(t("复习提醒"))
                .fontSize(Theme.FS_BODY)
                .fontColor(Theme.TEXT)
              Text(this.pushEnabled ? t("已开启系统通知与桌面提醒") : t("已关闭，不再发送提醒"))
                .fontSize(Theme.FS_TINY)
                .fontColor(Theme.TEXT_HINT)
                .margin({ top: 2 })
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
            Toggle({ type: ToggleType.Switch, isOn: this.pushEnabled })
              .onChange((isOn: boolean) => {
                if (isOn !== this.pushEnabled) {
                  this.setPushEnabled(isOn);
                }
              })
          }
          .width('100%')

          if (this.pushEnabled) {
            Button(t("立即发送复习提醒"))
              .width('100%')
              .height(36)
              .fontSize(Theme.FS_SMALL)
              .fontColor(Theme.PRIMARY)
              .backgroundColor(Theme.PRIMARY_LIGHT)
              .borderRadius(Theme.RADIUS_MD)
              .enabled(!this.reminderBusy)
              .onClick(() => { this.sendReminder(); })
              .margin({ top: Theme.SP_MD })
          }
        }
        .width('100%')
        .padding(Theme.SP_LG)
        .backgroundColor(Theme.CARD)
        .borderRadius(Theme.RADIUS_LG)
        .margin({ bottom: Theme.SP_MD })

        // 卡片组标题 + 重新生成入口
        Row() {
          Text(t("今日卡片"))
            .fontSize(Theme.FS_BODY)
            .fontWeight(FontWeight.Medium)
            .fontColor(Theme.TEXT)
            .layoutWeight(1)
          Button() {
            Row() {
              SymbolGlyph($r('sys.symbol.arrow_clockwise'))
                .fontSize(14)
                .fontColor([Theme.PRIMARY])
              Text(t("重新生成"))
                .fontSize(Theme.FS_SMALL)
                .fontColor(Theme.PRIMARY)
                .margin({ left: 4 })
            }
            .alignItems(VerticalAlign.Center)
          }
          .height(32)
          .padding({ left: 10, right: 10 })
          .backgroundColor(Theme.PRIMARY_LIGHT)
          .borderRadius(Theme.RADIUS_SM)
          .onClick(() => {
            this.generateCards();
            this.loadState();
            showToast(this.getUIContext(), { message: t("已根据最新核对结果重新生成"), duration: 2000 });
          })
        }
        .width('100%')
        .margin({ bottom: Theme.SP_SM })

        // 错题卡（易错点优先，按到期时间排序）
        if (this.filterDue(this.wrongCards()).length > 0) {
          this.groupTitle(t("错题卡"))
          ForEach(this.filterDue(this.wrongCards()), (card: ReviewCard) => {
            this.cardItem(card, true)
          }, (card: ReviewCard) => card.id)
        }

        // 复习卡
        if (this.filterDue(this.reviewCards()).length > 0) {
          this.groupTitle(t("复习卡"))
          ForEach(this.filterDue(this.reviewCards()), (card: ReviewCard) => {
            this.cardItem(card, false)
          }, (card: ReviewCard) => card.id)
        }

        if (this.cards.length > 0 && this.filterDue(this.cards).length === 0) {
          Column() {
            SymbolGlyph($r('sys.symbol.checkmark_circle'))
              .fontSize(36)
              .fontColor([Theme.SUCCESS])
            Text(t("今日暂无到期卡片"))
              .fontSize(Theme.FS_BODY)
              .fontColor(Theme.TEXT_SECONDARY)
              .margin({ top: Theme.SP_SM })
            Text(t("关闭「只看今日到期」可查看全部卡片"))
              .fontSize(Theme.FS_SMALL)
              .fontColor(Theme.TEXT_HINT)
              .margin({ top: 4 })
          }
          .width('100%')
          .padding({ top: 40, bottom: 40 })
        }

        if (this.cards.length === 0) {
          Column() {
            SymbolGlyph($r('sys.symbol.star'))
              .fontSize(40)
              .fontColor([Theme.DIVIDER])
            Text(t("暂无复习卡"))
              .fontSize(Theme.FS_BODY)
              .fontColor(Theme.TEXT_SECONDARY)
              .margin({ top: Theme.SP_MD })
            Text(t("先确认或修正至少一条笔记"))
              .fontSize(Theme.FS_SMALL)
              .fontColor(Theme.TEXT_HINT)
              .margin({ top: 4, bottom: Theme.SP_LG })
            Button(t("去笔记页核对"))
              .fontSize(Theme.FS_SMALL)
              .height(38)
              .width(160)
              .backgroundColor(Theme.PRIMARY)
              .borderRadius(Theme.RADIUS_MD)
              .onClick(() => { if (this.onGoNotes) { this.onGoNotes(); } })
          }
          .width('100%')
          .padding({ top: 40, bottom: 48 })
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
  stat(label: string, value: number, color: ResourceColor) {
    Column() {
      Text(value.toString())
        .fontSize(24)
        .fontWeight(FontWeight.Bold)
        .fontColor(color)
      Text(label)
        .fontSize(Theme.FS_TINY)
        .fontColor(Theme.TEXT_SECONDARY)
        .margin({ top: 4 })
    }
    .layoutWeight(1)
  }

  @Builder
  groupTitle(title: string) {
    Text(title)
      .fontSize(Theme.FS_SMALL)
      .fontWeight(FontWeight.Medium)
      .fontColor(Theme.TEXT_SECONDARY)
      .width('100%')
      .margin({ top: Theme.SP_SM, bottom: Theme.SP_SM })
  }

  @Builder
  cardItem(card: ReviewCard, isWrong: boolean) {
    Column() {
      Row() {
        Text(isWrong ? t("错题") : t("考点"))
          .fontSize(Theme.FS_TINY)
          .fontColor(Theme.ON_PRIMARY)
          .backgroundColor(isWrong ? Theme.DANGER : Theme.PRIMARY)
          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
          .borderRadius(Theme.RADIUS_SM)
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
      .margin({ bottom: Theme.SP_MD })

      Text(card.question)
        .fontSize(Theme.FS_BODY)
        .fontWeight(FontWeight.Medium)
        .fontColor(Theme.TEXT)
        .lineHeight(21)
        .width('100%')
        .textAlign(TextAlign.Start)

      if (this.showAnswer[card.id] === true) {
        Text(card.answer)
          .fontSize(Theme.FS_SMALL)
          .fontColor(Theme.TEXT_SECONDARY)
          .lineHeight(19)
          .width('100%')
          .textAlign(TextAlign.Start)
          .padding(Theme.SP_SM)
          .backgroundColor(Theme.BG)
          .borderRadius(Theme.RADIUS_MD)
          .margin({ top: Theme.SP_SM })
        Text(t("来源：") + card.sourceRef)
          .fontSize(Theme.FS_TINY)
          .fontColor(Theme.TEXT_HINT)
          .width('100%')
          .textAlign(TextAlign.Start)
          .margin({ top: 6 })
      }

      Row() {
        Button(this.showAnswer[card.id] === true ? t("收起答案") : t("查看答案"))
          .fontSize(Theme.FS_SMALL)
          .height(32)
          .fontColor(Theme.PRIMARY)
          .backgroundColor(Theme.PRIMARY_LIGHT)
          .borderRadius(Theme.RADIUS_MD)
          .onClick(() => {
            const next: Record<string, boolean> = {};
            for (const key of Object.keys(this.showAnswer)) {
              next[key] = this.showAnswer[key];
            }
            next[card.id] = !(this.showAnswer[card.id] === true);
            this.showAnswer = next;
          })
        Blank()
        Button(t("需巩固"))
          .fontSize(Theme.FS_SMALL)
          .height(32)
          .fontColor(Theme.WARNING)
          .backgroundColor(Theme.WARNING_LIGHT)
          .borderRadius(Theme.RADIUS_MD)
          .enabled(this.masteryBusyIds.indexOf(card.id) < 0)
          .onClick(() => this.markMastery(card, 1))
        Blank().width(6)
        Button(t("已掌握"))
          .fontSize(Theme.FS_SMALL)
          .height(32)
          .fontColor(Theme.ON_PRIMARY)
          .backgroundColor(Theme.SUCCESS)
          .borderRadius(Theme.RADIUS_MD)
          .enabled(this.masteryBusyIds.indexOf(card.id) < 0)
          .onClick(() => this.markMastery(card, 3))
      }
      .width('100%')
      .margin({ top: Theme.SP_MD })
    }
    .width('100%')
    .padding(Theme.SP_LG)
    .backgroundColor(Theme.CARD)
    .borderRadius(Theme.RADIUS_LG)
    .border({ width: 1, color: isWrong ? Theme.DANGER : Theme.DIVIDER })
    .margin({ bottom: Theme.SP_MD })
  }
}
