if (!("finalizeConstruction" in ViewPU.prototype)) {
    Reflect.set(ViewPU.prototype, "finalizeConstruction", () => { });
}
interface LibraryPage_Params {
    libTab?: number;
}
import { Theme } from "@bundle:com.flownote.learning/entry/ets/components/Theme";
import { SectionTitle } from "@bundle:com.flownote.learning/entry/ets/components/CommonComponents";
import { MaterialPanel } from "@bundle:com.flownote.learning/entry/ets/components/MaterialPanel";
import { GoalPanel } from "@bundle:com.flownote.learning/entry/ets/components/GoalPanel";
export class LibraryPage extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.__libTab = new ObservedPropertySimplePU(0, this, "libTab");
        this.setInitiallyProvidedValue(params);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: LibraryPage_Params) {
        if (params.libTab !== undefined) {
            this.libTab = params.libTab;
        }
    }
    updateStateVars(params: LibraryPage_Params) {
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
        this.__libTab.purgeDependencyOnElmtId(rmElmtId);
    }
    aboutToBeDeleted() {
        this.__libTab.aboutToBeDeleted();
        SubscriberManager.Get().delete(this.id__());
        this.aboutToBeDeletedInternal();
    }
    private __libTab: ObservedPropertySimplePU<number>;
    get libTab() {
        return this.__libTab.get();
    }
    set libTab(newValue: number) {
        this.__libTab.set(newValue);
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
                        title: '资料与目标',
                        subtitle: '上传资料 · 按画像整理 · 设定周期目标并生成计划'
                    }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/pages/LibraryPage.ets", line: 20, col: 9 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {
                            title: '资料与目标',
                            subtitle: '上传资料 · 按画像整理 · 设定周期目标并生成计划'
                        };
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {
                        title: '资料与目标',
                        subtitle: '上传资料 · 按画像整理 · 设定周期目标并生成计划'
                    });
                }
            }, { name: "SectionTitle" });
        }
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width('100%');
            Row.margin({ bottom: Theme.SP_LG });
        }, Row);
        this.tabButton.bind(this)(0, '资料整理');
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Blank.create();
            Blank.width(8);
        }, Blank);
        Blank.pop();
        this.tabButton.bind(this)(1, '目标与计划');
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.libTab === 0) {
                this.ifElseBranchUpdateFunction(0, () => {
                    {
                        this.observeComponentCreation2((elmtId, isInitialRender) => {
                            if (isInitialRender) {
                                let componentCall = new MaterialPanel(this, {}, undefined, elmtId, () => { }, { page: "entry/src/main/ets/pages/LibraryPage.ets", line: 34, col: 11 });
                                ViewPU.create(componentCall);
                                let paramsLambda = () => {
                                    return {};
                                };
                                componentCall.paramsGenerator_ = paramsLambda;
                            }
                            else {
                                this.updateStateVarsOfChildByElmtId(elmtId, {});
                            }
                        }, { name: "MaterialPanel" });
                    }
                });
            }
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                    {
                        this.observeComponentCreation2((elmtId, isInitialRender) => {
                            if (isInitialRender) {
                                let componentCall = new GoalPanel(this, {}, undefined, elmtId, () => { }, { page: "entry/src/main/ets/pages/LibraryPage.ets", line: 36, col: 11 });
                                ViewPU.create(componentCall);
                                let paramsLambda = () => {
                                    return {};
                                };
                                componentCall.paramsGenerator_ = paramsLambda;
                            }
                            else {
                                this.updateStateVarsOfChildByElmtId(elmtId, {});
                            }
                        }, { name: "GoalPanel" });
                    }
                });
            }
        }, If);
        If.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('说明：资料库支持粘贴纯文本，也支持从文件导入 PDF / Word / PPT / TXT / MD 并由端侧解析成文本落入资料库' +
                '（扫描件、图片内文字无法提取，不会假称已支持）。资料整理默认使用内置搜索（必应 RSS），也可自配检索端点。' +
                '课程视频与讲座音频可在采集页导入，云端大模型支持转写接口时可自动转写，不支持时会弹窗提示并暂不开放该功能。' +
                '外文资料的中文摘要与术语对照由云端大模型生成，仅供参考、未经事实核验。');
            Text.fontSize(Theme.FS_TINY);
            Text.fontColor(Theme.TEXT_HINT);
            Text.width('100%');
            Text.margin({ top: Theme.SP_LG, bottom: Theme.SP_XL });
        }, Text);
        Text.pop();
        Column.pop();
        Scroll.pop();
    }
    tabButton(index: number, label: string, parent = null) {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(label);
            Text.fontSize(Theme.FS_SMALL);
            Text.fontColor(this.libTab === index ? Color.White : Theme.PRIMARY);
            Text.backgroundColor(this.libTab === index ? Theme.PRIMARY : Theme.PRIMARY_LIGHT);
            Text.padding({ left: 14, right: 14, top: 8, bottom: 8 });
            Text.borderRadius(16);
            Text.layoutWeight(1);
            Text.textAlign(TextAlign.Center);
            Text.onClick(() => { this.libTab = index; });
        }, Text);
        Text.pop();
    }
    rerender() {
        this.updateDirtyElements();
    }
    public __resetStateVarsOnReuse__Internal(params: Object): void {
    }
}
