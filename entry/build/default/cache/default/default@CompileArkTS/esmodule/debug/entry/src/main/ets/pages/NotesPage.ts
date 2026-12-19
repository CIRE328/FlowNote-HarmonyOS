if (!("finalizeConstruction" in ViewPU.prototype)) {
    Reflect.set(ViewPU.prototype, "finalizeConstruction", () => { });
}
interface NotesPage_Params {
    sessions?: StudySession[];
    activeId?: string;
    confirmedIds?: string[];
    correctionTarget?: string;
    correctionText?: string;
    showCorrection?: boolean;
    previewUri?: string;
    showDoubt?: boolean;
    doubtResult?: DoubtResult;
    doubtBusy?: boolean;
    confirmBusy?: boolean;
    bilingualOnly?: boolean;
    pendingScroll?: number;
    dataRev?: number;
    onGoLibrary?: () => void;
    tts?: TtsReader;
    scroller?: Scroller;
}
import { StudySession, NoteSource, VerifyState, SceneUtil } from "@bundle:com.flownote.learning/entry/ets/model/DataModels";
import type { NoteItem } from "@bundle:com.flownote.learning/entry/ets/model/DataModels";
import { AIService } from "@bundle:com.flownote.learning/entry/ets/model/AIService";
import { StorageService } from "@bundle:com.flownote.learning/entry/ets/model/StorageService";
import { ConfirmedNoteStore } from "@bundle:com.flownote.learning/entry/ets/model/ConfirmedNoteStore";
import { ProfileSnapshotStore } from "@bundle:com.flownote.learning/entry/ets/model/ProfileSnapshotStore";
import { TtsReader } from "@bundle:com.flownote.learning/entry/ets/model/AICapabilityService";
import { LLMConfigService } from "@bundle:com.flownote.learning/entry/ets/model/LLMConfigService";
import type { LLMConfig } from "@bundle:com.flownote.learning/entry/ets/model/LLMConfigService";
import { DoubtDiscoveryService } from "@bundle:com.flownote.learning/entry/ets/model/DoubtDiscoveryService";
import type { DoubtItem, DoubtResult } from "@bundle:com.flownote.learning/entry/ets/model/DoubtDiscoveryService";
import { Theme } from "@bundle:com.flownote.learning/entry/ets/components/Theme";
import { SectionTitle, NoteCard } from "@bundle:com.flownote.learning/entry/ets/components/CommonComponents";
import { DoubtPanel } from "@bundle:com.flownote.learning/entry/ets/components/DoubtPanel";
import promptAction from "@ohos:promptAction";
export class NotesPage extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.__sessions = this.createStorageLink('flownote_sessions', [], "sessions");
        this.__activeId = this.createStorageLink('flownote_active_id', '', "activeId");
        this.__confirmedIds = new ObservedPropertyObjectPU([], this, "confirmedIds");
        this.__correctionTarget = new ObservedPropertySimplePU('', this, "correctionTarget");
        this.__correctionText = new ObservedPropertySimplePU('', this, "correctionText");
        this.__showCorrection = new ObservedPropertySimplePU(false, this, "showCorrection");
        this.__previewUri = new ObservedPropertySimplePU('', this, "previewUri");
        this.__showDoubt = new ObservedPropertySimplePU(false, this, "showDoubt");
        this.__doubtResult = new ObservedPropertyObjectPU({
            ok: false, items: [], source: '', citation: '', usedDimensions: [],
            degraded: false, error: ''
        }, this, "doubtResult");
        this.__doubtBusy = new ObservedPropertySimplePU(false, this, "doubtBusy");
        this.__confirmBusy = new ObservedPropertySimplePU(false, this, "confirmBusy");
        this.__bilingualOnly = new ObservedPropertySimplePU(false, this, "bilingualOnly");
        this.__pendingScroll = this.createStorageLink('flownote_pending_scroll', 0, "pendingScroll");
        this.__dataRev = this.createStorageLink('flownote_data_rev', 0, "dataRev");
        this.onGoLibrary = undefined;
        this.tts = new TtsReader();
        this.scroller = new Scroller();
        this.setInitiallyProvidedValue(params);
        this.declareWatch("pendingScroll", this.onPendingScroll);
        this.declareWatch("dataRev", this.onDataReset);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: NotesPage_Params) {
        if (params.confirmedIds !== undefined) {
            this.confirmedIds = params.confirmedIds;
        }
        if (params.correctionTarget !== undefined) {
            this.correctionTarget = params.correctionTarget;
        }
        if (params.correctionText !== undefined) {
            this.correctionText = params.correctionText;
        }
        if (params.showCorrection !== undefined) {
            this.showCorrection = params.showCorrection;
        }
        if (params.previewUri !== undefined) {
            this.previewUri = params.previewUri;
        }
        if (params.showDoubt !== undefined) {
            this.showDoubt = params.showDoubt;
        }
        if (params.doubtResult !== undefined) {
            this.doubtResult = params.doubtResult;
        }
        if (params.doubtBusy !== undefined) {
            this.doubtBusy = params.doubtBusy;
        }
        if (params.confirmBusy !== undefined) {
            this.confirmBusy = params.confirmBusy;
        }
        if (params.bilingualOnly !== undefined) {
            this.bilingualOnly = params.bilingualOnly;
        }
        if (params.onGoLibrary !== undefined) {
            this.onGoLibrary = params.onGoLibrary;
        }
        if (params.tts !== undefined) {
            this.tts = params.tts;
        }
        if (params.scroller !== undefined) {
            this.scroller = params.scroller;
        }
    }
    updateStateVars(params: NotesPage_Params) {
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
        this.__sessions.purgeDependencyOnElmtId(rmElmtId);
        this.__activeId.purgeDependencyOnElmtId(rmElmtId);
        this.__confirmedIds.purgeDependencyOnElmtId(rmElmtId);
        this.__correctionTarget.purgeDependencyOnElmtId(rmElmtId);
        this.__correctionText.purgeDependencyOnElmtId(rmElmtId);
        this.__showCorrection.purgeDependencyOnElmtId(rmElmtId);
        this.__previewUri.purgeDependencyOnElmtId(rmElmtId);
        this.__showDoubt.purgeDependencyOnElmtId(rmElmtId);
        this.__doubtResult.purgeDependencyOnElmtId(rmElmtId);
        this.__doubtBusy.purgeDependencyOnElmtId(rmElmtId);
        this.__confirmBusy.purgeDependencyOnElmtId(rmElmtId);
        this.__bilingualOnly.purgeDependencyOnElmtId(rmElmtId);
        this.__pendingScroll.purgeDependencyOnElmtId(rmElmtId);
        this.__dataRev.purgeDependencyOnElmtId(rmElmtId);
    }
    aboutToBeDeleted() {
        this.__sessions.aboutToBeDeleted();
        this.__activeId.aboutToBeDeleted();
        this.__confirmedIds.aboutToBeDeleted();
        this.__correctionTarget.aboutToBeDeleted();
        this.__correctionText.aboutToBeDeleted();
        this.__showCorrection.aboutToBeDeleted();
        this.__previewUri.aboutToBeDeleted();
        this.__showDoubt.aboutToBeDeleted();
        this.__doubtResult.aboutToBeDeleted();
        this.__doubtBusy.aboutToBeDeleted();
        this.__confirmBusy.aboutToBeDeleted();
        this.__bilingualOnly.aboutToBeDeleted();
        this.__pendingScroll.aboutToBeDeleted();
        this.__dataRev.aboutToBeDeleted();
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
    private __confirmedIds: ObservedPropertyObjectPU<string[]>;
    get confirmedIds() {
        return this.__confirmedIds.get();
    }
    set confirmedIds(newValue: string[]) {
        this.__confirmedIds.set(newValue);
    }
    private __correctionTarget: ObservedPropertySimplePU<string>;
    get correctionTarget() {
        return this.__correctionTarget.get();
    }
    set correctionTarget(newValue: string) {
        this.__correctionTarget.set(newValue);
    }
    private __correctionText: ObservedPropertySimplePU<string>;
    get correctionText() {
        return this.__correctionText.get();
    }
    set correctionText(newValue: string) {
        this.__correctionText.set(newValue);
    }
    private __showCorrection: ObservedPropertySimplePU<boolean>;
    get showCorrection() {
        return this.__showCorrection.get();
    }
    set showCorrection(newValue: boolean) {
        this.__showCorrection.set(newValue);
    }
    private __previewUri: ObservedPropertySimplePU<string>;
    get previewUri() {
        return this.__previewUri.get();
    }
    set previewUri(newValue: string) {
        this.__previewUri.set(newValue);
    }
    private __showDoubt: ObservedPropertySimplePU<boolean>;
    get showDoubt() {
        return this.__showDoubt.get();
    }
    set showDoubt(newValue: boolean) {
        this.__showDoubt.set(newValue);
    }
    private __doubtResult: ObservedPropertyObjectPU<DoubtResult>;
    get doubtResult() {
        return this.__doubtResult.get();
    }
    set doubtResult(newValue: DoubtResult) {
        this.__doubtResult.set(newValue);
    }
    private __doubtBusy: ObservedPropertySimplePU<boolean>;
    get doubtBusy() {
        return this.__doubtBusy.get();
    }
    set doubtBusy(newValue: boolean) {
        this.__doubtBusy.set(newValue);
    }
    private __confirmBusy: ObservedPropertySimplePU<boolean>;
    get confirmBusy() {
        return this.__confirmBusy.get();
    }
    set confirmBusy(newValue: boolean) {
        this.__confirmBusy.set(newValue);
    }
    private __bilingualOnly: ObservedPropertySimplePU<boolean>; // 原文-译文对照阅读模式
    get bilingualOnly() {
        return this.__bilingualOnly.get();
    }
    set bilingualOnly(newValue: boolean) {
        this.__bilingualOnly.set(newValue);
    }
    // 接力恢复时下发的目标滚动位置，变化后自动滚动
    private __pendingScroll: ObservedPropertyAbstractPU<number>;
    get pendingScroll() {
        return this.__pendingScroll.get();
    }
    set pendingScroll(newValue: number) {
        this.__pendingScroll.set(newValue);
    }
    // 设置页执行清除后自增，用于重新读取已确认入库记录
    private __dataRev: ObservedPropertyAbstractPU<number>;
    get dataRev() {
        return this.__dataRev.get();
    }
    set dataRev(newValue: number) {
        this.__dataRev.set(newValue);
    }
    private onGoLibrary?: () => void; // 跳到「资料」页（需求 2 入口）
    private tts: TtsReader;
    private scroller: Scroller;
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
            await ConfirmedNoteStore.put(note, session.id, session.course, session.scene, session.createdAt);
            this.sessions = [...this.sessions];
            await StorageService.saveSessions(this.sessions);
            await this.loadConfirmed();
            // 画像数据源变化 → 重算并落盘，下次云端调用读取的就是更新后的画像
            await ProfileSnapshotStore.refresh(this.sessions);
            promptAction.showToast({ message: '已确认并入库，画像已更新', duration: 2000 });
        }
        catch (error) {
            promptAction.showToast({ message: '入库失败，请重试', duration: 2000 });
        }
        finally {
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
                await ConfirmedNoteStore.put(note, session.id, session.course, session.scene, session.createdAt);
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
        }
        catch (error) {
            promptAction.showToast({ message: '疑点分析失败，请重试', duration: 2000 });
        }
        finally {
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
    initialRender() {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Stack.create();
            Stack.width('100%');
            Stack.height('100%');
        }, Stack);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Scroll.create(this.scroller);
            Scroll.width('100%');
            Scroll.height('100%');
            Scroll.backgroundColor(Theme.BG);
            Scroll.onScroll((xOffset: number, yOffset: number) => {
                AppStorage.setOrCreate('flownote_notes_offset', yOffset);
            });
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
                        title: '结构化笔记',
                        subtitle: '逐条确认或修正 · 确认后入库并参与用户画像'
                    }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/pages/NotesPage.ets", line: 248, col: 11 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {
                            title: '结构化笔记',
                            subtitle: '逐条确认或修正 · 确认后入库并参与用户画像'
                        };
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {
                        title: '结构化笔记',
                        subtitle: '逐条确认或修正 · 确认后入库并参与用户画像'
                    });
                }
            }, { name: "SectionTitle" });
        }
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            // 会话切换条：多会话测试集必须能切到指定会话逐条确认。
            // 此前 activeId 只在首次启动 / 接力恢复时设置，sessions[0] 之外的记录无法入库。
            if (this.sessions.length > 1) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Scroll.create();
                        Scroll.scrollable(ScrollDirection.Horizontal);
                        Scroll.width('100%');
                        Scroll.margin({ bottom: Theme.SP_MD });
                    }, Scroll);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Row.create();
                    }, Row);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        ForEach.create();
                        const forEachItemGenFunction = _item => {
                            const s = _item;
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Button.createWithLabel(s.title.substring(s.title.indexOf('】') + 1));
                                Button.fontSize(Theme.FS_TINY);
                                Button.height(30);
                                Button.backgroundColor(s.id === this.activeId ? Theme.PRIMARY : Theme.CARD);
                                Button.fontColor(s.id === this.activeId ? Color.White : Theme.TEXT_SECONDARY);
                                Button.border({ width: 1, color: s.id === this.activeId ? Theme.PRIMARY : Theme.DIVIDER });
                                Button.margin({ right: 6 });
                                Button.onClick(() => { this.activeId = s.id; });
                            }, Button);
                            Button.pop();
                        };
                        this.forEachUpdateFunction(elmtId, this.sessions, forEachItemGenFunction, (s: StudySession) => s.id, false, false);
                    }, ForEach);
                    ForEach.pop();
                    Row.pop();
                    Scroll.pop();
                });
            }
            // 需求 2 入口 + 入库概览
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                });
            }
        }, If);
        If.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 需求 2 入口 + 入库概览
            Row.create();
            // 需求 2 入口 + 入库概览
            Row.width('100%');
            // 需求 2 入口 + 入库概览
            Row.padding(Theme.SP_MD);
            // 需求 2 入口 + 入库概览
            Row.backgroundColor(Theme.CARD);
            // 需求 2 入口 + 入库概览
            Row.borderRadius(10);
            // 需求 2 入口 + 入库概览
            Row.border({ width: 1, color: Theme.DIVIDER });
            // 需求 2 入口 + 入库概览
            Row.margin({ bottom: Theme.SP_LG });
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.alignItems(HorizontalAlign.Start);
            Column.layoutWeight(1);
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('本节已入库 ' + this.confirmedInSession().toString() + ' / ' +
                this.currentSession().noteCount().toString() + ' 条');
            Text.fontSize(Theme.FS_SMALL);
            Text.fontColor(Theme.TEXT);
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('场景：' + SceneUtil.label(this.currentSession().scene) +
                '（可在采集页切换）');
            Text.fontSize(Theme.FS_TINY);
            Text.fontColor(Theme.TEXT_HINT);
            Text.margin({ top: 2 });
        }, Text);
        Text.pop();
        Column.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Button.createWithLabel('资料整理 →');
            Button.fontSize(Theme.FS_TINY);
            Button.height(32);
            Button.backgroundColor(Theme.PRIMARY_LIGHT);
            Button.fontColor(Theme.PRIMARY);
            Button.onClick(() => { if (this.onGoLibrary) {
                this.onGoLibrary();
            } });
        }, Button);
        Button.pop();
        // 需求 2 入口 + 入库概览
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('只有「已入库」的记录会参与画像统计；未确认、待确认的记录不会影响画像。' +
                '点「结合画像找疑点」可由云端提出疑点，采纳后回流校准画像。');
            Text.fontSize(Theme.FS_TINY);
            Text.fontColor(Theme.TEXT_SECONDARY);
            Text.width('100%');
            Text.margin({ bottom: Theme.SP_MD });
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 跨语言：原文-译文对照阅读模式
            Row.create();
            // 跨语言：原文-译文对照阅读模式
            Row.width('100%');
            // 跨语言：原文-译文对照阅读模式
            Row.padding(Theme.SP_MD);
            // 跨语言：原文-译文对照阅读模式
            Row.backgroundColor(Theme.CARD);
            // 跨语言：原文-译文对照阅读模式
            Row.borderRadius(10);
            // 跨语言：原文-译文对照阅读模式
            Row.border({ width: 1, color: Theme.DIVIDER });
            // 跨语言：原文-译文对照阅读模式
            Row.margin({ bottom: Theme.SP_MD });
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.alignItems(HorizontalAlign.Start);
            Column.layoutWeight(1);
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('原文-译文对照阅读');
            Text.fontSize(Theme.FS_SMALL);
            Text.fontColor(Theme.TEXT);
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('将译文与对应原文并排对照（共 ' + this.bilingualNotes().length.toString() + ' 组）');
            Text.fontSize(Theme.FS_TINY);
            Text.fontColor(Theme.TEXT_HINT);
            Text.margin({ top: 2 });
        }, Text);
        Text.pop();
        Column.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Toggle.create({ type: ToggleType.Switch, isOn: this.bilingualOnly });
            Toggle.onChange((isOn: boolean) => { this.bilingualOnly = isOn; });
        }, Toggle);
        Toggle.pop();
        // 跨语言：原文-译文对照阅读模式
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.bilingualOnly) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        If.create();
                        if (this.bilingualNotes().length === 0) {
                            this.ifElseBranchUpdateFunction(0, () => {
                                this.observeComponentCreation2((elmtId, isInitialRender) => {
                                    Text.create('当前会话暂无译文笔记。可在「采集」页开启「采集后翻译」，或导入外文文档后开启翻译生成对照笔记。');
                                    Text.fontSize(Theme.FS_SMALL);
                                    Text.fontColor(Theme.TEXT_HINT);
                                    Text.width('100%');
                                    Text.margin({ top: Theme.SP_MD, bottom: Theme.SP_MD });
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
                        const forEachItemGenFunction = (_item, index: number) => {
                            const note = _item;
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
                                Text.create('对照 #' + (index + 1).toString() + ' · ' + SceneUtil.label(this.currentSession().scene));
                                Text.fontSize(Theme.FS_TINY);
                                Text.fontColor(Theme.PRIMARY);
                                Text.fontWeight(FontWeight.Medium);
                            }, Text);
                            Text.pop();
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Blank.create();
                            }, Blank);
                            Blank.pop();
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Text.create(note.verifyLabel());
                                Text.fontSize(Theme.FS_TINY);
                                Text.fontColor(Theme.WARNING);
                            }, Text);
                            Text.pop();
                            Row.pop();
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Row.create();
                                Row.width('100%');
                                Row.alignItems(VerticalAlign.Top);
                            }, Row);
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Column.create();
                                Column.layoutWeight(1);
                                Column.alignItems(HorizontalAlign.Start);
                                Column.padding(Theme.SP_SM);
                                Column.backgroundColor(Theme.BG);
                                Column.borderRadius(8);
                            }, Column);
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Text.create('原文');
                                Text.fontSize(Theme.FS_TINY);
                                Text.fontColor(Theme.TEXT_HINT);
                            }, Text);
                            Text.pop();
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Text.create(note.originalText);
                                Text.fontSize(Theme.FS_SMALL);
                                Text.fontColor(Theme.TEXT);
                                Text.width('100%');
                                Text.margin({ top: 4 });
                            }, Text);
                            Text.pop();
                            Column.pop();
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Blank.create();
                                Blank.width(8);
                            }, Blank);
                            Blank.pop();
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Column.create();
                                Column.layoutWeight(1);
                                Column.alignItems(HorizontalAlign.Start);
                                Column.padding(Theme.SP_SM);
                                Column.backgroundColor(Theme.PRIMARY_LIGHT);
                                Column.borderRadius(8);
                            }, Column);
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Text.create('译文（云端生成 · 待核对）');
                                Text.fontSize(Theme.FS_TINY);
                                Text.fontColor(Theme.TEXT_HINT);
                            }, Text);
                            Text.pop();
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Text.create(note.text);
                                Text.fontSize(Theme.FS_SMALL);
                                Text.fontColor(Theme.TEXT);
                                Text.width('100%');
                                Text.margin({ top: 4 });
                            }, Text);
                            Text.pop();
                            Column.pop();
                            Row.pop();
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Row.create();
                                Row.width('100%');
                                Row.margin({ top: Theme.SP_SM });
                            }, Row);
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Text.create('来源：' + note.sourceRef);
                                Text.fontSize(Theme.FS_TINY);
                                Text.fontColor(Theme.TEXT_SECONDARY);
                                Text.layoutWeight(1);
                            }, Text);
                            Text.pop();
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Text.create('置信度 ' + note.confidencePercent().toString() + '%');
                                Text.fontSize(Theme.FS_TINY);
                                Text.fontColor(Theme.WARNING);
                            }, Text);
                            Text.pop();
                            Row.pop();
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Row.create();
                                Row.width('100%');
                                Row.margin({ top: Theme.SP_SM });
                            }, Row);
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Button.createWithLabel(this.isConfirmed(note.id) ? '确认无误（已入库）' : '确认无误并入库');
                                Button.fontSize(Theme.FS_TINY);
                                Button.height(28);
                                Button.layoutWeight(1);
                                Button.backgroundColor(this.isConfirmed(note.id) ? Theme.TEXT_HINT : Theme.SUCCESS);
                                Button.onClick(() => { this.confirmNote(note); });
                            }, Button);
                            Button.pop();
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Blank.create();
                                Blank.width(8);
                            }, Blank);
                            Blank.pop();
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Button.createWithLabel('修订译文');
                                Button.fontSize(Theme.FS_TINY);
                                Button.height(28);
                                Button.layoutWeight(1);
                                Button.backgroundColor(Theme.WARNING);
                                Button.onClick(() => { this.openCorrection(note); });
                            }, Button);
                            Button.pop();
                            Row.pop();
                            Column.pop();
                        };
                        this.forEachUpdateFunction(elmtId, this.bilingualNotes(), forEachItemGenFunction, (note: NoteItem) => note.id + '_bilingual', true, false);
                    }, ForEach);
                    ForEach.pop();
                });
            }
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        // 笔记列表
                        ForEach.create();
                        const forEachItemGenFunction = (_item, index: number) => {
                            const note = _item;
                            {
                                this.observeComponentCreation2((elmtId, isInitialRender) => {
                                    if (isInitialRender) {
                                        let componentCall = new NoteCard(this, {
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
                                        }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/pages/NotesPage.ets", line: 435, col: 15 });
                                        ViewPU.create(componentCall);
                                        let paramsLambda = () => {
                                            return {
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
                                            };
                                        };
                                        componentCall.paramsGenerator_ = paramsLambda;
                                    }
                                    else {
                                        this.updateStateVarsOfChildByElmtId(elmtId, {
                                            note: note,
                                            index: index,
                                            inDb: this.isConfirmed(note.id),
                                            sceneLabel: SceneUtil.label(this.currentSession().scene)
                                        });
                                    }
                                }, { name: "NoteCard" });
                            }
                        };
                        this.forEachUpdateFunction(elmtId, this.currentSession().notes, forEachItemGenFunction, (note: NoteItem) => note.id, true, false);
                    }, ForEach);
                    // 笔记列表
                    ForEach.pop();
                });
            }
        }, If);
        If.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (!this.bilingualOnly && this.currentSession().noteCount() === 0) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('暂无笔记，请先到「采集」页添加内容。');
                        Text.fontSize(Theme.FS_BODY);
                        Text.fontColor(Theme.TEXT_HINT);
                        Text.width('100%');
                        Text.textAlign(TextAlign.Center);
                        Text.margin({ top: 60 });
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
        Scroll.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            // 修正弹层
            if (this.showCorrection) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Column.create();
                        Column.width('100%');
                        Column.height('100%');
                        Column.justifyContent(FlexAlign.Center);
                        Column.backgroundColor('#99000000');
                    }, Column);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Column.create();
                        Column.width('86%');
                        Column.padding(Theme.SP_XL);
                        Column.backgroundColor(Theme.CARD);
                        Column.borderRadius(16);
                    }, Column);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('修正笔记');
                        Text.fontSize(Theme.FS_H2);
                        Text.fontWeight(FontWeight.Bold);
                        Text.fontColor(Theme.TEXT);
                        Text.margin({ bottom: Theme.SP_MD });
                    }, Text);
                    Text.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        TextArea.create({ placeholder: '输入正确内容', text: this.correctionText });
                        TextArea.width('100%');
                        TextArea.height(120);
                        TextArea.fontSize(Theme.FS_BODY);
                        TextArea.backgroundColor(Theme.BG);
                        TextArea.onChange((value: string) => { this.correctionText = value; });
                        TextArea.margin({ bottom: Theme.SP_MD });
                    }, TextArea);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Row.create();
                        Row.width('100%');
                    }, Row);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Button.createWithLabel('取消');
                        Button.layoutWeight(1);
                        Button.height(40);
                        Button.backgroundColor(Theme.CARD);
                        Button.fontColor(Theme.TEXT_SECONDARY);
                        Button.onClick(() => { this.showCorrection = false; });
                    }, Button);
                    Button.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Blank.create();
                        Blank.width(12);
                    }, Blank);
                    Blank.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Button.createWithLabel('保存修正并入库');
                        Button.layoutWeight(1);
                        Button.height(40);
                        Button.backgroundColor(Theme.PRIMARY);
                        Button.onClick(() => { this.submitCorrection(); });
                    }, Button);
                    Button.pop();
                    Row.pop();
                    Column.pop();
                    Column.pop();
                });
            }
            // 图片大图预览
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                });
            }
        }, If);
        If.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            // 图片大图预览
            if (this.previewUri.length > 0) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Column.create();
                        Column.width('100%');
                        Column.height('100%');
                        Column.backgroundColor('#000000');
                        Column.justifyContent(FlexAlign.Center);
                        Column.onClick(() => { this.previewUri = ''; });
                    }, Column);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Image.create(this.previewUri);
                        Image.width('100%');
                        Image.objectFit(ImageFit.Contain);
                        Image.layoutWeight(1);
                    }, Image);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('点击任意处关闭');
                        Text.fontSize(Theme.FS_SMALL);
                        Text.fontColor('#CCFFFFFF');
                        Text.margin({ top: Theme.SP_MD, bottom: Theme.SP_XL });
                    }, Text);
                    Text.pop();
                    Column.pop();
                });
            }
            // 疑难点确认面板
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                });
            }
        }, If);
        If.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            // 疑难点确认面板
            if (this.showDoubt) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Column.create();
                        Column.width('100%');
                        Column.height('100%');
                    }, Column);
                    {
                        this.observeComponentCreation2((elmtId, isInitialRender) => {
                            if (isInitialRender) {
                                let componentCall = new DoubtPanel(this, {
                                    result: this.doubtResult,
                                    onDecide: (item: DoubtItem, adopt: boolean) => { this.decideDoubt(item, adopt); },
                                    onClose: () => { this.showDoubt = false; }
                                }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/pages/NotesPage.ets", line: 534, col: 11 });
                                ViewPU.create(componentCall);
                                let paramsLambda = () => {
                                    return {
                                        result: this.doubtResult,
                                        onDecide: (item: DoubtItem, adopt: boolean) => { this.decideDoubt(item, adopt); },
                                        onClose: () => { this.showDoubt = false; }
                                    };
                                };
                                componentCall.paramsGenerator_ = paramsLambda;
                            }
                            else {
                                this.updateStateVarsOfChildByElmtId(elmtId, {
                                    result: this.doubtResult
                                });
                            }
                        }, { name: "DoubtPanel" });
                    }
                    Column.pop();
                });
            }
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                });
            }
        }, If);
        If.pop();
        Stack.pop();
    }
    rerender() {
        this.updateDirtyElements();
    }
    public __resetStateVarsOnReuse__Internal(params: Object): void {
    }
}
