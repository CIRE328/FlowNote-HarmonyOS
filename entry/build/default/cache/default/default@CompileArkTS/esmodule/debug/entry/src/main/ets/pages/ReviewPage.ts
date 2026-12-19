if (!("finalizeConstruction" in ViewPU.prototype)) {
    Reflect.set(ViewPU.prototype, "finalizeConstruction", () => { });
}
interface ReviewPage_Params {
    sessions?: StudySession[];
    activeId?: string;
    dataRev?: number;
    cards?: ReviewCard[];
    schedules?: Record<string, ReviewSchedule>;
    pushEnabled?: boolean;
    showAnswer?: Record<string, boolean>;
    refreshKey?: number;
    dueOnly?: boolean;
    onGoNotes?: () => void;
}
import { StudySession, CardKind } from "@bundle:com.flownote.learning/entry/ets/model/DataModels";
import type { ReviewCard } from "@bundle:com.flownote.learning/entry/ets/model/DataModels";
import { AIService } from "@bundle:com.flownote.learning/entry/ets/model/AIService";
import { StorageService } from "@bundle:com.flownote.learning/entry/ets/model/StorageService";
import { NotificationService } from "@bundle:com.flownote.learning/entry/ets/model/NotificationService";
import { ReviewScheduler } from "@bundle:com.flownote.learning/entry/ets/model/ReviewScheduler";
import type { ReviewSchedule } from "@bundle:com.flownote.learning/entry/ets/model/ReviewScheduler";
import { Theme } from "@bundle:com.flownote.learning/entry/ets/components/Theme";
import { SectionTitle } from "@bundle:com.flownote.learning/entry/ets/components/CommonComponents";
import promptAction from "@ohos:promptAction";
import type common from "@ohos:app.ability.common";
export class ReviewPage extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.__sessions = this.createStorageLink('flownote_sessions', [], "sessions");
        this.__activeId = this.createStorageLink('flownote_active_id', '', "activeId");
        this.__dataRev = this.createStorageLink('flownote_data_rev', 0, "dataRev");
        this.__cards = new ObservedPropertyObjectPU([], this, "cards");
        this.__schedules = new ObservedPropertyObjectPU({}, this, "schedules");
        this.__pushEnabled = new ObservedPropertySimplePU(true, this, "pushEnabled");
        this.__showAnswer = new ObservedPropertyObjectPU({}, this, "showAnswer");
        this.__refreshKey = new ObservedPropertySimplePU(0, this, "refreshKey");
        this.__dueOnly = new ObservedPropertySimplePU(false, this, "dueOnly");
        this.onGoNotes = undefined;
        this.setInitiallyProvidedValue(params);
        this.declareWatch("dataRev", this.onDataReset);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: ReviewPage_Params) {
        if (params.cards !== undefined) {
            this.cards = params.cards;
        }
        if (params.schedules !== undefined) {
            this.schedules = params.schedules;
        }
        if (params.pushEnabled !== undefined) {
            this.pushEnabled = params.pushEnabled;
        }
        if (params.showAnswer !== undefined) {
            this.showAnswer = params.showAnswer;
        }
        if (params.refreshKey !== undefined) {
            this.refreshKey = params.refreshKey;
        }
        if (params.dueOnly !== undefined) {
            this.dueOnly = params.dueOnly;
        }
        if (params.onGoNotes !== undefined) {
            this.onGoNotes = params.onGoNotes;
        }
    }
    updateStateVars(params: ReviewPage_Params) {
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
        this.__sessions.purgeDependencyOnElmtId(rmElmtId);
        this.__activeId.purgeDependencyOnElmtId(rmElmtId);
        this.__dataRev.purgeDependencyOnElmtId(rmElmtId);
        this.__cards.purgeDependencyOnElmtId(rmElmtId);
        this.__schedules.purgeDependencyOnElmtId(rmElmtId);
        this.__pushEnabled.purgeDependencyOnElmtId(rmElmtId);
        this.__showAnswer.purgeDependencyOnElmtId(rmElmtId);
        this.__refreshKey.purgeDependencyOnElmtId(rmElmtId);
        this.__dueOnly.purgeDependencyOnElmtId(rmElmtId);
    }
    aboutToBeDeleted() {
        this.__sessions.aboutToBeDeleted();
        this.__activeId.aboutToBeDeleted();
        this.__dataRev.aboutToBeDeleted();
        this.__cards.aboutToBeDeleted();
        this.__schedules.aboutToBeDeleted();
        this.__pushEnabled.aboutToBeDeleted();
        this.__showAnswer.aboutToBeDeleted();
        this.__refreshKey.aboutToBeDeleted();
        this.__dueOnly.aboutToBeDeleted();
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
    // 设置页执行清除后自增，触发复习卡按剩余数据重新生成
    private __dataRev: ObservedPropertyAbstractPU<number>;
    get dataRev() {
        return this.__dataRev.get();
    }
    set dataRev(newValue: number) {
        this.__dataRev.set(newValue);
    }
    private __cards: ObservedPropertyObjectPU<ReviewCard[]>;
    get cards() {
        return this.__cards.get();
    }
    set cards(newValue: ReviewCard[]) {
        this.__cards.set(newValue);
    }
    private __schedules: ObservedPropertyObjectPU<Record<string, ReviewSchedule>>; // 间隔重复排程（按 cardId）
    get schedules() {
        return this.__schedules.get();
    }
    set schedules(newValue: Record<string, ReviewSchedule>) {
        this.__schedules.set(newValue);
    }
    private __pushEnabled: ObservedPropertySimplePU<boolean>;
    get pushEnabled() {
        return this.__pushEnabled.get();
    }
    set pushEnabled(newValue: boolean) {
        this.__pushEnabled.set(newValue);
    }
    private __showAnswer: ObservedPropertyObjectPU<Record<string, boolean>>;
    get showAnswer() {
        return this.__showAnswer.get();
    }
    set showAnswer(newValue: Record<string, boolean>) {
        this.__showAnswer.set(newValue);
    }
    private __refreshKey: ObservedPropertySimplePU<number>;
    get refreshKey() {
        return this.__refreshKey.get();
    }
    set refreshKey(newValue: number) {
        this.__refreshKey.set(newValue);
    }
    private __dueOnly: ObservedPropertySimplePU<boolean>; // 只看今日到期/已到期卡片
    get dueOnly() {
        return this.__dueOnly.get();
    }
    set dueOnly(newValue: boolean) {
        this.__dueOnly.set(newValue);
    }
    private onGoNotes?: () => void;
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
        }
        catch (error) {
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
        const next: ReviewSchedule = ReviewScheduler.grade(card.id, this.scheduleOf(card), quality, now);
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
    initialRender() {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Scroll.create();
            Scroll.width('100%');
            Scroll.height('100%');
            Scroll.backgroundColor(Theme.BG);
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
                        title: '复习闭环',
                        subtitle: '基于你的核对与修正生成，掌握度反馈持续校准'
                    }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/pages/ReviewPage.ets", line: 203, col: 9 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {
                            title: '复习闭环',
                            subtitle: '基于你的核对与修正生成，掌握度反馈持续校准'
                        };
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {
                        title: '复习闭环',
                        subtitle: '基于你的核对与修正生成，掌握度反馈持续校准'
                    });
                }
            }, { name: "SectionTitle" });
        }
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 复习概览：今日到期 / 复习 / 错题 / 已掌握
            Row.create();
            // 复习概览：今日到期 / 复习 / 错题 / 已掌握
            Row.width('100%');
            // 复习概览：今日到期 / 复习 / 错题 / 已掌握
            Row.padding(Theme.SP_LG);
            // 复习概览：今日到期 / 复习 / 错题 / 已掌握
            Row.backgroundColor(Theme.CARD);
            // 复习概览：今日到期 / 复习 / 错题 / 已掌握
            Row.borderRadius(12);
            // 复习概览：今日到期 / 复习 / 错题 / 已掌握
            Row.margin({ bottom: Theme.SP_MD });
        }, Row);
        this.stat.bind(this)('今日到期', this.dueCount(), Theme.WARNING);
        this.stat.bind(this)('复习', this.reviewCards().length, Theme.PRIMARY);
        this.stat.bind(this)('错题', this.wrongCards().length, Theme.DANGER);
        this.stat.bind(this)('已掌握', this.masteredCount(), Theme.SUCCESS);
        // 复习概览：今日到期 / 复习 / 错题 / 已掌握
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 间隔重复自动排程说明 + 只看今日到期
            Column.create();
            // 间隔重复自动排程说明 + 只看今日到期
            Column.width('100%');
            // 间隔重复自动排程说明 + 只看今日到期
            Column.padding(Theme.SP_MD);
            // 间隔重复自动排程说明 + 只看今日到期
            Column.backgroundColor(Theme.CARD);
            // 间隔重复自动排程说明 + 只看今日到期
            Column.borderRadius(12);
            // 间隔重复自动排程说明 + 只看今日到期
            Column.margin({ bottom: Theme.SP_MD });
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width('100%');
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.alignItems(HorizontalAlign.Start);
            Column.layoutWeight(1);
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('间隔重复 · 自动排程');
            Text.fontSize(Theme.FS_BODY);
            Text.fontColor(Theme.TEXT);
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('已掌握：1 天 → 3 天 → 间隔 × 难度因子递增；需巩固：1 小时后重排');
            Text.fontSize(Theme.FS_TINY);
            Text.fontColor(Theme.TEXT_HINT);
            Text.margin({ top: 2 });
        }, Text);
        Text.pop();
        Column.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Toggle.create({ type: ToggleType.Switch, isOn: this.dueOnly });
            Toggle.onChange((isOn: boolean) => { this.dueOnly = isOn; });
        }, Toggle);
        Toggle.pop();
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.dueOnly
                ? '当前只显示今日到期 / 已到期的卡片（共 ' + this.filterDue(ObservedObject.GetRawObject(this.cards)).length.toString() + ' 张）'
                : '当前显示全部卡片；打开右侧开关可只看今日到期（' + this.dueCount().toString() + ' 张）');
            Text.fontSize(Theme.FS_TINY);
            Text.fontColor(Theme.TEXT_SECONDARY);
            Text.width('100%');
            Text.margin({ top: 6 });
        }, Text);
        Text.pop();
        // 间隔重复自动排程说明 + 只看今日到期
        Column.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 复习提醒：用户可控（可关闭），并支持立即发送系统通知
            Column.create();
            // 复习提醒：用户可控（可关闭），并支持立即发送系统通知
            Column.width('100%');
            // 复习提醒：用户可控（可关闭），并支持立即发送系统通知
            Column.padding(Theme.SP_MD);
            // 复习提醒：用户可控（可关闭），并支持立即发送系统通知
            Column.backgroundColor(Theme.CARD);
            // 复习提醒：用户可控（可关闭），并支持立即发送系统通知
            Column.borderRadius(12);
            // 复习提醒：用户可控（可关闭），并支持立即发送系统通知
            Column.margin({ bottom: Theme.SP_LG });
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width('100%');
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.alignItems(HorizontalAlign.Start);
            Column.layoutWeight(1);
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('复习提醒');
            Text.fontSize(Theme.FS_BODY);
            Text.fontColor(Theme.TEXT);
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('关闭后不再发送复习通知与桌面提醒');
            Text.fontSize(Theme.FS_TINY);
            Text.fontColor(Theme.TEXT_HINT);
            Text.margin({ top: 2 });
        }, Text);
        Text.pop();
        Column.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Toggle.create({ type: ToggleType.Switch, isOn: this.pushEnabled });
            Toggle.onChange((isOn: boolean) => {
                this.pushEnabled = isOn;
                StorageService.putString('review_push_enabled', isOn ? 'true' : 'false');
            });
        }, Toggle);
        Toggle.pop();
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Button.createWithLabel('立即发送复习提醒');
            Button.width('100%');
            Button.height(36);
            Button.fontSize(Theme.FS_SMALL);
            Button.backgroundColor(Theme.PRIMARY_LIGHT);
            Button.fontColor(Theme.PRIMARY);
            Button.enabled(this.pushEnabled);
            Button.onClick(() => { this.sendReminder(); });
            Button.margin({ top: Theme.SP_SM });
        }, Button);
        Button.pop();
        // 复习提醒：用户可控（可关闭），并支持立即发送系统通知
        Column.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Button.createWithLabel('重新生成复习卡');
            Button.width('100%');
            Button.height(40);
            Button.fontSize(Theme.FS_SMALL);
            Button.backgroundColor(Theme.PRIMARY_LIGHT);
            Button.fontColor(Theme.PRIMARY);
            Button.onClick(() => {
                this.generateCards();
                this.loadState();
                promptAction.showToast({ message: '已根据最新核对结果重新生成', duration: 2000 });
            });
            Button.margin({ bottom: Theme.SP_LG });
        }, Button);
        Button.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            // 错题卡（易错点优先，按到期时间排序）
            if (this.filterDue(this.wrongCards()).length > 0) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.groupTitle.bind(this)('错题卡', '来自存疑、低置信度或被修正的内容');
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        ForEach.create();
                        const forEachItemGenFunction = _item => {
                            const card = _item;
                            this.cardItem.bind(this)(card, true);
                        };
                        this.forEachUpdateFunction(elmtId, this.filterDue(this.wrongCards()), forEachItemGenFunction, (card: ReviewCard) => card.id, false, false);
                    }, ForEach);
                    ForEach.pop();
                });
            }
            // 复习卡
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                });
            }
        }, If);
        If.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            // 复习卡
            if (this.filterDue(this.reviewCards()).length > 0) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.groupTitle.bind(this)('复习卡', '来自已核对 / 已修正的笔记');
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        ForEach.create();
                        const forEachItemGenFunction = _item => {
                            const card = _item;
                            this.cardItem.bind(this)(card, false);
                        };
                        this.forEachUpdateFunction(elmtId, this.filterDue(this.reviewCards()), forEachItemGenFunction, (card: ReviewCard) => card.id, false, false);
                    }, ForEach);
                    ForEach.pop();
                });
            }
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                });
            }
        }, If);
        If.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.cards.length > 0 && this.filterDue(ObservedObject.GetRawObject(this.cards)).length === 0) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('今日暂无到期卡片，可关闭「只看今日到期」查看全部卡片。');
                        Text.fontSize(Theme.FS_SMALL);
                        Text.fontColor(Theme.TEXT_HINT);
                        Text.width('100%');
                        Text.textAlign(TextAlign.Center);
                        Text.margin({ top: Theme.SP_LG, bottom: Theme.SP_LG });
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
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.cards.length === 0) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Column.create();
                        Column.width('100%');
                        Column.padding({ top: 48, bottom: 48 });
                    }, Column);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('★');
                        Text.fontSize(40);
                        Text.fontColor(Theme.DIVIDER);
                    }, Text);
                    Text.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('暂无复习卡');
                        Text.fontSize(Theme.FS_BODY);
                        Text.fontColor(Theme.TEXT_SECONDARY);
                        Text.margin({ top: Theme.SP_MD });
                    }, Text);
                    Text.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('先确认或修正至少一条笔记，即可生成复习卡');
                        Text.fontSize(Theme.FS_SMALL);
                        Text.fontColor(Theme.TEXT_HINT);
                        Text.margin({ top: 6, bottom: Theme.SP_LG });
                    }, Text);
                    Text.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Button.createWithLabel('去笔记页核对');
                        Button.fontSize(Theme.FS_SMALL);
                        Button.height(38);
                        Button.width(160);
                        Button.backgroundColor(Theme.PRIMARY);
                        Button.onClick(() => { if (this.onGoNotes) {
                            this.onGoNotes();
                        } });
                    }, Button);
                    Button.pop();
                    Column.pop();
                });
            }
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                });
            }
        }, If);
        If.pop();
        Column.pop();
        Scroll.pop();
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
    stat(label: string, value: number, color: string, parent = null) {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.layoutWeight(1);
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(value.toString());
            Text.fontSize(26);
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
    groupTitle(title: string, desc: string, parent = null) {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width('100%');
            Row.margin({ bottom: Theme.SP_SM });
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(title);
            Text.fontSize(Theme.FS_BODY);
            Text.fontWeight(FontWeight.Medium);
            Text.fontColor(Theme.TEXT);
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(desc);
            Text.fontSize(Theme.FS_TINY);
            Text.fontColor(Theme.TEXT_HINT);
            Text.margin({ left: 6 });
            Text.layoutWeight(1);
            Text.maxLines(1);
            Text.textOverflow({ overflow: TextOverflow.Ellipsis });
        }, Text);
        Text.pop();
        Row.pop();
    }
    cardItem(card: ReviewCard, isWrong: boolean, parent = null) {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.width('100%');
            Column.padding(Theme.SP_MD);
            Column.backgroundColor(Theme.CARD);
            Column.borderRadius(12);
            Column.border({ width: 1, color: isWrong ? '#FFCDD2' : Theme.DIVIDER });
            Column.margin({ bottom: Theme.SP_MD });
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width('100%');
            Row.margin({ bottom: Theme.SP_SM });
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(isWrong ? '错题' : '考点');
            Text.fontSize(Theme.FS_TINY);
            Text.fontColor(Color.White);
            Text.backgroundColor(isWrong ? Theme.DANGER : Theme.PRIMARY);
            Text.padding({ left: 6, right: 6, top: 2, bottom: 2 });
            Text.borderRadius(6);
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Blank.create();
        }, Blank);
        Blank.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.dueLabel(card));
            Text.fontSize(Theme.FS_TINY);
            Text.fontColor(this.isDue(card) ? Theme.PRIMARY : Theme.TEXT_HINT);
            Text.margin({ right: 8 });
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(card.masteryLabel());
            Text.fontSize(Theme.FS_TINY);
            Text.fontColor(card.mastery >= 3 ? Theme.SUCCESS : Theme.WARNING);
        }, Text);
        Text.pop();
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(card.question);
            Text.fontSize(Theme.FS_BODY);
            Text.fontWeight(FontWeight.Medium);
            Text.fontColor(Theme.TEXT);
            Text.width('100%');
            Text.textAlign(TextAlign.Start);
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.showAnswer[card.id] === true) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create(card.answer);
                        Text.fontSize(Theme.FS_SMALL);
                        Text.fontColor(Theme.TEXT_SECONDARY);
                        Text.width('100%');
                        Text.textAlign(TextAlign.Start);
                        Text.margin({ top: Theme.SP_SM });
                    }, Text);
                    Text.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('来源：' + card.sourceRef);
                        Text.fontSize(Theme.FS_TINY);
                        Text.fontColor(Theme.TEXT_HINT);
                        Text.width('100%');
                        Text.textAlign(TextAlign.Start);
                        Text.margin({ top: 6 });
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
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width('100%');
            Row.margin({ top: Theme.SP_MD });
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Button.createWithLabel(this.showAnswer[card.id] === true ? '收起答案' : '查看答案');
            Button.fontSize(Theme.FS_TINY);
            Button.height(30);
            Button.backgroundColor(Theme.PRIMARY_LIGHT);
            Button.fontColor(Theme.PRIMARY);
            Button.onClick(() => {
                this.showAnswer[card.id] = !(this.showAnswer[card.id] === true);
                this.refreshKey = this.refreshKey + 1;
            });
        }, Button);
        Button.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Blank.create();
        }, Blank);
        Blank.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Button.createWithLabel('需巩固');
            Button.fontSize(Theme.FS_TINY);
            Button.height(30);
            Button.backgroundColor(Theme.WARNING);
            Button.onClick(() => this.markMastery(card, 1));
        }, Button);
        Button.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Blank.create();
            Blank.width(6);
        }, Blank);
        Blank.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Button.createWithLabel('已掌握');
            Button.fontSize(Theme.FS_TINY);
            Button.height(30);
            Button.backgroundColor(Theme.SUCCESS);
            Button.onClick(() => this.markMastery(card, 3));
        }, Button);
        Button.pop();
        Row.pop();
        Column.pop();
    }
    rerender() {
        this.updateDirtyElements();
    }
    public __resetStateVarsOnReuse__Internal(params: Object): void {
    }
}
