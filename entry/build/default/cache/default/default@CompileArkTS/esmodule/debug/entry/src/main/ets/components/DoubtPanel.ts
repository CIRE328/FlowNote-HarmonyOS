if (!("finalizeConstruction" in ViewPU.prototype)) {
    Reflect.set(ViewPU.prototype, "finalizeConstruction", () => { });
}
interface DoubtPanel_Params {
    result?: DoubtResult;
    noteText?: string;
    onDecide?: (item: DoubtItem, adopt: boolean) => void;
    onClose?: () => void;
    handledIds?: string[];
}
import { Theme } from "@bundle:com.flownote.learning/entry/ets/components/Theme";
import type { DoubtItem, DoubtResult } from '../model/DoubtDiscoveryService';
import { ProfileDim } from "@bundle:com.flownote.learning/entry/ets/model/LearnerProfile";
export class DoubtPanel extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.__result = new SynchedPropertyObjectOneWayPU(params.result, this, "result");
        this.__noteText = new SynchedPropertySimpleOneWayPU(params.noteText, this, "noteText");
        this.onDecide = undefined;
        this.onClose = undefined;
        this.__handledIds = new ObservedPropertyObjectPU([], this, "handledIds");
        this.setInitiallyProvidedValue(params);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: DoubtPanel_Params) {
        if (params.result === undefined) {
            this.__result.set(DoubtPanel.emptyResult());
        }
        if (params.noteText === undefined) {
            this.__noteText.set('');
        }
        if (params.onDecide !== undefined) {
            this.onDecide = params.onDecide;
        }
        if (params.onClose !== undefined) {
            this.onClose = params.onClose;
        }
        if (params.handledIds !== undefined) {
            this.handledIds = params.handledIds;
        }
    }
    updateStateVars(params: DoubtPanel_Params) {
        this.__result.reset(params.result);
        this.__noteText.reset(params.noteText);
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
        this.__result.purgeDependencyOnElmtId(rmElmtId);
        this.__noteText.purgeDependencyOnElmtId(rmElmtId);
        this.__handledIds.purgeDependencyOnElmtId(rmElmtId);
    }
    aboutToBeDeleted() {
        this.__result.aboutToBeDeleted();
        this.__noteText.aboutToBeDeleted();
        this.__handledIds.aboutToBeDeleted();
        SubscriberManager.Get().delete(this.id__());
        this.aboutToBeDeletedInternal();
    }
    private __result: SynchedPropertySimpleOneWayPU<DoubtResult>;
    get result() {
        return this.__result.get();
    }
    set result(newValue: DoubtResult) {
        this.__result.set(newValue);
    }
    private __noteText: SynchedPropertySimpleOneWayPU<string>;
    get noteText() {
        return this.__noteText.get();
    }
    set noteText(newValue: string) {
        this.__noteText.set(newValue);
    }
    private onDecide?: (item: DoubtItem, adopt: boolean) => void;
    private onClose?: () => void;
    private __handledIds: ObservedPropertyObjectPU<string[]>;
    get handledIds() {
        return this.__handledIds.get();
    }
    set handledIds(newValue: string[]) {
        this.__handledIds.set(newValue);
    }
    static emptyResult(): DoubtResult {
        return {
            ok: false,
            items: [],
            source: '',
            citation: '',
            usedDimensions: [],
            degraded: false,
            error: ''
        };
    }
    private isHandled(id: string): boolean {
        return this.handledIds.indexOf(id) >= 0;
    }
    private markHandled(id: string): void {
        if (this.handledIds.indexOf(id) < 0) {
            const next: string[] = [];
            for (const item of this.handledIds) {
                next.push(item);
            }
            next.push(id);
            this.handledIds = next;
        }
    }
    private pendingCount(): number {
        let n: number = 0;
        for (const item of this.result.items) {
            if (!this.isHandled(item.id)) {
                n++;
            }
        }
        return n;
    }
    initialRender() {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.width('100%');
            Column.height('100%');
            Column.padding(Theme.SP_LG);
            Column.backgroundColor(Theme.BG);
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 标题栏
            Row.create();
            // 标题栏
            Row.width('100%');
            // 标题栏
            Row.margin({ bottom: Theme.SP_SM });
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('疑难点建议');
            Text.fontSize(Theme.FS_H2);
            Text.fontWeight(FontWeight.Bold);
            Text.fontColor(Theme.TEXT);
            Text.layoutWeight(1);
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('关闭');
            Text.fontSize(Theme.FS_SMALL);
            Text.fontColor(Theme.PRIMARY);
            Text.onClick(() => { if (this.onClose) {
                this.onClose();
            } });
        }, Text);
        Text.pop();
        // 标题栏
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 来源标注（数据诚实）
            Column.create();
            // 来源标注（数据诚实）
            Column.width('100%');
            // 来源标注（数据诚实）
            Column.padding(Theme.SP_MD);
            // 来源标注（数据诚实）
            Column.backgroundColor(this.result.degraded ? '#FFF8E1' : Theme.PRIMARY_LIGHT);
            // 来源标注（数据诚实）
            Column.borderRadius(10);
            // 来源标注（数据诚实）
            Column.margin({ bottom: Theme.SP_MD });
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width('100%');
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.result.degraded ? '端侧规则 · 降级结果' : '云端生成 · AI 推断');
            Text.fontSize(Theme.FS_TINY);
            Text.fontColor(this.result.degraded ? Theme.WARNING : Theme.PRIMARY);
            Text.fontWeight(FontWeight.Bold);
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Blank.create();
        }, Blank);
        Blank.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('待处理 ' + this.pendingCount().toString() + ' 条');
            Text.fontSize(Theme.FS_TINY);
            Text.fontColor(Theme.TEXT_HINT);
        }, Text);
        Text.pop();
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.result.citation);
            Text.fontSize(Theme.FS_TINY);
            Text.fontColor(Theme.TEXT_SECONDARY);
            Text.width('100%');
            Text.margin({ top: 4 });
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.result.error.length > 0) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create(this.result.error);
                        Text.fontSize(Theme.FS_TINY);
                        Text.fontColor(this.result.degraded ? Theme.WARNING : Theme.DANGER);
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
        // 来源标注（数据诚实）
        Column.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.result.items.length === 0) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('未发现可定位到原文的疑点。可稍后重试，或直接在笔记页手动标记。');
                        Text.fontSize(Theme.FS_SMALL);
                        Text.fontColor(Theme.TEXT_SECONDARY);
                        Text.width('100%');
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
            Scroll.create();
            Scroll.layoutWeight(1);
            Scroll.width('100%');
        }, Scroll);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.width('100%');
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            ForEach.create();
            const forEachItemGenFunction = _item => {
                const item = _item;
                this.observeComponentCreation2((elmtId, isInitialRender) => {
                    If.create();
                    if (!this.isHandled(item.id)) {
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
                                // 原文片段：已通过原文定位校验
                                Text.create('"' + item.quote + '"');
                                // 原文片段：已通过原文定位校验
                                Text.fontSize(Theme.FS_BODY);
                                // 原文片段：已通过原文定位校验
                                Text.fontColor(Theme.TEXT);
                                // 原文片段：已通过原文定位校验
                                Text.fontWeight(FontWeight.Medium);
                                // 原文片段：已通过原文定位校验
                                Text.width('100%');
                                // 原文片段：已通过原文定位校验
                                Text.backgroundColor(Theme.ACCENT_LIGHT);
                                // 原文片段：已通过原文定位校验
                                Text.padding(Theme.SP_SM);
                                // 原文片段：已通过原文定位校验
                                Text.borderRadius(6);
                            }, Text);
                            // 原文片段：已通过原文定位校验
                            Text.pop();
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Row.create();
                                Row.width('100%');
                                Row.margin({ top: Theme.SP_SM });
                            }, Row);
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Text.create('依据维度：' + ProfileDim.label(item.dimension));
                                Text.fontSize(Theme.FS_TINY);
                                Text.fontColor(Theme.ACCENT);
                            }, Text);
                            Text.pop();
                            Row.pop();
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Text.create(item.reason);
                                Text.fontSize(Theme.FS_SMALL);
                                Text.fontColor(Theme.TEXT_SECONDARY);
                                Text.width('100%');
                                Text.margin({ top: 4 });
                            }, Text);
                            Text.pop();
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Text.create('建议：' + item.suggestion);
                                Text.fontSize(Theme.FS_SMALL);
                                Text.fontColor(Theme.TEXT_SECONDARY);
                                Text.width('100%');
                                Text.margin({ top: 4 });
                            }, Text);
                            Text.pop();
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Row.create();
                                Row.width('100%');
                                Row.margin({ top: Theme.SP_MD });
                            }, Row);
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Button.createWithLabel('忽略');
                                Button.fontSize(Theme.FS_TINY);
                                Button.height(30);
                                Button.layoutWeight(1);
                                Button.backgroundColor(Theme.CARD);
                                Button.fontColor(Theme.TEXT_SECONDARY);
                                Button.border({ width: 1, color: Theme.DIVIDER });
                                Button.onClick(() => {
                                    this.markHandled(item.id);
                                    if (this.onDecide) {
                                        this.onDecide(item, false);
                                    }
                                });
                            }, Button);
                            Button.pop();
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Blank.create();
                                Blank.width(8);
                            }, Blank);
                            Blank.pop();
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Button.createWithLabel('采纳 · 标记待确认');
                                Button.fontSize(Theme.FS_TINY);
                                Button.height(30);
                                Button.layoutWeight(1);
                                Button.backgroundColor(Theme.WARNING);
                                Button.onClick(() => {
                                    this.markHandled(item.id);
                                    if (this.onDecide) {
                                        this.onDecide(item, true);
                                    }
                                });
                            }, Button);
                            Button.pop();
                            Row.pop();
                            Column.pop();
                        });
                    }
                    else {
                        this.ifElseBranchUpdateFunction(1, () => {
                        });
                    }
                }, If);
                If.pop();
            };
            this.forEachUpdateFunction(elmtId, this.result.items, forEachItemGenFunction, (item: DoubtItem) => item.id, false, false);
        }, ForEach);
        ForEach.pop();
        Column.pop();
        Scroll.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('采纳后该笔记会标为「待确认」，复习页将自动生成错题卡；忽略会调整画像权重。');
            Text.fontSize(Theme.FS_TINY);
            Text.fontColor(Theme.TEXT_HINT);
            Text.width('100%');
            Text.margin({ top: Theme.SP_SM });
        }, Text);
        Text.pop();
        Column.pop();
    }
    rerender() {
        this.updateDirtyElements();
    }
    public __resetStateVarsOnReuse__Internal(params: Object): void {
    }
}
