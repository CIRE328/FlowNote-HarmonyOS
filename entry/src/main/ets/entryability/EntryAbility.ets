// EntryAbility.ets
// 应用入口。职责：
//  1. 加载窗口、设置状态栏配色
//  2. 初始化持久化服务并载入会话
//  3. 实现应用接续（onContinue / onCreate / onNewWant），把完整学习任务跨端迁移
//
// 【应用接续链路（已对照本机 API 26 SDK 与官方文档核实）】
//  源端：系统触发迁移时回调 onContinue(wantParam)，把接力包 JSON 写入
//        wantParam['relayPackage']，返回 AGREE。数据 < 100KB。
//  目标端：onCreate / onNewWant 收到 launchReason === CONTINUATION 的请求，
//        从 want.parameters 取出接力包并反序列化恢复到 AppStorage，
//        再调用 setMissionContinueState(ACTIVE) 允许后续迁回源端。
//  触发方：由系统（Dock 栏 / 超级终端 / 多设备协同）发起，应用侧不主动调用。
//         本机 SDK 中旧 continuationManager 已 deprecated since 22，
//         新版 continueManager 仅提供快速拉起结果监听，均不用于主动发起。

import { AbilityConstant, Configuration, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { resourceManager } from '@kit.LocalizationKit';
import { StorageService } from '../model/StorageService';
import { AppStateKeys } from '../model/AppState';
import {
  StudySession, NoteItem, NoteSource, MediaType, VerifyState, StudyScene
} from '../model/DataModels';
import { MaterialStore, MaterialItem, MaterialOrigin } from '../model/MaterialStore';
import { ConfirmedNoteStore } from '../model/ConfirmedNoteStore';
import {
  DeviceTypeService, DeviceProfile, DeviceCategory, DeviceOverride
} from '../model/DeviceTypeService';
import { RelayService, RelayPackage } from '../model/RelayService';
import { ThemeModeService } from '../model/ThemeModeService';

const DOMAIN: number = 0x5200;
const TAG: string = 'FlowNoteEntry';

export default class EntryAbility extends UIAbility {

  private mainWindow: window.Window | null = null;
  private initTask: Promise<void> | null = null;

  // 应用启动：初始化数据 + 恢复可能的接续数据
  // 注意：生命周期方法签名必须保持 void，异步初始化放入独立方法
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, TAG, 'onCreate, launchReason=%{public}d', launchParam.launchReason);
    // 恢复目标端状态（同步部分），再异步初始化存储
    this.restoreFromWant(want, launchParam);
    this.initTask = this.initData();
  }

  private async initData(): Promise<void> {
    await StorageService.init(this.context);
    // 接续恢复的数据优先，不用本地缓存覆盖
    const continued: StudySession[] | undefined = AppStorage.get<StudySession[]>(AppStateKeys.SESSIONS);
    if (continued != null && continued.length > 0) {
      return;
    }
    const saved: StudySession[] = await StorageService.loadSessions();
    const merged: StudySession[] = await this.restoreMissingNotes(saved);
    if (merged.length > 0) {
      AppStorage.setOrCreate(AppStateKeys.SESSIONS, merged);
      const active: string | undefined = AppStorage.get<string>(AppStateKeys.ACTIVE_ID);
      if (active == null || active.length === 0) {
        AppStorage.setOrCreate(AppStateKeys.ACTIVE_ID, merged[0].id);
      }
      await StorageService.saveSessions(merged);
      await this.backfillConfirmedMaterials(merged);
    }
  }

  // 已入库但资料库中缺失的笔记，启动时补写入资料库
  private async backfillConfirmedMaterials(sessions: StudySession[]): Promise<void> {
    const records = await ConfirmedNoteStore.all();
    if (records.length === 0) {
      return;
    }
    const materials: MaterialItem[] = await MaterialStore.all();
    const materialIds: string[] = [];
    for (const m of materials) {
      materialIds.push(m.id);
    }
    for (const r of records) {
      if (materialIds.indexOf(r.noteId) >= 0) {
        continue;
      }
      for (const s of sessions) {
        let found: NoteItem | null = null;
        for (const n of s.notes) {
          if (n.id === r.noteId) {
            found = n;
            break;
          }
        }
        if (found !== null) {
          await MaterialStore.ensureFromNote(found, r.course, r.scene);
          materialIds.push(r.noteId);
          break;
        }
      }
    }
  }

  // 从资料库中找回缺失的内容（如覆盖安装后会话缓存丢失，但资料库仍保留记录）
  // 所有出现在资料库但未出现在任何笔记会话中的内容，统一放入末尾的「已恢复内容」会话
  private async restoreMissingNotes(sessions: StudySession[]): Promise<StudySession[]> {
    // 兼容旧标题「已恢复笔记」，并始终将该会话调整到最后一个
    let target: StudySession | null = null;
    for (let i = 0; i < sessions.length; i++) {
      const s: StudySession = sessions[i];
      if (s.title === '已恢复笔记' || s.title === '已恢复内容') {
        s.title = '已恢复内容';
        target = s;
        sessions.splice(i, 1);
        sessions.push(target);
        break;
      }
    }
    const materials: MaterialItem[] = await MaterialStore.all();
    if (materials.length === 0) {
      return sessions;
    }
    const existingIds: string[] = [];
    for (const s of sessions) {
      for (const n of s.notes) {
        existingIds.push(n.id);
      }
    }
    const missing: MaterialItem[] = [];
    for (const m of materials) {
      if (existingIds.indexOf(m.id) < 0) {
        missing.push(m);
      }
    }
    if (missing.length === 0) {
      return sessions;
    }
    if (target === null) {
      target = new StudySession(
        's-recovered-' + Date.now().toString(),
        '已恢复内容',
        missing[0].course,
        missing[0].createdAt,
        '本机'
      );
      target.scene = missing[0].scene === StudyScene.AFTER_CLASS
        ? StudyScene.AFTER_CLASS : StudyScene.IN_CLASS;
      sessions.push(target);
    }
    for (const m of missing) {
      const source: NoteSource = this.noteSourceForMaterial(m);
      const title: string = m.title.length > 0 ? m.title : MaterialOrigin.label(m.origin);
      const note = new NoteItem(m.id, m.content.length > 0 ? m.content : title, source,
        MaterialOrigin.label(m.origin), 0, 0.95);
      note.mediaUri = m.mediaUri.length > 0 ? m.mediaUri : '';
      if (source === NoteSource.OCR || (source === NoteSource.HANDWRITING && m.mediaUri.length > 0)) {
        note.mediaType = MediaType.IMAGE;
      } else if (source === NoteSource.AUDIO) {
        note.mediaType = MediaType.AUDIO;
      } else if (source === NoteSource.DOCUMENT) {
        note.mediaType = MediaType.DOCUMENT;
      } else {
        note.mediaType = MediaType.NONE;
      }
      note.verify = VerifyState.UNCHECKED;
      target.notes.push(note);
    }
    return sessions;
  }

  private noteSourceForMaterial(m: MaterialItem): NoteSource {
    if (m.id.startsWith('hw-') || m.id.startsWith('doubt-')) {
      return NoteSource.HANDWRITING;
    }
    if (m.id.startsWith('ocr-')) {
      return NoteSource.OCR;
    }
    if (m.id.startsWith('asr-') || m.id.startsWith('media-offline-') ||
      m.id.startsWith('media-asr-')) {
      return NoteSource.AUDIO;
    }
    if (m.id.startsWith('doc-')) {
      return NoteSource.DOCUMENT;
    }
    if (m.id.startsWith('media-')) {
      return NoteSource.MEDIA;
    }
    if (m.origin === MaterialOrigin.HANDWRITING) {
      return NoteSource.HANDWRITING;
    }
    if (m.origin === MaterialOrigin.OCR) {
      return NoteSource.OCR;
    }
    if (m.origin === MaterialOrigin.ASR) {
      return NoteSource.AUDIO;
    }
    if (m.origin === MaterialOrigin.IMPORT) {
      return NoteSource.DOCUMENT;
    }
    return NoteSource.HANDWRITING;
  }

  // 从接续 Want 恢复学习任务
  private restoreFromWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    const isContinuation: boolean =
      launchParam.launchReason === AbilityConstant.LaunchReason.CONTINUATION;

    if (isContinuation) {
      // 允许后续从本端再迁回源端（官方推荐在目标端 ACTIVE）
      try {
        this.context.setMissionContinueState(AbilityConstant.ContinueState.ACTIVE)
          .catch((err: BusinessError) => {
            hilog.warn(DOMAIN, TAG, 'setMissionContinueState failed: %{public}s', JSON.stringify(err));
          });
      } catch (err) {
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
        AppStorage.setOrCreate(AppStateKeys.RELAY_STATUS,
          restored !== null ? '已从其他设备恢复 ' + pkg.noteCount + ' 条笔记' : '数据超限，仅恢复会话索引');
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
    this.loadMainContent(windowStage);
  }

  // 先等待本地存储与会话加载完成，再进入首页，避免页面误判为空数据并写入演示数据
  private async loadMainContent(windowStage: window.WindowStage): Promise<void> {
    if (this.initTask !== null) {
      await this.initTask;
    }
    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, TAG, 'loadContent failed: %{public}s', JSON.stringify(err));
        return;
      }
      hilog.info(DOMAIN, TAG, 'loadContent success');
      // 使用沉浸式布局：由应用顶部品牌栏自行把蓝色背景绘制到状态栏区域，
      // 避免系统在下拉通知中心、进入多任务时把“系统状态栏底色”恢复为白色。
      this.setColorBar(windowStage);
      this.applySavedThemeMode();
    });
  }

  // 应用上次保存的外观模式（跟随系统 / 浅色 / 深色）
  private async applySavedThemeMode(): Promise<void> {
    const mode: string = await ThemeModeService.load();
    AppStorage.setOrCreate('flownote_theme_mode', mode);
    ThemeModeService.apply(mode, this.context);
    if (this.mainWindow !== null) {
      // 手动模式不会等待系统回调，立即刷新状态栏与导航栏内容色
      this.applySystemBarColors(this.mainWindow);
    }
  }

  // 判断当前是否深色模式：优先使用配置变更回调传入的模式，
  // 其次从资源管理器读取实时配置（this.context.config 在部分场景下不会同步刷新）
  private isDarkMode(colorMode?: ConfigurationConstant.ColorMode): boolean {
    // 手动指定外观模式时以用户选择为准；跟随系统时才看系统回调配置
    const mode: string = AppStorage.get<string>('flownote_theme_mode') ?? ThemeModeService.SYSTEM;
    if (mode === ThemeModeService.DARK) {
      return true;
    }
    if (mode === ThemeModeService.LIGHT) {
      return false;
    }
    if (colorMode !== undefined) {
      return colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    }
    try {
      const cfg = this.context.resourceManager.getConfigurationSync();
      // 注意：resourceManager.ColorMode 中 DARK = 0，与 ConfigurationConstant.ColorMode 取值相反
      return cfg.colorMode === resourceManager.ColorMode.DARK;
    } catch (e) {
      return this.context.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    }
  }

  // 跟随浅色 / 深色模式刷新状态栏与导航栏配色
  private applySystemBarColors(mainWindow: window.Window, colorMode?: ConfigurationConstant.ColorMode): void {
    const dark: boolean = this.isDarkMode(colorMode);
    try {
      mainWindow.setWindowSystemBarProperties({
        // 顶栏与底部 Tab 同色（浅色为白底、深色为深底），状态栏图标随模式反色
        statusBarContentColor: dark ? '#FFFFFF' : '#000000',
        // 全屏沉浸式下导航栏透明，底部区域由页面自绘
        navigationBarColor: '#00000000',
        navigationBarContentColor: dark ? '#FFFFFF' : '#000000'
      }).catch((err: BusinessError) => {
        hilog.warn(DOMAIN, TAG, 'setWindowSystemBarProperties failed: %{public}s', JSON.stringify(err));
      });
      hilog.info(DOMAIN, TAG, 'system bar colorMode dark=%{public}s', dark ? 'true' : 'false');
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'applySystemBarColors exception');
    }
  }

  onConfigurationUpdate(newConfig: Configuration): void {
    if (this.mainWindow !== null) {
      // 直接采用回调中最新的 colorMode，避免读取到未刷新的旧配置
      this.applySystemBarColors(this.mainWindow, newConfig.colorMode);
    }
  }

  // 状态栏/导航栏配置：全屏沉浸式 + 白色状态栏图标，背景蓝色由 Index 顶部品牌栏绘制。
  private setColorBar(stage: window.WindowStage): void {
    try {
      const mainWindow: window.Window = stage.getMainWindowSync();
      this.mainWindow = mainWindow;
      mainWindow.setWindowLayoutFullScreen(true).then(() => {
        this.applySystemBarColors(mainWindow);
      }).then(() => {
        hilog.info(DOMAIN, TAG, 'setColorBar success');
        this.syncAvoidArea(mainWindow);
        // 旋转/折叠屏等避让区域变化时同步更新，保证顶部文字始终避开摄像头与状态栏
        try {
          mainWindow.on('avoidAreaChange', (data: window.AvoidAreaOptions) => {
            if (data.type === window.AvoidAreaType.TYPE_SYSTEM ||
              data.type === window.AvoidAreaType.TYPE_CUTOUT) {
              if (data.area.topRect.height > 0) {
                AppStorage.setOrCreate('flownote_avoid_top_px', data.area.topRect.height);
              }
            } else if (data.type === window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR) {
              AppStorage.setOrCreate('flownote_avoid_bottom_px', data.area.bottomRect.height);
            }
          });
        } catch (e) {
          hilog.warn(DOMAIN, TAG, 'listen avoidAreaChange failed');
        }
      }).catch((err: BusinessError) => {
        hilog.warn(DOMAIN, TAG, 'setColorBar failed: %{public}s', JSON.stringify(err));
      });
    } catch (err) {
      const e = err as BusinessError;
      hilog.warn(DOMAIN, TAG, 'setColorBar exception: %{public}s', JSON.stringify(e));
    }
  }

  // 读取状态栏（含挖孔）与底部导航条高度（px），写入 AppStorage 供页面留出安全距离
  private syncAvoidArea(mainWindow: window.Window): void {
    try {
      const sys: window.AvoidArea = mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      let topPx: number = sys.topRect.height;
      const cut: window.AvoidArea = mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_CUTOUT);
      if (cut.topRect.height > topPx) {
        topPx = cut.topRect.height;
      }
      AppStorage.setOrCreate('flownote_avoid_top_px', topPx);
      const nav: window.AvoidArea =
        mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      AppStorage.setOrCreate('flownote_avoid_bottom_px', nav.bottomRect.height);
      hilog.info(DOMAIN, TAG, 'avoid area top=%{public}d bottom=%{public}d', topPx, nav.bottomRect.height);
    } catch (e) {
      const err = e as BusinessError;
      hilog.warn(DOMAIN, TAG, 'syncAvoidArea failed: %{public}s', JSON.stringify(err));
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
    const overrideStr: string =
      (AppStorage.get<string>(AppStateKeys.DEVICE_OVERRIDE) as string) ?? DeviceOverride.AUTO;
    // 统一由 parseOverride 解析，自动覆盖 手机/平板/电脑/跟随自动 四种取值
    const override: DeviceOverride = DeviceTypeService.parseOverride(overrideStr);
    const from: DeviceCategory = DeviceTypeService.effectiveCategory(profile, override);
    const target: DeviceCategory = RelayService.suggestTarget(from);

    const pkg: RelayPackage = RelayService.build(
      sessions, activeId, profile, from, override, target
    );
    wantParam['relayPackage'] = RelayService.toJson(pkg);
    wantParam['activeSessionId'] = activeId;
    wantParam['sessionTitle'] = pkg.sessionTitle;
    hilog.info(DOMAIN, TAG, 'onContinue AGREE, bytes=%{public}d, trimmed=%{public}s',
      pkg.byteSize, pkg.trimmed ? 'true' : 'false');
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
