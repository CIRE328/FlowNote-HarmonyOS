if (!("finalizeConstruction" in ViewPU.prototype)) {
    Reflect.set(ViewPU.prototype, "finalizeConstruction", () => { });
}
interface AboutPanel_Params {
}
interface HelpPanel_Params {
}
interface SettingsPanel_Params {
    override?: string;
    effectiveCategory?: string;
    sessions?: StudySession[];
    profile?: DeviceProfile;
    foldLive?: string;
    cancelFold?: (() => void) | null;
}
interface TipsPanel_Params {
}
import { DeviceTypeService, DeviceProfile, DeviceCategory, DeviceOverride } from "@bundle:com.flownote.learning/entry/ets/model/DeviceTypeService";
import { StorageService, KEY_DEVICE_OVERRIDE } from "@bundle:com.flownote.learning/entry/ets/model/StorageService";
import { DataResetService } from "@bundle:com.flownote.learning/entry/ets/model/DataResetService";
import type { StudySession } from '../model/DataModels';
import { Theme } from "@bundle:com.flownote.learning/entry/ets/components/Theme";
import promptAction from "@ohos:promptAction";
import { LLMSettingsPanel } from "@bundle:com.flownote.learning/entry/ets/components/LLMSettingsPanel";
const APP_VERSION: string = '1.4.0';
export class TipsPanel extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.setInitiallyProvidedValue(params);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: TipsPanel_Params) {
    }
    updateStateVars(params: TipsPanel_Params) {
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
    }
    aboutToBeDeleted() {
        SubscriberManager.Get().delete(this.id__());
        this.aboutToBeDeletedInternal();
    }
    initialRender() {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Scroll.create();
            Scroll.width('100%');
            Scroll.height('100%');
        }, Scroll);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.width('100%');
            Column.padding(Theme.SP_LG);
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('快速上手');
            Text.fontSize(Theme.FS_H2);
            Text.fontWeight(FontWeight.Bold);
            Text.fontColor(Theme.TEXT);
            Text.width('100%');
            Text.margin({ bottom: Theme.SP_MD });
        }, Text);
        Text.pop();
        this.step.bind(this)('1', '采集', '在「采集」页先选「课堂内 / 课下」，再拍照识别板书或开启语音转写；内容自动成为笔记。');
        this.step.bind(this)('2', '确认入库', '在「笔记」页逐条「确认无误并入库」或「我要修正」；只有入库记录参与画像，可撤销。');
        this.step.bind(this)('3', '复习', '在「复习」页生成复习卡与错题卡，按掌握度持续巩固；反馈会回流画像。');
        this.step.bind(this)('4', '画像', '在「画像」页查看八维饼图；学习规划问答引用本机画像快照，可校准学习偏向。');
        this.step.bind(this)('5', '资料与目标', '在「资料」页上传资料并按画像整理（分类可改），设置定期目标生成个性化计划。');
        this.step.bind(this)('6', '接入', '左上角菜单「设置」内的「在线大模型」自填服务地址、Key 与模型名；「资料」页可另配检索端点。随时可关闭。');
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('提示：识别结果来自端侧 AI，可能存在误差，请以确认后的内容为准；' +
                '云端回答、疑点、整理结果与计划均为 AI 推断，界面已逐处标注来源，请自行判断。' +
                '未接入云端时不会发起任何网络请求。');
            Text.fontSize(Theme.FS_SMALL);
            Text.fontColor(Theme.TEXT_SECONDARY);
            Text.width('100%');
            Text.margin({ top: Theme.SP_MD });
        }, Text);
        Text.pop();
        Column.pop();
        Scroll.pop();
    }
    step(no: string, title: string, desc: string, parent = null) {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width('100%');
            Row.alignItems(VerticalAlign.Top);
            Row.margin({ bottom: Theme.SP_LG });
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(no);
            Text.fontSize(Theme.FS_BODY);
            Text.fontWeight(FontWeight.Bold);
            Text.fontColor(Color.White);
            Text.width(24);
            Text.height(24);
            Text.textAlign(TextAlign.Center);
            Text.backgroundColor(Theme.PRIMARY);
            Text.borderRadius(12);
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.layoutWeight(1);
            Column.alignItems(HorizontalAlign.Start);
            Column.margin({ left: Theme.SP_MD });
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(title);
            Text.fontSize(Theme.FS_BODY);
            Text.fontWeight(FontWeight.Medium);
            Text.fontColor(Theme.TEXT);
            Text.width('100%');
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(desc);
            Text.fontSize(Theme.FS_SMALL);
            Text.fontColor(Theme.TEXT_SECONDARY);
            Text.width('100%');
            Text.margin({ top: 2 });
        }, Text);
        Text.pop();
        Column.pop();
        Row.pop();
    }
    rerender() {
        this.updateDirtyElements();
    }
    public __resetStateVarsOnReuse__Internal(params: Object): void {
    }
}
export class SettingsPanel extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.__override = this.createStorageLink('flownote_device_override', DeviceOverride.AUTO, "override");
        this.__effectiveCategory = this.createStorageLink('flownote_device_category', DeviceCategory.PHONE, "effectiveCategory");
        this.__sessions = this.createStorageLink('flownote_sessions', [], "sessions");
        this.__profile = new ObservedPropertyObjectPU(new DeviceProfile(), this, "profile");
        this.__foldLive = new ObservedPropertySimplePU('', this, "foldLive");
        this.cancelFold = null;
        this.setInitiallyProvidedValue(params);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: SettingsPanel_Params) {
        if (params.profile !== undefined) {
            this.profile = params.profile;
        }
        if (params.foldLive !== undefined) {
            this.foldLive = params.foldLive;
        }
        if (params.cancelFold !== undefined) {
            this.cancelFold = params.cancelFold;
        }
    }
    updateStateVars(params: SettingsPanel_Params) {
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
        this.__override.purgeDependencyOnElmtId(rmElmtId);
        this.__effectiveCategory.purgeDependencyOnElmtId(rmElmtId);
        this.__sessions.purgeDependencyOnElmtId(rmElmtId);
        this.__profile.purgeDependencyOnElmtId(rmElmtId);
        this.__foldLive.purgeDependencyOnElmtId(rmElmtId);
    }
    aboutToBeDeleted() {
        this.__override.aboutToBeDeleted();
        this.__effectiveCategory.aboutToBeDeleted();
        this.__sessions.aboutToBeDeleted();
        this.__profile.aboutToBeDeleted();
        this.__foldLive.aboutToBeDeleted();
        SubscriberManager.Get().delete(this.id__());
        this.aboutToBeDeletedInternal();
    }
    private __override: ObservedPropertyAbstractPU<string>;
    get override() {
        return this.__override.get();
    }
    set override(newValue: string) {
        this.__override.set(newValue);
    }
    private __effectiveCategory: ObservedPropertyAbstractPU<string>;
    get effectiveCategory() {
        return this.__effectiveCategory.get();
    }
    set effectiveCategory(newValue: string) {
        this.__effectiveCategory.set(newValue);
    }
    private __sessions: ObservedPropertyAbstractPU<StudySession[]>;
    get sessions() {
        return this.__sessions.get();
    }
    set sessions(newValue: StudySession[]) {
        this.__sessions.set(newValue);
    }
    private __profile: ObservedPropertyObjectPU<DeviceProfile>;
    get profile() {
        return this.__profile.get();
    }
    set profile(newValue: DeviceProfile) {
        this.__profile.set(newValue);
    }
    private __foldLive: ObservedPropertySimplePU<string>;
    get foldLive() {
        return this.__foldLive.get();
    }
    set foldLive(newValue: string) {
        this.__foldLive.set(newValue);
    }
    private cancelFold: (() => void) | null;
    // 使用统计（作为验证数据的来源）
    private totalNotes(): number {
        let count = 0;
        for (const s of this.sessions) {
            count += s.notes.length;
        }
        return count;
    }
    private correctedCount(): number {
        let count = 0;
        for (const s of this.sessions) {
            for (const n of s.notes) {
                if (n.hasHistory()) {
                    count++;
                }
            }
        }
        return count;
    }
    private doubtCount(): number {
        let count = 0;
        for (const s of this.sessions) {
            count += s.doubtCount();
        }
        return count;
    }
    // 第一档：清除本机全部信息（二次确认）
    private async clearAllInformation(): Promise<void> {
        try {
            const result = await promptAction.showDialog({
                title: '清除所有信息',
                message: '将清空本机全部数据：所有笔记与已确认入库记录、接力记录、复习进度、' +
                    '学习者画像与快照、资料库、目标与计划、云端大模型与检索配置及密钥、设备校正设置。' +
                    '清除后不可恢复，是否继续？',
                buttons: [
                    { text: '取消', color: '#616161' },
                    { text: '确认清除', color: '#C62828' }
                ]
            });
            if (result.index !== 1) {
                return;
            }
            const ok = await DataResetService.clearAllInformation();
            if (ok) {
                // 设备校正本身已被清除，运行时状态同步回到「跟随自动」
                this.override = DeviceOverride.AUTO;
                this.applyCategory();
                this.resetRuntimeState();
                promptAction.showToast({ message: '已清除本机所有信息', duration: 2200 });
            }
            else {
                promptAction.showToast({ message: '清除失败，请稍后重试', duration: 2000 });
            }
        }
        catch (error) {
            // 用户取消对话框
        }
    }
    // 第二档：只删笔记、接力与复习进度（二次确认）
    private async clearLearningData(): Promise<void> {
        try {
            const result = await promptAction.showDialog({
                title: '删除笔记、接力与复习进度',
                message: '将删除本机所有笔记（含已确认入库记录）、接力记录与复习进度，不可恢复；' +
                    '资料库、目标与计划、画像校准、云端配置与设备设置会保留。是否继续？',
                buttons: [
                    { text: '取消', color: '#616161' },
                    { text: '确认删除', color: '#C62828' }
                ]
            });
            if (result.index !== 1) {
                return;
            }
            const ok = await DataResetService.clearLearningData();
            if (ok) {
                this.resetRuntimeState();
                promptAction.showToast({ message: '已删除笔记、接力与复习进度', duration: 2200 });
            }
            else {
                promptAction.showToast({ message: '删除失败，请稍后重试', duration: 2000 });
            }
        }
        catch (error) {
            // 用户取消对话框
        }
    }
    // 清除后复位内存状态，并通过 data_rev 通知各页重新读取本机数据
    private resetRuntimeState(): void {
        AppStorage.setOrCreate('flownote_sessions', []);
        AppStorage.setOrCreate('flownote_active_id', '');
        AppStorage.setOrCreate('flownote_continue_device', '');
        AppStorage.setOrCreate('flownote_relay_status', '');
        AppStorage.setOrCreate('flownote_notes_offset', 0);
        AppStorage.setOrCreate('flownote_pending_scroll', 0);
        const rev: number = AppStorage.get<number>('flownote_data_rev') ?? 0;
        AppStorage.setOrCreate('flownote_data_rev', rev + 1);
        this.sessions = [];
    }
    aboutToAppear(): void {
        this.profile = DeviceTypeService.detect();
        this.foldLive = this.profile.foldLabel;
        // 规范化持久化值（非法值回落为「跟随自动」）
        this.override = DeviceTypeService.parseOverride(this.override);
        this.applyCategory();
        this.cancelFold = DeviceTypeService.registerFoldListener((status: number) => {
            this.foldLive = DeviceTypeService.foldLabel(status, true);
        });
    }
    aboutToDisappear(): void {
        if (this.cancelFold !== null) {
            this.cancelFold();
            this.cancelFold = null;
        }
    }
    private applyCategory(): void {
        const ov = DeviceTypeService.parseOverride(this.override);
        const cat: DeviceCategory = DeviceTypeService.effectiveCategory(this.profile, ov);
        this.effectiveCategory = cat;
        AppStorage.setOrCreate('flownote_device_raw_type', this.profile.rawType);
        AppStorage.setOrCreate('flownote_device_fold_label', this.profile.foldLabel);
    }
    private async choose(v: DeviceOverride): Promise<void> {
        this.override = v;
        this.applyCategory();
        await StorageService.putString(KEY_DEVICE_OVERRIDE, v);
    }
    initialRender() {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Scroll.create();
            Scroll.width('100%');
            Scroll.height('100%');
        }, Scroll);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.width('100%');
            Column.padding(Theme.SP_LG);
        }, Column);
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new 
                    // 在线大模型（原「大模型」独立菜单，现合入设置）
                    LLMSettingsPanel(this, {}, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/AppPanels.ets", line: 233, col: 9 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {};
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {});
                }
            }, { name: "LLMSettingsPanel" });
        }
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Divider.create();
            Divider.color(Theme.DIVIDER);
            Divider.margin({ top: Theme.SP_LG, bottom: Theme.SP_LG });
        }, Divider);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('设备识别');
            Text.fontSize(Theme.FS_H2);
            Text.fontWeight(FontWeight.Bold);
            Text.fontColor(Theme.TEXT);
            Text.width('100%');
            Text.margin({ bottom: Theme.SP_MD });
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width('100%');
            Row.margin({ bottom: Theme.SP_MD });
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(DeviceTypeService.categorySymbol(DeviceTypeService.parseCategory(this.effectiveCategory)));
            Text.fontSize(32);
            Text.fontColor(Theme.PRIMARY);
            Text.margin({ right: Theme.SP_MD });
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.alignItems(HorizontalAlign.Start);
            Column.layoutWeight(1);
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('当前设备：' + DeviceTypeService.categoryLabel(DeviceTypeService.parseCategory(this.effectiveCategory)));
            Text.fontSize(Theme.FS_BODY);
            Text.fontWeight(FontWeight.Bold);
            Text.fontColor(Theme.PRIMARY);
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.profile.foldForm);
            Text.fontSize(Theme.FS_SMALL);
            Text.fontColor(Theme.ACCENT);
            Text.margin({ top: 2 });
        }, Text);
        Text.pop();
        Column.pop();
        Row.pop();
        this.infoRow.bind(this)('deviceType', this.profile.rawType);
        this.infoRow.bind(this)('折叠状态', this.foldLive.length > 0 ? this.foldLive : this.profile.foldLabel);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('判定依据：' + this.profile.reason);
            Text.fontSize(Theme.FS_SMALL);
            Text.fontColor(Theme.TEXT_SECONDARY);
            Text.width('100%');
            Text.margin({ top: Theme.SP_SM });
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Divider.create();
            Divider.color(Theme.DIVIDER);
            Divider.margin({ top: Theme.SP_LG, bottom: Theme.SP_LG });
        }, Divider);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('手动校正');
            Text.fontSize(Theme.FS_H2);
            Text.fontWeight(FontWeight.Bold);
            Text.fontColor(Theme.TEXT);
            Text.width('100%');
            Text.margin({ bottom: 4 });
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('自动识别有误时可强制指定，设置会被记住。');
            Text.fontSize(Theme.FS_SMALL);
            Text.fontColor(Theme.TEXT_SECONDARY);
            Text.width('100%');
            Text.margin({ bottom: Theme.SP_MD });
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width('100%');
            Row.margin({ bottom: 8 });
        }, Row);
        this.option.bind(this)('跟随自动', DeviceOverride.AUTO);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Blank.create();
            Blank.width(8);
        }, Blank);
        Blank.pop();
        this.option.bind(this)('手机', DeviceOverride.PHONE);
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width('100%');
        }, Row);
        this.option.bind(this)('平板', DeviceOverride.TABLET);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Blank.create();
            Blank.width(8);
        }, Blank);
        Blank.pop();
        this.option.bind(this)('电脑', DeviceOverride.PC);
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('当前生效：' + DeviceTypeService.overrideLabel(DeviceTypeService.parseOverride(this.override)));
            Text.fontSize(Theme.FS_SMALL);
            Text.fontColor(Theme.PRIMARY);
            Text.width('100%');
            Text.margin({ top: Theme.SP_MD });
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Divider.create();
            Divider.color(Theme.DIVIDER);
            Divider.margin({ top: Theme.SP_LG, bottom: Theme.SP_LG });
        }, Divider);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('使用统计');
            Text.fontSize(Theme.FS_H2);
            Text.fontWeight(FontWeight.Bold);
            Text.fontColor(Theme.TEXT);
            Text.width('100%');
            Text.margin({ bottom: Theme.SP_SM });
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width('100%');
            Row.padding({ top: Theme.SP_SM, bottom: Theme.SP_SM });
        }, Row);
        this.statItem.bind(this)('会话', this.sessions.length);
        this.statItem.bind(this)('笔记', this.totalNotes());
        this.statItem.bind(this)('已修正', this.correctedCount());
        this.statItem.bind(this)('存疑', this.doubtCount());
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Divider.create();
            Divider.color(Theme.DIVIDER);
            Divider.margin({ top: Theme.SP_LG, bottom: Theme.SP_LG });
        }, Divider);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('数据管理');
            Text.fontSize(Theme.FS_H2);
            Text.fontWeight(FontWeight.Bold);
            Text.fontColor(Theme.TEXT);
            Text.width('100%');
            Text.margin({ bottom: 4 });
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('两档清除都只作用于本机，不会改动云端账号里的数据，都需二次确认。');
            Text.fontSize(Theme.FS_SMALL);
            Text.fontColor(Theme.TEXT_SECONDARY);
            Text.width('100%');
            Text.margin({ bottom: Theme.SP_MD });
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Button.createWithLabel('清除所有信息');
            Button.width('100%');
            Button.height(42);
            Button.fontSize(Theme.FS_SMALL);
            Button.backgroundColor(Theme.DANGER);
            Button.fontColor(Color.White);
            Button.onClick(() => { this.clearAllInformation(); });
        }, Button);
        Button.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('清空本机全部数据：笔记与已确认入库记录、接力记录、复习进度、画像与快照、' +
                '资料库、目标与计划、云端与检索配置、设备校正设置。');
            Text.fontSize(Theme.FS_TINY);
            Text.fontColor(Theme.TEXT_SECONDARY);
            Text.width('100%');
            Text.margin({ top: 6, bottom: Theme.SP_MD });
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Button.createWithLabel('删除笔记、接力与复习进度');
            Button.width('100%');
            Button.height(42);
            Button.fontSize(Theme.FS_SMALL);
            Button.backgroundColor(Theme.CARD);
            Button.fontColor(Theme.DANGER);
            Button.border({ width: 1, color: Theme.DANGER });
            Button.onClick(() => { this.clearLearningData(); });
        }, Button);
        Button.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('只删学习过程数据；资料库、目标与计划、画像校准、云端配置与设备设置会保留。');
            Text.fontSize(Theme.FS_TINY);
            Text.fontColor(Theme.TEXT_SECONDARY);
            Text.width('100%');
            Text.margin({ top: 6 });
        }, Text);
        Text.pop();
        Column.pop();
        Scroll.pop();
    }
    option(label: string, value: DeviceOverride, parent = null) {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Button.createWithLabel(label);
            Button.fontSize(Theme.FS_SMALL);
            Button.layoutWeight(1);
            Button.height(38);
            Button.backgroundColor(this.override === value ? Theme.PRIMARY : Theme.CARD);
            Button.fontColor(this.override === value ? Color.White : Theme.TEXT_SECONDARY);
            Button.border({ width: 1, color: this.override === value ? Theme.PRIMARY : Theme.DIVIDER });
            Button.onClick(() => { this.choose(value); });
        }, Button);
        Button.pop();
    }
    infoRow(label: string, value: string, parent = null) {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width('100%');
            Row.padding({ top: 4, bottom: 4 });
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(label);
            Text.fontSize(Theme.FS_SMALL);
            Text.fontColor(Theme.TEXT_SECONDARY);
            Text.width(80);
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(value);
            Text.fontSize(Theme.FS_SMALL);
            Text.fontColor(Theme.TEXT);
            Text.layoutWeight(1);
        }, Text);
        Text.pop();
        Row.pop();
    }
    statItem(label: string, value: number, parent = null) {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.layoutWeight(1);
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(value.toString());
            Text.fontSize(20);
            Text.fontWeight(FontWeight.Bold);
            Text.fontColor(Theme.PRIMARY);
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(label);
            Text.fontSize(Theme.FS_TINY);
            Text.fontColor(Theme.TEXT_SECONDARY);
            Text.margin({ top: 2 });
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
export class HelpPanel extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.setInitiallyProvidedValue(params);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: HelpPanel_Params) {
    }
    updateStateVars(params: HelpPanel_Params) {
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
    }
    aboutToBeDeleted() {
        SubscriberManager.Get().delete(this.id__());
        this.aboutToBeDeletedInternal();
    }
    initialRender() {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Scroll.create();
            Scroll.width('100%');
            Scroll.height('100%');
        }, Scroll);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.width('100%');
            Column.padding(Theme.SP_LG);
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('功能说明');
            Text.fontSize(Theme.FS_H2);
            Text.fontWeight(FontWeight.Bold);
            Text.fontColor(Theme.TEXT);
            Text.width('100%');
            Text.margin({ bottom: Theme.SP_MD });
        }, Text);
        Text.pop();
        this.section.bind(this)('采集', '拍照与相册选图调用系统选择器，无需相机/相册权限；语音采集需麦克风权限；' +
            '手写批注可在采集页直接书写并保存为图片笔记。' +
            '板书照片与语音都会经华为端侧 AI 识别为文字，识别结果可能不完整，可手动补充。' +
            '采集前可先标记本节属于「课堂内」还是「课下」，该场景会贯穿笔记、资料、目标、画像与计划。');
        this.section.bind(this)('笔记与确认入库', '每条笔记标注时间码、场景、来源（拍照/语音/手写）与置信度。低置信度会标为「待确认」，' +
            '请逐条「确认无误并入库」或「我要修正」；修正会留下历史记录，可点击图片查看大图、点击语音朗读。' +
            '只有确认入库的记录才写入本机「数据库」并参与画像统计，入库状态可见、可撤销；' +
            '术语标签在入库时由端侧 NLP 静默补齐，笔记页不再提供「端侧整理」按钮与「核对提示」面板。');
        this.section.bind(this)('接力', '学习任务打包后在设备间迁移：手机适合采集、平板适合整理、电脑适合桌面复盘。' +
            '接力数据按官方约束限制在 100KB 内，超出时会降级为仅传递任务标识；' +
            '同时会记录阅读位置，切换设备后自动回到上次看到的地方。' +
            '系统级跨设备接续需两台登录同一华为账号、开启 WLAN/蓝牙与「多设备协同 > 接续」的真机，模拟器不支持。');
        this.section.bind(this)('复习', '基于已确认入库的笔记生成复习卡；存疑、低置信度或被修正过的内容会单独生成「错题卡」。' +
            '掌握度与提醒开关都会被记住。开启提醒后可发送系统通知，并在桌面通过元服务卡片查看待复习数量。');
        this.section.bind(this)('跨设备同步', '接力时会把数据发布到分布式数据对象，供其他设备加入同步；' +
            '该能力需要双端登录同一账号、开启 WLAN/蓝牙并完成组网，单机仅走本地接力包恢复。');
        this.section.bind(this)('画像与本机快照', '「画像」页用 Canvas 自绘饼图展示八个维度：学习偏向（VARK，由记录方式推断）、' +
            '课程分布、知识点热度、薄弱环节、掌握度、学习时段、课堂/课下分布、资料偏好。' +
            '画像只由已确认入库记录、上传资料与本机复习反馈确定性统计得出，不是模型生成；点击扇区可查看数据口径。' +
            '画像以 JSON 快照保存在本机并附版本签名，云端调用读取 300~500 字紧凑上下文，' +
            '签名不变则不重算、不重传原始笔记；确认 / 上传 / 反馈后自动重算，形成闭环。' +
            'VARK 属于推断值，可在画像页手动校准，也可重置。');
        this.section.bind(this)('疑难点建议', '在「笔记」页对某条记录点「结合画像找疑点」，云端大模型会结合本机画像给出最多 3 条疑点。' +
            '每条都必须引用笔记原文片段并通过逐字校验，通不过的会被丢弃，防止凭空生成。' +
            '采纳后该笔记标为「待确认」并留下修正痕迹，复习页据此生成错题卡；' +
            '忽略或采纳都会回流调整画像维度权重并触发快照重算。云端未开启、配置不全或调用失败时，' +
            '自动降级为端侧规则标记，界面会如实标注「端侧规则 · 降级结果」。');
        this.section.bind(this)('端侧技能辅助', 'HarmonyOS 没有「给端侧模型挂 skill」的机制，工程采用 Tool/Skill Registry + 两阶段编排：' +
            '把 OCR、分词实体抽取、TTS 朗读、本机笔记统计登记为带参数 schema 的技能，' +
            '由云端模型决定是否调用，App 在本地执行后把结果回传，再由云端生成回答。' +
            '图片、录音等原始素材不出设备。若模型不支持工具调用，会自动降级为纯文本回答，' +
            '不虚构技能执行结果。');
        this.section.bind(this)('学习规划问答', '在「画像」页输入学习规划问题，系统把本机紧凑画像快照（不含原始笔记全文）注入提示词，' +
            '由云端大模型生成建议。回答标注「云端生成」，并列出本次引用了哪些画像维度、' +
            '调用了哪些端侧技能；点「有用 / 无用」会把反馈回流校准画像。');
        this.section.bind(this)('资料整理', '在「资料」页添加纯文本资料，标记课程、场景与语言后点「整理」：云端结合画像（可选联网检索）' +
            '输出分门别类的结果，并逐条校验资料 id，禁止编造条目。分类名可改、条目可移出，' +
            '须由你点「保存分类」才写回资料库，结果始终可修改。' +
            '未配置检索端点或检索失败会如实显示「未联网检索」，不假称搜索过。');
        this.section.bind(this)('目标与计划', '在「资料」页的「目标与计划」中设置周期、科目、课堂/课下场景与每次时长；' +
            '云端按画像生成计划并强制分为【课堂内】与【课下】两段，计划落盘可回看。' +
            '云端不可用时降级为端侧通用模板并明确标注「非 AI 生成」。');
        this.section.bind(this)('跨语言资料的边界', '外文资料的文本摘录可直接录入，整理时由云端生成中文摘要与最多 3 条术语中外对照，' +
            '界面标注「云端生成、未经事实核验」；课程视频与学术讲座可先用端侧 ASR/OCR 转成文本再录入。' +
            '本版本不解析 PDF/DOCX 二进制文档、不解码音视频、不做端侧实时翻译，也不自动抓取外文原文，' +
            '不假称支持整篇外文论文或整场讲座。');
        this.section.bind(this)('在线大模型', '主推理采用云端 API 大模型，由用户在「设置」菜单的「在线大模型」中自行填写兼容 OpenAI ' +
            '/chat/completions 协议的服务地址、API Key 与模型名。端侧模型仅承担识图、语音、' +
            '分词等辅助感知。开关关闭或配置不全时不会发出任何网络请求；' +
            '无网、鉴权失败、限流等都会返回可读错误，不填充假数据。' +
            '密钥目前明文保存在本机 Preferences 且未加密，请勿在公共设备填写，可随时清除。' +
            '「对小艺说一句话唤起本应用」需通过意图框架（Intents Kit）注册预置意图并在 AGC 审核，当前版本未启用。');
        this.section.bind(this)('AI 能力来源', '端侧模型共四类，均由华为 HarmonyOS 提供，离线运行、数据不出设备：' +
            'Core Vision Kit 做文字识别（OCR）、Core Speech Kit 做语音识别与朗读、' +
            'Natural Language Kit 做中文分词与实体抽取（入库时补齐的术语标签就来自它）。' +
            '另有部分是规则代码而不是模型：来源引用补齐、置信度判定、错题卡分类、' +
            '复习卡的固定句式出题、八维画像与紧凑上下文统计、资料分类的 id 校验、计划端侧模板。' +
            '笔记页的「端侧整理」按钮与「核对提示」文案已随需求 5 移除。界面已逐处标注，不把规则说成 AI。' +
            '云端部分为用户自行配置的 API 大模型，负责语义归纳、疑点推理、规划问答、' +
            '资料整理、目标计划与外文摘要，所有云端输出均标注「云端生成」。');
        this.section.bind(this)('数据说明', '首次启动会生成一组标题带「【测试数据集】」的演示会话（4 个会话 / 14 条记录），' +
            '用于验证画像、确认入库、疑点发现、资料整理与目标计划；其中术语标签为人工预置，' +
            '不是端侧 NLP 模型的真实输出。真实采集的数据来自你的设备，不与演示数据混淆。' +
            '会话、修正历史、接力包、掌握度、云端配置、画像快照与校准、已确认记录数据库、资料库、' +
            '目标与计划均用 Preferences 保存在本机。云端只接收 300~500 字紧凑画像、' +
            '用户主动选择的那一条记录文本、资料标题与 80 字摘录，以及可选的检索关键词；' +
            '图片、录音等原始素材不出设备。' +
            '「设置」页提供两档清除，都需二次确认且只作用于本机：' +
            '「清除所有信息」清空全部数据（含资料库、目标与计划、画像与快照、云端与检索配置、设备校正）；' +
            '「删除笔记、接力与复习进度」只清学习过程数据，保留上述配置。' +
            '会话被清空后重启应用会重新生成演示数据集，这是首次启动的初始化逻辑。');
        Column.pop();
        Scroll.pop();
    }
    section(title: string, body: string, parent = null) {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.width('100%');
            Column.margin({ bottom: Theme.SP_LG });
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(title);
            Text.fontSize(Theme.FS_BODY);
            Text.fontWeight(FontWeight.Medium);
            Text.fontColor(Theme.PRIMARY);
            Text.width('100%');
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(body);
            Text.fontSize(Theme.FS_SMALL);
            Text.fontColor(Theme.TEXT_SECONDARY);
            Text.width('100%');
            Text.margin({ top: 4 });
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
export class AboutPanel extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.setInitiallyProvidedValue(params);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: AboutPanel_Params) {
    }
    updateStateVars(params: AboutPanel_Params) {
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
    }
    aboutToBeDeleted() {
        SubscriberManager.Get().delete(this.id__());
        this.aboutToBeDeletedInternal();
    }
    initialRender() {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Scroll.create();
            Scroll.width('100%');
            Scroll.height('100%');
        }, Scroll);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.width('100%');
            Column.padding(Theme.SP_LG);
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('接力式 AI 学习流');
            Text.fontSize(Theme.FS_TITLE);
            Text.fontWeight(FontWeight.Bold);
            Text.fontColor(Theme.PRIMARY);
            Text.width('100%');
            Text.margin({ top: Theme.SP_MD });
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('FlowNote · 让学习跨设备不中断');
            Text.fontSize(Theme.FS_SMALL);
            Text.fontColor(Theme.TEXT_SECONDARY);
            Text.width('100%');
            Text.margin({ top: 4, bottom: Theme.SP_LG });
        }, Text);
        Text.pop();
        this.row.bind(this)('版本', APP_VERSION);
        this.row.bind(this)('运行平台', 'HarmonyOS NEXT 7.0（API 26）');
        this.row.bind(this)('核心能力', '端侧 OCR / 语音 / 朗读 / 分词实体、手写批注、跨设备接力、八维画像与饼图（本机快照）、确认入库数据库、资料整理与目标计划、课堂/课下场景、云端大模型规划问答与疑点发现');
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Divider.create();
            Divider.color(Theme.DIVIDER);
            Divider.margin({ top: Theme.SP_LG, bottom: Theme.SP_LG });
        }, Divider);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('AI 说明');
            Text.fontSize(Theme.FS_BODY);
            Text.fontWeight(FontWeight.Medium);
            Text.fontColor(Theme.TEXT);
            Text.width('100%');
            Text.margin({ bottom: 4 });
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('端侧模型：OCR（Core Vision Kit）、语音识别与朗读（Core Speech Kit）、' +
                '中文分词与实体抽取（Natural Language Kit），均离线运行、数据不出设备；' +
                '在两阶段编排中作为可被云端调用的端侧技能。' +
                '端侧统计：八维学习者画像只由已确认入库记录、上传资料与本机复习反馈确定性统计生成，' +
                '以 JSON 快照落盘并附版本签名，云端只读取 300~500 字紧凑上下文，非模型推理。' +
                '规则代码：来源补齐、置信度判定、错题卡分类、出题句式、画像统计、资料分类 id 校验、计划端侧模板；' +
                '笔记页「端侧整理」与「核对提示」已移除。' +
                '云端大模型：由用户自行接入兼容 OpenAI 协议的 API，负责学习规划问答、结合画像的疑难点发现、' +
                '资料整理、目标计划与外文摘要；所有云端输出在界面标注「云端生成」，' +
                '并列出引用的画像维度与调用的端侧技能。云端可随时关闭，关闭后不发起任何请求。');
            Text.fontSize(Theme.FS_SMALL);
            Text.fontColor(Theme.TEXT_SECONDARY);
            Text.width('100%');
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('团队成员：孟科企、曹家齐');
            Text.fontSize(Theme.FS_SMALL);
            Text.fontColor(Theme.TEXT_HINT);
            Text.width('100%');
            Text.margin({ top: Theme.SP_LG });
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('负责人邮箱：mengkeqi@mails.neu.edu.cn');
            Text.fontSize(Theme.FS_SMALL);
            Text.fontColor(Theme.TEXT_HINT);
            Text.width('100%');
            Text.margin({ top: Theme.SP_LG });
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('第二十届全国大学生软件创新大赛作品，赛题一：AI 赋能学习生产力——面向移动终端的场景创新');
            Text.fontSize(Theme.FS_SMALL);
            Text.fontColor(Theme.TEXT_HINT);
            Text.width('100%');
            Text.margin({ top: Theme.SP_LG });
        }, Text);
        Text.pop();
        Column.pop();
        Scroll.pop();
    }
    row(label: string, value: string, parent = null) {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width('100%');
            Row.padding({ top: 5, bottom: 5 });
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(label);
            Text.fontSize(Theme.FS_SMALL);
            Text.fontColor(Theme.TEXT_SECONDARY);
            Text.width(80);
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(value);
            Text.fontSize(Theme.FS_SMALL);
            Text.fontColor(Theme.TEXT);
            Text.layoutWeight(1);
        }, Text);
        Text.pop();
        Row.pop();
    }
    rerender() {
        this.updateDirtyElements();
    }
    public __resetStateVarsOnReuse__Internal(params: Object): void {
    }
}
