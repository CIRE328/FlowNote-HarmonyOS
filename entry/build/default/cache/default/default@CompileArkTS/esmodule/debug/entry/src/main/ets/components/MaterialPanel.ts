if (!("finalizeConstruction" in ViewPU.prototype)) {
    Reflect.set(ViewPU.prototype, "finalizeConstruction", () => { });
}
interface MaterialPanel_Params {
    sessions?: StudySession[];
    activeId?: string;
    dataRev?: number;
    libItems?: MaterialItem[];
    libResult?: OrganizeResult;
    libBusy?: boolean;
    libShowAdd?: boolean;
    libShowSearch?: boolean;
    libTitle?: string;
    libContent?: string;
    libCourse?: string;
    libLang?: string;
    libScene?: string;
    libEditId?: string;
    libEditCategory?: string;
    libEndpoint?: string;
    libSearchKey?: string;
    libImportBusy?: boolean;
}
import { StudyScene, SceneUtil } from "@bundle:com.flownote.learning/entry/ets/model/DataModels";
import type { StudySession } from "@bundle:com.flownote.learning/entry/ets/model/DataModels";
import { Theme } from "@bundle:com.flownote.learning/entry/ets/components/Theme";
import { SectionTitle } from "@bundle:com.flownote.learning/entry/ets/components/CommonComponents";
import { MaterialStore, MaterialLang, MaterialOrigin, emptyOrganizeResult } from "@bundle:com.flownote.learning/entry/ets/model/MaterialStore";
import type { MaterialItem, MaterialCategory, OrganizeResult } from "@bundle:com.flownote.learning/entry/ets/model/MaterialStore";
import { MaterialOrganizeService } from "@bundle:com.flownote.learning/entry/ets/model/MaterialOrganizeService";
import { ProfileSnapshotStore } from "@bundle:com.flownote.learning/entry/ets/model/ProfileSnapshotStore";
import { LLMConfigService } from "@bundle:com.flownote.learning/entry/ets/model/LLMConfigService";
import type { LLMConfig } from "@bundle:com.flownote.learning/entry/ets/model/LLMConfigService";
import { WebSearchService } from "@bundle:com.flownote.learning/entry/ets/model/WebSearchService";
import { DeviceService } from "@bundle:com.flownote.learning/entry/ets/model/DeviceService";
import { DocumentParseService } from "@bundle:com.flownote.learning/entry/ets/model/DocumentParseService";
import fileIo from "@ohos:file.fs";
import promptAction from "@ohos:promptAction";
export class MaterialPanel extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.__sessions = this.createStorageLink('flownote_sessions', [], "sessions");
        this.__activeId = this.createStorageLink('flownote_active_id', '', "activeId");
        this.__dataRev = this.createStorageLink('flownote_data_rev', 0, "dataRev");
        this.__libItems = new ObservedPropertyObjectPU([], this, "libItems");
        this.__libResult = new ObservedPropertyObjectPU(emptyOrganizeResult(), this, "libResult");
        this.__libBusy = new ObservedPropertySimplePU(false, this, "libBusy");
        this.__libShowAdd = new ObservedPropertySimplePU(false, this, "libShowAdd");
        this.__libShowSearch = new ObservedPropertySimplePU(false, this, "libShowSearch");
        this.__libTitle = new ObservedPropertySimplePU('', this, "libTitle");
        this.__libContent = new ObservedPropertySimplePU('', this, "libContent");
        this.__libCourse = new ObservedPropertySimplePU('', this, "libCourse");
        this.__libLang = new ObservedPropertySimplePU(MaterialLang.ZH, this, "libLang");
        this.__libScene = new ObservedPropertySimplePU(StudyScene.IN_CLASS, this, "libScene");
        this.__libEditId = new ObservedPropertySimplePU('', this, "libEditId");
        this.__libEditCategory = new ObservedPropertySimplePU('', this, "libEditCategory");
        this.__libEndpoint = new ObservedPropertySimplePU('', this, "libEndpoint");
        this.__libSearchKey = new ObservedPropertySimplePU('', this, "libSearchKey");
        this.__libImportBusy = new ObservedPropertySimplePU(false, this, "libImportBusy");
        this.setInitiallyProvidedValue(params);
        this.declareWatch("dataRev", this.onDataReset);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: MaterialPanel_Params) {
        if (params.libItems !== undefined) {
            this.libItems = params.libItems;
        }
        if (params.libResult !== undefined) {
            this.libResult = params.libResult;
        }
        if (params.libBusy !== undefined) {
            this.libBusy = params.libBusy;
        }
        if (params.libShowAdd !== undefined) {
            this.libShowAdd = params.libShowAdd;
        }
        if (params.libShowSearch !== undefined) {
            this.libShowSearch = params.libShowSearch;
        }
        if (params.libTitle !== undefined) {
            this.libTitle = params.libTitle;
        }
        if (params.libContent !== undefined) {
            this.libContent = params.libContent;
        }
        if (params.libCourse !== undefined) {
            this.libCourse = params.libCourse;
        }
        if (params.libLang !== undefined) {
            this.libLang = params.libLang;
        }
        if (params.libScene !== undefined) {
            this.libScene = params.libScene;
        }
        if (params.libEditId !== undefined) {
            this.libEditId = params.libEditId;
        }
        if (params.libEditCategory !== undefined) {
            this.libEditCategory = params.libEditCategory;
        }
        if (params.libEndpoint !== undefined) {
            this.libEndpoint = params.libEndpoint;
        }
        if (params.libSearchKey !== undefined) {
            this.libSearchKey = params.libSearchKey;
        }
        if (params.libImportBusy !== undefined) {
            this.libImportBusy = params.libImportBusy;
        }
    }
    updateStateVars(params: MaterialPanel_Params) {
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
        this.__sessions.purgeDependencyOnElmtId(rmElmtId);
        this.__activeId.purgeDependencyOnElmtId(rmElmtId);
        this.__dataRev.purgeDependencyOnElmtId(rmElmtId);
        this.__libItems.purgeDependencyOnElmtId(rmElmtId);
        this.__libResult.purgeDependencyOnElmtId(rmElmtId);
        this.__libBusy.purgeDependencyOnElmtId(rmElmtId);
        this.__libShowAdd.purgeDependencyOnElmtId(rmElmtId);
        this.__libShowSearch.purgeDependencyOnElmtId(rmElmtId);
        this.__libTitle.purgeDependencyOnElmtId(rmElmtId);
        this.__libContent.purgeDependencyOnElmtId(rmElmtId);
        this.__libCourse.purgeDependencyOnElmtId(rmElmtId);
        this.__libLang.purgeDependencyOnElmtId(rmElmtId);
        this.__libScene.purgeDependencyOnElmtId(rmElmtId);
        this.__libEditId.purgeDependencyOnElmtId(rmElmtId);
        this.__libEditCategory.purgeDependencyOnElmtId(rmElmtId);
        this.__libEndpoint.purgeDependencyOnElmtId(rmElmtId);
        this.__libSearchKey.purgeDependencyOnElmtId(rmElmtId);
        this.__libImportBusy.purgeDependencyOnElmtId(rmElmtId);
    }
    aboutToBeDeleted() {
        this.__sessions.aboutToBeDeleted();
        this.__activeId.aboutToBeDeleted();
        this.__dataRev.aboutToBeDeleted();
        this.__libItems.aboutToBeDeleted();
        this.__libResult.aboutToBeDeleted();
        this.__libBusy.aboutToBeDeleted();
        this.__libShowAdd.aboutToBeDeleted();
        this.__libShowSearch.aboutToBeDeleted();
        this.__libTitle.aboutToBeDeleted();
        this.__libContent.aboutToBeDeleted();
        this.__libCourse.aboutToBeDeleted();
        this.__libLang.aboutToBeDeleted();
        this.__libScene.aboutToBeDeleted();
        this.__libEditId.aboutToBeDeleted();
        this.__libEditCategory.aboutToBeDeleted();
        this.__libEndpoint.aboutToBeDeleted();
        this.__libSearchKey.aboutToBeDeleted();
        this.__libImportBusy.aboutToBeDeleted();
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
    // 设置页执行清除后自增，触发资料库与检索配置重新读取
    private __dataRev: ObservedPropertyAbstractPU<number>;
    get dataRev() {
        return this.__dataRev.get();
    }
    set dataRev(newValue: number) {
        this.__dataRev.set(newValue);
    }
    private __libItems: ObservedPropertyObjectPU<MaterialItem[]>;
    get libItems() {
        return this.__libItems.get();
    }
    set libItems(newValue: MaterialItem[]) {
        this.__libItems.set(newValue);
    }
    private __libResult: ObservedPropertyObjectPU<OrganizeResult>;
    get libResult() {
        return this.__libResult.get();
    }
    set libResult(newValue: OrganizeResult) {
        this.__libResult.set(newValue);
    }
    private __libBusy: ObservedPropertySimplePU<boolean>;
    get libBusy() {
        return this.__libBusy.get();
    }
    set libBusy(newValue: boolean) {
        this.__libBusy.set(newValue);
    }
    private __libShowAdd: ObservedPropertySimplePU<boolean>;
    get libShowAdd() {
        return this.__libShowAdd.get();
    }
    set libShowAdd(newValue: boolean) {
        this.__libShowAdd.set(newValue);
    }
    private __libShowSearch: ObservedPropertySimplePU<boolean>;
    get libShowSearch() {
        return this.__libShowSearch.get();
    }
    set libShowSearch(newValue: boolean) {
        this.__libShowSearch.set(newValue);
    }
    private __libTitle: ObservedPropertySimplePU<string>;
    get libTitle() {
        return this.__libTitle.get();
    }
    set libTitle(newValue: string) {
        this.__libTitle.set(newValue);
    }
    private __libContent: ObservedPropertySimplePU<string>;
    get libContent() {
        return this.__libContent.get();
    }
    set libContent(newValue: string) {
        this.__libContent.set(newValue);
    }
    private __libCourse: ObservedPropertySimplePU<string>;
    get libCourse() {
        return this.__libCourse.get();
    }
    set libCourse(newValue: string) {
        this.__libCourse.set(newValue);
    }
    private __libLang: ObservedPropertySimplePU<string>;
    get libLang() {
        return this.__libLang.get();
    }
    set libLang(newValue: string) {
        this.__libLang.set(newValue);
    }
    private __libScene: ObservedPropertySimplePU<string>;
    get libScene() {
        return this.__libScene.get();
    }
    set libScene(newValue: string) {
        this.__libScene.set(newValue);
    }
    private __libEditId: ObservedPropertySimplePU<string>;
    get libEditId() {
        return this.__libEditId.get();
    }
    set libEditId(newValue: string) {
        this.__libEditId.set(newValue);
    }
    private __libEditCategory: ObservedPropertySimplePU<string>;
    get libEditCategory() {
        return this.__libEditCategory.get();
    }
    set libEditCategory(newValue: string) {
        this.__libEditCategory.set(newValue);
    }
    private __libEndpoint: ObservedPropertySimplePU<string>;
    get libEndpoint() {
        return this.__libEndpoint.get();
    }
    set libEndpoint(newValue: string) {
        this.__libEndpoint.set(newValue);
    }
    private __libSearchKey: ObservedPropertySimplePU<string>;
    get libSearchKey() {
        return this.__libSearchKey.get();
    }
    set libSearchKey(newValue: string) {
        this.__libSearchKey.set(newValue);
    }
    private __libImportBusy: ObservedPropertySimplePU<boolean>;
    get libImportBusy() {
        return this.__libImportBusy.get();
    }
    set libImportBusy(newValue: boolean) {
        this.__libImportBusy.set(newValue);
    }
    aboutToAppear(): void {
        this.loadItems();
        this.loadSearchConfig();
    }
    // 设置页清除数据后，重新读取资料库与检索配置
    onDataReset(): void {
        this.loadItems();
        this.loadSearchConfig();
    }
    private async loadItems(): Promise<void> {
        this.libItems = await MaterialStore.all();
    }
    private async loadSearchConfig(): Promise<void> {
        this.libEndpoint = await WebSearchService.endpoint();
        this.libSearchKey = await WebSearchService.apiKey();
    }
    private currentCourse(): string {
        for (const s of this.sessions) {
            if (s.id === this.activeId) {
                return s.course;
            }
        }
        return this.sessions.length > 0 ? this.sessions[0].course : '';
    }
    // 新增资料（粘贴文本 / 由采集端侧 OCR 得到的文本）
    private async addItem(): Promise<void> {
        if (this.libTitle.trim().length === 0 || this.libContent.trim().length === 0) {
            promptAction.showToast({ message: '请填写标题与内容', duration: 1800 });
            return;
        }
        const item: MaterialItem = {
            id: 'mat-' + Date.now().toString(),
            title: this.libTitle.trim(),
            content: this.libContent.trim(),
            course: this.libCourse.trim().length > 0 ? this.libCourse.trim() : this.currentCourse(),
            scene: this.libScene,
            lang: this.libLang,
            origin: MaterialOrigin.PASTE,
            category: '',
            summary: '',
            createdAt: Date.now()
        };
        await MaterialStore.add(item);
        // 需求 1：资料也是画像数据源，刷新本地快照
        await ProfileSnapshotStore.refresh(this.sessions);
        this.libTitle = '';
        this.libContent = '';
        this.libCourse = '';
        this.libShowAdd = false;
        await this.loadItems();
        promptAction.showToast({ message: '资料已保存到本机，画像已更新', duration: 1800 });
    }
    // 从文件导入资料：PDF / Word / PPT 走端侧解析，TXT / MD 直接读取，解析出的文本落入资料库
    private async importFileToLibrary(): Promise<void> {
        if (this.libImportBusy) {
            return;
        }
        const picked = await DeviceService.pickDocument(getContext(this), [
            'PDF|.pdf', 'Word|.docx', 'PPT|.pptx', '文本|.txt,.md'
        ]);
        if (!picked.success) {
            promptAction.showToast({ message: picked.message, duration: 2200 });
            return;
        }
        const suffix: string = DeviceService.fileSuffix(picked.fileName);
        if (suffix !== 'pdf' && suffix !== 'docx' && suffix !== 'pptx' && suffix !== 'txt' && suffix !== 'md') {
            promptAction.showToast({ message: '仅支持 PDF / Word / PPT / TXT / MD 文件', duration: 2200 });
            return;
        }
        this.libImportBusy = true;
        let sandboxPath: string = '';
        try {
            sandboxPath = DeviceService.copyUriToSandbox(getContext(this), picked.uri, '.' + suffix);
        }
        catch (error) {
            this.libImportBusy = false;
            promptAction.showToast({ message: '读取文件失败', duration: 2200 });
            return;
        }
        let text: string = '';
        let kindMsg: string = '文本导入成功';
        try {
            if (suffix === 'txt' || suffix === 'md') {
                text = fileIo.readTextSync(sandboxPath);
                kindMsg = '文本导入成功';
            }
            else {
                const parsed = await DocumentParseService.parse(sandboxPath, suffix);
                if (!parsed.success || parsed.text.trim().length === 0) {
                    this.libImportBusy = false;
                    if (suffix === 'pdf') {
                        AlertDialog.show({
                            title: 'PDF 识别失败',
                            message: parsed.message,
                            autoCancel: true,
                            alignment: DialogAlignment.Center,
                            confirm: {
                                value: '知道了',
                                action: () => { }
                            }
                        });
                    }
                    else {
                        promptAction.showToast({ message: parsed.message, duration: 2600 });
                    }
                    return;
                }
                text = parsed.text.trim();
                kindMsg = parsed.message;
            }
        }
        catch (error) {
            this.libImportBusy = false;
            promptAction.showToast({ message: '解析文件失败', duration: 2200 });
            return;
        }
        this.libImportBusy = false;
        if (text.trim().length === 0) {
            promptAction.showToast({ message: '未从文件中解析到文字内容', duration: 2400 });
            return;
        }
        if (text.length > 6000) {
            text = text.substring(0, 6000) + '\n…（内容过长已截断，完整内容见原始文件）';
        }
        const dot: number = picked.fileName.lastIndexOf('.');
        const title: string = dot > 0 ? picked.fileName.substring(0, dot) : picked.fileName;
        const item: MaterialItem = {
            id: 'mat-' + Date.now().toString(),
            title: title.length > 0 ? title : '导入资料',
            content: text.trim(),
            course: this.libCourse.trim().length > 0 ? this.libCourse.trim() : this.currentCourse(),
            scene: this.libScene,
            lang: this.detectLang(text),
            origin: MaterialOrigin.IMPORT,
            category: '',
            summary: '',
            createdAt: Date.now()
        };
        await MaterialStore.add(item);
        await ProfileSnapshotStore.refresh(this.sessions);
        await this.loadItems();
        this.libCourse = '';
        this.libShowAdd = false;
        promptAction.showToast({ message: kindMsg + '，已解析并保存到资料库', duration: 2400 });
    }
    // 简单语种判定：拉丁字母占比明显高于汉字时视为外文资料
    private detectLang(text: string): string {
        let cjk: number = 0;
        let latin: number = 0;
        const n: number = Math.min(text.length, 600);
        for (let i = 0; i < n; i++) {
            const c: number = text.charCodeAt(i);
            if (c >= 0x4E00 && c <= 0x9FFF) {
                cjk++;
            }
            else if ((c >= 65 && c <= 90) || (c >= 97 && c <= 122)) {
                latin++;
            }
        }
        if (latin > 20 && cjk < latin * 0.3) {
            return MaterialLang.EN;
        }
        return MaterialLang.ZH;
    }
    private async removeItem(id: string): Promise<void> {
        await MaterialStore.remove(id);
        await ProfileSnapshotStore.refresh(this.sessions);
        await this.loadItems();
    }
    // 【需求 2 主按钮】按画像整理
    private async organize(): Promise<void> {
        if (this.libBusy) {
            return;
        }
        this.libBusy = true;
        promptAction.showToast({ message: '正在结合画像整理资料…', duration: 1500 });
        try {
            const config: LLMConfig = await LLMConfigService.load();
            const result: OrganizeResult = await MaterialOrganizeService.organize(this.libItems, this.sessions, config);
            this.libResult = result;
        }
        catch (error) {
            const failed: OrganizeResult = emptyOrganizeResult();
            failed.error = '整理失败，请重试';
            this.libResult = failed;
        }
        finally {
            this.libBusy = false;
        }
    }
    // 用户修改分类名（需求 2「允许用户修改」）
    private renameCategory(index: number, name: string): void {
        const next: MaterialCategory[] = [];
        for (let i = 0; i < this.libResult.categories.length; i++) {
            const c: MaterialCategory = this.libResult.categories[i];
            if (i === index) {
                next.push({ name: name, itemIds: c.itemIds, reason: c.reason });
            }
            else {
                next.push(c);
            }
        }
        const updated: OrganizeResult = {
            ok: this.libResult.ok,
            categories: next,
            webUsed: this.libResult.webUsed,
            webSources: this.libResult.webSources,
            foreignNotes: this.libResult.foreignNotes,
            source: this.libResult.source,
            degraded: this.libResult.degraded,
            citation: this.libResult.citation,
            usedDimensions: this.libResult.usedDimensions,
            error: this.libResult.error
        };
        this.libResult = updated;
    }
    // 把某条资料从分类移到「未分类」
    private removeFromCategory(catIndex: number, itemId: string): void {
        const next: MaterialCategory[] = [];
        let rest: string[] = [];
        for (let i = 0; i < this.libResult.categories.length; i++) {
            const c: MaterialCategory = this.libResult.categories[i];
            if (i === catIndex) {
                const ids: string[] = [];
                for (const id of c.itemIds) {
                    if (id === itemId) {
                        rest.push(id);
                    }
                    else {
                        ids.push(id);
                    }
                }
                if (ids.length > 0) {
                    next.push({ name: c.name, itemIds: ids, reason: c.reason });
                }
            }
            else {
                next.push(c);
            }
        }
        // 找现有「未分类」桶合并
        let merged: boolean = false;
        for (let i = 0; i < next.length; i++) {
            if (next[i].name === '未分类') {
                const ids: string[] = [];
                for (const id of next[i].itemIds) {
                    ids.push(id);
                }
                for (const id of rest) {
                    ids.push(id);
                }
                next[i] = { name: '未分类', itemIds: ids, reason: next[i].reason };
                merged = true;
                break;
            }
        }
        if (!merged && rest.length > 0) {
            next.push({ name: '未分类', itemIds: rest, reason: '用户手动移出分类' });
        }
        const updated: OrganizeResult = {
            ok: this.libResult.ok,
            categories: next,
            webUsed: this.libResult.webUsed,
            webSources: this.libResult.webSources,
            foreignNotes: this.libResult.foreignNotes,
            source: this.libResult.source,
            degraded: this.libResult.degraded,
            citation: this.libResult.citation,
            usedDimensions: this.libResult.usedDimensions,
            error: this.libResult.error
        };
        this.libResult = updated;
    }
    // 保存用户确认后的分类结果到资料库，并刷新画像
    private async applyCategories(): Promise<void> {
        if (this.libResult.categories.length === 0) {
            promptAction.showToast({ message: '暂无分类结果', duration: 1800 });
            return;
        }
        await MaterialStore.applyCategories(this.libResult.categories);
        await ProfileSnapshotStore.refresh(this.sessions);
        await this.loadItems();
        promptAction.showToast({ message: '分类已保存到资料库，画像已更新', duration: 2000 });
    }
    // 用户直接修改某条资料的分类（需求 2「允许用户修改」）
    private async saveItemCategory(): Promise<void> {
        for (const m of this.libItems) {
            if (m.id === this.libEditId) {
                const updated: MaterialItem = {
                    id: m.id, title: m.title, content: m.content, course: m.course,
                    scene: m.scene, lang: m.lang, origin: m.origin,
                    category: this.libEditCategory.trim(), summary: m.summary,
                    createdAt: m.createdAt
                };
                await MaterialStore.update(updated);
                break;
            }
        }
        this.libEditId = '';
        this.libEditCategory = '';
        await ProfileSnapshotStore.refresh(this.sessions);
        await this.loadItems();
        promptAction.showToast({ message: '资料分类已修改', duration: 1800 });
    }
    private async saveSearchConfig(): Promise<void> {
        await WebSearchService.configure(this.libEndpoint, this.libSearchKey);
        this.libShowSearch = false;
        promptAction.showToast({ message: '检索端点已保存', duration: 1800 });
    }
    private async clearSearchConfig(): Promise<void> {
        await WebSearchService.clear();
        this.libEndpoint = '';
        this.libSearchKey = '';
    }
    private titleOf(id: string): string {
        for (const m of this.libItems) {
            if (m.id === id) {
                return m.title.length > 12 ? m.title.substring(0, 12) + '…' : m.title;
            }
        }
        return id;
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
                        title: '资料整理',
                        subtitle: '按用户画像分门别类 · 分类可修改 · 外文资料生成中文摘要'
                    }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/MaterialPanel.ets", line: 382, col: 7 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {
                            title: '资料整理',
                            subtitle: '按用户画像分门别类 · 分类可修改 · 外文资料生成中文摘要'
                        };
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {
                        title: '资料整理',
                        subtitle: '按用户画像分门别类 · 分类可修改 · 外文资料生成中文摘要'
                    });
                }
            }, { name: "SectionTitle" });
        }
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // ===== 资料库列表 =====
            Row.create();
            // ===== 资料库列表 =====
            Row.width('100%');
            // ===== 资料库列表 =====
            Row.margin({ bottom: Theme.SP_SM });
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('资料库（' + this.libItems.length.toString() + ' 份）');
            Text.fontSize(Theme.FS_BODY);
            Text.fontWeight(FontWeight.Medium);
            Text.fontColor(Theme.TEXT);
            Text.layoutWeight(1);
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('+ 添加资料');
            Text.fontSize(Theme.FS_SMALL);
            Text.fontColor(Theme.PRIMARY);
            Text.onClick(() => { this.libShowAdd = !this.libShowAdd; });
        }, Text);
        Text.pop();
        // ===== 资料库列表 =====
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.libShowAdd) {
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
                        TextInput.create({ placeholder: '资料标题', text: this.libTitle });
                        TextInput.width('100%');
                        TextInput.height(40);
                        TextInput.fontSize(Theme.FS_SMALL);
                        TextInput.backgroundColor(Theme.BG);
                        TextInput.borderRadius(8);
                        TextInput.onChange((v: string) => { this.libTitle = v; });
                    }, TextInput);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        TextInput.create({ placeholder: '课程（留空则用当前会话课程）', text: this.libCourse });
                        TextInput.width('100%');
                        TextInput.height(40);
                        TextInput.fontSize(Theme.FS_SMALL);
                        TextInput.backgroundColor(Theme.BG);
                        TextInput.borderRadius(8);
                        TextInput.margin({ top: 6 });
                        TextInput.onChange((v: string) => { this.libCourse = v; });
                    }, TextInput);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        TextArea.create({ placeholder: '粘贴资料正文（纯文本 / 讲义摘录 / 外文段落）', text: this.libContent });
                        TextArea.width('100%');
                        TextArea.height(90);
                        TextArea.fontSize(Theme.FS_SMALL);
                        TextArea.backgroundColor(Theme.BG);
                        TextArea.borderRadius(8);
                        TextArea.margin({ top: 6 });
                        TextArea.onChange((v: string) => { this.libContent = v; });
                    }, TextArea);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Row.create();
                        Row.width('100%');
                        Row.margin({ top: 6 });
                    }, Row);
                    this.langChip.bind(this)('中文', MaterialLang.ZH);
                    this.langChip.bind(this)('外文', MaterialLang.EN);
                    this.langChip.bind(this)('其他', MaterialLang.OTHER);
                    Row.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Row.create();
                        Row.width('100%');
                        Row.margin({ top: 6 });
                    }, Row);
                    this.sceneChip.bind(this)('课堂', StudyScene.IN_CLASS);
                    this.sceneChip.bind(this)('课下', StudyScene.AFTER_CLASS);
                    Row.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('说明：可粘贴纯文本，或从文件导入 PDF / Word / PPT / TXT / MD（端侧解析文字，扫描件/图片内文字无法提取）。导入后的解析内容会一并落入资料库。');
                        Text.fontSize(Theme.FS_TINY);
                        Text.fontColor(Theme.TEXT_HINT);
                        Text.width('100%');
                        Text.margin({ top: 6 });
                    }, Text);
                    Text.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Button.createWithLabel(this.libImportBusy ? '正在解析文件…' : '从文件导入（PDF / Word / PPT / TXT）');
                        Button.width('100%');
                        Button.height(38);
                        Button.fontSize(Theme.FS_SMALL);
                        Button.backgroundColor(Theme.CARD);
                        Button.fontColor(Theme.PRIMARY);
                        Button.border({ width: 1, color: Theme.PRIMARY });
                        Button.enabled(!this.libImportBusy);
                        Button.margin({ top: Theme.SP_SM });
                        Button.onClick(() => { this.importFileToLibrary(); });
                    }, Button);
                    Button.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Button.createWithLabel('保存到资料库');
                        Button.width('100%');
                        Button.height(38);
                        Button.fontSize(Theme.FS_SMALL);
                        Button.backgroundColor(Theme.PRIMARY);
                        Button.margin({ top: 6 });
                        Button.onClick(() => { this.addItem(); });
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
            if (this.libItems.length === 0) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('资料库为空。添加讲义摘录、外文段落等文本资料后即可按画像整理。');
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
                const m = _item;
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
                    Text.create(m.title);
                    Text.fontSize(Theme.FS_SMALL);
                    Text.fontColor(Theme.TEXT);
                    Text.fontWeight(FontWeight.Medium);
                    Text.layoutWeight(1);
                    Text.maxLines(1);
                    Text.textOverflow({ overflow: TextOverflow.Ellipsis });
                }, Text);
                Text.pop();
                this.observeComponentCreation2((elmtId, isInitialRender) => {
                    Text.create(MaterialLang.label(m.lang));
                    Text.fontSize(Theme.FS_TINY);
                    Text.fontColor(Theme.ACCENT);
                    Text.backgroundColor(Theme.ACCENT_LIGHT);
                    Text.padding({ left: 6, right: 6, top: 2, bottom: 2 });
                    Text.borderRadius(8);
                }, Text);
                Text.pop();
                Row.pop();
                this.observeComponentCreation2((elmtId, isInitialRender) => {
                    Row.create();
                    Row.width('100%');
                    Row.margin({ top: 4 });
                }, Row);
                this.observeComponentCreation2((elmtId, isInitialRender) => {
                    Text.create(SceneUtil.label(m.scene) + ' · ' +
                        (m.category.length > 0 ? '分类：' + m.category : '未分类') +
                        ' · ' + MaterialOrigin.label(m.origin));
                    Text.fontSize(Theme.FS_TINY);
                    Text.fontColor(Theme.TEXT_SECONDARY);
                    Text.layoutWeight(1);
                }, Text);
                Text.pop();
                this.observeComponentCreation2((elmtId, isInitialRender) => {
                    Text.create('改分类');
                    Text.fontSize(Theme.FS_TINY);
                    Text.fontColor(Theme.PRIMARY);
                    Text.onClick(() => { this.libEditId = m.id; this.libEditCategory = m.category; });
                }, Text);
                Text.pop();
                this.observeComponentCreation2((elmtId, isInitialRender) => {
                    Text.create('  删除');
                    Text.fontSize(Theme.FS_TINY);
                    Text.fontColor(Theme.DANGER);
                    Text.onClick(() => { this.removeItem(m.id); });
                }, Text);
                Text.pop();
                Row.pop();
                this.observeComponentCreation2((elmtId, isInitialRender) => {
                    If.create();
                    if (this.libEditId === m.id) {
                        this.ifElseBranchUpdateFunction(0, () => {
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Row.create();
                                Row.width('100%');
                                Row.margin({ top: 6 });
                            }, Row);
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                TextInput.create({ placeholder: '输入新分类名', text: this.libEditCategory });
                                TextInput.layoutWeight(1);
                                TextInput.height(32);
                                TextInput.fontSize(Theme.FS_TINY);
                                TextInput.backgroundColor(Theme.BG);
                                TextInput.borderRadius(6);
                                TextInput.onChange((v: string) => { this.libEditCategory = v; });
                            }, TextInput);
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Button.createWithLabel('保存');
                                Button.fontSize(Theme.FS_TINY);
                                Button.height(32);
                                Button.backgroundColor(Theme.PRIMARY);
                                Button.margin({ left: 6 });
                                Button.onClick(() => { this.saveItemCategory(); });
                            }, Button);
                            Button.pop();
                            Row.pop();
                        });
                    }
                    else {
                        this.ifElseBranchUpdateFunction(1, () => {
                        });
                    }
                }, If);
                If.pop();
                Column.pop();
            };
            this.forEachUpdateFunction(elmtId, this.libItems, forEachItemGenFunction, (m: MaterialItem) => m.id, false, false);
        }, ForEach);
        ForEach.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // ===== 需求 2 主按钮 =====
            Button.createWithLabel(this.libBusy ? '整理中…' : '按画像整理资料');
            // ===== 需求 2 主按钮 =====
            Button.width('100%');
            // ===== 需求 2 主按钮 =====
            Button.height(44);
            // ===== 需求 2 主按钮 =====
            Button.fontSize(Theme.FS_BODY);
            // ===== 需求 2 主按钮 =====
            Button.backgroundColor(this.libBusy ? Theme.TEXT_HINT : Theme.PRIMARY);
            // ===== 需求 2 主按钮 =====
            Button.enabled(!this.libBusy && this.libItems.length > 0);
            // ===== 需求 2 主按钮 =====
            Button.onClick(() => { this.organize(); });
            // ===== 需求 2 主按钮 =====
            Button.margin({ top: Theme.SP_SM, bottom: Theme.SP_SM });
        }, Button);
        // ===== 需求 2 主按钮 =====
        Button.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('检索端点设置');
            Text.fontSize(Theme.FS_TINY);
            Text.fontColor(Theme.PRIMARY);
            Text.onClick(() => { this.libShowSearch = !this.libShowSearch; });
            Text.margin({ bottom: Theme.SP_MD });
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.libShowSearch) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Column.create();
                        Column.width('100%');
                        Column.padding(Theme.SP_MD);
                        Column.backgroundColor(Theme.PRIMARY_LIGHT);
                        Column.borderRadius(10);
                        Column.margin({ bottom: Theme.SP_MD });
                    }, Column);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('默认使用内置搜索（必应 RSS，无需配置）。下方可填写自定义检索端点（支持 GET ?q=关键词，返回 {results:[{title,url,snippet}]}），填写后优先使用自定义端点；' +
                            '两者都失败时会如实标注「未联网检索」，不会假称搜索过。');
                        Text.fontSize(Theme.FS_TINY);
                        Text.fontColor(Theme.TEXT_SECONDARY);
                        Text.width('100%');
                    }, Text);
                    Text.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        TextInput.create({ placeholder: 'https://your-search-endpoint/search', text: this.libEndpoint });
                        TextInput.width('100%');
                        TextInput.height(38);
                        TextInput.fontSize(Theme.FS_TINY);
                        TextInput.backgroundColor(Theme.BG);
                        TextInput.borderRadius(8);
                        TextInput.margin({ top: 6 });
                        TextInput.onChange((v: string) => { this.libEndpoint = v; });
                    }, TextInput);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        TextInput.create({ placeholder: 'Bearer Key（可选）', text: this.libSearchKey });
                        TextInput.width('100%');
                        TextInput.height(38);
                        TextInput.fontSize(Theme.FS_TINY);
                        TextInput.backgroundColor(Theme.BG);
                        TextInput.borderRadius(8);
                        TextInput.margin({ top: 6 });
                        TextInput.onChange((v: string) => { this.libSearchKey = v; });
                    }, TextInput);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Row.create();
                        Row.width('100%');
                        Row.margin({ top: 6 });
                    }, Row);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Button.createWithLabel('保存');
                        Button.fontSize(Theme.FS_TINY);
                        Button.height(32);
                        Button.layoutWeight(1);
                        Button.backgroundColor(Theme.PRIMARY);
                        Button.onClick(() => { this.saveSearchConfig(); });
                    }, Button);
                    Button.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Blank.create();
                        Blank.width(8);
                    }, Blank);
                    Blank.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Button.createWithLabel('清除');
                        Button.fontSize(Theme.FS_TINY);
                        Button.height(32);
                        Button.layoutWeight(1);
                        Button.backgroundColor(Theme.CARD);
                        Button.fontColor(Theme.DANGER);
                        Button.border({ width: 1, color: Theme.DANGER });
                        Button.onClick(() => { this.clearSearchConfig(); });
                    }, Button);
                    Button.pop();
                    Row.pop();
                    Column.pop();
                });
            }
            // ===== 整理结果 =====
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                });
            }
        }, If);
        If.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            // ===== 整理结果 =====
            if (this.libResult.source.length > 0) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Column.create();
                        Column.width('100%');
                        Column.padding(Theme.SP_MD);
                        Column.backgroundColor(this.libResult.degraded ? '#FFF8E1' : Theme.PRIMARY_LIGHT);
                        Column.borderRadius(10);
                        Column.margin({ bottom: Theme.SP_MD });
                    }, Column);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Row.create();
                        Row.width('100%');
                    }, Row);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create(this.libResult.degraded ? '端侧规则 · 降级结果' : '云端生成 · 按画像整理');
                        Text.fontSize(Theme.FS_TINY);
                        Text.fontColor(this.libResult.degraded ? Theme.WARNING : Theme.PRIMARY);
                        Text.fontWeight(FontWeight.Bold);
                        Text.layoutWeight(1);
                    }, Text);
                    Text.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create(this.libResult.webUsed ? '已联网检索' : '未联网检索');
                        Text.fontSize(Theme.FS_TINY);
                        Text.fontColor(this.libResult.webUsed ? Theme.SUCCESS : Theme.TEXT_HINT);
                    }, Text);
                    Text.pop();
                    Row.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create(this.libResult.citation);
                        Text.fontSize(Theme.FS_TINY);
                        Text.fontColor(Theme.TEXT_SECONDARY);
                        Text.width('100%');
                        Text.margin({ top: 4 });
                    }, Text);
                    Text.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        If.create();
                        if (this.libResult.error.length > 0) {
                            this.ifElseBranchUpdateFunction(0, () => {
                                this.observeComponentCreation2((elmtId, isInitialRender) => {
                                    Text.create(this.libResult.error);
                                    Text.fontSize(Theme.FS_TINY);
                                    Text.fontColor(this.libResult.degraded ? Theme.WARNING : Theme.DANGER);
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
                        if (this.libResult.webSources.length > 0) {
                            this.ifElseBranchUpdateFunction(0, () => {
                                this.observeComponentCreation2((elmtId, isInitialRender) => {
                                    Text.create('检索：' + this.libResult.webSources.join(' / '));
                                    Text.fontSize(Theme.FS_TINY);
                                    Text.fontColor(Theme.TEXT_HINT);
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
                    Column.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        // 分类卡片：名称可改、条目可移出
                        ForEach.create();
                        const forEachItemGenFunction = (_item, idx: number) => {
                            const c = _item;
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
                                TextInput.create({ placeholder: '分类名', text: c.name });
                                TextInput.width('100%');
                                TextInput.height(34);
                                TextInput.fontSize(Theme.FS_SMALL);
                                TextInput.backgroundColor(Theme.BG);
                                TextInput.borderRadius(6);
                                TextInput.onChange((v: string) => { this.renameCategory(idx, v); });
                            }, TextInput);
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Text.create('依据：' + c.reason);
                                Text.fontSize(Theme.FS_TINY);
                                Text.fontColor(Theme.TEXT_HINT);
                                Text.width('100%');
                                Text.margin({ top: 4 });
                            }, Text);
                            Text.pop();
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Flex.create({ wrap: FlexWrap.Wrap });
                                Flex.width('100%');
                                Flex.margin({ top: 6 });
                            }, Flex);
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                ForEach.create();
                                const forEachItemGenFunction = _item => {
                                    const id = _item;
                                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                                        Row.create();
                                        Row.padding({ left: 8, right: 8, top: 3, bottom: 3 });
                                        Row.backgroundColor(Theme.ACCENT_LIGHT);
                                        Row.borderRadius(10);
                                        Row.margin({ right: 6, bottom: 6 });
                                    }, Row);
                                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                                        Text.create(this.titleOf(id));
                                        Text.fontSize(Theme.FS_TINY);
                                        Text.fontColor(Theme.TEXT);
                                    }, Text);
                                    Text.pop();
                                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                                        Text.create(' ×');
                                        Text.fontSize(Theme.FS_TINY);
                                        Text.fontColor(Theme.DANGER);
                                        Text.onClick(() => { this.removeFromCategory(idx, id); });
                                    }, Text);
                                    Text.pop();
                                    Row.pop();
                                };
                                this.forEachUpdateFunction(elmtId, c.itemIds, forEachItemGenFunction, (id: string) => id, false, false);
                            }, ForEach);
                            ForEach.pop();
                            Flex.pop();
                            Column.pop();
                        };
                        this.forEachUpdateFunction(elmtId, this.libResult.categories, forEachItemGenFunction, (c: MaterialCategory) => c.name + '-' + c.itemIds.length.toString(), true, false);
                    }, ForEach);
                    // 分类卡片：名称可改、条目可移出
                    ForEach.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        If.create();
                        // 需求 6：外文摘要与术语对照
                        if (this.libResult.foreignNotes.length > 0) {
                            this.ifElseBranchUpdateFunction(0, () => {
                                this.observeComponentCreation2((elmtId, isInitialRender) => {
                                    Column.create();
                                    Column.width('100%');
                                    Column.padding(Theme.SP_MD);
                                    Column.backgroundColor(Theme.ACCENT_LIGHT);
                                    Column.borderRadius(10);
                                    Column.margin({ bottom: Theme.SP_MD });
                                }, Column);
                                this.observeComponentCreation2((elmtId, isInitialRender) => {
                                    Text.create('外文资料 · 中文摘要与术语对照（云端生成）');
                                    Text.fontSize(Theme.FS_TINY);
                                    Text.fontColor(Theme.ACCENT);
                                    Text.fontWeight(FontWeight.Bold);
                                    Text.width('100%');
                                }, Text);
                                Text.pop();
                                this.observeComponentCreation2((elmtId, isInitialRender) => {
                                    ForEach.create();
                                    const forEachItemGenFunction = _item => {
                                        const line = _item;
                                        this.observeComponentCreation2((elmtId, isInitialRender) => {
                                            Text.create(line);
                                            Text.fontSize(Theme.FS_TINY);
                                            Text.fontColor(Theme.TEXT_SECONDARY);
                                            Text.width('100%');
                                            Text.margin({ top: 6 });
                                        }, Text);
                                        Text.pop();
                                    };
                                    this.forEachUpdateFunction(elmtId, this.libResult.foreignNotes, forEachItemGenFunction, (line: string) => line, false, false);
                                }, ForEach);
                                ForEach.pop();
                                this.observeComponentCreation2((elmtId, isInitialRender) => {
                                    Text.create('说明：摘要与释义由你接入的云端大模型生成，未经事实核验；音视频内容可在采集页导入并转写。');
                                    Text.fontSize(Theme.FS_TINY);
                                    Text.fontColor(Theme.TEXT_HINT);
                                    Text.width('100%');
                                    Text.margin({ top: 6 });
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
                        Button.createWithLabel('保存分类到资料库');
                        Button.width('100%');
                        Button.height(40);
                        Button.fontSize(Theme.FS_SMALL);
                        Button.backgroundColor(Theme.SUCCESS);
                        Button.onClick(() => { this.applyCategories(); });
                    }, Button);
                    Button.pop();
                });
            }
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                });
            }
        }, If);
        If.pop();
        Column.pop();
    }
    langChip(label: string, value: string, parent = null) {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(label);
            Text.fontSize(Theme.FS_TINY);
            Text.fontColor(this.libLang === value ? Color.White : Theme.TEXT_SECONDARY);
            Text.backgroundColor(this.libLang === value ? Theme.PRIMARY : Theme.BG);
            Text.padding({ left: 12, right: 12, top: 5, bottom: 5 });
            Text.borderRadius(12);
            Text.margin({ right: 8 });
            Text.onClick(() => { this.libLang = value; });
        }, Text);
        Text.pop();
    }
    sceneChip(label: string, value: string, parent = null) {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(label);
            Text.fontSize(Theme.FS_TINY);
            Text.fontColor(this.libScene === value ? Color.White : Theme.TEXT_SECONDARY);
            Text.backgroundColor(this.libScene === value ? Theme.PRIMARY : Theme.BG);
            Text.padding({ left: 12, right: 12, top: 5, bottom: 5 });
            Text.borderRadius(12);
            Text.margin({ right: 8 });
            Text.onClick(() => { this.libScene = value; });
        }, Text);
        Text.pop();
    }
    rerender() {
        this.updateDirtyElements();
    }
    public __resetStateVarsOnReuse__Internal(params: Object): void {
    }
}
