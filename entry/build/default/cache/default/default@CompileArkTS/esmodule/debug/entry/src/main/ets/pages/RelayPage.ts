if (!("finalizeConstruction" in ViewPU.prototype)) {
    Reflect.set(ViewPU.prototype, "finalizeConstruction", () => { });
}
interface RelayPage_Params {
    sessions?: StudySession[];
    activeId?: string;
    continueDevice?: string;
    relayStatus?: string;
    deviceCategory?: string;
    dataRev?: number;
    target?: DeviceCategory;
    logs?: RelayLogItem[];
    packageInfo?: string;
    onGoReview?: () => void;
}
import { StudySession } from "@bundle:com.flownote.learning/entry/ets/model/DataModels";
import { StorageService } from "@bundle:com.flownote.learning/entry/ets/model/StorageService";
import { DeviceTypeService, DeviceCategory, DeviceOverride } from "@bundle:com.flownote.learning/entry/ets/model/DeviceTypeService";
import { RelayService, RelayLogItem, RELAY_LIMIT_BYTES } from "@bundle:com.flownote.learning/entry/ets/model/RelayService";
import { DistributedSyncService } from "@bundle:com.flownote.learning/entry/ets/model/DistributedSyncService";
import { AppStateKeys } from "@bundle:com.flownote.learning/entry/ets/model/AppState";
import { Theme } from "@bundle:com.flownote.learning/entry/ets/components/Theme";
import { SectionTitle } from "@bundle:com.flownote.learning/entry/ets/components/CommonComponents";
import promptAction from "@ohos:promptAction";
import type common from "@ohos:app.ability.common";
export class RelayPage extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.__sessions = this.createStorageLink('flownote_sessions', [], "sessions");
        this.__activeId = this.createStorageLink('flownote_active_id', '', "activeId");
        this.__continueDevice = this.createStorageLink('flownote_continue_device', '', "continueDevice");
        this.__relayStatus = this.createStorageLink('flownote_relay_status', '', "relayStatus");
        this.__deviceCategory = this.createStorageLink('flownote_device_category', DeviceCategory.PHONE, "deviceCategory");
        this.__dataRev = this.createStorageLink('flownote_data_rev', 0, "dataRev");
        this.__target = new ObservedPropertySimplePU(DeviceCategory.TABLET, this, "target");
        this.__logs = new ObservedPropertyObjectPU([], this, "logs");
        this.__packageInfo = new ObservedPropertySimplePU('', this, "packageInfo");
        this.onGoReview = undefined;
        this.setInitiallyProvidedValue(params);
        this.declareWatch("dataRev", this.onDataReset);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: RelayPage_Params) {
        if (params.target !== undefined) {
            this.target = params.target;
        }
        if (params.logs !== undefined) {
            this.logs = params.logs;
        }
        if (params.packageInfo !== undefined) {
            this.packageInfo = params.packageInfo;
        }
        if (params.onGoReview !== undefined) {
            this.onGoReview = params.onGoReview;
        }
    }
    updateStateVars(params: RelayPage_Params) {
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
        this.__sessions.purgeDependencyOnElmtId(rmElmtId);
        this.__activeId.purgeDependencyOnElmtId(rmElmtId);
        this.__continueDevice.purgeDependencyOnElmtId(rmElmtId);
        this.__relayStatus.purgeDependencyOnElmtId(rmElmtId);
        this.__deviceCategory.purgeDependencyOnElmtId(rmElmtId);
        this.__dataRev.purgeDependencyOnElmtId(rmElmtId);
        this.__target.purgeDependencyOnElmtId(rmElmtId);
        this.__logs.purgeDependencyOnElmtId(rmElmtId);
        this.__packageInfo.purgeDependencyOnElmtId(rmElmtId);
    }
    aboutToBeDeleted() {
        this.__sessions.aboutToBeDeleted();
        this.__activeId.aboutToBeDeleted();
        this.__continueDevice.aboutToBeDeleted();
        this.__relayStatus.aboutToBeDeleted();
        this.__deviceCategory.aboutToBeDeleted();
        this.__dataRev.aboutToBeDeleted();
        this.__target.aboutToBeDeleted();
        this.__logs.aboutToBeDeleted();
        this.__packageInfo.aboutToBeDeleted();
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
    private __continueDevice: ObservedPropertyAbstractPU<string>;
    get continueDevice() {
        return this.__continueDevice.get();
    }
    set continueDevice(newValue: string) {
        this.__continueDevice.set(newValue);
    }
    private __relayStatus: ObservedPropertyAbstractPU<string>;
    get relayStatus() {
        return this.__relayStatus.get();
    }
    set relayStatus(newValue: string) {
        this.__relayStatus.set(newValue);
    }
    private __deviceCategory: ObservedPropertyAbstractPU<string>;
    get deviceCategory() {
        return this.__deviceCategory.get();
    }
    set deviceCategory(newValue: string) {
        this.__deviceCategory.set(newValue);
    }
    // 设置页执行清除后自增，触发接力日志与接力包信息重新读取
    private __dataRev: ObservedPropertyAbstractPU<number>;
    get dataRev() {
        return this.__dataRev.get();
    }
    set dataRev(newValue: number) {
        this.__dataRev.set(newValue);
    }
    private __target: ObservedPropertySimplePU<DeviceCategory>;
    get target() {
        return this.__target.get();
    }
    set target(newValue: DeviceCategory) {
        this.__target.set(newValue);
    }
    private __logs: ObservedPropertyObjectPU<RelayLogItem[]>;
    get logs() {
        return this.__logs.get();
    }
    set logs(newValue: RelayLogItem[]) {
        this.__logs.set(newValue);
    }
    private __packageInfo: ObservedPropertySimplePU<string>;
    get packageInfo() {
        return this.__packageInfo.get();
    }
    set packageInfo(newValue: string) {
        this.__packageInfo.set(newValue);
    }
    private onGoReview?: () => void;
    aboutToAppear(): void {
        // 目标设备按当前生效设备自动推荐
        this.target = RelayService.suggestTarget(this.effective());
        this.refreshLogs();
        this.refreshPackageInfo();
    }
    // 设置页清除数据后，清掉界面上的接力日志与接力包信息
    onDataReset(): void {
        this.logs = [];
        this.packageInfo = '';
        this.refreshLogs();
        this.refreshPackageInfo();
    }
    // 当前生效设备（来自设置）
    private effective(): DeviceCategory {
        return DeviceTypeService.parseCategory(this.deviceCategory);
    }
    private currentSession(): StudySession {
        for (const session of this.sessions) {
            if (session.id === this.activeId) {
                return session;
            }
        }
        if (this.sessions.length === 0) {
            // 清除数据后会话为空：返回空占位，避免界面读取 undefined
            return new StudySession('', '本机暂无会话', '', 0, '');
        }
        return this.sessions[0];
    }
    private async startRelay(): Promise<void> {
        // 读取用户在「设置」中选择的设备覆盖值，随接力包一并记录
        const ovStr: string = (AppStorage.get<string>('flownote_device_override') as string) ?? DeviceOverride.AUTO;
        const pkg = RelayService.build(this.sessions, this.activeId, DeviceTypeService.detect(), this.effective(), DeviceTypeService.parseOverride(ovStr), this.target);
        // 尝试发布到分布式数据对象（双设备组网时生效；失败则降级为本地接力包）
        let distOk: boolean = false;
        if (!pkg.trimmed && pkg.sessionsJson.length > 0) {
            const context = getContext(this) as common.UIAbilityContext;
            const granted = await DistributedSyncService.ensurePermission(context);
            if (granted) {
                const sid = await DistributedSyncService.publish(context, pkg.sessionsJson);
                if (sid.length > 0) {
                    pkg.distributedSessionId = sid;
                    distOk = true;
                }
            }
        }
        await RelayService.savePackage(pkg);
        const toLabel = DeviceTypeService.categoryLabel(this.target);
        this.relayStatus = '已打包，待在' + toLabel + '接续' + (distOk ? '（已开启跨设备同步）' : '');
        this.continueDevice = '';
        AppStorage.setOrCreate(AppStateKeys.RELAY_STATUS, this.relayStatus);
        const log = new RelayLogItem();
        log.time = RelayService.formatTime(Date.now());
        log.from = DeviceTypeService.categoryLabel(this.effective());
        log.to = toLabel;
        log.mode = '发起接力';
        log.noteCount = pkg.noteCount;
        log.byteSize = pkg.byteSize;
        log.result = pkg.trimmed ? '超限降级(仅ID)' : '打包成功';
        await RelayService.appendLog(log);
        await this.refreshLogs();
        await this.refreshPackageInfo();
        promptAction.showToast({ message: '接力包已生成', duration: 1800 });
    }
    private async receiveRelay(): Promise<void> {
        const pkg = await RelayService.loadPackage();
        if (pkg === null) {
            promptAction.showToast({ message: '请先发起接力', duration: 1800 });
            return;
        }
        const toLabel = DeviceTypeService.categoryLabel(DeviceTypeService.parseCategory(pkg.toCategory));
        const fromLabel = DeviceTypeService.categoryLabel(DeviceTypeService.parseCategory(pkg.fromCategory));
        const restored = RelayService.restoreSessions(pkg);
        if (restored !== null) {
            for (const s of restored) {
                if (s.id === pkg.sessionId) {
                    s.device = toLabel;
                }
            }
            this.sessions = restored;
            await StorageService.saveSessions(restored);
        }
        this.activeId = pkg.sessionId;
        // 恢复阅读位置：笔记页监听该值后自动滚动
        if (pkg.scrollOffset > 0) {
            AppStorage.setOrCreate('flownote_pending_scroll', pkg.scrollOffset);
        }
        // 若接力包携带分布式会话，订阅远端最新数据（双设备组网时生效）
        if (pkg.distributedSessionId.length > 0) {
            const context = getContext(this) as common.UIAbilityContext;
            const localJson: string = StorageService.encodeSessions(this.sessions);
            await DistributedSyncService.subscribe(context, pkg.distributedSessionId, (payload: string) => {
                if (payload.length > 0 && payload !== localJson) {
                    const remote = StorageService.decodeSessions(payload);
                    if (remote.length > 0) {
                        this.sessions = remote;
                        StorageService.saveSessions(remote);
                        promptAction.showToast({ message: '已同步其他设备的最新笔记', duration: 2000 });
                    }
                }
            });
        }
        this.continueDevice = '已在' + toLabel + '接续';
        this.relayStatus = restored !== null ? '已恢复 ' + pkg.noteCount + ' 条笔记' : '仅恢复任务标识';
        AppStorage.setOrCreate(AppStateKeys.RELAY_STATUS, this.relayStatus);
        const log = new RelayLogItem();
        log.time = RelayService.formatTime(Date.now());
        log.from = fromLabel;
        log.to = toLabel;
        log.mode = '接收接力';
        log.noteCount = pkg.noteCount;
        log.byteSize = pkg.byteSize;
        log.result = restored !== null ? '恢复成功' : '仅恢复ID';
        await RelayService.appendLog(log);
        await this.refreshLogs();
        promptAction.showToast({ message: this.relayStatus, duration: 1800 });
    }
    private async refreshLogs(): Promise<void> {
        this.logs = await RelayService.loadLogs();
    }
    private async refreshPackageInfo(): Promise<void> {
        const pkg = await RelayService.loadPackage();
        if (pkg === null) {
            this.packageInfo = '';
            return;
        }
        const percent = Math.round(pkg.byteSize / RELAY_LIMIT_BYTES * 100);
        this.packageInfo = `接力包 ${pkg.noteCount} 条笔记 · ${pkg.byteSize}B（占 100KB 的 ${percent}%）`;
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
                        title: '跨设备接力',
                        subtitle: '把学习任务迁移到更合适的设备继续'
                    }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/pages/RelayPage.ets", line: 185, col: 9 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {
                            title: '跨设备接力',
                            subtitle: '把学习任务迁移到更合适的设备继续'
                        };
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {
                        title: '跨设备接力',
                        subtitle: '把学习任务迁移到更合适的设备继续'
                    });
                }
            }, { name: "SectionTitle" });
        }
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 任务卡片
            Column.create();
            // 任务卡片
            Column.width('100%');
            // 任务卡片
            Column.padding(Theme.SP_LG);
            // 任务卡片
            Column.backgroundColor(Theme.CARD);
            // 任务卡片
            Column.borderRadius(12);
            // 任务卡片
            Column.margin({ bottom: Theme.SP_MD });
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width('100%');
            Row.margin({ bottom: Theme.SP_SM });
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.currentSession().course);
            Text.fontSize(Theme.FS_TINY);
            Text.fontColor(Theme.PRIMARY);
            Text.backgroundColor(Theme.PRIMARY_LIGHT);
            Text.padding({ left: 8, right: 8, top: 3, bottom: 3 });
            Text.borderRadius(10);
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Blank.create();
        }, Blank);
        Blank.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.continueDevice.length > 0) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create(this.continueDevice);
                        Text.fontSize(Theme.FS_TINY);
                        Text.fontColor(Theme.SUCCESS);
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
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.currentSession().title);
            Text.fontSize(Theme.FS_H2);
            Text.fontWeight(FontWeight.Bold);
            Text.fontColor(Theme.TEXT);
            Text.width('100%');
            Text.textAlign(TextAlign.Start);
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width('100%');
            Row.margin({ top: Theme.SP_SM });
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('笔记 ' + this.currentSession().noteCount() + ' 条');
            Text.fontSize(Theme.FS_SMALL);
            Text.fontColor(Theme.TEXT_SECONDARY);
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(' · ');
            Text.fontSize(Theme.FS_SMALL);
            Text.fontColor(Theme.TEXT_HINT);
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('存疑 ' + this.currentSession().doubtCount() + ' 条');
            Text.fontSize(Theme.FS_SMALL);
            Text.fontColor(Theme.WARNING);
        }, Text);
        Text.pop();
        Row.pop();
        // 任务卡片
        Column.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 接力方向（当前 -> 目标）
            Row.create();
            // 接力方向（当前 -> 目标）
            Row.width('100%');
            // 接力方向（当前 -> 目标）
            Row.padding({ top: Theme.SP_MD, bottom: Theme.SP_MD });
            // 接力方向（当前 -> 目标）
            Row.backgroundColor(Theme.CARD);
            // 接力方向（当前 -> 目标）
            Row.borderRadius(12);
            // 接力方向（当前 -> 目标）
            Row.margin({ bottom: Theme.SP_MD });
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.layoutWeight(1);
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(DeviceTypeService.categorySymbol(this.effective()));
            Text.fontSize(28);
            Text.fontColor(Theme.PRIMARY);
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(DeviceTypeService.categoryLabel(this.effective()));
            Text.fontSize(Theme.FS_SMALL);
            Text.fontColor(Theme.TEXT);
            Text.margin({ top: 4 });
        }, Text);
        Text.pop();
        Column.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('→');
            Text.fontSize(24);
            Text.fontColor(Theme.TEXT_HINT);
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.layoutWeight(1);
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(DeviceTypeService.categorySymbol(this.target));
            Text.fontSize(28);
            Text.fontColor(Theme.ACCENT);
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(DeviceTypeService.categoryLabel(this.target));
            Text.fontSize(Theme.FS_SMALL);
            Text.fontColor(Theme.TEXT);
            Text.margin({ top: 4 });
        }, Text);
        Text.pop();
        Column.pop();
        // 接力方向（当前 -> 目标）
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 目标设备
            Text.create('接力到');
            // 目标设备
            Text.fontSize(Theme.FS_SMALL);
            // 目标设备
            Text.fontColor(Theme.TEXT_SECONDARY);
            // 目标设备
            Text.width('100%');
            // 目标设备
            Text.margin({ bottom: Theme.SP_SM });
        }, Text);
        // 目标设备
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width('100%');
            Row.margin({ bottom: Theme.SP_MD });
        }, Row);
        this.targetButton.bind(this)('手机', DeviceCategory.PHONE);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Blank.create();
            Blank.width(6);
        }, Blank);
        Blank.pop();
        this.targetButton.bind(this)('平板', DeviceCategory.TABLET);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Blank.create();
            Blank.width(6);
        }, Blank);
        Blank.pop();
        this.targetButton.bind(this)('电脑', DeviceCategory.PC);
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Button.createWithLabel('发起接力');
            Button.width('100%');
            Button.height(44);
            Button.fontSize(Theme.FS_BODY);
            Button.backgroundColor(Theme.ACCENT);
            Button.onClick(() => { this.startRelay(); });
            Button.margin({ bottom: Theme.SP_SM });
        }, Button);
        Button.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Button.createWithLabel('接收接力');
            Button.width('100%');
            Button.height(44);
            Button.fontSize(Theme.FS_BODY);
            Button.backgroundColor(Theme.PRIMARY);
            Button.onClick(() => { this.receiveRelay(); });
            Button.margin({ bottom: Theme.SP_SM });
        }, Button);
        Button.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            // 状态反馈（有内容才显示，避免空占位）
            if (this.continueDevice.length > 0 || this.relayStatus.length > 0 || this.packageInfo.length > 0) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Column.create();
                        Column.width('100%');
                        Column.padding(Theme.SP_MD);
                        Column.backgroundColor(Theme.PRIMARY_LIGHT);
                        Column.borderRadius(8);
                        Column.margin({ bottom: Theme.SP_LG });
                    }, Column);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        If.create();
                        if (this.continueDevice.length > 0) {
                            this.ifElseBranchUpdateFunction(0, () => {
                                this.observeComponentCreation2((elmtId, isInitialRender) => {
                                    Text.create(this.continueDevice);
                                    Text.fontSize(Theme.FS_SMALL);
                                    Text.fontColor(Theme.SUCCESS);
                                    Text.width('100%');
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
                        if (this.relayStatus.length > 0) {
                            this.ifElseBranchUpdateFunction(0, () => {
                                this.observeComponentCreation2((elmtId, isInitialRender) => {
                                    Text.create(this.relayStatus);
                                    Text.fontSize(Theme.FS_SMALL);
                                    Text.fontColor(Theme.ACCENT);
                                    Text.width('100%');
                                    Text.margin({ top: 2 });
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
                        if (this.packageInfo.length > 0) {
                            this.ifElseBranchUpdateFunction(0, () => {
                                this.observeComponentCreation2((elmtId, isInitialRender) => {
                                    Text.create(this.packageInfo);
                                    Text.fontSize(Theme.FS_SMALL);
                                    Text.fontColor(Theme.TEXT_SECONDARY);
                                    Text.width('100%');
                                    Text.margin({ top: 2 });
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
            // 接力记录
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                });
            }
        }, If);
        If.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            // 接力记录
            if (this.logs.length > 0) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('接力记录');
                        Text.fontSize(Theme.FS_BODY);
                        Text.fontWeight(FontWeight.Medium);
                        Text.fontColor(Theme.TEXT);
                        Text.width('100%');
                        Text.margin({ bottom: Theme.SP_SM });
                    }, Text);
                    Text.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        ForEach.create();
                        const forEachItemGenFunction = (_item, index: number) => {
                            const item = _item;
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Row.create();
                                Row.width('100%');
                                Row.padding({ top: 6, bottom: 6 });
                            }, Row);
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Text.create(item.mode);
                                Text.fontSize(Theme.FS_TINY);
                                Text.fontColor(Color.White);
                                Text.backgroundColor(item.mode === '接收接力' ? Theme.PRIMARY : Theme.ACCENT);
                                Text.padding({ left: 6, right: 6, top: 1, bottom: 1 });
                                Text.borderRadius(6);
                            }, Text);
                            Text.pop();
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Text.create(`${item.from} → ${item.to} · ${item.noteCount} 条 · ${item.byteSize}B`);
                                Text.fontSize(Theme.FS_SMALL);
                                Text.fontColor(Theme.TEXT_SECONDARY);
                                Text.layoutWeight(1);
                                Text.margin({ left: 8 });
                            }, Text);
                            Text.pop();
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Text.create(item.time);
                                Text.fontSize(Theme.FS_TINY);
                                Text.fontColor(Theme.TEXT_HINT);
                            }, Text);
                            Text.pop();
                            Row.pop();
                        };
                        this.forEachUpdateFunction(elmtId, this.logs, forEachItemGenFunction, (item: RelayLogItem, index: number) => item.time + '_' + index.toString(), true, true);
                    }, ForEach);
                    ForEach.pop();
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
            Row.justifyContent(FlexAlign.Center);
            Row.margin({ top: Theme.SP_LG });
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('下一步：生成复习卡');
            Text.fontSize(Theme.FS_SMALL);
            Text.fontColor(Theme.PRIMARY);
            Text.onClick(() => { if (this.onGoReview) {
                this.onGoReview();
            } });
        }, Text);
        Text.pop();
        Row.pop();
        Column.pop();
        Scroll.pop();
    }
    targetButton(label: string, value: DeviceCategory, parent = null) {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Button.createWithLabel(label);
            Button.fontSize(Theme.FS_SMALL);
            Button.layoutWeight(1);
            Button.height(38);
            Button.backgroundColor(this.target === value ? Theme.PRIMARY : Theme.CARD);
            Button.fontColor(this.target === value ? Color.White : Theme.TEXT_SECONDARY);
            Button.border({ width: 1, color: this.target === value ? Theme.PRIMARY : Theme.DIVIDER });
            Button.onClick(() => { this.target = value; });
        }, Button);
        Button.pop();
    }
    rerender() {
        this.updateDirtyElements();
    }
    public __resetStateVarsOnReuse__Internal(params: Object): void {
    }
}
