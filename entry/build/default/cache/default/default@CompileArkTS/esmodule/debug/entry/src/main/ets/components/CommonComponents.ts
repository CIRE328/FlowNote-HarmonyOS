if (!("finalizeConstruction" in ViewPU.prototype)) {
    Reflect.set(ViewPU.prototype, "finalizeConstruction", () => { });
}
interface NoteCard_Params {
    note?: NoteItem;
    index?: number;
    inDb?: boolean;
    sceneLabel?: string;
    onConfirm?: () => void;
    onCorrect?: () => void;
    onRevoke?: () => void;
    onOpenImage?: () => void;
    onSpeak?: () => void;
    onDoubt?: () => void;
    showHistory?: boolean;
}
interface SectionTitle_Params {
    title?: string;
    subtitle?: string;
}
interface VerifyTag_Params {
    state?: VerifyState;
}
import { Theme } from "@bundle:com.flownote.learning/entry/ets/components/Theme";
import { VerifyState, MediaType, NoteSource } from "@bundle:com.flownote.learning/entry/ets/model/DataModels";
import type { NoteItem } from "@bundle:com.flownote.learning/entry/ets/model/DataModels";
export class VerifyTag extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.__state = new SynchedPropertySimpleOneWayPU(params.state, this, "state");
        this.setInitiallyProvidedValue(params);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: VerifyTag_Params) {
    }
    updateStateVars(params: VerifyTag_Params) {
        this.__state.reset(params.state);
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
        this.__state.purgeDependencyOnElmtId(rmElmtId);
    }
    aboutToBeDeleted() {
        this.__state.aboutToBeDeleted();
        SubscriberManager.Get().delete(this.id__());
        this.aboutToBeDeletedInternal();
    }
    private __state: SynchedPropertySimpleOneWayPU<VerifyState>;
    get state() {
        return this.__state.get();
    }
    set state(newValue: VerifyState) {
        this.__state.set(newValue);
    }
    initialRender() {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.label());
            Text.fontSize(Theme.FS_TINY);
            Text.fontColor(this.color());
            Text.backgroundColor(this.bg());
            Text.padding({ left: 8, right: 8, top: 2, bottom: 2 });
            Text.borderRadius(10);
        }, Text);
        Text.pop();
    }
    private label(): string {
        if (this.state === VerifyState.CONFIRMED) {
            return '已核对';
        }
        if (this.state === VerifyState.CORRECTED) {
            return '已修正';
        }
        if (this.state === VerifyState.DOUBT) {
            return '待确认';
        }
        return '未核对';
    }
    private color(): string {
        if (this.state === VerifyState.CONFIRMED || this.state === VerifyState.CORRECTED) {
            return Theme.SUCCESS;
        }
        if (this.state === VerifyState.DOUBT) {
            return Theme.WARNING;
        }
        return Theme.TEXT_HINT;
    }
    private bg(): string {
        if (this.state === VerifyState.CONFIRMED || this.state === VerifyState.CORRECTED) {
            return '#E8F5E9';
        }
        if (this.state === VerifyState.DOUBT) {
            return '#FFF3E0';
        }
        return '#F5F5F5';
    }
    rerender() {
        this.updateDirtyElements();
    }
    public __resetStateVarsOnReuse__Internal(params: Object): void {
    }
}
export class SectionTitle extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.__title = new SynchedPropertySimpleOneWayPU(params.title, this, "title");
        this.__subtitle = new SynchedPropertySimpleOneWayPU(params.subtitle, this, "subtitle");
        this.setInitiallyProvidedValue(params);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: SectionTitle_Params) {
    }
    updateStateVars(params: SectionTitle_Params) {
        this.__title.reset(params.title);
        this.__subtitle.reset(params.subtitle);
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
        this.__title.purgeDependencyOnElmtId(rmElmtId);
        this.__subtitle.purgeDependencyOnElmtId(rmElmtId);
    }
    aboutToBeDeleted() {
        this.__title.aboutToBeDeleted();
        this.__subtitle.aboutToBeDeleted();
        SubscriberManager.Get().delete(this.id__());
        this.aboutToBeDeletedInternal();
    }
    private __title: SynchedPropertySimpleOneWayPU<string>;
    get title() {
        return this.__title.get();
    }
    set title(newValue: string) {
        this.__title.set(newValue);
    }
    private __subtitle: SynchedPropertySimpleOneWayPU<string>;
    get subtitle() {
        return this.__subtitle.get();
    }
    set subtitle(newValue: string) {
        this.__subtitle.set(newValue);
    }
    initialRender() {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.width('100%');
            Column.margin({ bottom: Theme.SP_MD });
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.title);
            Text.fontSize(Theme.FS_H2);
            Text.fontWeight(FontWeight.Bold);
            Text.fontColor(Theme.TEXT);
            Text.width('100%');
            Text.textAlign(TextAlign.Start);
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.subtitle.length > 0) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create(this.subtitle);
                        Text.fontSize(Theme.FS_SMALL);
                        Text.fontColor(Theme.TEXT_SECONDARY);
                        Text.width('100%');
                        Text.textAlign(TextAlign.Start);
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
    }
    rerender() {
        this.updateDirtyElements();
    }
    public __resetStateVarsOnReuse__Internal(params: Object): void {
    }
}
export class NoteCard extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.__note = new SynchedPropertyObjectOneWayPU(params.note, this, "note");
        this.__index = new SynchedPropertySimpleOneWayPU(params.index, this, "index");
        this.__inDb = new SynchedPropertySimpleOneWayPU(params.inDb, this, "inDb");
        this.__sceneLabel = new SynchedPropertySimpleOneWayPU(params.sceneLabel, this, "sceneLabel");
        this.onConfirm = undefined;
        this.onCorrect = undefined;
        this.onRevoke = undefined;
        this.onOpenImage = undefined;
        this.onSpeak = undefined;
        this.onDoubt = undefined;
        this.__showHistory = new ObservedPropertySimplePU(false, this, "showHistory");
        this.setInitiallyProvidedValue(params);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: NoteCard_Params) {
        if (params.inDb === undefined) {
            this.__inDb.set(false);
        }
        if (params.sceneLabel === undefined) {
            this.__sceneLabel.set('课堂');
        }
        if (params.onConfirm !== undefined) {
            this.onConfirm = params.onConfirm;
        }
        if (params.onCorrect !== undefined) {
            this.onCorrect = params.onCorrect;
        }
        if (params.onRevoke !== undefined) {
            this.onRevoke = params.onRevoke;
        }
        if (params.onOpenImage !== undefined) {
            this.onOpenImage = params.onOpenImage;
        }
        if (params.onSpeak !== undefined) {
            this.onSpeak = params.onSpeak;
        }
        if (params.onDoubt !== undefined) {
            this.onDoubt = params.onDoubt;
        }
        if (params.showHistory !== undefined) {
            this.showHistory = params.showHistory;
        }
    }
    updateStateVars(params: NoteCard_Params) {
        this.__note.reset(params.note);
        this.__index.reset(params.index);
        this.__inDb.reset(params.inDb);
        this.__sceneLabel.reset(params.sceneLabel);
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
        this.__note.purgeDependencyOnElmtId(rmElmtId);
        this.__index.purgeDependencyOnElmtId(rmElmtId);
        this.__inDb.purgeDependencyOnElmtId(rmElmtId);
        this.__sceneLabel.purgeDependencyOnElmtId(rmElmtId);
        this.__showHistory.purgeDependencyOnElmtId(rmElmtId);
    }
    aboutToBeDeleted() {
        this.__note.aboutToBeDeleted();
        this.__index.aboutToBeDeleted();
        this.__inDb.aboutToBeDeleted();
        this.__sceneLabel.aboutToBeDeleted();
        this.__showHistory.aboutToBeDeleted();
        SubscriberManager.Get().delete(this.id__());
        this.aboutToBeDeletedInternal();
    }
    private __note: SynchedPropertySimpleOneWayPU<NoteItem>;
    get note() {
        return this.__note.get();
    }
    set note(newValue: NoteItem) {
        this.__note.set(newValue);
    }
    private __index: SynchedPropertySimpleOneWayPU<number>;
    get index() {
        return this.__index.get();
    }
    set index(newValue: number) {
        this.__index.set(newValue);
    }
    private __inDb: SynchedPropertySimpleOneWayPU<boolean>; // 是否已进入「已确认记录数据库」
    get inDb() {
        return this.__inDb.get();
    }
    set inDb(newValue: boolean) {
        this.__inDb.set(newValue);
    }
    private __sceneLabel: SynchedPropertySimpleOneWayPU<string>; // 需求 4：课堂 / 课下
    get sceneLabel() {
        return this.__sceneLabel.get();
    }
    set sceneLabel(newValue: string) {
        this.__sceneLabel.set(newValue);
    }
    private onConfirm?: () => void;
    private onCorrect?: () => void;
    private onRevoke?: () => void; // 撤销入库（用户可控）
    private onOpenImage?: () => void; // 点击图片查看大图
    private onSpeak?: () => void; // 朗读这条笔记（TTS）
    private onDoubt?: () => void; // 结合画像主动发现疑难点（云端生成）
    private __showHistory: ObservedPropertySimplePU<boolean>;
    get showHistory() {
        return this.__showHistory.get();
    }
    set showHistory(newValue: boolean) {
        this.__showHistory.set(newValue);
    }
    initialRender() {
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
            Text.create(`#${this.index + 1}  ${this.note.sourceLabel()}`);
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
            Text.create(this.sceneLabel);
            Text.fontSize(Theme.FS_TINY);
            Text.fontColor(Theme.ACCENT);
            Text.backgroundColor(Theme.ACCENT_LIGHT);
            Text.padding({ left: 6, right: 6, top: 2, bottom: 2 });
            Text.borderRadius(8);
            Text.margin({ right: 6 });
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.note.timeText());
            Text.fontSize(Theme.FS_TINY);
            Text.fontColor(Theme.TEXT_HINT);
            Text.margin({ right: 8 });
        }, Text);
        Text.pop();
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new VerifyTag(this, { state: this.note.verify }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/CommonComponents.ets", line: 117, col: 9 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {
                            state: this.note.verify
                        };
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {
                        state: this.note.verify
                    });
                }
            }, { name: "VerifyTag" });
        }
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            // 真实素材展示：图片缩略图（可点击查看）/ 语音朗读入口
            if (this.note.mediaType === MediaType.IMAGE && this.note.mediaUri.length > 0) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Stack.create({ alignContent: Alignment.BottomEnd });
                        Stack.width('100%');
                        Stack.borderRadius(8);
                        Stack.onClick(() => { if (this.onOpenImage) {
                            this.onOpenImage();
                        } });
                        Stack.margin({ bottom: Theme.SP_SM });
                    }, Stack);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Image.create(this.note.mediaUri);
                        Image.width('100%');
                        Image.height(150);
                        Image.objectFit(ImageFit.Cover);
                        Image.borderRadius(8);
                    }, Image);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('点击查看');
                        Text.fontSize(Theme.FS_TINY);
                        Text.fontColor(Color.White);
                        Text.backgroundColor('#66000000');
                        Text.padding({ left: 6, right: 6, top: 2, bottom: 2 });
                        Text.borderRadius(4);
                        Text.margin({ right: 6, bottom: 6 });
                    }, Text);
                    Text.pop();
                    Stack.pop();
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
            if (this.note.mediaType === MediaType.AUDIO && this.note.mediaUri.length > 0) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Row.create();
                        Row.width('100%');
                        Row.margin({ bottom: Theme.SP_SM });
                    }, Row);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('音频');
                        Text.fontSize(Theme.FS_TINY);
                        Text.fontColor(Color.White);
                        Text.backgroundColor(Theme.ACCENT);
                        Text.padding({ left: 8, right: 8, top: 2, bottom: 2 });
                        Text.borderRadius(10);
                    }, Text);
                    Text.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('▶ 朗读这条');
                        Text.fontSize(Theme.FS_TINY);
                        Text.fontColor(Theme.PRIMARY);
                        Text.margin({ left: 8 });
                        Text.onClick(() => { if (this.onSpeak) {
                            this.onSpeak();
                        } });
                    }, Text);
                    Text.pop();
                    Row.pop();
                });
            }
            // 跨语言：译文笔记做「原文 · 译文」双栏对照阅读，而不是两条孤立记录
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                });
            }
        }, If);
        If.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            // 跨语言：译文笔记做「原文 · 译文」双栏对照阅读，而不是两条孤立记录
            if (this.note.source === NoteSource.TRANSLATION && this.note.originalText.length > 0 &&
                this.note.originalText !== this.note.text) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Column.create();
                        Column.width('100%');
                    }, Column);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Row.create();
                        Row.width('100%');
                        Row.margin({ bottom: 6 });
                    }, Row);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('原文 · 译文对照阅读');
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
                        Text.create('云端翻译 · 待核对');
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
                        Text.create(this.note.originalText);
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
                        Text.create('译文');
                        Text.fontSize(Theme.FS_TINY);
                        Text.fontColor(Theme.TEXT_HINT);
                    }, Text);
                    Text.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create(this.note.text);
                        Text.fontSize(Theme.FS_SMALL);
                        Text.fontColor(Theme.TEXT);
                        Text.width('100%');
                        Text.margin({ top: 4 });
                    }, Text);
                    Text.pop();
                    Column.pop();
                    Row.pop();
                    Column.pop();
                });
            }
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create(this.note.text);
                        Text.fontSize(Theme.FS_BODY);
                        Text.fontColor(Theme.TEXT);
                        Text.width('100%');
                        Text.textAlign(TextAlign.Start);
                    }, Text);
                    Text.pop();
                });
            }
        }, If);
        If.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            // 术语 / 实体标签：由端侧 NLP 分词与实体抽取产出
            if (this.note.hasTags()) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Flex.create({ wrap: FlexWrap.Wrap });
                        Flex.width('100%');
                        Flex.margin({ top: 6 });
                    }, Flex);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        ForEach.create();
                        const forEachItemGenFunction = (_item, i: number) => {
                            const tag = _item;
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Text.create(tag);
                                Text.fontSize(Theme.FS_TINY);
                                Text.fontColor(Theme.ACCENT);
                                Text.backgroundColor(Theme.ACCENT_LIGHT);
                                Text.padding({ left: 6, right: 6, top: 2, bottom: 2 });
                                Text.borderRadius(4);
                                Text.margin({ right: 6, bottom: 4 });
                            }, Text);
                            Text.pop();
                        };
                        this.forEachUpdateFunction(elmtId, this.note.tagList(), forEachItemGenFunction, (tag: string, i: number) => tag + '_' + i.toString(), true, true);
                    }, ForEach);
                    ForEach.pop();
                    Flex.pop();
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
            Text.create(`来源：${this.note.sourceRef}`);
            Text.fontSize(Theme.FS_TINY);
            Text.fontColor(Theme.TEXT_SECONDARY);
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Blank.create();
        }, Blank);
        Blank.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(`置信度 ${this.note.confidencePercent()}%`);
            Text.fontSize(Theme.FS_TINY);
            Text.fontColor(this.note.confidence >= 0.75 ? Theme.SUCCESS : Theme.WARNING);
        }, Text);
        Text.pop();
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            // 修正留痕
            if (this.note.hasHistory()) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Row.create();
                        Row.width('100%');
                        Row.margin({ top: 6 });
                        Row.onClick(() => { this.showHistory = !this.showHistory; });
                    }, Row);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create(`已修正 ${this.note.historyLines().length} 次`);
                        Text.fontSize(Theme.FS_TINY);
                        Text.fontColor(Theme.SUCCESS);
                    }, Text);
                    Text.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create(this.showHistory ? '收起' : '查看');
                        Text.fontSize(Theme.FS_TINY);
                        Text.fontColor(Theme.PRIMARY);
                        Text.margin({ left: 6 });
                    }, Text);
                    Text.pop();
                    Row.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        If.create();
                        if (this.showHistory) {
                            this.ifElseBranchUpdateFunction(0, () => {
                                this.observeComponentCreation2((elmtId, isInitialRender) => {
                                    Column.create();
                                    Column.width('100%');
                                    Column.padding(Theme.SP_SM);
                                    Column.backgroundColor(Theme.BG);
                                    Column.borderRadius(6);
                                    Column.margin({ top: 4 });
                                }, Column);
                                this.observeComponentCreation2((elmtId, isInitialRender) => {
                                    ForEach.create();
                                    const forEachItemGenFunction = (_item, i: number) => {
                                        const line = _item;
                                        this.observeComponentCreation2((elmtId, isInitialRender) => {
                                            Text.create(line);
                                            Text.fontSize(Theme.FS_TINY);
                                            Text.fontColor(Theme.TEXT_SECONDARY);
                                            Text.width('100%');
                                            Text.margin({ top: 2 });
                                        }, Text);
                                        Text.pop();
                                    };
                                    this.forEachUpdateFunction(elmtId, this.note.historyLines(), forEachItemGenFunction, (line: string, i: number) => i.toString() + '_' + line, true, true);
                                }, ForEach);
                                ForEach.pop();
                                Column.pop();
                            });
                        }
                        else {
                            this.ifElseBranchUpdateFunction(1, () => {
                            });
                        }
                    }, If);
                    If.pop();
                });
            }
            // 需求 5：每条记录都保留「确认无误 / 我要修正」，去掉「核对提示」
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                });
            }
        }, If);
        If.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 需求 5：每条记录都保留「确认无误 / 我要修正」，去掉「核对提示」
            Row.create();
            // 需求 5：每条记录都保留「确认无误 / 我要修正」，去掉「核对提示」
            Row.width('100%');
            // 需求 5：每条记录都保留「确认无误 / 我要修正」，去掉「核对提示」
            Row.margin({ top: Theme.SP_SM });
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Button.createWithLabel(this.inDb ? '确认无误（已入库）' : '确认无误并入库');
            Button.fontSize(Theme.FS_TINY);
            Button.height(28);
            Button.layoutWeight(1);
            Button.backgroundColor(this.inDb ? Theme.TEXT_HINT : Theme.SUCCESS);
            Button.onClick(() => { if (this.onConfirm) {
                this.onConfirm();
            } });
        }, Button);
        Button.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Blank.create();
            Blank.width(8);
        }, Blank);
        Blank.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Button.createWithLabel('我要修正');
            Button.fontSize(Theme.FS_TINY);
            Button.height(28);
            Button.layoutWeight(1);
            Button.backgroundColor(Theme.WARNING);
            Button.onClick(() => { if (this.onCorrect) {
                this.onCorrect();
            } });
        }, Button);
        Button.pop();
        // 需求 5：每条记录都保留「确认无误 / 我要修正」，去掉「核对提示」
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.inDb) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Row.create();
                        Row.width('100%');
                        Row.margin({ top: 6 });
                    }, Row);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('✓ 已进入数据库，参与用户画像');
                        Text.fontSize(Theme.FS_TINY);
                        Text.fontColor(Theme.SUCCESS);
                        Text.layoutWeight(1);
                    }, Text);
                    Text.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('撤销入库');
                        Text.fontSize(Theme.FS_TINY);
                        Text.fontColor(Theme.PRIMARY);
                        Text.onClick(() => { if (this.onRevoke) {
                            this.onRevoke();
                        } });
                    }, Text);
                    Text.pop();
                    Row.pop();
                });
            }
            // AI 主动发现疑难点：结合用户画像，由云端生成、用户确认
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                });
            }
        }, If);
        If.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // AI 主动发现疑难点：结合用户画像，由云端生成、用户确认
            Button.createWithLabel('结合画像找疑点');
            // AI 主动发现疑难点：结合用户画像，由云端生成、用户确认
            Button.fontSize(Theme.FS_TINY);
            // AI 主动发现疑难点：结合用户画像，由云端生成、用户确认
            Button.height(30);
            // AI 主动发现疑难点：结合用户画像，由云端生成、用户确认
            Button.width('100%');
            // AI 主动发现疑难点：结合用户画像，由云端生成、用户确认
            Button.backgroundColor(Theme.ACCENT_LIGHT);
            // AI 主动发现疑难点：结合用户画像，由云端生成、用户确认
            Button.fontColor(Theme.ACCENT);
            // AI 主动发现疑难点：结合用户画像，由云端生成、用户确认
            Button.onClick(() => { if (this.onDoubt) {
                this.onDoubt();
            } });
            // AI 主动发现疑难点：结合用户画像，由云端生成、用户确认
            Button.margin({ top: Theme.SP_SM });
        }, Button);
        // AI 主动发现疑难点：结合用户画像，由云端生成、用户确认
        Button.pop();
        Column.pop();
    }
    rerender() {
        this.updateDirtyElements();
    }
    public __resetStateVarsOnReuse__Internal(params: Object): void {
    }
}
