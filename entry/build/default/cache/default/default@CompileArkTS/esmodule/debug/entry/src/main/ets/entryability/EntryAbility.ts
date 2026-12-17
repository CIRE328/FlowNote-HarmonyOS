import AbilityConstant from "@ohos:app.ability.AbilityConstant";
import UIAbility from "@ohos:app.ability.UIAbility";
import type Want from "@ohos:app.ability.Want";
import hilog from "@ohos:hilog";
import type window from "@ohos:window";
import type { BusinessError } from "@ohos:base";
import { StorageService } from "@bundle:com.flownote.learning/entry/ets/model/StorageService";
import { AppStateKeys } from "@bundle:com.flownote.learning/entry/ets/model/AppState";
import type { StudySession } from '../model/DataModels';
import { DeviceTypeService, DeviceOverride } from "@bundle:com.flownote.learning/entry/ets/model/DeviceTypeService";
import type { DeviceProfile, DeviceCategory } from "@bundle:com.flownote.learning/entry/ets/model/DeviceTypeService";
import { RelayService } from "@bundle:com.flownote.learning/entry/ets/model/RelayService";
import type { RelayPackage } from "@bundle:com.flownote.learning/entry/ets/model/RelayService";
const DOMAIN: number = 0x5200;
const TAG: string = 'FlowNoteEntry';
export default class EntryAbility extends UIAbility {
    // 应用启动：初始化数据 + 恢复可能的接续数据
    // 注意：生命周期方法签名必须保持 void，异步初始化放入独立方法
    onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
        hilog.info(DOMAIN, TAG, 'onCreate, launchReason=%{public}d', launchParam.launchReason);
        // 恢复目标端状态（同步部分），再异步初始化存储
        this.restoreFromWant(want, launchParam);
        this.initData();
    }
    private async initData(): Promise<void> {
        await StorageService.init(this.context);
    }
    // 从接续 Want 恢复学习任务
    private restoreFromWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
        const isContinuation: boolean = launchParam.launchReason === AbilityConstant.LaunchReason.CONTINUATION;
        if (isContinuation) {
            // 允许后续从本端再迁回源端（官方推荐在目标端 ACTIVE）
            try {
                this.context.setMissionContinueState(AbilityConstant.ContinueState.ACTIVE)
                    .catch((err: BusinessError) => {
                    hilog.warn(DOMAIN, TAG, 'setMissionContinueState failed: %{public}s', JSON.stringify(err));
                });
            }
            catch (err) {
                hilog.warn(DOMAIN, TAG, 'setMissionContinueState exception');
            }
        }
        if (want.parameters == null) {
            return;
        }
        // 优先：完整接力包
        const pkgValue: Object | undefined = want.parameters['relayPackage'];
        if (pkgValue != null) {
            const pkg: RelayPackage | null = RelayService.fromJson(pkgValue as string);
            if (pkg !== null) {
                const restored: StudySession[] | null = RelayService.restoreSessions(pkg);
                if (restored !== null && restored.length > 0) {
                    AppStorage.setOrCreate(AppStateKeys.SESSIONS, restored);
                    hilog.info(DOMAIN, TAG, 'continuation restored %{public}d sessions', restored.length);
                }
                AppStorage.setOrCreate(AppStateKeys.ACTIVE_ID, pkg.sessionId);
                // 恢复源端阅读位置
                if (pkg.scrollOffset > 0) {
                    AppStorage.setOrCreate('flownote_pending_scroll', pkg.scrollOffset);
                }
                const toCategory: DeviceCategory = DeviceTypeService.parseCategory(pkg.toCategory);
                const toLabel: string = DeviceTypeService.categoryLabel(toCategory);
                AppStorage.setOrCreate(AppStateKeys.CONTINUE_DEVICE, '已在' + toLabel + '接续');
                AppStorage.setOrCreate(AppStateKeys.RELAY_STATUS, restored !== null ? '已从其他设备恢复 ' + pkg.noteCount + ' 条笔记' : '数据超限，仅恢复会话索引');
                return;
            }
        }
        // 兼容：仅传会话 ID 的情况
        const idValue: Object | undefined = want.parameters['activeSessionId'];
        if (idValue != null) {
            const continuedId: string = idValue as string;
            if (continuedId.length > 0) {
                AppStorage.setOrCreate(AppStateKeys.ACTIVE_ID, continuedId);
                AppStorage.setOrCreate(AppStateKeys.CONTINUE_DEVICE, '已从其他设备接续');
            }
        }
    }
    onWindowStageCreate(windowStage: window.WindowStage): void {
        windowStage.loadContent('pages/Index', (err) => {
            if (err.code) {
                hilog.error(DOMAIN, TAG, 'loadContent failed: %{public}s', JSON.stringify(err));
                return;
            }
            hilog.info(DOMAIN, TAG, 'loadContent success');
            // 不启用全屏布局：让系统自动为状态栏与底部手势条预留安全区域，避免 UI 顶入状态栏。
            // 仅把状态栏配色设为与顶部品牌栏一致（深蓝底 + 白字），使两者视觉连贯。
            this.setColorBar(windowStage);
        });
    }
    // 状态栏配色：与应用顶部品牌栏（#0D47A1）一致，使状态栏与品牌栏连成一体。
    private setColorBar(stage: window.WindowStage): void {
        try {
            const mainWindow: window.Window = stage.getMainWindowSync();
            const props: window.SystemBarProperties = {
                statusBarColor: '#0D47A1',
                statusBarContentColor: '#FFFFFF'
            };
            mainWindow.setWindowSystemBarProperties(props)
                .then(() => { hilog.info(DOMAIN, TAG, 'setColorBar success'); })
                .catch((err: BusinessError) => {
                hilog.warn(DOMAIN, TAG, 'setColorBar failed: %{public}s', JSON.stringify(err));
            });
        }
        catch (err) {
            const e = err as BusinessError;
            hilog.warn(DOMAIN, TAG, 'setColorBar exception: %{public}s', JSON.stringify(e));
        }
    }
    // 【应用接续核心】源端：把完整任务状态写入 wantParam，同意迁移
    onContinue(wantParam: Record<string, Object>): AbilityConstant.OnContinueResult {
        const sessions = AppStorage.get<StudySession[]>(AppStateKeys.SESSIONS);
        const activeId: string = (AppStorage.get<string>(AppStateKeys.ACTIVE_ID) as string) ?? '';
        if (sessions == null || sessions.length === 0) {
            hilog.warn(DOMAIN, TAG, 'onContinue reject: no session');
            return AbilityConstant.OnContinueResult.REJECT;
        }
        // 读取设备识别结果（页面 aboutToAppear 已写入；未就绪时用自动识别兜底）
        const profile: DeviceProfile = DeviceTypeService.detect();
        const overrideStr: string = (AppStorage.get<string>(AppStateKeys.DEVICE_OVERRIDE) as string) ?? DeviceOverride.AUTO;
        // 统一由 parseOverride 解析，自动覆盖 手机/平板/电脑/跟随自动 四种取值
        const override: DeviceOverride = DeviceTypeService.parseOverride(overrideStr);
        const from: DeviceCategory = DeviceTypeService.effectiveCategory(profile, override);
        const target: DeviceCategory = RelayService.suggestTarget(from);
        const pkg: RelayPackage = RelayService.build(sessions, activeId, profile, from, override, target);
        wantParam['relayPackage'] = RelayService.toJson(pkg);
        wantParam['activeSessionId'] = activeId;
        wantParam['sessionTitle'] = pkg.sessionTitle;
        hilog.info(DOMAIN, TAG, 'onContinue AGREE, bytes=%{public}d, trimmed=%{public}s', pkg.byteSize, pkg.trimmed ? 'true' : 'false');
        return AbilityConstant.OnContinueResult.AGREE;
    }
    // 热启动时接收接续数据
    onNewWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
        hilog.info(DOMAIN, TAG, 'onNewWant, launchReason=%{public}d', launchParam.launchReason);
        this.restoreFromWant(want, launchParam);
    }
    onForeground(): void {
        hilog.info(DOMAIN, TAG, 'onForeground');
    }
    onBackground(): void {
        hilog.info(DOMAIN, TAG, 'onBackground');
    }
    onDestroy(): void {
        hilog.info(DOMAIN, TAG, 'onDestroy');
    }
}
