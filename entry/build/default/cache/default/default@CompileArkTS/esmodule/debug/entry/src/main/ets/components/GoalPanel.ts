if (!("finalizeConstruction" in ViewPU.prototype)) {
    Reflect.set(ViewPU.prototype, "finalizeConstruction", () => { });
}
interface GoalPanel_Params {
    sessions?: StudySession[];
    activeId?: string;
    dataRev?: number;
    goalItems?: StudyGoal[];
    goalPlans?: StudyPlan[];
    goalShowAdd?: boolean;
    goalTitle?: string;
    goalCourse?: string;
    goalPeriod?: string;
    goalScene?: string;
    goalMinutes?: string;
    goalNote?: string;
    goalBusyId?: string;
    goalResult?: PlanResult;
    goalExpandedId?: string;
}
import { StudyScene, SceneUtil } from "@bundle:com.flownote.learning/entry/ets/model/DataModels";
import type { StudySession } from "@bundle:com.flownote.learning/entry/ets/model/DataModels";
import { Theme } from "@bundle:com.flownote.learning/entry/ets/components/Theme";
import { SectionTitle } from "@bundle:com.flownote.learning/entry/ets/components/CommonComponents";
import { GoalPeriod, GoalStore, emptyPlanResult } from "@bundle:com.flownote.learning/entry/ets/model/GoalStore";
import type { StudyGoal, StudyPlan, PlanResult } from "@bundle:com.flownote.learning/entry/ets/model/GoalStore";
import { GoalPlanService } from "@bundle:com.flownote.learning/entry/ets/model/GoalPlanService";
import { LLMConfigService } from "@bundle:com.flownote.learning/entry/ets/model/LLMConfigService";
import type { LLMConfig } from "@bundle:com.flownote.learning/entry/ets/model/LLMConfigService";
import promptAction from "@ohos:promptAction";
export class GoalPanel extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.__sessions = this.createStorageLink('flownote_sessions', [], "sessions");
        this.__activeId = this.createStorageLink('flownote_active_id', '', "activeId");
        this.__dataRev = this.createStorageLink('flownote_data_rev', 0, "dataRev");
        this.__goalItems = new ObservedPropertyObjectPU([], this, "goalItems");
        this.__goalPlans = new ObservedPropertyObjectPU([], this, "goalPlans");
        this.__goalShowAdd = new ObservedPropertySimplePU(false, this, "goalShowAdd");
        this.__goalTitle = new ObservedPropertySimplePU('', this, "goalTitle");
        this.__goalCourse = new ObservedPropertySimplePU('', this, "goalCourse");
        this.__goalPeriod = new ObservedPropertySimplePU(GoalPeriod.WEEKLY, this, "goalPeriod");
        this.__goalScene = new ObservedPropertySimplePU('all', this, "goalScene");
        this.__goalMinutes = new ObservedPropertySimplePU('120', this, "goalMinutes");
        this.__goalNote = new ObservedPropertySimplePU('', this, "goalNote");
        this.__goalBusyId = new ObservedPropertySimplePU('', this, "goalBusyId");
        this.__goalResult = new ObservedPropertyObjectPU(emptyPlanResult(), this, "goalResult");
        this.__goalExpandedId = new ObservedPropertySimplePU('', this, "goalExpandedId");
        this.setInitiallyProvidedValue(params);
        this.declareWatch("dataRev", this.onDataReset);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: GoalPanel_Params) {
        if (params.goalItems !== undefined) {
            this.goalItems = params.goalItems;
        }
        if (params.goalPlans !== undefined) {
            this.goalPlans = params.goalPlans;
        }
        if (params.goalShowAdd !== undefined) {
            this.goalShowAdd = params.goalShowAdd;
        }
        if (params.goalTitle !== undefined) {
            this.goalTitle = params.goalTitle;
        }
        if (params.goalCourse !== undefined) {
            this.goalCourse = params.goalCourse;
        }
        if (params.goalPeriod !== undefined) {
            this.goalPeriod = params.goalPeriod;
        }
        if (params.goalScene !== undefined) {
            this.goalScene = params.goalScene;
        }
        if (params.goalMinutes !== undefined) {
            this.goalMinutes = params.goalMinutes;
        }
        if (params.goalNote !== undefined) {
            this.goalNote = params.goalNote;
        }
        if (params.goalBusyId !== undefined) {
            this.goalBusyId = params.goalBusyId;
        }
        if (params.goalResult !== undefined) {
            this.goalResult = params.goalResult;
        }
        if (params.goalExpandedId !== undefined) {
            this.goalExpandedId = params.goalExpandedId;
        }
    }
    updateStateVars(params: GoalPanel_Params) {
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
        this.__sessions.purgeDependencyOnElmtId(rmElmtId);
        this.__activeId.purgeDependencyOnElmtId(rmElmtId);
        this.__dataRev.purgeDependencyOnElmtId(rmElmtId);
        this.__goalItems.purgeDependencyOnElmtId(rmElmtId);
        this.__goalPlans.purgeDependencyOnElmtId(rmElmtId);
        this.__goalShowAdd.purgeDependencyOnElmtId(rmElmtId);
        this.__goalTitle.purgeDependencyOnElmtId(rmElmtId);
        this.__goalCourse.purgeDependencyOnElmtId(rmElmtId);
        this.__goalPeriod.purgeDependencyOnElmtId(rmElmtId);
        this.__goalScene.purgeDependencyOnElmtId(rmElmtId);
        this.__goalMinutes.purgeDependencyOnElmtId(rmElmtId);
        this.__goalNote.purgeDependencyOnElmtId(rmElmtId);
        this.__goalBusyId.purgeDependencyOnElmtId(rmElmtId);
        this.__goalResult.purgeDependencyOnElmtId(rmElmtId);
        this.__goalExpandedId.purgeDependencyOnElmtId(rmElmtId);
    }
    aboutToBeDeleted() {
        this.__sessions.aboutToBeDeleted();
        this.__activeId.aboutToBeDeleted();
        this.__dataRev.aboutToBeDeleted();
        this.__goalItems.aboutToBeDeleted();
        this.__goalPlans.aboutToBeDeleted();
        this.__goalShowAdd.aboutToBeDeleted();
        this.__goalTitle.aboutToBeDeleted();
        this.__goalCourse.aboutToBeDeleted();
        this.__goalPeriod.aboutToBeDeleted();
        this.__goalScene.aboutToBeDeleted();
        this.__goalMinutes.aboutToBeDeleted();
        this.__goalNote.aboutToBeDeleted();
        this.__goalBusyId.aboutToBeDeleted();
        this.__goalResult.aboutToBeDeleted();
        this.__goalExpandedId.aboutToBeDeleted();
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
    // 设置页执行清除后自增，触发目标与计划重新读取
    private __dataRev: ObservedPropertyAbstractPU<number>;
    get dataRev() {
        return this.__dataRev.get();
    }
    set dataRev(newValue: number) {
        this.__dataRev.set(newValue);
    }
    private __goalItems: ObservedPropertyObjectPU<StudyGoal[]>;
    get goalItems() {
        return this.__goalItems.get();
    }
    set goalItems(newValue: StudyGoal[]) {
        this.__goalItems.set(newValue);
    }
    private __goalPlans: ObservedPropertyObjectPU<StudyPlan[]>;
    get goalPlans() {
        return this.__goalPlans.get();
    }
    set goalPlans(newValue: StudyPlan[]) {
        this.__goalPlans.set(newValue);
    }
    private __goalShowAdd: ObservedPropertySimplePU<boolean>;
    get goalShowAdd() {
        return this.__goalShowAdd.get();
    }
    set goalShowAdd(newValue: boolean) {
        this.__goalShowAdd.set(newValue);
    }
    private __goalTitle: ObservedPropertySimplePU<string>;
    get goalTitle() {
        return this.__goalTitle.get();
    }
    set goalTitle(newValue: string) {
        this.__goalTitle.set(newValue);
    }
    private __goalCourse: ObservedPropertySimplePU<string>;
    get goalCourse() {
        return this.__goalCourse.get();
    }
    set goalCourse(newValue: string) {
        this.__goalCourse.set(newValue);
    }
    private __goalPeriod: ObservedPropertySimplePU<string>;
    get goalPeriod() {
        return this.__goalPeriod.get();
    }
    set goalPeriod(newValue: string) {
        this.__goalPeriod.set(newValue);
    }
    private __goalScene: ObservedPropertySimplePU<string>;
    get goalScene() {
        return this.__goalScene.get();
    }
    set goalScene(newValue: string) {
        this.__goalScene.set(newValue);
    }
    private __goalMinutes: ObservedPropertySimplePU<string>;
    get goalMinutes() {
        return this.__goalMinutes.get();
    }
    set goalMinutes(newValue: string) {
        this.__goalMinutes.set(newValue);
    }
    private __goalNote: ObservedPropertySimplePU<string>;
    get goalNote() {
        return this.__goalNote.get();
    }
    set goalNote(newValue: string) {
        this.__goalNote.set(newValue);
    }
    private __goalBusyId: ObservedPropertySimplePU<string>;
    get goalBusyId() {
        return this.__goalBusyId.get();
    }
    set goalBusyId(newValue: string) {
        this.__goalBusyId.set(newValue);
    }
    private __goalResult: ObservedPropertyObjectPU<PlanResult>;
    get goalResult() {
        return this.__goalResult.get();
    }
    set goalResult(newValue: PlanResult) {
        this.__goalResult.set(newValue);
    }
    private __goalExpandedId: ObservedPropertySimplePU<string>;
    get goalExpandedId() {
        return this.__goalExpandedId.get();
    }
    set goalExpandedId(newValue: string) {
        this.__goalExpandedId.set(newValue);
    }
    aboutToAppear(): void {
        this.loadGoals();
    }
    // 设置页清除数据后，重新读取目标与计划
    onDataReset(): void {
        this.loadGoals();
    }
    private async loadGoals(): Promise<void> {
        this.goalItems = await GoalStore.goals();
        this.goalPlans = await GoalStore.plans();
    }
    private currentCourse(): string {
        for (const s of this.sessions) {
            if (s.id === this.activeId) {
                return s.course;
            }
        }
        return this.sessions.length > 0 ? this.sessions[0].course : '';
    }
    private async addGoal(): Promise<void> {
        if (this.goalTitle.trim().length === 0) {
            promptAction.showToast({ message: '请填写目标名称', duration: 1800 });
            return;
        }
        let minutes: number = parseInt(this.goalMinutes, 10);
        if (isNaN(minutes) || minutes < 10) {
            minutes = 60;
        }
        if (minutes > 2000) {
            minutes = 2000;
        }
        const goal: StudyGoal = {
            id: 'goal-' + Date.now().toString(),
            title: this.goalTitle.trim(),
            course: this.goalCourse.trim().length > 0 ? this.goalCourse.trim() : this.currentCourse(),
            scene: this.goalScene,
            period: this.goalPeriod,
            minutesPerPeriod: minutes,
            note: this.goalNote.trim(),
            createdAt: Date.now(),
            done: false
        };
        await GoalStore.addGoal(goal);
        this.goalTitle = '';
        this.goalCourse = '';
        this.goalNote = '';
        this.goalShowAdd = false;
        await this.loadGoals();
        promptAction.showToast({ message: '目标已保存', duration: 1800 });
    }
    private async toggleDone(goal: StudyGoal): Promise<void> {
        const updated: StudyGoal = {
            id: goal.id, title: goal.title, course: goal.course, scene: goal.scene,
            period: goal.period, minutesPerPeriod: goal.minutesPerPeriod,
            note: goal.note, createdAt: goal.createdAt, done: !goal.done
        };
        await GoalStore.updateGoal(updated);
        await this.loadGoals();
    }
    private async removeGoal(id: string): Promise<void> {
        await GoalStore.removeGoal(id);
        await this.loadGoals();
    }
    // 【需求 3 主流程】按画像生成计划
    private async generate(goal: StudyGoal): Promise<void> {
        if (this.goalBusyId.length > 0) {
            return;
        }
        this.goalBusyId = goal.id;
        this.goalResult = emptyPlanResult();
        promptAction.showToast({ message: '正在结合画像生成计划…', duration: 1500 });
        try {
            const config: LLMConfig = await LLMConfigService.load();
            const result: PlanResult = await GoalPlanService.generate(goal, this.sessions, config);
            this.goalResult = result;
            await this.loadGoals();
            this.goalExpandedId = goal.id;
        }
        catch (error) {
            const failed: PlanResult = emptyPlanResult();
            failed.error = '生成失败，请重试';
            this.goalResult = failed;
        }
        finally {
            this.goalBusyId = '';
        }
    }
    private plansOf(goalId: string): StudyPlan[] {
        const result: StudyPlan[] = [];
        for (const p of this.goalPlans) {
            if (p.goalId === goalId) {
                result.push(p);
            }
        }
        result.sort((a: StudyPlan, b: StudyPlan) => b.generatedAt - a.generatedAt);
        return result;
    }
    private dateText(ts: number): string {
        if (ts <= 0) {
            return '';
        }
        const d: Date = new Date(ts);
        const pad = (n: number): string => (n < 10 ? '0' + n.toString() : n.toString());
        return (d.getMonth() + 1).toString() + '/' + d.getDate().toString() + ' ' +
            pad(d.getHours()) + ':' + pad(d.getMinutes());
    }
    initialRender() {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.width('100%');
        }, Column);
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new SectionTitle(this, {
                        title: '定期目标与学习计划',
                        subtitle: '设定周期目标 · 大模型按画像生成 · 区分课堂内与课下'
                    }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/GoalPanel.ets", line: 154, col: 7 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {
                            title: '定期目标与学习计划',
                            subtitle: '设定周期目标 · 大模型按画像生成 · 区分课堂内与课下'
                        };
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {
                        title: '定期目标与学习计划',
                        subtitle: '设定周期目标 · 大模型按画像生成 · 区分课堂内与课下'
                    });
                }
            }, { name: "SectionTitle" });
        }
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width('100%');
            Row.margin({ bottom: Theme.SP_SM });
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('我的目标（' + this.goalItems.length.toString() + '）');
            Text.fontSize(Theme.FS_BODY);
            Text.fontWeight(FontWeight.Medium);
            Text.fontColor(Theme.TEXT);
            Text.layoutWeight(1);
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('+ 新目标');
            Text.fontSize(Theme.FS_SMALL);
            Text.fontColor(Theme.PRIMARY);
            Text.onClick(() => { this.goalShowAdd = !this.goalShowAdd; });
        }, Text);
        Text.pop();
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.goalShowAdd) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Column.create();
                        Column.width('100%');
                        Column.padding(Theme.SP_MD);
                        Column.backgroundColor(Theme.CARD);
                        Column.borderRadius(10);
                        Column.border({ width: 1, color: Theme.DIVIDER });
                        Column.margin({ bottom: Theme.SP_MD });
                    }, Column);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        TextInput.create({ placeholder: '目标，例如：掌握定积分的应用', text: this.goalTitle });
                        TextInput.width('100%');
                        TextInput.height(40);
                        TextInput.fontSize(Theme.FS_SMALL);
                        TextInput.backgroundColor(Theme.BG);
                        TextInput.borderRadius(8);
                        TextInput.onChange((v: string) => { this.goalTitle = v; });
                    }, TextInput);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        TextInput.create({ placeholder: '科目（留空用当前会话课程）', text: this.goalCourse });
                        TextInput.width('100%');
                        TextInput.height(40);
                        TextInput.fontSize(Theme.FS_SMALL);
                        TextInput.backgroundColor(Theme.BG);
                        TextInput.borderRadius(8);
                        TextInput.margin({ top: 6 });
                        TextInput.onChange((v: string) => { this.goalCourse = v; });
                    }, TextInput);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('周期');
                        Text.fontSize(Theme.FS_TINY);
                        Text.fontColor(Theme.TEXT_HINT);
                        Text.width('100%');
                        Text.margin({ top: 8 });
                    }, Text);
                    Text.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Row.create();
                        Row.width('100%');
                        Row.margin({ top: 4 });
                    }, Row);
                    this.periodChip.bind(this)('每天', GoalPeriod.DAILY);
                    this.periodChip.bind(this)('每周', GoalPeriod.WEEKLY);
                    this.periodChip.bind(this)('每月', GoalPeriod.MONTHLY);
                    Row.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('场景（需求 4）');
                        Text.fontSize(Theme.FS_TINY);
                        Text.fontColor(Theme.TEXT_HINT);
                        Text.width('100%');
                        Text.margin({ top: 8 });
                    }, Text);
                    Text.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Row.create();
                        Row.width('100%');
                        Row.margin({ top: 4 });
                    }, Row);
                    this.sceneChip.bind(this)('不限', 'all');
                    this.sceneChip.bind(this)('课堂', StudyScene.IN_CLASS);
                    this.sceneChip.bind(this)('课下', StudyScene.AFTER_CLASS);
                    Row.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        TextInput.create({ placeholder: '每周期可投入分钟数', text: this.goalMinutes });
                        TextInput.width('100%');
                        TextInput.height(40);
                        TextInput.fontSize(Theme.FS_SMALL);
                        TextInput.backgroundColor(Theme.BG);
                        TextInput.borderRadius(8);
                        TextInput.margin({ top: 8 });
                        TextInput.onChange((v: string) => { this.goalMinutes = v; });
                    }, TextInput);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        TextInput.create({ placeholder: '补充要求（可选）', text: this.goalNote });
                        TextInput.width('100%');
                        TextInput.height(40);
                        TextInput.fontSize(Theme.FS_SMALL);
                        TextInput.backgroundColor(Theme.BG);
                        TextInput.borderRadius(8);
                        TextInput.margin({ top: 6 });
                        TextInput.onChange((v: string) => { this.goalNote = v; });
                    }, TextInput);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Button.createWithLabel('保存目标');
                        Button.width('100%');
                        Button.height(38);
                        Button.fontSize(Theme.FS_SMALL);
                        Button.backgroundColor(Theme.PRIMARY);
                        Button.margin({ top: Theme.SP_SM });
                        Button.onClick(() => { this.addGoal(); });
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
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.goalItems.length === 0) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('还没有目标。新增一个周期目标后，可让云端结合画像生成个性化学习计划。');
                        Text.fontSize(Theme.FS_SMALL);
                        Text.fontColor(Theme.TEXT_HINT);
                        Text.width('100%');
                        Text.margin({ bottom: Theme.SP_MD });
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
            ForEach.create();
            const forEachItemGenFunction = _item => {
                const goal = _item;
                this.observeComponentCreation2((elmtId, isInitialRender) => {
                    Column.create();
                    Column.width('100%');
                    Column.padding(Theme.SP_MD);
                    Column.backgroundColor(Theme.CARD);
                    Column.borderRadius(10);
                    Column.border({ width: 1, color: Theme.DIVIDER });
                    Column.margin({ bottom: Theme.SP_SM });
                }, Column);
                this.observeComponentCreation2((elmtId, isInitialRender) => {
                    Row.create();
                    Row.width('100%');
                }, Row);
                this.observeComponentCreation2((elmtId, isInitialRender) => {
                    Text.create(goal.done ? '✓ ' : '');
                    Text.fontSize(Theme.FS_SMALL);
                    Text.fontColor(Theme.SUCCESS);
                }, Text);
                Text.pop();
                this.observeComponentCreation2((elmtId, isInitialRender) => {
                    Text.create(goal.title);
                    Text.fontSize(Theme.FS_BODY);
                    Text.fontColor(Theme.TEXT);
                    Text.fontWeight(FontWeight.Medium);
                    Text.layoutWeight(1);
                    Text.maxLines(1);
                    Text.textOverflow({ overflow: TextOverflow.Ellipsis });
                }, Text);
                Text.pop();
                Row.pop();
                this.observeComponentCreation2((elmtId, isInitialRender) => {
                    Text.create(GoalPeriod.label(goal.period) + ' · ' + goal.course + ' · ' +
                        (goal.scene === 'all' ? '课堂内+课下' : SceneUtil.label(goal.scene)) +
                        ' · 每周期 ' + goal.minutesPerPeriod.toString() + ' 分钟');
                    Text.fontSize(Theme.FS_TINY);
                    Text.fontColor(Theme.TEXT_SECONDARY);
                    Text.width('100%');
                    Text.margin({ top: 4 });
                }, Text);
                Text.pop();
                this.observeComponentCreation2((elmtId, isInitialRender) => {
                    If.create();
                    if (goal.note.length > 0) {
                        this.ifElseBranchUpdateFunction(0, () => {
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Text.create('备注：' + goal.note);
                                Text.fontSize(Theme.FS_TINY);
                                Text.fontColor(Theme.TEXT_HINT);
                                Text.width('100%');
                                Text.margin({ top: 2 });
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
                    Row.margin({ top: Theme.SP_SM });
                }, Row);
                this.observeComponentCreation2((elmtId, isInitialRender) => {
                    Button.createWithLabel(this.goalBusyId === goal.id ? '生成中…' : '按画像生成计划');
                    Button.fontSize(Theme.FS_TINY);
                    Button.height(32);
                    Button.layoutWeight(1);
                    Button.backgroundColor(this.goalBusyId === goal.id ? Theme.TEXT_HINT : Theme.PRIMARY);
                    Button.enabled(this.goalBusyId.length === 0);
                    Button.onClick(() => { this.generate(goal); });
                }, Button);
                Button.pop();
                this.observeComponentCreation2((elmtId, isInitialRender) => {
                    Blank.create();
                    Blank.width(6);
                }, Blank);
                Blank.pop();
                this.observeComponentCreation2((elmtId, isInitialRender) => {
                    Button.createWithLabel(goal.done ? '标记未完成' : '标记完成');
                    Button.fontSize(Theme.FS_TINY);
                    Button.height(32);
                    Button.layoutWeight(1);
                    Button.backgroundColor(Theme.CARD);
                    Button.fontColor(Theme.SUCCESS);
                    Button.border({ width: 1, color: Theme.SUCCESS });
                    Button.onClick(() => { this.toggleDone(goal); });
                }, Button);
                Button.pop();
                this.observeComponentCreation2((elmtId, isInitialRender) => {
                    Blank.create();
                    Blank.width(6);
                }, Blank);
                Blank.pop();
                this.observeComponentCreation2((elmtId, isInitialRender) => {
                    Button.createWithLabel('删除');
                    Button.fontSize(Theme.FS_TINY);
                    Button.height(32);
                    Button.layoutWeight(1);
                    Button.backgroundColor(Theme.CARD);
                    Button.fontColor(Theme.DANGER);
                    Button.border({ width: 1, color: Theme.DANGER });
                    Button.onClick(() => { this.removeGoal(goal.id); });
                }, Button);
                Button.pop();
                Row.pop();
                this.observeComponentCreation2((elmtId, isInitialRender) => {
                    If.create();
                    // 历史计划（可回看）
                    if (this.goalExpandedId === goal.id) {
                        this.ifElseBranchUpdateFunction(0, () => {
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Column.create();
                                Column.width('100%');
                                Column.margin({ top: Theme.SP_SM });
                            }, Column);
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                If.create();
                                if (this.goalResult.error.length > 0) {
                                    this.ifElseBranchUpdateFunction(0, () => {
                                        this.observeComponentCreation2((elmtId, isInitialRender) => {
                                            Text.create(this.goalResult.error);
                                            Text.fontSize(Theme.FS_TINY);
                                            Text.fontColor(Theme.DANGER);
                                            Text.width('100%');
                                            Text.margin({ bottom: 6 });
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
                                ForEach.create();
                                const forEachItemGenFunction = _item => {
                                    const p = _item;
                                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                                        Column.create();
                                        Column.width('100%');
                                        Column.padding(Theme.SP_MD);
                                        Column.backgroundColor(Theme.BG);
                                        Column.borderRadius(8);
                                        Column.margin({ top: 6 });
                                    }, Column);
                                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                                        Row.create();
                                        Row.width('100%');
                                    }, Row);
                                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                                        Text.create(p.degraded ? '端侧模板 · 降级' : '云端生成 · AI 计划');
                                        Text.fontSize(Theme.FS_TINY);
                                        Text.fontColor(p.degraded ? Theme.WARNING : Theme.PRIMARY);
                                        Text.fontWeight(FontWeight.Bold);
                                        Text.layoutWeight(1);
                                    }, Text);
                                    Text.pop();
                                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                                        Text.create(this.dateText(p.generatedAt));
                                        Text.fontSize(Theme.FS_TINY);
                                        Text.fontColor(Theme.TEXT_HINT);
                                    }, Text);
                                    Text.pop();
                                    Row.pop();
                                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                                        Text.create(p.content);
                                        Text.fontSize(Theme.FS_SMALL);
                                        Text.fontColor(Theme.TEXT);
                                        Text.width('100%');
                                        Text.margin({ top: 6 });
                                    }, Text);
                                    Text.pop();
                                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                                        Text.create(p.citation);
                                        Text.fontSize(Theme.FS_TINY);
                                        Text.fontColor(Theme.ACCENT);
                                        Text.width('100%');
                                        Text.margin({ top: 6 });
                                    }, Text);
                                    Text.pop();
                                    Column.pop();
                                };
                                this.forEachUpdateFunction(elmtId, this.plansOf(goal.id), forEachItemGenFunction, (p: StudyPlan) => p.id, false, false);
                            }, ForEach);
                            ForEach.pop();
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                If.create();
                                if (this.plansOf(goal.id).length === 0) {
                                    this.ifElseBranchUpdateFunction(0, () => {
                                        this.observeComponentCreation2((elmtId, isInitialRender) => {
                                            Text.create('暂无计划，点上方按钮生成。');
                                            Text.fontSize(Theme.FS_TINY);
                                            Text.fontColor(Theme.TEXT_HINT);
                                            Text.width('100%');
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
                            Column.pop();
                        });
                    }
                    else if (this.plansOf(goal.id).length > 0) {
                        this.ifElseBranchUpdateFunction(1, () => {
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Text.create('已有 ' + this.plansOf(goal.id).length.toString() + ' 份计划，点击标题查看');
                                Text.fontSize(Theme.FS_TINY);
                                Text.fontColor(Theme.PRIMARY);
                                Text.width('100%');
                                Text.margin({ top: 6 });
                                Text.onClick(() => { this.goalExpandedId = goal.id; });
                            }, Text);
                            Text.pop();
                        });
                    }
                    else {
                        this.ifElseBranchUpdateFunction(2, () => {
                        });
                    }
                }, If);
                If.pop();
                Column.pop();
            };
            this.forEachUpdateFunction(elmtId, this.goalItems, forEachItemGenFunction, (goal: StudyGoal) => goal.id, false, false);
        }, ForEach);
        ForEach.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('提示：计划由你自行配置的云端 API 生成，读取的是保存在本机的用户画像；' +
                '未配置或失败时降级为端侧模板，界面会如实标注。');
            Text.fontSize(Theme.FS_TINY);
            Text.fontColor(Theme.TEXT_HINT);
            Text.width('100%');
            Text.margin({ top: Theme.SP_SM, bottom: Theme.SP_LG });
        }, Text);
        Text.pop();
        Column.pop();
    }
    periodChip(label: string, value: string, parent = null) {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(label);
            Text.fontSize(Theme.FS_TINY);
            Text.fontColor(this.goalPeriod === value ? Color.White : Theme.TEXT_SECONDARY);
            Text.backgroundColor(this.goalPeriod === value ? Theme.PRIMARY : Theme.BG);
            Text.padding({ left: 12, right: 12, top: 5, bottom: 5 });
            Text.borderRadius(12);
            Text.margin({ right: 8 });
            Text.onClick(() => { this.goalPeriod = value; });
        }, Text);
        Text.pop();
    }
    sceneChip(label: string, value: string, parent = null) {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(label);
            Text.fontSize(Theme.FS_TINY);
            Text.fontColor(this.goalScene === value ? Color.White : Theme.TEXT_SECONDARY);
            Text.backgroundColor(this.goalScene === value ? Theme.PRIMARY : Theme.BG);
            Text.padding({ left: 12, right: 12, top: 5, bottom: 5 });
            Text.borderRadius(12);
            Text.margin({ right: 8 });
            Text.onClick(() => { this.goalScene = value; });
        }, Text);
        Text.pop();
    }
    rerender() {
        this.updateDirtyElements();
    }
    public __resetStateVarsOnReuse__Internal(params: Object): void {
    }
}
