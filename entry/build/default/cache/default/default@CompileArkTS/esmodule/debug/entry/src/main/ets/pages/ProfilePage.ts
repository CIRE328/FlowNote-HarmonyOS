if (!("finalizeConstruction" in ViewPU.prototype)) {
    Reflect.set(ViewPU.prototype, "finalizeConstruction", () => { });
}
interface ProfilePage_Params {
    sessions?: StudySession[];
    activeId?: string;
    dataRev?: number;
    profile?: LearnerProfile;
    dimIndex?: number;
    selectedSlice?: number;
    refreshKey?: number;
    question?: string;
    answer?: string;
    answerCitation?: string;
    answerSkills?: string;
    answerError?: string;
    answering?: boolean;
    feedbackText?: string;
    lastDims?: string[];
    useSkills?: boolean;
    snapshotInfo?: SnapshotInfo;
}
import type { StudySession } from '../model/DataModels';
import { Theme } from "@bundle:com.flownote.learning/entry/ets/components/Theme";
import { SectionTitle } from "@bundle:com.flownote.learning/entry/ets/components/CommonComponents";
import { PieChart } from "@bundle:com.flownote.learning/entry/ets/components/PieChart";
import { ProfileSnapshotStore } from "@bundle:com.flownote.learning/entry/ets/model/ProfileSnapshotStore";
import type { SnapshotInfo } from "@bundle:com.flownote.learning/entry/ets/model/ProfileSnapshotStore";
import { LearnerProfileStore } from "@bundle:com.flownote.learning/entry/ets/model/LearnerProfile";
import type { LearnerProfile, ProfileDimension, ProfileSlice } from "@bundle:com.flownote.learning/entry/ets/model/LearnerProfile";
import { PromptBuilder } from "@bundle:com.flownote.learning/entry/ets/model/PromptBuilder";
import type { PromptBundle } from "@bundle:com.flownote.learning/entry/ets/model/PromptBuilder";
import { LLMConfigService } from "@bundle:com.flownote.learning/entry/ets/model/LLMConfigService";
import type { LLMConfig } from "@bundle:com.flownote.learning/entry/ets/model/LLMConfigService";
import { CloudLLMService } from "@bundle:com.flownote.learning/entry/ets/model/CloudLLMService";
import type { LLMResult } from "@bundle:com.flownote.learning/entry/ets/model/CloudLLMService";
import { SkillOrchestrator } from "@bundle:com.flownote.learning/entry/ets/model/SkillOrchestrator";
import type { SkillContext, SkillRunResult } from '../model/EdgeSkill';
import promptAction from "@ohos:promptAction";
export class ProfilePage extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.__sessions = this.createStorageLink('flownote_sessions', [], "sessions");
        this.__activeId = this.createStorageLink('flownote_active_id', '', "activeId");
        this.__dataRev = this.createStorageLink('flownote_data_rev', 0, "dataRev");
        this.__profile = new ObservedPropertyObjectPU(ProfilePage.emptyProfile(), this, "profile");
        this.__dimIndex = new ObservedPropertySimplePU(0, this, "dimIndex");
        this.__selectedSlice = new ObservedPropertySimplePU(-1, this, "selectedSlice");
        this.__refreshKey = new ObservedPropertySimplePU(0, this, "refreshKey");
        this.__question = new ObservedPropertySimplePU('', this, "question");
        this.__answer = new ObservedPropertySimplePU('', this, "answer");
        this.__answerCitation = new ObservedPropertySimplePU('', this, "answerCitation");
        this.__answerSkills = new ObservedPropertySimplePU('', this, "answerSkills");
        this.__answerError = new ObservedPropertySimplePU('', this, "answerError");
        this.__answering = new ObservedPropertySimplePU(false, this, "answering");
        this.__feedbackText = new ObservedPropertySimplePU('', this, "feedbackText");
        this.__lastDims = new ObservedPropertyObjectPU([], this, "lastDims");
        this.__useSkills = new ObservedPropertySimplePU(true, this, "useSkills");
        this.__snapshotInfo = new ObservedPropertyObjectPU({
            exists: false, generatedAt: 0, signature: '', compactLength: 0
        }, this, "snapshotInfo");
        this.setInitiallyProvidedValue(params);
        this.declareWatch("dataRev", this.onDataReset);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: ProfilePage_Params) {
        if (params.profile !== undefined) {
            this.profile = params.profile;
        }
        if (params.dimIndex !== undefined) {
            this.dimIndex = params.dimIndex;
        }
        if (params.selectedSlice !== undefined) {
            this.selectedSlice = params.selectedSlice;
        }
        if (params.refreshKey !== undefined) {
            this.refreshKey = params.refreshKey;
        }
        if (params.question !== undefined) {
            this.question = params.question;
        }
        if (params.answer !== undefined) {
            this.answer = params.answer;
        }
        if (params.answerCitation !== undefined) {
            this.answerCitation = params.answerCitation;
        }
        if (params.answerSkills !== undefined) {
            this.answerSkills = params.answerSkills;
        }
        if (params.answerError !== undefined) {
            this.answerError = params.answerError;
        }
        if (params.answering !== undefined) {
            this.answering = params.answering;
        }
        if (params.feedbackText !== undefined) {
            this.feedbackText = params.feedbackText;
        }
        if (params.lastDims !== undefined) {
            this.lastDims = params.lastDims;
        }
        if (params.useSkills !== undefined) {
            this.useSkills = params.useSkills;
        }
        if (params.snapshotInfo !== undefined) {
            this.snapshotInfo = params.snapshotInfo;
        }
    }
    updateStateVars(params: ProfilePage_Params) {
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
        this.__sessions.purgeDependencyOnElmtId(rmElmtId);
        this.__activeId.purgeDependencyOnElmtId(rmElmtId);
        this.__dataRev.purgeDependencyOnElmtId(rmElmtId);
        this.__profile.purgeDependencyOnElmtId(rmElmtId);
        this.__dimIndex.purgeDependencyOnElmtId(rmElmtId);
        this.__selectedSlice.purgeDependencyOnElmtId(rmElmtId);
        this.__refreshKey.purgeDependencyOnElmtId(rmElmtId);
        this.__question.purgeDependencyOnElmtId(rmElmtId);
        this.__answer.purgeDependencyOnElmtId(rmElmtId);
        this.__answerCitation.purgeDependencyOnElmtId(rmElmtId);
        this.__answerSkills.purgeDependencyOnElmtId(rmElmtId);
        this.__answerError.purgeDependencyOnElmtId(rmElmtId);
        this.__answering.purgeDependencyOnElmtId(rmElmtId);
        this.__feedbackText.purgeDependencyOnElmtId(rmElmtId);
        this.__lastDims.purgeDependencyOnElmtId(rmElmtId);
        this.__useSkills.purgeDependencyOnElmtId(rmElmtId);
        this.__snapshotInfo.purgeDependencyOnElmtId(rmElmtId);
    }
    aboutToBeDeleted() {
        this.__sessions.aboutToBeDeleted();
        this.__activeId.aboutToBeDeleted();
        this.__dataRev.aboutToBeDeleted();
        this.__profile.aboutToBeDeleted();
        this.__dimIndex.aboutToBeDeleted();
        this.__selectedSlice.aboutToBeDeleted();
        this.__refreshKey.aboutToBeDeleted();
        this.__question.aboutToBeDeleted();
        this.__answer.aboutToBeDeleted();
        this.__answerCitation.aboutToBeDeleted();
        this.__answerSkills.aboutToBeDeleted();
        this.__answerError.aboutToBeDeleted();
        this.__answering.aboutToBeDeleted();
        this.__feedbackText.aboutToBeDeleted();
        this.__lastDims.aboutToBeDeleted();
        this.__useSkills.aboutToBeDeleted();
        this.__snapshotInfo.aboutToBeDeleted();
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
    // 设置页执行清除后自增，触发画像按最新数据重算
    private __dataRev: ObservedPropertyAbstractPU<number>;
    get dataRev() {
        return this.__dataRev.get();
    }
    set dataRev(newValue: number) {
        this.__dataRev.set(newValue);
    }
    private __profile: ObservedPropertyObjectPU<LearnerProfile>;
    get profile() {
        return this.__profile.get();
    }
    set profile(newValue: LearnerProfile) {
        this.__profile.set(newValue);
    }
    private __dimIndex: ObservedPropertySimplePU<number>;
    get dimIndex() {
        return this.__dimIndex.get();
    }
    set dimIndex(newValue: number) {
        this.__dimIndex.set(newValue);
    }
    private __selectedSlice: ObservedPropertySimplePU<number>;
    get selectedSlice() {
        return this.__selectedSlice.get();
    }
    set selectedSlice(newValue: number) {
        this.__selectedSlice.set(newValue);
    }
    private __refreshKey: ObservedPropertySimplePU<number>;
    get refreshKey() {
        return this.__refreshKey.get();
    }
    set refreshKey(newValue: number) {
        this.__refreshKey.set(newValue);
    }
    private __question: ObservedPropertySimplePU<string>;
    get question() {
        return this.__question.get();
    }
    set question(newValue: string) {
        this.__question.set(newValue);
    }
    private __answer: ObservedPropertySimplePU<string>;
    get answer() {
        return this.__answer.get();
    }
    set answer(newValue: string) {
        this.__answer.set(newValue);
    }
    private __answerCitation: ObservedPropertySimplePU<string>;
    get answerCitation() {
        return this.__answerCitation.get();
    }
    set answerCitation(newValue: string) {
        this.__answerCitation.set(newValue);
    }
    private __answerSkills: ObservedPropertySimplePU<string>;
    get answerSkills() {
        return this.__answerSkills.get();
    }
    set answerSkills(newValue: string) {
        this.__answerSkills.set(newValue);
    }
    private __answerError: ObservedPropertySimplePU<string>;
    get answerError() {
        return this.__answerError.get();
    }
    set answerError(newValue: string) {
        this.__answerError.set(newValue);
    }
    private __answering: ObservedPropertySimplePU<boolean>;
    get answering() {
        return this.__answering.get();
    }
    set answering(newValue: boolean) {
        this.__answering.set(newValue);
    }
    private __feedbackText: ObservedPropertySimplePU<string>;
    get feedbackText() {
        return this.__feedbackText.get();
    }
    set feedbackText(newValue: string) {
        this.__feedbackText.set(newValue);
    }
    private __lastDims: ObservedPropertyObjectPU<string[]>;
    get lastDims() {
        return this.__lastDims.get();
    }
    set lastDims(newValue: string[]) {
        this.__lastDims.set(newValue);
    }
    private __useSkills: ObservedPropertySimplePU<boolean>;
    get useSkills() {
        return this.__useSkills.get();
    }
    set useSkills(newValue: boolean) {
        this.__useSkills.set(newValue);
    }
    // 需求 1：画像快照状态（是否命中本机缓存、生成时间、紧凑上下文长度）
    private __snapshotInfo: ObservedPropertyObjectPU<SnapshotInfo>;
    get snapshotInfo() {
        return this.__snapshotInfo.get();
    }
    set snapshotInfo(newValue: SnapshotInfo) {
        this.__snapshotInfo.set(newValue);
    }
    static emptyProfile(): LearnerProfile {
        return {
            generatedAt: 0,
            sessionCount: 0,
            noteCount: 0,
            dimensions: [],
            varkOverride: '',
            feedback: {},
            sampleEnough: false,
            summary: '正在生成画像…',
            confirmedNoteCount: 0,
            materialCount: 0,
            compact: ''
        };
    }
    aboutToAppear(): void {
        this.reload();
    }
    // 设置页清除数据后，按剩余数据重新统计画像
    onDataReset(): void {
        this.reload();
    }
    // 需求 1：读取本地画像快照；数据变化时自动重算并落盘
    private async reload(): Promise<void> {
        const p: LearnerProfile = await ProfileSnapshotStore.resolve(this.sessions);
        this.profile = p;
        this.snapshotInfo = await ProfileSnapshotStore.info();
        this.selectedSlice = -1;
        this.refreshKey = this.refreshKey + 1;
    }
    // 用户主动「刷新画像」：强制重算并落盘
    private async forceRefresh(): Promise<void> {
        const p: LearnerProfile = await ProfileSnapshotStore.refresh(this.sessions);
        this.profile = p;
        this.snapshotInfo = await ProfileSnapshotStore.info();
        this.selectedSlice = -1;
        this.refreshKey = this.refreshKey + 1;
        promptAction.showToast({ message: '画像已重新统计并保存到本机', duration: 1800 });
    }
    private currentDim(): ProfileDimension | null {
        if (this.dimIndex < 0 || this.dimIndex >= this.profile.dimensions.length) {
            return null;
        }
        return this.profile.dimensions[this.dimIndex];
    }
    private currentSlices(): ProfileSlice[] {
        const dim: ProfileDimension | null = this.currentDim();
        return dim === null ? [] : dim.slices;
    }
    private sliceTotal(): number {
        let total: number = 0;
        for (const s of this.currentSlices()) {
            total += s.count;
        }
        return total;
    }
    private async setDim(index: number): Promise<void> {
        this.dimIndex = index;
        this.selectedSlice = -1;
        this.refreshKey = this.refreshKey + 1;
    }
    // 用户校准 VARK（推断值可修正）
    private async calibrate(vark: string): Promise<void> {
        await LearnerProfileStore.saveOverrideWithVersion(vark);
        await this.reload();
        promptAction.showToast({ message: '已校准学习偏向：' + vark, duration: 1800 });
    }
    private async resetProfile(): Promise<void> {
        await LearnerProfileStore.reset();
        await this.reload();
        promptAction.showToast({ message: '已重置画像校准与反馈', duration: 1800 });
    }
    // 学习规划问答：PromptBuilder 注入画像 → 云端生成；可选走 SkillOrchestrator 让云端调用端侧技能
    private async ask(): Promise<void> {
        const q: string = this.question.trim();
        if (q.length === 0) {
            promptAction.showToast({ message: '请输入你的学习规划问题', duration: 1800 });
            return;
        }
        if (this.answering) {
            return;
        }
        this.answering = true;
        this.answer = '';
        this.answerError = '';
        this.answerCitation = '';
        this.answerSkills = '';
        this.feedbackText = '';
        try {
            const config: LLMConfig = await LLMConfigService.load();
            // 需求 1：每次调用前都读取本地画像快照（签名变化会自动重算）
            const profile: LearnerProfile = await ProfileSnapshotStore.resolve(this.sessions);
            this.profile = profile;
            const bundle: PromptBundle = PromptBuilder.plan(q, profile);
            this.lastDims = bundle.usedDimensions;
            this.answerCitation = bundle.citation;
            if (this.useSkills) {
                const ctx: SkillContext = { sessions: this.sessions, activeId: this.activeId };
                const run: SkillRunResult = await SkillOrchestrator.run(PromptBuilder.planSystem(profile, bundle.usedDimensions), q, config, ctx);
                if (run.ok) {
                    this.answer = run.answer;
                    this.answerSkills = run.calledSkills.length > 0
                        ? '本次调用端侧技能：' + run.calledSkills.join('、') +
                            (run.degraded ? '（部分降级）' : '')
                        : (run.degraded ? '模型未调用端侧技能，已降级为纯文本回答' : '本次未调用端侧技能');
                }
                else {
                    this.answerError = run.error;
                }
            }
            else {
                const result: LLMResult = await CloudLLMService.chat(bundle.messages, config);
                if (result.ok) {
                    this.answer = result.content;
                    this.answerSkills = '本次未启用端侧技能编排';
                }
                else {
                    this.answerError = result.error;
                }
            }
        }
        catch (error) {
            this.answerError = '请求异常，请稍后重试';
        }
        finally {
            this.answering = false;
        }
    }
    // 有用/无用反馈 → 回流校准被引用的画像维度权重
    private async giveFeedback(useful: boolean): Promise<void> {
        for (const key of this.lastDims) {
            await LearnerProfileStore.recordFeedback(key, useful);
        }
        this.feedbackText = useful ? '已记录：该建议有用，相关维度权重上调' :
            '已记录：该建议无用，相关维度权重下调';
        await this.reload();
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
                        title: '学习者画像',
                        subtitle: '端侧统计生成 · 可解释 · 可校准 · 驱动个性化规划'
                    }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/pages/ProfilePage.ets", line: 201, col: 9 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {
                            title: '学习者画像',
                            subtitle: '端侧统计生成 · 可解释 · 可校准 · 驱动个性化规划'
                        };
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {
                        title: '学习者画像',
                        subtitle: '端侧统计生成 · 可解释 · 可校准 · 驱动个性化规划'
                    });
                }
            }, { name: "SectionTitle" });
        }
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // ===== 概览卡 =====
            Column.create();
            // ===== 概览卡 =====
            Column.width('100%');
            // ===== 概览卡 =====
            Column.padding(Theme.SP_MD);
            // ===== 概览卡 =====
            Column.backgroundColor(Theme.PRIMARY_LIGHT);
            // ===== 概览卡 =====
            Column.borderRadius(12);
            // ===== 概览卡 =====
            Column.margin({ bottom: Theme.SP_LG });
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width('100%');
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('画像摘要');
            Text.fontSize(Theme.FS_TINY);
            Text.fontColor(Theme.PRIMARY);
            Text.fontWeight(FontWeight.Bold);
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Blank.create();
        }, Blank);
        Blank.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.profile.noteCount.toString() + ' 条笔记');
            Text.fontSize(Theme.FS_TINY);
            Text.fontColor(Theme.TEXT_HINT);
        }, Text);
        Text.pop();
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.profile.summary);
            Text.fontSize(Theme.FS_SMALL);
            Text.fontColor(Theme.TEXT);
            Text.width('100%');
            Text.margin({ top: 6 });
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('数据来源：仅统计「已确认入库」的记录与上传资料，VARK 为推断值。非云端生成。');
            Text.fontSize(Theme.FS_TINY);
            Text.fontColor(Theme.TEXT_HINT);
            Text.width('100%');
            Text.margin({ top: 6 });
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.snapshotInfo.exists) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('画像快照已保存在本机 · 紧凑上下文 ' +
                            this.snapshotInfo.compactLength.toString() + ' 字 · 每次调用直接读取，无需重传原始笔记');
                        Text.fontSize(Theme.FS_TINY);
                        Text.fontColor(Theme.SUCCESS);
                        Text.width('100%');
                        Text.margin({ top: 4 });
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
            if (!this.profile.sampleEnough) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('样本不足 3 条（已确认记录 + 资料），画像与建议可能不稳定；请先在笔记页确认记录或上传资料。');
                        Text.fontSize(Theme.FS_TINY);
                        Text.fontColor(Theme.WARNING);
                        Text.width('100%');
                        Text.margin({ top: 4 });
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
            Button.createWithLabel('刷新画像');
            Button.fontSize(Theme.FS_TINY);
            Button.height(30);
            Button.layoutWeight(1);
            Button.backgroundColor(Theme.PRIMARY_LIGHT);
            Button.fontColor(Theme.PRIMARY);
            Button.onClick(() => { this.forceRefresh(); });
        }, Button);
        Button.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Blank.create();
            Blank.width(8);
        }, Blank);
        Blank.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Button.createWithLabel('重置校准');
            Button.fontSize(Theme.FS_TINY);
            Button.height(30);
            Button.layoutWeight(1);
            Button.backgroundColor(Theme.CARD);
            Button.fontColor(Theme.DANGER);
            Button.border({ width: 1, color: Theme.DANGER });
            Button.onClick(() => { this.resetProfile(); });
        }, Button);
        Button.pop();
        Row.pop();
        // ===== 概览卡 =====
        Column.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // ===== 维度切换 =====
            Text.create('画像维度（点击查看来源）');
            // ===== 维度切换 =====
            Text.fontSize(Theme.FS_BODY);
            // ===== 维度切换 =====
            Text.fontWeight(FontWeight.Medium);
            // ===== 维度切换 =====
            Text.fontColor(Theme.TEXT);
            // ===== 维度切换 =====
            Text.width('100%');
            // ===== 维度切换 =====
            Text.margin({ bottom: Theme.SP_SM });
        }, Text);
        // ===== 维度切换 =====
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Flex.create({ wrap: FlexWrap.Wrap });
            Flex.width('100%');
            Flex.margin({ bottom: Theme.SP_MD });
        }, Flex);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            ForEach.create();
            const forEachItemGenFunction = (_item, index: number) => {
                const dim = _item;
                this.observeComponentCreation2((elmtId, isInitialRender) => {
                    Text.create(dim.label);
                    Text.fontSize(Theme.FS_TINY);
                    Text.fontColor(this.dimIndex === index ? Color.White : Theme.PRIMARY);
                    Text.backgroundColor(this.dimIndex === index ? Theme.PRIMARY : Theme.PRIMARY_LIGHT);
                    Text.padding({ left: 10, right: 10, top: 6, bottom: 6 });
                    Text.borderRadius(14);
                    Text.margin({ right: 8, bottom: 8 });
                    Text.onClick(() => { this.setDim(index); });
                }, Text);
                Text.pop();
            };
            this.forEachUpdateFunction(elmtId, this.profile.dimensions, forEachItemGenFunction, (dim: ProfileDimension) => dim.key, true, false);
        }, ForEach);
        ForEach.pop();
        Flex.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            // ===== 饼图 =====
            if (this.currentDim() !== null) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Column.create();
                        Column.width('100%');
                        Column.padding(Theme.SP_MD);
                        Column.backgroundColor(Theme.CARD);
                        Column.borderRadius(12);
                        Column.border({ width: 1, color: Theme.DIVIDER });
                        Column.margin({ bottom: Theme.SP_MD });
                    }, Column);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Row.create();
                        Row.width('100%');
                        Row.margin({ bottom: Theme.SP_SM });
                    }, Row);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create(this.currentDim()!.label);
                        Text.fontSize(Theme.FS_BODY);
                        Text.fontWeight(FontWeight.Bold);
                        Text.fontColor(Theme.TEXT);
                    }, Text);
                    Text.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Blank.create();
                    }, Blank);
                    Blank.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        If.create();
                        if (this.currentDim()!.inferred) {
                            this.ifElseBranchUpdateFunction(0, () => {
                                this.observeComponentCreation2((elmtId, isInitialRender) => {
                                    Text.create('推断值 · 可校准');
                                    Text.fontSize(Theme.FS_TINY);
                                    Text.fontColor(Theme.WARNING);
                                }, Text);
                                Text.pop();
                            });
                        }
                        else {
                            this.ifElseBranchUpdateFunction(1, () => {
                                this.observeComponentCreation2((elmtId, isInitialRender) => {
                                    Text.create('直接统计');
                                    Text.fontSize(Theme.FS_TINY);
                                    Text.fontColor(Theme.SUCCESS);
                                }, Text);
                                Text.pop();
                            });
                        }
                    }, If);
                    If.pop();
                    Row.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        If.create();
                        if (this.currentSlices().length > 0) {
                            this.ifElseBranchUpdateFunction(0, () => {
                                {
                                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                                        if (isInitialRender) {
                                            let componentCall = new PieChart(this, {
                                                slices: this.currentSlices(),
                                                centerLabel: this.sliceTotal().toString(),
                                                refreshKey: this.refreshKey,
                                                onSliceTap: (index: number) => {
                                                    this.selectedSlice = index;
                                                }
                                            }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/pages/ProfilePage.ets", line: 316, col: 15 });
                                            ViewPU.create(componentCall);
                                            let paramsLambda = () => {
                                                return {
                                                    slices: this.currentSlices(),
                                                    centerLabel: this.sliceTotal().toString(),
                                                    refreshKey: this.refreshKey,
                                                    onSliceTap: (index: number) => {
                                                        this.selectedSlice = index;
                                                    }
                                                };
                                            };
                                            componentCall.paramsGenerator_ = paramsLambda;
                                        }
                                        else {
                                            this.updateStateVarsOfChildByElmtId(elmtId, {
                                                slices: this.currentSlices(),
                                                centerLabel: this.sliceTotal().toString(),
                                                refreshKey: this.refreshKey
                                            });
                                        }
                                    }, { name: "PieChart" });
                                }
                            });
                        }
                        else {
                            this.ifElseBranchUpdateFunction(1, () => {
                                this.observeComponentCreation2((elmtId, isInitialRender) => {
                                    Text.create('该维度暂无数据');
                                    Text.fontSize(Theme.FS_SMALL);
                                    Text.fontColor(Theme.TEXT_HINT);
                                    Text.width('100%');
                                    Text.textAlign(TextAlign.Center);
                                    Text.margin({ top: 40, bottom: 40 });
                                }, Text);
                                Text.pop();
                            });
                        }
                    }, If);
                    If.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        If.create();
                        // 点击扇区 -> 显示该切片来源
                        if (this.selectedSlice >= 0 && this.selectedSlice < this.currentSlices().length) {
                            this.ifElseBranchUpdateFunction(0, () => {
                                this.observeComponentCreation2((elmtId, isInitialRender) => {
                                    Column.create();
                                    Column.width('100%');
                                    Column.padding(Theme.SP_MD);
                                    Column.backgroundColor(Theme.ACCENT_LIGHT);
                                    Column.borderRadius(10);
                                    Column.margin({ top: Theme.SP_MD });
                                }, Column);
                                this.observeComponentCreation2((elmtId, isInitialRender) => {
                                    Text.create('来源明细');
                                    Text.fontSize(Theme.FS_TINY);
                                    Text.fontColor(Theme.ACCENT);
                                    Text.fontWeight(FontWeight.Bold);
                                    Text.width('100%');
                                }, Text);
                                Text.pop();
                                this.observeComponentCreation2((elmtId, isInitialRender) => {
                                    Text.create(this.currentSlices()[this.selectedSlice].label + '：' +
                                        this.currentSlices()[this.selectedSlice].count.toString() + ' 条，占 ' +
                                        Math.round(this.currentSlices()[this.selectedSlice].ratio * 100).toString() + '%');
                                    Text.fontSize(Theme.FS_SMALL);
                                    Text.fontColor(Theme.TEXT);
                                    Text.width('100%');
                                    Text.margin({ top: 4 });
                                }, Text);
                                Text.pop();
                                this.observeComponentCreation2((elmtId, isInitialRender) => {
                                    Text.create('口径：' + this.currentDim()!.evidence);
                                    Text.fontSize(Theme.FS_TINY);
                                    Text.fontColor(Theme.TEXT_SECONDARY);
                                    Text.width('100%');
                                    Text.margin({ top: 4 });
                                }, Text);
                                Text.pop();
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
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        // 口径说明（数据诚实）
                        Column.create();
                        // 口径说明（数据诚实）
                        Column.width('100%');
                        // 口径说明（数据诚实）
                        Column.padding(Theme.SP_MD);
                        // 口径说明（数据诚实）
                        Column.backgroundColor(Theme.BG);
                        // 口径说明（数据诚实）
                        Column.borderRadius(8);
                        // 口径说明（数据诚实）
                        Column.margin({ bottom: Theme.SP_LG });
                    }, Column);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('数据口径 · ' + this.currentDim()!.label);
                        Text.fontSize(Theme.FS_TINY);
                        Text.fontColor(Theme.TEXT_SECONDARY);
                        Text.fontWeight(FontWeight.Bold);
                        Text.width('100%');
                    }, Text);
                    Text.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create(this.currentDim()!.evidence);
                        Text.fontSize(Theme.FS_TINY);
                        Text.fontColor(Theme.TEXT_HINT);
                        Text.width('100%');
                        Text.margin({ top: 4 });
                    }, Text);
                    Text.pop();
                    // 口径说明（数据诚实）
                    Column.pop();
                });
            }
            // ===== VARK 校准（用户可控）=====
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                });
            }
        }, If);
        If.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // ===== VARK 校准（用户可控）=====
            Column.create();
            // ===== VARK 校准（用户可控）=====
            Column.width('100%');
            // ===== VARK 校准（用户可控）=====
            Column.padding(Theme.SP_MD);
            // ===== VARK 校准（用户可控）=====
            Column.backgroundColor(Theme.CARD);
            // ===== VARK 校准（用户可控）=====
            Column.borderRadius(12);
            // ===== VARK 校准（用户可控）=====
            Column.border({ width: 1, color: Theme.DIVIDER });
            // ===== VARK 校准（用户可控）=====
            Column.margin({ bottom: Theme.SP_LG });
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('校准学习偏向');
            Text.fontSize(Theme.FS_BODY);
            Text.fontWeight(FontWeight.Medium);
            Text.fontColor(Theme.TEXT);
            Text.width('100%');
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('VARK 由记录方式推断，可能与真实偏好不符，可手动修正；校准只影响排序与注入，不改动原始证据。');
            Text.fontSize(Theme.FS_TINY);
            Text.fontColor(Theme.TEXT_HINT);
            Text.width('100%');
            Text.margin({ top: 4, bottom: Theme.SP_SM });
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width('100%');
        }, Row);
        this.calibrateButton.bind(this)('听觉型 A', 'A');
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Blank.create();
            Blank.width(6);
        }, Blank);
        Blank.pop();
        this.calibrateButton.bind(this)('视觉型 V', 'V');
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Blank.create();
            Blank.width(6);
        }, Blank);
        Blank.pop();
        this.calibrateButton.bind(this)('读写型 R', 'R');
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('当前：' + (this.profile.varkOverride.length > 0
                ? '已校准为 ' + this.profile.varkOverride : '跟随推断值'));
            Text.fontSize(Theme.FS_TINY);
            Text.fontColor(Theme.PRIMARY);
            Text.width('100%');
            Text.margin({ top: Theme.SP_SM });
        }, Text);
        Text.pop();
        // ===== VARK 校准（用户可控）=====
        Column.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Divider.create();
            Divider.color(Theme.DIVIDER);
            Divider.margin({ bottom: Theme.SP_LG });
        }, Divider);
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new 
                    // ===== 学习规划问答 =====
                    SectionTitle(this, {
                        title: '学习规划问答',
                        subtitle: '云端生成 · 依据上方画像 · 回答标注引用维度'
                    }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/pages/ProfilePage.ets", line: 425, col: 9 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {
                            title: '学习规划问答',
                            subtitle: '云端生成 · 依据上方画像 · 回答标注引用维度'
                        };
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {
                        title: '学习规划问答',
                        subtitle: '云端生成 · 依据上方画像 · 回答标注引用维度'
                    });
                }
            }, { name: "SectionTitle" });
        }
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width('100%');
            Row.margin({ bottom: Theme.SP_MD });
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.alignItems(HorizontalAlign.Start);
            Column.layoutWeight(1);
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('启用端侧技能辅助');
            Text.fontSize(Theme.FS_SMALL);
            Text.fontColor(Theme.TEXT);
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('允许云端决定调用端侧 OCR / 分词 / 统计等技能');
            Text.fontSize(Theme.FS_TINY);
            Text.fontColor(Theme.TEXT_HINT);
            Text.margin({ top: 2 });
        }, Text);
        Text.pop();
        Column.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Toggle.create({ type: ToggleType.Switch, isOn: this.useSkills });
            Toggle.onChange((isOn: boolean) => { this.useSkills = isOn; });
        }, Toggle);
        Toggle.pop();
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            TextInput.create({ placeholder: '例如：我该怎么安排本周复习？/ 我适合用什么方式学这门课？', text: this.question });
            TextInput.width('100%');
            TextInput.height(44);
            TextInput.fontSize(Theme.FS_BODY);
            TextInput.backgroundColor(Theme.CARD);
            TextInput.borderRadius(8);
            TextInput.onChange((value: string) => { this.question = value; });
            TextInput.margin({ bottom: Theme.SP_SM });
        }, TextInput);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Button.createWithLabel(this.answering ? '生成中…' : '生成规划建议');
            Button.width('100%');
            Button.height(42);
            Button.fontSize(Theme.FS_BODY);
            Button.backgroundColor(this.answering ? Theme.TEXT_HINT : Theme.PRIMARY);
            Button.enabled(!this.answering);
            Button.onClick(() => { this.ask(); });
            Button.margin({ bottom: Theme.SP_MD });
        }, Button);
        Button.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.answerCitation.length > 0) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create(this.answerCitation);
                        Text.fontSize(Theme.FS_TINY);
                        Text.fontColor(Theme.ACCENT);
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
            If.create();
            if (this.answerError.length > 0) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Column.create();
                        Column.width('100%');
                        Column.padding(Theme.SP_MD);
                        Column.backgroundColor('#FFEBEE');
                        Column.borderRadius(10);
                        Column.margin({ bottom: Theme.SP_MD });
                    }, Column);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('云端生成失败');
                        Text.fontSize(Theme.FS_TINY);
                        Text.fontColor(Theme.DANGER);
                        Text.fontWeight(FontWeight.Bold);
                        Text.width('100%');
                    }, Text);
                    Text.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create(this.answerError);
                        Text.fontSize(Theme.FS_SMALL);
                        Text.fontColor(Theme.DANGER);
                        Text.width('100%');
                        Text.margin({ top: 4 });
                    }, Text);
                    Text.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('请到左上角菜单「大模型」检查配置，或关闭技能辅助后重试。');
                        Text.fontSize(Theme.FS_TINY);
                        Text.fontColor(Theme.TEXT_HINT);
                        Text.width('100%');
                        Text.margin({ top: 4 });
                    }, Text);
                    Text.pop();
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
            if (this.answer.length > 0) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Column.create();
                        Column.width('100%');
                        Column.padding(Theme.SP_MD);
                        Column.backgroundColor(Theme.CARD);
                        Column.borderRadius(12);
                        Column.border({ width: 1, color: Theme.DIVIDER });
                        Column.margin({ bottom: Theme.SP_MD });
                    }, Column);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Row.create();
                        Row.width('100%');
                    }, Row);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('云端生成 · AI 建议');
                        Text.fontSize(Theme.FS_TINY);
                        Text.fontColor(Theme.PRIMARY);
                        Text.fontWeight(FontWeight.Bold);
                    }, Text);
                    Text.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Blank.create();
                    }, Blank);
                    Blank.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('非端侧推理');
                        Text.fontSize(Theme.FS_TINY);
                        Text.fontColor(Theme.TEXT_HINT);
                    }, Text);
                    Text.pop();
                    Row.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create(this.answer);
                        Text.fontSize(Theme.FS_SMALL);
                        Text.fontColor(Theme.TEXT);
                        Text.width('100%');
                        Text.margin({ top: 8 });
                    }, Text);
                    Text.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        If.create();
                        if (this.answerSkills.length > 0) {
                            this.ifElseBranchUpdateFunction(0, () => {
                                this.observeComponentCreation2((elmtId, isInitialRender) => {
                                    Text.create(this.answerSkills);
                                    Text.fontSize(Theme.FS_TINY);
                                    Text.fontColor(Theme.ACCENT);
                                    Text.width('100%');
                                    Text.margin({ top: 8 });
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
                        Button.createWithLabel('有用');
                        Button.fontSize(Theme.FS_TINY);
                        Button.height(30);
                        Button.layoutWeight(1);
                        Button.backgroundColor(Theme.SUCCESS);
                        Button.onClick(() => { this.giveFeedback(true); });
                    }, Button);
                    Button.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Blank.create();
                        Blank.width(8);
                    }, Blank);
                    Blank.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Button.createWithLabel('无用');
                        Button.fontSize(Theme.FS_TINY);
                        Button.height(30);
                        Button.layoutWeight(1);
                        Button.backgroundColor(Theme.CARD);
                        Button.fontColor(Theme.TEXT_SECONDARY);
                        Button.border({ width: 1, color: Theme.DIVIDER });
                        Button.onClick(() => { this.giveFeedback(false); });
                    }, Button);
                    Button.pop();
                    Row.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        If.create();
                        if (this.feedbackText.length > 0) {
                            this.ifElseBranchUpdateFunction(0, () => {
                                this.observeComponentCreation2((elmtId, isInitialRender) => {
                                    Text.create(this.feedbackText);
                                    Text.fontSize(Theme.FS_TINY);
                                    Text.fontColor(Theme.SUCCESS);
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
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                });
            }
        }, If);
        If.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('提示：回答由你自行配置的云端 API 生成；画像仅以聚合形式注入，原始笔记不会随问答上传。');
            Text.fontSize(Theme.FS_TINY);
            Text.fontColor(Theme.TEXT_HINT);
            Text.width('100%');
            Text.margin({ bottom: Theme.SP_XL });
        }, Text);
        Text.pop();
        Column.pop();
        Scroll.pop();
    }
    calibrateButton(label: string, value: string, parent = null) {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Button.createWithLabel(label);
            Button.fontSize(Theme.FS_TINY);
            Button.height(32);
            Button.layoutWeight(1);
            Button.backgroundColor(this.profile.varkOverride === value ? Theme.PRIMARY : Theme.CARD);
            Button.fontColor(this.profile.varkOverride === value ? Color.White : Theme.TEXT_SECONDARY);
            Button.border({ width: 1, color: this.profile.varkOverride === value ? Theme.PRIMARY : Theme.DIVIDER });
            Button.onClick(() => { this.calibrate(value); });
        }, Button);
        Button.pop();
    }
    rerender() {
        this.updateDirtyElements();
    }
    public __resetStateVarsOnReuse__Internal(params: Object): void {
    }
}
