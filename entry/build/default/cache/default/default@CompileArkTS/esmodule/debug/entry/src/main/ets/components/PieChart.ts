if (!("finalizeConstruction" in ViewPU.prototype)) {
    Reflect.set(ViewPU.prototype, "finalizeConstruction", () => { });
}
interface PieChart_Params {
    slices?: ProfileSlice[];
    centerLabel?: string;
    refreshKey?: number;
    onSliceTap?: (index: number) => void;
    settings?: RenderingContextSettings;
    ctx?: CanvasRenderingContext2D;
    ready?: boolean;
}
import { Theme } from "@bundle:com.flownote.learning/entry/ets/components/Theme";
import type { ProfileSlice } from '../model/LearnerProfile';
const CHART_SIZE: number = 240;
const RADIUS: number = 96;
const CENTER: number = CHART_SIZE / 2;
const SLICE_COLORS: string[] = [
    '#1565C0', '#00897B', '#EF6C00', '#5E35B1', '#C62828', '#2E7D32', '#9E9E9E'
];
export class PieChart extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.__slices = new SynchedPropertyObjectOneWayPU(params.slices, this, "slices");
        this.__centerLabel = new SynchedPropertySimpleOneWayPU(params.centerLabel, this, "centerLabel");
        this.__refreshKey = new SynchedPropertySimpleOneWayPU(params.refreshKey, this, "refreshKey");
        this.onSliceTap = undefined;
        this.settings = new RenderingContextSettings(true);
        this.ctx = new CanvasRenderingContext2D(this.settings);
        this.ready = false;
        this.setInitiallyProvidedValue(params);
        this.declareWatch("slices", this.onSlicesChange);
        this.declareWatch("refreshKey", this.onRefreshChange);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: PieChart_Params) {
        if (params.slices === undefined) {
            this.__slices.set([]);
        }
        if (params.centerLabel === undefined) {
            this.__centerLabel.set('');
        }
        if (params.refreshKey === undefined) {
            this.__refreshKey.set(0);
        }
        if (params.onSliceTap !== undefined) {
            this.onSliceTap = params.onSliceTap;
        }
        if (params.settings !== undefined) {
            this.settings = params.settings;
        }
        if (params.ctx !== undefined) {
            this.ctx = params.ctx;
        }
        if (params.ready !== undefined) {
            this.ready = params.ready;
        }
    }
    updateStateVars(params: PieChart_Params) {
        this.__slices.reset(params.slices);
        this.__centerLabel.reset(params.centerLabel);
        this.__refreshKey.reset(params.refreshKey);
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
        this.__slices.purgeDependencyOnElmtId(rmElmtId);
        this.__centerLabel.purgeDependencyOnElmtId(rmElmtId);
        this.__refreshKey.purgeDependencyOnElmtId(rmElmtId);
    }
    aboutToBeDeleted() {
        this.__slices.aboutToBeDeleted();
        this.__centerLabel.aboutToBeDeleted();
        this.__refreshKey.aboutToBeDeleted();
        SubscriberManager.Get().delete(this.id__());
        this.aboutToBeDeletedInternal();
    }
    private __slices: SynchedPropertySimpleOneWayPU<ProfileSlice[]>;
    get slices() {
        return this.__slices.get();
    }
    set slices(newValue: ProfileSlice[]) {
        this.__slices.set(newValue);
    }
    private __centerLabel: SynchedPropertySimpleOneWayPU<string>;
    get centerLabel() {
        return this.__centerLabel.get();
    }
    set centerLabel(newValue: string) {
        this.__centerLabel.set(newValue);
    }
    private __refreshKey: SynchedPropertySimpleOneWayPU<number>;
    get refreshKey() {
        return this.__refreshKey.get();
    }
    set refreshKey(newValue: number) {
        this.__refreshKey.set(newValue);
    }
    private onSliceTap?: (index: number) => void;
    private settings: RenderingContextSettings;
    private ctx: CanvasRenderingContext2D;
    private ready: boolean;
    private totalCount(): number {
        let total: number = 0;
        for (const s of this.slices) {
            total += s.count;
        }
        return total;
    }
    private colorAt(index: number): string {
        return SLICE_COLORS[index % SLICE_COLORS.length];
    }
    // 切换维度 / 刷新画像时重绘（Canvas 不会随 @Prop 自动重画）
    onSlicesChange(): void {
        this.draw();
    }
    onRefreshChange(): void {
        this.draw();
    }
    private draw(): void {
        if (!this.ready) {
            return;
        }
        this.ctx.clearRect(0, 0, CHART_SIZE, CHART_SIZE);
        const total: number = this.totalCount();
        if (total <= 0) {
            return;
        }
        let start: number = -Math.PI / 2;
        for (let i = 0; i < this.slices.length; i++) {
            const sweep: number = (this.slices[i].count / total) * Math.PI * 2;
            const end: number = start + sweep;
            this.ctx.beginPath();
            this.ctx.moveTo(CENTER, CENTER);
            this.ctx.arc(CENTER, CENTER, RADIUS, start, end);
            this.ctx.closePath();
            this.ctx.fillStyle = this.colorAt(i);
            this.ctx.fill();
            // 扇区间留 1px 白色描边，提升可读性
            this.ctx.strokeStyle = Theme.CARD;
            this.ctx.lineWidth = 1;
            this.ctx.stroke();
            start = end;
        }
        // 中心留白，形成环形，便于放置总量文字
        this.ctx.beginPath();
        this.ctx.arc(CENTER, CENTER, 48, 0, Math.PI * 2);
        this.ctx.closePath();
        this.ctx.fillStyle = Theme.CARD;
        this.ctx.fill();
    }
    // 点击命中检测：把坐标转成「自 12 点方向顺时针」的角度，判断落在哪个扇区
    private hitIndex(x: number, y: number): number {
        const dx: number = x - CENTER;
        const dy: number = y - CENTER;
        if (Math.sqrt(dx * dx + dy * dy) > RADIUS) {
            return -1;
        }
        let angle: number = Math.atan2(dy, dx) + Math.PI / 2;
        if (angle < 0) {
            angle += Math.PI * 2;
        }
        const total: number = this.totalCount();
        if (total <= 0) {
            return -1;
        }
        let acc: number = 0;
        for (let i = 0; i < this.slices.length; i++) {
            acc += (this.slices[i].count / total) * Math.PI * 2;
            if (angle <= acc) {
                return i;
            }
        }
        return -1;
    }
    initialRender() {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.width('100%');
            Column.alignItems(HorizontalAlign.Center);
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Stack.create({ alignContent: Alignment.Center });
            Stack.width(CHART_SIZE);
            Stack.height(CHART_SIZE);
        }, Stack);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Canvas.create(this.ctx);
            Canvas.width(CHART_SIZE);
            Canvas.height(CHART_SIZE);
            Canvas.onReady(() => {
                this.ready = true;
                this.draw();
            });
            Canvas.onClick((event: ClickEvent) => {
                const idx: number = this.hitIndex(event.x, event.y);
                if (idx >= 0 && this.onSliceTap) {
                    this.onSliceTap(idx);
                }
            });
        }, Canvas);
        Canvas.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.centerLabel);
            Text.fontSize(Theme.FS_SMALL);
            Text.fontWeight(FontWeight.Bold);
            Text.fontColor(Theme.TEXT);
            Text.textAlign(TextAlign.Center);
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('条记录');
            Text.fontSize(Theme.FS_TINY);
            Text.fontColor(Theme.TEXT_HINT);
            Text.margin({ top: 2 });
        }, Text);
        Text.pop();
        Column.pop();
        Stack.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 图例：色块 + 名称 + 占比
            Flex.create({ wrap: FlexWrap.Wrap });
            // 图例：色块 + 名称 + 占比
            Flex.width('100%');
            // 图例：色块 + 名称 + 占比
            Flex.margin({ top: Theme.SP_MD });
        }, Flex);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            ForEach.create();
            const forEachItemGenFunction = (_item, index: number) => {
                const slice = _item;
                this.observeComponentCreation2((elmtId, isInitialRender) => {
                    Row.create();
                    Row.padding({ left: 6, right: 6, top: 4, bottom: 4 });
                    Row.margin({ right: 8, bottom: 6 });
                    Row.onClick(() => {
                        if (this.onSliceTap) {
                            this.onSliceTap(index);
                        }
                    });
                }, Row);
                this.observeComponentCreation2((elmtId, isInitialRender) => {
                    Row.create();
                    Row.width(10);
                    Row.height(10);
                    Row.backgroundColor(this.colorAt(index));
                    Row.borderRadius(2);
                }, Row);
                Row.pop();
                this.observeComponentCreation2((elmtId, isInitialRender) => {
                    Text.create(slice.label);
                    Text.fontSize(Theme.FS_TINY);
                    Text.fontColor(Theme.TEXT_SECONDARY);
                    Text.margin({ left: 4 });
                }, Text);
                Text.pop();
                this.observeComponentCreation2((elmtId, isInitialRender) => {
                    Text.create(Math.round(slice.ratio * 100).toString() + '%');
                    Text.fontSize(Theme.FS_TINY);
                    Text.fontColor(Theme.TEXT_HINT);
                    Text.margin({ left: 4 });
                }, Text);
                Text.pop();
                Row.pop();
            };
            this.forEachUpdateFunction(elmtId, this.slices, forEachItemGenFunction, (slice: ProfileSlice, index: number) => slice.label + '_' + index.toString(), true, true);
        }, ForEach);
        ForEach.pop();
        // 图例：色块 + 名称 + 占比
        Flex.pop();
        Column.pop();
    }
    rerender() {
        this.updateDirtyElements();
    }
    public __resetStateVarsOnReuse__Internal(params: Object): void {
    }
}
