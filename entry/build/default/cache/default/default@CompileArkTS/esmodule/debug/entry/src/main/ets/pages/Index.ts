if (!("finalizeConstruction" in ViewPU.prototype)) {
    Reflect.set(ViewPU.prototype, "finalizeConstruction", () => { });
}
interface Index_Params {
    currentTab?: number;
    showPanel?: boolean;
    panelType?: string;
    sessions?: StudySession[];
    activeId?: string;
    avoidTopPx?: number;
    avoidBottomPx?: number;
}
import type { StudySession } from '../model/DataModels';
import { SeedData } from "@bundle:com.flownote.learning/entry/ets/model/SeedData";
import { StorageService } from "@bundle:com.flownote.learning/entry/ets/model/StorageService";
import { DeviceTypeService, DeviceOverride } from "@bundle:com.flownote.learning/entry/ets/model/DeviceTypeService";
import { AppStateKeys } from "@bundle:com.flownote.learning/entry/ets/model/AppState";
import { Theme } from "@bundle:com.flownote.learning/entry/ets/components/Theme";
import { TipsPanel, SettingsPanel, HelpPanel, AboutPanel } from "@bundle:com.flownote.learning/entry/ets/components/AppPanels";
import { CapturePage } from "@bundle:com.flownote.learning/entry/ets/pages/CapturePage";
import { NotesPage } from "@bundle:com.flownote.learning/entry/ets/pages/NotesPage";
import { RelayPage } from "@bundle:com.flownote.learning/entry/ets/pages/RelayPage";
import { ReviewPage } from "@bundle:com.flownote.learning/entry/ets/pages/ReviewPage";
import { ProfilePage } from "@bundle:com.flownote.learning/entry/ets/pages/ProfilePage";
import { LibraryPage } from "@bundle:com.flownote.learning/entry/ets/pages/LibraryPage";
class Index extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.__currentTab = new ObservedPropertySimplePU(0, this, "currentTab");
        this.__showPanel = new ObservedPropertySimplePU(false, this, "showPanel");
        this.__panelType = new ObservedPropertySimplePU('tips', this, "panelType");
        this.__sessions = this.createStorageLink('flownote_sessions', [], "sessions");
        this.__activeId = this.createStorageLink('flownote_active_id', '', "activeId");
        this.__avoidTopPx = this.createStorageLink('flownote_avoid_top_px', 0, "avoidTopPx");
        this.__avoidBottomPx = this.createStorageLink('flownote_avoid_bottom_px', 0, "avoidBottomPx");
        this.setInitiallyProvidedValue(params);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: Index_Params) {
        if (params.currentTab !== undefined) {
            this.currentTab = params.currentTab;
        }
        if (params.showPanel !== undefined) {
            this.showPanel = params.showPanel;
        }
        if (params.panelType !== undefined) {
            this.panelType = params.panelType;
        }
    }
    updateStateVars(params: Index_Params) {
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
        this.__currentTab.purgeDependencyOnElmtId(rmElmtId);
        this.__showPanel.purgeDependencyOnElmtId(rmElmtId);
        this.__panelType.purgeDependencyOnElmtId(rmElmtId);
        this.__sessions.purgeDependencyOnElmtId(rmElmtId);
        this.__activeId.purgeDependencyOnElmtId(rmElmtId);
        this.__avoidTopPx.purgeDependencyOnElmtId(rmElmtId);
        this.__avoidBottomPx.purgeDependencyOnElmtId(rmElmtId);
    }
    aboutToBeDeleted() {
        this.__currentTab.aboutToBeDeleted();
        this.__showPanel.aboutToBeDeleted();
        this.__panelType.aboutToBeDeleted();
        this.__sessions.aboutToBeDeleted();
        this.__activeId.aboutToBeDeleted();
        this.__avoidTopPx.aboutToBeDeleted();
        this.__avoidBottomPx.aboutToBeDeleted();
        SubscriberManager.Get().delete(this.id__());
        this.aboutToBeDeletedInternal();
    }
    private __currentTab: ObservedPropertySimplePU<number>;
    get currentTab() {
        return this.__currentTab.get();
    }
    set currentTab(newValue: number) {
        this.__currentTab.set(newValue);
    }
    private __showPanel: ObservedPropertySimplePU<boolean>;
    get showPanel() {
        return this.__showPanel.get();
    }
    set showPanel(newValue: boolean) {
        this.__showPanel.set(newValue);
    }
    private __panelType: ObservedPropertySimplePU<string>;
    get panelType() {
        return this.__panelType.get();
    }
    set panelType(newValue: string) {
        this.__panelType.set(newValue);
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
    // 沉浸式布局下的安全避让高度（px，由 EntryAbility 从窗口避让区域读取）
    private __avoidTopPx: ObservedPropertyAbstractPU<number>;
    get avoidTopPx() {
        return this.__avoidTopPx.get();
    }
    set avoidTopPx(newValue: number) {
        this.__avoidTopPx.set(newValue);
    }
    private __avoidBottomPx: ObservedPropertyAbstractPU<number>;
    get avoidBottomPx() {
        return this.__avoidBottomPx.get();
    }
    set avoidBottomPx(newValue: number) {
        this.__avoidBottomPx.set(newValue);
    }
    aboutToAppear(): void {
        // 设备识别与接力相关的 AppStorage 键预初始化，保证 @StorageLink 有值。
        // 关键：仅在键不存在时才初始化，避免覆盖 EntryAbility.onCreate 中
        // 应用接续已恢复的 continue_device / relay_status 等结果。
        const profile = DeviceTypeService.detect();
        if (!AppStorage.has(AppStateKeys.DEVICE_CATEGORY)) {
            AppStorage.setOrCreate(AppStateKeys.DEVICE_CATEGORY, profile.autoCategory);
        }
        if (!AppStorage.has(AppStateKeys.DEVICE_OVERRIDE)) {
            AppStorage.setOrCreate(AppStateKeys.DEVICE_OVERRIDE, DeviceOverride.AUTO);
        }
        if (!AppStorage.has(AppStateKeys.DEVICE_RAW_TYPE)) {
            AppStorage.setOrCreate(AppStateKeys.DEVICE_RAW_TYPE, profile.rawType);
        }
        if (!AppStorage.has(AppStateKeys.DEVICE_FOLD_LABEL)) {
            AppStorage.setOrCreate(AppStateKeys.DEVICE_FOLD_LABEL, profile.foldLabel);
        }
        if (!AppStorage.has('flownote_continue_device')) {
            AppStorage.setOrCreate('flownote_continue_device', '');
        }
        if (!AppStorage.has(AppStateKeys.RELAY_STATUS)) {
            AppStorage.setOrCreate(AppStateKeys.RELAY_STATUS, '');
        }
        if (!AppStorage.has('flownote_avoid_top_px')) {
            AppStorage.setOrCreate('flownote_avoid_top_px', 0);
        }
        if (!AppStorage.has('flownote_avoid_bottom_px')) {
            AppStorage.setOrCreate('flownote_avoid_bottom_px', 0);
        }
        // 首次启动：初始化测试数据集（会话标题带「【测试数据集】」前缀，明确标注为演示数据）
        if (this.sessions.length === 0) {
            const demos: StudySession[] = SeedData.createDemoSessions();
            // 设备字段按自动识别结果写入，避免在平板/电脑上仍显示"手机"
            const label: string = DeviceTypeService.categoryLabel(profile.autoCategory);
            for (const s of demos) {
                s.device = label;
            }
            this.sessions = demos;
            this.activeId = demos[0].id;
            StorageService.saveSessions(this.sessions);
        }
        else if (this.activeId.length === 0) {
            this.activeId = this.sessions[0].id;
        }
    }
    // 打开某个菜单面板
    private openPanel(type: string): void {
        this.panelType = type;
        this.showPanel = true;
    }
    // 菜单项（左上角按钮点击弹出）：设置 - 快速上手 - 功能说明 - 关于
    private menuItems(): MenuElement[] {
        return [
            { value: '设置', action: () => { this.openPanel('settings'); } },
            { value: '快速上手', action: () => { this.openPanel('tips'); } },
            { value: '功能说明', action: () => { this.openPanel('help'); } },
            { value: '关于', action: () => { this.openPanel('about'); } }
        ];
    }
    initialRender() {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.width('100%');
            Column.height('100%');
            Column.backgroundColor(Theme.BG);
            Column.bindSheet({ value: this.showPanel, changeEvent: newValue => { this.showPanel = newValue; } }, { builder: () => {
                    this.panelBuilder.call(this);
                } }, {
                // 提示/关于内容较少，用中等高度避免大片留白；设置/帮助/大模型内容多，用大高度
                height: (this.panelType === 'tips' || this.panelType === 'about')
                    ? SheetSize.MEDIUM : SheetSize.LARGE,
                showClose: true,
                dragBar: true
            });
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 顶部品牌栏（左侧菜单按钮）
            Row.create();
            // 顶部品牌栏（左侧菜单按钮）
            Row.width('100%');
            // 顶部品牌栏（左侧菜单按钮）
            Row.alignItems(VerticalAlign.Center);
            // 顶部品牌栏（左侧菜单按钮）
            Row.padding({
                left: Theme.SP_LG, right: Theme.SP_LG,
                top: Theme.SP_LG + px2vp(this.avoidTopPx), bottom: Theme.SP_LG
            });
            // 顶部品牌栏（左侧菜单按钮）
            Row.backgroundColor(Theme.PRIMARY_DARK);
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 菜单按钮：用三条自绘横线（而非 ☰ 字符），避免字体基线差异导致与标题错位；
            // 36×32 按钮盒与标题行同一垂直居中基准。
            Row.create();
            // 菜单按钮：用三条自绘横线（而非 ☰ 字符），避免字体基线差异导致与标题错位；
            // 36×32 按钮盒与标题行同一垂直居中基准。
            Row.width(36);
            // 菜单按钮：用三条自绘横线（而非 ☰ 字符），避免字体基线差异导致与标题错位；
            // 36×32 按钮盒与标题行同一垂直居中基准。
            Row.height(32);
            // 菜单按钮：用三条自绘横线（而非 ☰ 字符），避免字体基线差异导致与标题错位；
            // 36×32 按钮盒与标题行同一垂直居中基准。
            Row.justifyContent(FlexAlign.Center);
            // 菜单按钮：用三条自绘横线（而非 ☰ 字符），避免字体基线差异导致与标题错位；
            // 36×32 按钮盒与标题行同一垂直居中基准。
            Row.alignItems(VerticalAlign.Center);
            // 菜单按钮：用三条自绘横线（而非 ☰ 字符），避免字体基线差异导致与标题错位；
            // 36×32 按钮盒与标题行同一垂直居中基准。
            Row.margin({ right: Theme.SP_SM });
            // 菜单按钮：用三条自绘横线（而非 ☰ 字符），避免字体基线差异导致与标题错位；
            // 36×32 按钮盒与标题行同一垂直居中基准。
            Row.bindMenu(this.menuItems());
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.alignItems(HorizontalAlign.Center);
            Column.justifyContent(FlexAlign.Center);
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width(18);
            Row.height(2);
            Row.backgroundColor(Color.White);
            Row.borderRadius(1);
        }, Row);
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width(18);
            Row.height(2);
            Row.backgroundColor(Color.White);
            Row.borderRadius(1);
            Row.margin({ top: 4 });
        }, Row);
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width(18);
            Row.height(2);
            Row.backgroundColor(Color.White);
            Row.borderRadius(1);
            Row.margin({ top: 4 });
        }, Row);
        Row.pop();
        Column.pop();
        // 菜单按钮：用三条自绘横线（而非 ☰ 字符），避免字体基线差异导致与标题错位；
        // 36×32 按钮盒与标题行同一垂直居中基准。
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('接力式 AI 学习流');
            Text.fontSize(Theme.FS_TITLE);
            Text.fontWeight(FontWeight.Bold);
            Text.fontColor(Color.White);
            Text.layoutWeight(1);
        }, Text);
        Text.pop();
        // 顶部品牌栏（左侧菜单按钮）
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Tabs.create({ barPosition: BarPosition.End, index: this.currentTab });
            Tabs.width('100%');
            Tabs.layoutWeight(1);
            Tabs.barHeight(64);
            Tabs.backgroundColor(Theme.CARD);
            Tabs.padding({ bottom: Math.max(0, px2vp(this.avoidBottomPx) - 16) });
            Tabs.onChange((index: number) => { this.currentTab = index; });
        }, Tabs);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            TabContent.create(() => {
                {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        if (isInitialRender) {
                            let componentCall = new CapturePage(this, { onGoNotes: () => { this.currentTab = 1; } }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/pages/Index.ets", line: 148, col: 11 });
                            ViewPU.create(componentCall);
                            let paramsLambda = () => {
                                return {
                                    onGoNotes: () => { this.currentTab = 1; }
                                };
                            };
                            componentCall.paramsGenerator_ = paramsLambda;
                        }
                        else {
                            this.updateStateVarsOfChildByElmtId(elmtId, {});
                        }
                    }, { name: "CapturePage" });
                }
            });
            TabContent.tabBar({ builder: () => {
                    this.tabBuilder.call(this, 0, '采集');
                } });
        }, TabContent);
        TabContent.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            TabContent.create(() => {
                {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        if (isInitialRender) {
                            let componentCall = new NotesPage(this, { onGoLibrary: () => { this.currentTab = 5; } }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/pages/Index.ets", line: 153, col: 11 });
                            ViewPU.create(componentCall);
                            let paramsLambda = () => {
                                return {
                                    onGoLibrary: () => { this.currentTab = 5; }
                                };
                            };
                            componentCall.paramsGenerator_ = paramsLambda;
                        }
                        else {
                            this.updateStateVarsOfChildByElmtId(elmtId, {});
                        }
                    }, { name: "NotesPage" });
                }
            });
            TabContent.tabBar({ builder: () => {
                    this.tabBuilder.call(this, 1, '笔记');
                } });
        }, TabContent);
        TabContent.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            TabContent.create(() => {
                {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        if (isInitialRender) {
                            let componentCall = new RelayPage(this, { onGoReview: () => { this.currentTab = 3; } }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/pages/Index.ets", line: 158, col: 11 });
                            ViewPU.create(componentCall);
                            let paramsLambda = () => {
                                return {
                                    onGoReview: () => { this.currentTab = 3; }
                                };
                            };
                            componentCall.paramsGenerator_ = paramsLambda;
                        }
                        else {
                            this.updateStateVarsOfChildByElmtId(elmtId, {});
                        }
                    }, { name: "RelayPage" });
                }
            });
            TabContent.tabBar({ builder: () => {
                    this.tabBuilder.call(this, 2, '接力');
                } });
        }, TabContent);
        TabContent.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            TabContent.create(() => {
                {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        if (isInitialRender) {
                            let componentCall = new ReviewPage(this, { onGoNotes: () => { this.currentTab = 1; } }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/pages/Index.ets", line: 163, col: 11 });
                            ViewPU.create(componentCall);
                            let paramsLambda = () => {
                                return {
                                    onGoNotes: () => { this.currentTab = 1; }
                                };
                            };
                            componentCall.paramsGenerator_ = paramsLambda;
                        }
                        else {
                            this.updateStateVarsOfChildByElmtId(elmtId, {});
                        }
                    }, { name: "ReviewPage" });
                }
            });
            TabContent.tabBar({ builder: () => {
                    this.tabBuilder.call(this, 3, '复习');
                } });
        }, TabContent);
        TabContent.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            TabContent.create(() => {
                {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        if (isInitialRender) {
                            let componentCall = new ProfilePage(this, {}, undefined, elmtId, () => { }, { page: "entry/src/main/ets/pages/Index.ets", line: 168, col: 11 });
                            ViewPU.create(componentCall);
                            let paramsLambda = () => {
                                return {};
                            };
                            componentCall.paramsGenerator_ = paramsLambda;
                        }
                        else {
                            this.updateStateVarsOfChildByElmtId(elmtId, {});
                        }
                    }, { name: "ProfilePage" });
                }
            });
            TabContent.tabBar({ builder: () => {
                    this.tabBuilder.call(this, 4, '画像');
                } });
        }, TabContent);
        TabContent.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            TabContent.create(() => {
                {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        if (isInitialRender) {
                            let componentCall = new LibraryPage(this, {}, undefined, elmtId, () => { }, { page: "entry/src/main/ets/pages/Index.ets", line: 173, col: 11 });
                            ViewPU.create(componentCall);
                            let paramsLambda = () => {
                                return {};
                            };
                            componentCall.paramsGenerator_ = paramsLambda;
                        }
                        else {
                            this.updateStateVarsOfChildByElmtId(elmtId, {});
                        }
                    }, { name: "LibraryPage" });
                }
            });
            TabContent.tabBar({ builder: () => {
                    this.tabBuilder.call(this, 5, '资料');
                } });
        }, TabContent);
        TabContent.pop();
        Tabs.pop();
        Column.pop();
    }
    panelBuilder(parent = null) {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.width('100%');
            Column.height('100%');
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.panelType === 'settings') {
                this.ifElseBranchUpdateFunction(0, () => {
                    {
                        this.observeComponentCreation2((elmtId, isInitialRender) => {
                            if (isInitialRender) {
                                let componentCall = new SettingsPanel(this, {}, undefined, elmtId, () => { }, { page: "entry/src/main/ets/pages/Index.ets", line: 202, col: 9 });
                                ViewPU.create(componentCall);
                                let paramsLambda = () => {
                                    return {};
                                };
                                componentCall.paramsGenerator_ = paramsLambda;
                            }
                            else {
                                this.updateStateVarsOfChildByElmtId(elmtId, {});
                            }
                        }, { name: "SettingsPanel" });
                    }
                });
            }
            else if (this.panelType === 'help') {
                this.ifElseBranchUpdateFunction(1, () => {
                    {
                        this.observeComponentCreation2((elmtId, isInitialRender) => {
                            if (isInitialRender) {
                                let componentCall = new HelpPanel(this, {}, undefined, elmtId, () => { }, { page: "entry/src/main/ets/pages/Index.ets", line: 204, col: 9 });
                                ViewPU.create(componentCall);
                                let paramsLambda = () => {
                                    return {};
                                };
                                componentCall.paramsGenerator_ = paramsLambda;
                            }
                            else {
                                this.updateStateVarsOfChildByElmtId(elmtId, {});
                            }
                        }, { name: "HelpPanel" });
                    }
                });
            }
            else if (this.panelType === 'about') {
                this.ifElseBranchUpdateFunction(2, () => {
                    {
                        this.observeComponentCreation2((elmtId, isInitialRender) => {
                            if (isInitialRender) {
                                let componentCall = new AboutPanel(this, {}, undefined, elmtId, () => { }, { page: "entry/src/main/ets/pages/Index.ets", line: 206, col: 9 });
                                ViewPU.create(componentCall);
                                let paramsLambda = () => {
                                    return {};
                                };
                                componentCall.paramsGenerator_ = paramsLambda;
                            }
                            else {
                                this.updateStateVarsOfChildByElmtId(elmtId, {});
                            }
                        }, { name: "AboutPanel" });
                    }
                });
            }
            else {
                this.ifElseBranchUpdateFunction(3, () => {
                    {
                        this.observeComponentCreation2((elmtId, isInitialRender) => {
                            if (isInitialRender) {
                                let componentCall = new TipsPanel(this, {}, undefined, elmtId, () => { }, { page: "entry/src/main/ets/pages/Index.ets", line: 208, col: 9 });
                                ViewPU.create(componentCall);
                                let paramsLambda = () => {
                                    return {};
                                };
                                componentCall.paramsGenerator_ = paramsLambda;
                            }
                            else {
                                this.updateStateVarsOfChildByElmtId(elmtId, {});
                            }
                        }, { name: "TipsPanel" });
                    }
                });
            }
        }, If);
        If.pop();
        Column.pop();
    }
    tabBuilder(index: number, name: string, parent = null) {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.width('100%');
            Column.height(56);
            Column.alignItems(HorizontalAlign.Center);
            Column.justifyContent(FlexAlign.Center);
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 图标统一放在 24×24 的固定盒内居中，保证 6 个 Tab 图标高度与基线一致。
            // 「画像」使用系统字体原生支持的 ◉（U+25C9），与 ◎≡⇄★▤ 同属常见符号区、字形度量一致。
            Text.create(this.tabSymbol(index));
            // 图标统一放在 24×24 的固定盒内居中，保证 6 个 Tab 图标高度与基线一致。
            // 「画像」使用系统字体原生支持的 ◉（U+25C9），与 ◎≡⇄★▤ 同属常见符号区、字形度量一致。
            Text.fontSize(20);
            // 图标统一放在 24×24 的固定盒内居中，保证 6 个 Tab 图标高度与基线一致。
            // 「画像」使用系统字体原生支持的 ◉（U+25C9），与 ◎≡⇄★▤ 同属常见符号区、字形度量一致。
            Text.lineHeight(24);
            // 图标统一放在 24×24 的固定盒内居中，保证 6 个 Tab 图标高度与基线一致。
            // 「画像」使用系统字体原生支持的 ◉（U+25C9），与 ◎≡⇄★▤ 同属常见符号区、字形度量一致。
            Text.height(24);
            // 图标统一放在 24×24 的固定盒内居中，保证 6 个 Tab 图标高度与基线一致。
            // 「画像」使用系统字体原生支持的 ◉（U+25C9），与 ◎≡⇄★▤ 同属常见符号区、字形度量一致。
            Text.width('100%');
            // 图标统一放在 24×24 的固定盒内居中，保证 6 个 Tab 图标高度与基线一致。
            // 「画像」使用系统字体原生支持的 ◉（U+25C9），与 ◎≡⇄★▤ 同属常见符号区、字形度量一致。
            Text.textAlign(TextAlign.Center);
            // 图标统一放在 24×24 的固定盒内居中，保证 6 个 Tab 图标高度与基线一致。
            // 「画像」使用系统字体原生支持的 ◉（U+25C9），与 ◎≡⇄★▤ 同属常见符号区、字形度量一致。
            Text.fontColor(this.currentTab === index ? Theme.PRIMARY : Theme.TEXT_HINT);
        }, Text);
        // 图标统一放在 24×24 的固定盒内居中，保证 6 个 Tab 图标高度与基线一致。
        // 「画像」使用系统字体原生支持的 ◉（U+25C9），与 ◎≡⇄★▤ 同属常见符号区、字形度量一致。
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(name);
            Text.fontSize(Theme.FS_TINY);
            Text.lineHeight(16);
            Text.height(16);
            Text.width('100%');
            Text.textAlign(TextAlign.Center);
            Text.fontColor(this.currentTab === index ? Theme.PRIMARY : Theme.TEXT_HINT);
            Text.margin({ top: 2 });
        }, Text);
        Text.pop();
        Column.pop();
    }
    private tabSymbol(index: number): string {
        if (index === 0) {
            return '◎';
        }
        if (index === 1) {
            return '≡';
        }
        if (index === 2) {
            return '⇄';
        }
        if (index === 3) {
            return '★';
        }
        if (index === 4) {
            return '◉';
        }
        return '▤';
    }
    rerender() {
        this.updateDirtyElements();
    }
    public __resetStateVarsOnReuse__Internal(params: Object): void {
    }
    static getEntryName(): string {
        return "Index";
    }
}
registerNamedRoute(() => new Index(undefined, {}), "", { bundleName: "com.flownote.learning", moduleName: "entry", pagePath: "pages/Index", pageFullPath: "entry/src/main/ets/pages/Index", integratedHsp: "false", moduleType: "followWithHap" });
