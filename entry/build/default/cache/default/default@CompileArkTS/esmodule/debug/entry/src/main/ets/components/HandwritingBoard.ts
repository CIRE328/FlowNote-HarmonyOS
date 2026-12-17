if (!("finalizeConstruction" in ViewPU.prototype)) {
    Reflect.set(ViewPU.prototype, "finalizeConstruction", () => { });
}
interface HandwritingBoard_Params {
    onSave?: (uri: string) => void;
    onCancel?: () => void;
    settings?: RenderingContextSettings;
    ctx?: CanvasRenderingContext2D;
    drawing?: boolean;
    hasInk?: boolean;
    saving?: boolean;
}
import { Theme } from "@bundle:com.flownote.learning/entry/ets/components/Theme";
import fileIo from "@ohos:file.fs";
import util from "@ohos:util";
import type common from "@ohos:app.ability.common";
import type { BusinessError } from "@ohos:base";
import promptAction from "@ohos:promptAction";
export class HandwritingBoard extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.onSave = undefined;
        this.onCancel = undefined;
        this.settings = new RenderingContextSettings(true);
        this.ctx = new CanvasRenderingContext2D(this.settings);
        this.drawing = false;
        this.__hasInk = new ObservedPropertySimplePU(false, this, "hasInk");
        this.__saving = new ObservedPropertySimplePU(false, this, "saving");
        this.setInitiallyProvidedValue(params);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: HandwritingBoard_Params) {
        if (params.onSave !== undefined) {
            this.onSave = params.onSave;
        }
        if (params.onCancel !== undefined) {
            this.onCancel = params.onCancel;
        }
        if (params.settings !== undefined) {
            this.settings = params.settings;
        }
        if (params.ctx !== undefined) {
            this.ctx = params.ctx;
        }
        if (params.drawing !== undefined) {
            this.drawing = params.drawing;
        }
        if (params.hasInk !== undefined) {
            this.hasInk = params.hasInk;
        }
        if (params.saving !== undefined) {
            this.saving = params.saving;
        }
    }
    updateStateVars(params: HandwritingBoard_Params) {
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
        this.__hasInk.purgeDependencyOnElmtId(rmElmtId);
        this.__saving.purgeDependencyOnElmtId(rmElmtId);
    }
    aboutToBeDeleted() {
        this.__hasInk.aboutToBeDeleted();
        this.__saving.aboutToBeDeleted();
        SubscriberManager.Get().delete(this.id__());
        this.aboutToBeDeletedInternal();
    }
    private onSave?: (uri: string) => void;
    private onCancel?: () => void;
    private settings: RenderingContextSettings;
    private ctx: CanvasRenderingContext2D;
    private drawing: boolean;
    private __hasInk: ObservedPropertySimplePU<boolean>;
    get hasInk() {
        return this.__hasInk.get();
    }
    set hasInk(newValue: boolean) {
        this.__hasInk.set(newValue);
    }
    private __saving: ObservedPropertySimplePU<boolean>;
    get saving() {
        return this.__saving.get();
    }
    set saving(newValue: boolean) {
        this.__saving.set(newValue);
    }
    private setupPen(): void {
        this.ctx.lineWidth = 3;
        this.ctx.strokeStyle = '#212121';
        this.ctx.lineCap = 'round';
        this.ctx.lineJoin = 'round';
    }
    private clearAll(): void {
        this.ctx.clearRect(0, 0, 10000, 10000);
        this.hasInk = false;
    }
    private handleTouch(event: TouchEvent): void {
        if (event.touches.length === 0) {
            return;
        }
        const x: number = event.touches[0].x;
        const y: number = event.touches[0].y;
        if (event.type === TouchType.Down) {
            this.ctx.beginPath();
            this.ctx.moveTo(x, y);
            this.drawing = true;
            this.hasInk = true;
        }
        else if (event.type === TouchType.Move && this.drawing) {
            this.ctx.lineTo(x, y);
            this.ctx.stroke();
        }
        else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
            this.drawing = false;
        }
    }
    // 导出为 PNG 文件，返回可被 Image 组件使用的 uri
    private async save(): Promise<void> {
        if (!this.hasInk) {
            promptAction.showToast({ message: '还没有书写内容', duration: 1600 });
            return;
        }
        this.saving = true;
        try {
            const dataUrl: string = this.ctx.toDataURL('image/png');
            const commaIndex: number = dataUrl.indexOf(',');
            const base64: string = commaIndex >= 0 ? dataUrl.substring(commaIndex + 1) : dataUrl;
            const helper = new util.Base64Helper();
            const bytes: Uint8Array = helper.decodeSync(base64);
            const buffer: ArrayBuffer = bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength);
            const context = getContext(this) as common.UIAbilityContext;
            const path: string = context.filesDir + '/handwriting_' + Date.now().toString() + '.png';
            const file = fileIo.openSync(path, fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE);
            fileIo.writeSync(file.fd, buffer);
            fileIo.closeSync(file);
            if (this.onSave) {
                this.onSave('file://' + path);
            }
        }
        catch (error) {
            const e = error as BusinessError;
            promptAction.showToast({ message: '保存失败：' + e.message, duration: 2200 });
        }
        this.saving = false;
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
            // 顶部操作栏
            Row.create();
            // 顶部操作栏
            Row.width('100%');
            // 顶部操作栏
            Row.margin({ bottom: Theme.SP_SM });
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('手写批注');
            Text.fontSize(Theme.FS_H2);
            Text.fontWeight(FontWeight.Bold);
            Text.fontColor(Theme.TEXT);
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Blank.create();
        }, Blank);
        Blank.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('清除');
            Text.fontSize(Theme.FS_SMALL);
            Text.fontColor(Theme.WARNING);
            Text.padding({ left: 8, right: 8, top: 4, bottom: 4 });
            Text.onClick(() => this.clearAll());
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('取消');
            Text.fontSize(Theme.FS_SMALL);
            Text.fontColor(Theme.TEXT_SECONDARY);
            Text.padding({ left: 8, right: 8, top: 4, bottom: 4 });
            Text.onClick(() => { if (this.onCancel) {
                this.onCancel();
            } });
        }, Text);
        Text.pop();
        // 顶部操作栏
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 画布
            Canvas.create(this.ctx);
            // 画布
            Canvas.width('100%');
            // 画布
            Canvas.layoutWeight(1);
            // 画布
            Canvas.backgroundColor(Color.White);
            // 画布
            Canvas.borderRadius(12);
            // 画布
            Canvas.onReady(() => { this.setupPen(); });
            // 画布
            Canvas.onTouch((event: TouchEvent) => { this.handleTouch(event); });
        }, Canvas);
        // 画布
        Canvas.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Button.createWithLabel(this.saving ? '保存中…' : '保存为笔记');
            Button.width('100%');
            Button.height(44);
            Button.fontSize(Theme.FS_BODY);
            Button.backgroundColor(Theme.PRIMARY);
            Button.enabled(!this.saving);
            Button.onClick(() => { this.save(); });
            Button.margin({ top: Theme.SP_MD });
        }, Button);
        Button.pop();
        Column.pop();
    }
    rerender() {
        this.updateDirtyElements();
    }
    public __resetStateVarsOnReuse__Internal(params: Object): void {
    }
}
