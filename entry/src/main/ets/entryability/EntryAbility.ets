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
import { DistributedSyncService } from '../model/DistributedSyncService';
import { ThemeModeService } from '../model/ThemeModeService';
import { I18nService, t } from '../model/I18nService';

const DOMAIN: number = 0x5200;
const TAG: string = 'FlowNoteEntry';

export default class EntryAbility extends UIAbility {

  private mainWindow: window.Window | null = null;
  private initTask: Promise<void> = Promise.resolve();
  // 存储是否已初始化完成（决定接续数据是立即持久化还是交给 initData 合并落盘）
  private dataInitialized: boolean = false;
  // 冷启动时收到接续数据，需在 initData 中与本地已存会话合并并落盘
  private pendingContinuation: boolean = false;
  // 冷启动接续包是否因超限裁剪（仅此场景才需要从资料库找回缺失笔记）
  private pendingContinuationTrimmed: boolean = false;
  // 系统接续待订阅的分布式会话及对应的笔记会话 ID
  private pendingSyncSessionId: string = '';
  private pendingSyncTargetSessionId: string = '';
  // 防止重复进入订阅流程
  private syncSubscribing: boolean = false;
  // 首页内容是否已经加载完成（热启动接续时据此决定是否立即订阅）
  private contentLoaded: boolean = false;
  // 热启动接续落盘串行队列，避免连续接续时并发写覆盖
  private persistChain: Promise<void> = Promise.resolve();
  // 冷启动接续时的提示信息暂存，待语言恢复后再生成文案（避免按默认中文固化）
  private pendingStatusReady: boolean = false;
  private pendingStatusRestored: boolean = false;
  private pendingStatusHasSync: boolean = false;
  private pendingStatusNoteCount: number = 0;
  private pendingStatusDeviceLabel: string = '';
  // 冷启动接续时恢复设备覆盖设置前暂存的阅读位置
  private pendingScrollValue: number = 0;
  private pendingScrollFromCategory: string = '';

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
    // 恢复上次保存的界面语言（默认简体中文），需在界面加载前写入 AppStorage
    const savedLang: string = await I18nService.load();
    I18nService.apply(savedLang);
    // 恢复设备类别手动覆盖（设置页写入，重启后需继续生效）
    try {
      const overrideSaved: string = await StorageService.getString('device_override', '');
      if (overrideSaved.length > 0) {
        AppStorage.setOrCreate(AppStateKeys.DEVICE_OVERRIDE, overrideSaved);
      }
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'restore device override failed');
    }
    // 设备覆盖设置已恢复，使用生效设备名重算冷启动接续提示与待恢复阅读位置
    if (this.pendingStatusReady) {
      this.pendingStatusDeviceLabel = this.currentDeviceLabel();
    }
    if (this.pendingScrollValue > 0) {
      const fromLabel: string = DeviceTypeService.categoryLabel(
        DeviceTypeService.parseCategory(this.pendingScrollFromCategory));
      if (fromLabel === this.currentDeviceLabel()) {
        AppStorage.setOrCreate('flownote_pending_scroll', 0);
        AppStorage.setOrCreate('flownote_pending_scroll', this.pendingScrollValue);
      }
      this.pendingScrollValue = 0;
      this.pendingScrollFromCategory = '';
    }
    // 语言已恢复，再生成冷启动接续的界面提示文案
    this.applyPendingRestoreStatus();
    if (this.pendingContinuation) {
      this.pendingContinuation = false;
      const wasTrimmed: boolean = this.pendingContinuationTrimmed;
      this.pendingContinuationTrimmed = false;
      const continued: StudySession[] | undefined = AppStorage.get<StudySession[]>(AppStateKeys.SESSIONS);
      if (continued != null && continued.length > 0) {
        // 冷启动接续：与本地已存会话合并（保留本地会话），再持久化，避免重启后丢失接续内容
        const saved: StudySession[] = await StorageService.loadSessions();
        let merged: StudySession[] = RelayService.mergeSessions(saved, continued, this.currentDeviceLabel());
        // 仅当接力包因超限被裁剪、确实缺失笔记时，才从资料库找回；
        // 普通完整接续不再扫描资料库，避免把已删除/未入库的资料"复活"成笔记
        if (wasTrimmed) {
          merged = await this.restoreMissingNotes(merged);
        }
        AppStorage.setOrCreate(AppStateKeys.SESSIONS, merged);
        const active: string | undefined = AppStorage.get<string>(AppStateKeys.ACTIVE_ID);
        if (active == null || active.length === 0 || !RelayService.hasSession(merged, active)) {
          AppStorage.setOrCreate(AppStateKeys.ACTIVE_ID, merged.length > 0 ? merged[0].id : '');
        }
        if (!(await StorageService.saveSessionsChecked(merged))) {
          hilog.warn(DOMAIN, TAG, 'persist continued sessions failed');
        }
        await ConfirmedNoteStore.syncFromSessions(merged);
        await this.backfillConfirmedMaterials(merged);
        this.dataInitialized = true;
        this.trySubscribePendingSyncIfLoaded();
        return;
      }
    }
    const saved: StudySession[] = await StorageService.loadSessions();
    const merged: StudySession[] = saved;
    if (merged.length > 0) {
      AppStorage.setOrCreate(AppStateKeys.SESSIONS, merged);
      const active: string | undefined = AppStorage.get<string>(AppStateKeys.ACTIVE_ID);
      if (active == null || active.length === 0 || !RelayService.hasSession(merged, active)) {
        AppStorage.setOrCreate(AppStateKeys.ACTIVE_ID, merged[0].id);
      }
      if (!(await StorageService.saveSessionsChecked(merged))) {
        hilog.warn(DOMAIN, TAG, 'persist startup sessions failed');
      }
      await this.backfillConfirmedMaterials(merged);
    }
    this.dataInitialized = true;
    this.trySubscribePendingSyncIfLoaded();
  }

  // 冷启动接续提示文案：待 I18nService.apply 之后按当前语言生成
  private applyPendingRestoreStatus(): void {
    if (!this.pendingStatusReady) {
      return;
    }
    this.pendingStatusReady = false;
    AppStorage.setOrCreate(AppStateKeys.CONTINUE_DEVICE,
      t('已在{0}接续', t(this.pendingStatusDeviceLabel)));
    let status: string = '';
    if (this.pendingStatusRestored) {
      status = t('已从其他设备恢复 {0} 条笔记', this.pendingStatusNoteCount.toString());
    } else if (this.pendingStatusHasSync) {
      status = t('仅恢复会话索引，等待跨设备同步完整笔记');
    } else {
      status = t('接力包数据超限，未携带完整笔记');
    }
    AppStorage.setOrCreate(AppStateKeys.RELAY_STATUS, status);
  }

  // 当前生效设备类别（与设置页的手动覆盖保持一致）
  private currentDeviceLabel(): string {
    const profile: DeviceProfile = DeviceTypeService.detect();
    const overrideStr: string =
      (AppStorage.get<string>(AppStateKeys.DEVICE_OVERRIDE) as string) ?? DeviceOverride.AUTO;
    const category: DeviceCategory = DeviceTypeService.effectiveCategory(
      profile, DeviceTypeService.parseOverride(overrideStr));
    return DeviceTypeService.categoryLabel(category);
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
    // 始终将该会话调整到最后一个（按固定 ID 前缀识别）
    let target: StudySession | null = null;
    for (let i = 0; i < sessions.length; i++) {
      const s: StudySession = sessions[i];
      if (s.id.startsWith('s-recovered-')) {
        // 标题按当前界面语言刷新，避免语言切换后仍显示旧语言
        s.title = t('已恢复内容');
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
    // 已确认入库的笔记恢复后保持「已核对」状态，避免与入库记录不一致
    const records = await ConfirmedNoteStore.all();
    const confirmedIds: string[] = [];
    for (const r of records) {
      confirmedIds.push(r.noteId);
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
        t('已恢复内容'),
        missing[0].course,
        missing[0].createdAt,
        t('本机')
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
      note.verify = confirmedIds.indexOf(m.id) >= 0 ? VerifyState.CONFIRMED : VerifyState.UNCHECKED;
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

    const currentLabel: string = this.currentDeviceLabel();

    // 只在系统应用接续（launchReason === CONTINUATION）时接收接力包，
    // 防止外部通过普通拉起方式注入伪造的接力数据（checksum 仅为完整性校验，非签名）。
    if (!isContinuation || want.parameters == null) {
      return;
    }

    // 优先：完整接力包
    const pkgValue: Object | undefined = want.parameters['relayPackage'];
    if (pkgValue != null && typeof pkgValue === 'string' && pkgValue.length > 0) {
      const pkg: RelayPackage | null = RelayService.fromJson(pkgValue);
      if (pkg !== null) {
        // 过期接力包不再应用，避免系统重投递旧 want 时反复改动本机数据
        if (Date.now() - pkg.createdAt > 7 * 24 * 60 * 60 * 1000) {
          hilog.warn(DOMAIN, TAG, 'relay package expired, ignored');
          return;
        }
        const restored: StudySession[] | null = RelayService.restoreSessions(pkg);
        const existing: StudySession[] = AppStorage.get<StudySession[]>(AppStateKeys.SESSIONS) ?? [];
        let merged: StudySession[] = existing;
        if (restored !== null && restored.length > 0) {
          // 合并而非覆盖：保留目标端本地会话与本地独有笔记
          merged = RelayService.mergeSessions(existing, restored, currentLabel);
          AppStorage.setOrCreate(AppStateKeys.SESSIONS, merged);
          if (this.dataInitialized) {
            // 热启动：存储已就绪，串行异步落盘并补齐目标端衍生数据（避免并发写覆盖）
            this.persistChain = this.persistChain
              .then(() => this.persistHotRestored(merged))
              .catch(() => {
                hilog.warn(DOMAIN, TAG, 'persistHotRestored chain failed');
              });
          } else {
            // 冷启动：等 StorageService.init 完成后由 initData 合并并落盘
            this.pendingContinuation = true;
            this.pendingContinuationTrimmed = pkg.trimmed;
          }
          // 仅同类设备恢复像素滚动位置，跨设备屏幕尺寸不同不恢复，避免跳到错误位置
          const fromLabel: string = DeviceTypeService.categoryLabel(
            DeviceTypeService.parseCategory(pkg.fromCategory));
          if (pkg.scrollOffset > 0) {
            if (this.dataInitialized) {
              if (fromLabel === currentLabel) {
                AppStorage.setOrCreate('flownote_pending_scroll', 0);
                AppStorage.setOrCreate('flownote_pending_scroll', pkg.scrollOffset);
              }
            } else {
              // 冷启动时设备覆盖值尚未从存储恢复，先暂存待 initData 恢复后再判断并应用
              this.pendingScrollValue = pkg.scrollOffset;
              this.pendingScrollFromCategory = pkg.fromCategory;
            }
          }
        }
        // 只有本机存在该会话时才切换，避免 activeId 悬空
        if (RelayService.hasSession(merged, pkg.sessionId)) {
          AppStorage.setOrCreate(AppStateKeys.ACTIVE_ID, pkg.sessionId);
        }
        // 待订阅的分布式数据对象：在窗口内容加载后申请权限并订阅
        if (pkg.distributedSessionId.length > 0) {
          this.pendingSyncSessionId = pkg.distributedSessionId;
          this.pendingSyncTargetSessionId = pkg.sessionId;
          AppStorage.setOrCreate('flownote_pending_dosync', pkg.distributedSessionId);
        }
        if (this.dataInitialized) {
          // 热启动：界面语言已就绪，直接生成提示
          const status: string = this.buildRestoreStatus(restored !== null && restored.length > 0,
            pkg.noteCount, pkg.distributedSessionId.length > 0);
          AppStorage.setOrCreate(AppStateKeys.CONTINUE_DEVICE,
            t('已在{0}接续', t(currentLabel)));
          AppStorage.setOrCreate(AppStateKeys.RELAY_STATUS, status);
        } else {
          // 冷启动：语言尚未恢复，先暂存结构化信息，待 I18nService.apply 后再生成文案
          this.pendingStatusReady = true;
          this.pendingStatusRestored = restored !== null && restored.length > 0;
          this.pendingStatusHasSync = pkg.distributedSessionId.length > 0;
          this.pendingStatusNoteCount = pkg.noteCount;
          this.pendingStatusDeviceLabel = currentLabel;
        }
        // 若内容已加载（如热启动接续完成后再加载），立即尝试订阅分布式会话
        if (this.contentLoaded) {
          this.trySubscribePendingSyncIfLoaded();
        }
        hilog.info(DOMAIN, TAG, 'continuation restored=%{public}s trimmed=%{public}s',
          restored !== null ? 'true' : 'false', pkg.trimmed ? 'true' : 'false');
        return;
      }
    }
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    this.loadMainContent(windowStage);
  }

  // 先等待本地存储与会话加载完成，再进入首页，避免页面误判为空数据并写入演示数据
  private async loadMainContent(windowStage: window.WindowStage): Promise<void> {
    await this.initTask;
    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, TAG, 'loadContent failed: %{public}s', JSON.stringify(err));
        return;
      }
      hilog.info(DOMAIN, TAG, 'loadContent success');
      this.contentLoaded = true;
      // 使用沉浸式布局：由应用顶部品牌栏自行把蓝色背景绘制到状态栏区域，
      // 避免系统在下拉通知中心、进入多任务时把“系统状态栏底色”恢复为白色。
      this.setColorBar(windowStage);
      this.applySavedThemeMode();
      // 系统接续若携带分布式会话，在界面就绪后申请权限并订阅远端完整笔记
      this.trySubscribePendingSyncIfLoaded();
    });
  }

  private buildRestoreStatus(restored: boolean, noteCount: number, hasSync: boolean): string {
    if (restored) {
      return t('已从其他设备恢复 {0} 条笔记', noteCount.toString());
    }
    if (hasSync) {
      return t('仅恢复会话索引，等待跨设备同步完整笔记');
    }
    return t('接力包数据超限，未携带完整笔记');
  }

  // 仅在界面已加载且存在待订阅会话时触发
  private trySubscribePendingSyncIfLoaded(): void {
    if (!this.contentLoaded || !this.dataInitialized) {
      return;
    }
    const sessionKey: string = AppStorage.get<string>('flownote_pending_dosync') ?? '';
    if (sessionKey.length === 0) {
      return;
    }
    this.trySubscribePendingSync();
  }

  // 订阅系统接续带来的分布式数据对象（超限降级或实时同步场景）
  private async trySubscribePendingSync(): Promise<void> {
    if (this.syncSubscribing) {
      return;
    }
    const sessionKey: string = AppStorage.get<string>('flownote_pending_dosync') ?? '';
    if (sessionKey.length === 0) {
      return;
    }
    this.syncSubscribing = true;
    try {
      const targetSessionId: string = this.pendingSyncTargetSessionId;
      const granted: boolean = await DistributedSyncService.ensurePermission(this.context);
      if (!granted) {
        // 保留待订阅标记，待用户授权后重试
        AppStorage.setOrCreate(AppStateKeys.RELAY_STATUS, t('跨设备同步未授权，无法接收完整笔记'));
        return;
      }
      const ok: boolean = await DistributedSyncService.subscribe(this.context, sessionKey,
        (payload: string) => {
          this.applyRemoteSessions(payload, targetSessionId);
        });
      if (!ok) {
        // 订阅失败同样保留待订阅标记，后续回到前台或再次接续时重试
        AppStorage.setOrCreate(AppStateKeys.RELAY_STATUS, t('跨设备同步未连接，仅恢复会话索引'));
        return;
      }
      // 仅在订阅成功后清除待处理标记
      AppStorage.setOrCreate('flownote_pending_dosync', '');
      this.pendingSyncSessionId = '';
      this.pendingSyncTargetSessionId = '';
    } finally {
      this.syncSubscribing = false;
    }
  }

  // 热启动接续：持久化并补齐衍生数据后，再补写资料库
  private async persistHotRestored(merged: StudySession[]): Promise<void> {
    try {
      if (!(await StorageService.saveSessionsChecked(merged))) {
        hilog.warn(DOMAIN, TAG, 'persistHotRestored save failed');
        return;
      }
      await ConfirmedNoteStore.syncFromSessions(merged);
      await this.backfillConfirmedMaterials(merged);
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'persistHotRestored failed');
    }
  }

  // 收到远端最新会话：合并本地数据并持久化，同时补齐已确认资料
  private async applyRemoteSessions(payload: string, targetSessionId: string): Promise<void> {
    try {
      const remote: StudySession[] | null = RelayService.decodeSessions(payload);
      if (remote === null || remote.length === 0) {
        return;
      }
      const currentLabel: string = this.currentDeviceLabel();
      const existing: StudySession[] = AppStorage.get<StudySession[]>(AppStateKeys.SESSIONS) ?? [];
      const merged: StudySession[] = RelayService.mergeSessions(existing, remote, currentLabel);
      AppStorage.setOrCreate(AppStateKeys.SESSIONS, merged);
      if (!(await StorageService.saveSessionsChecked(merged))) {
        AppStorage.setOrCreate(AppStateKeys.RELAY_STATUS, t('同步数据保存失败，重启后可能丢失'));
        return;
      }
      if (RelayService.hasSession(merged, targetSessionId)) {
        AppStorage.setOrCreate(AppStateKeys.ACTIVE_ID, targetSessionId);
      } else if (RelayService.hasSession(merged, remote[0].id)) {
        AppStorage.setOrCreate(AppStateKeys.ACTIVE_ID, remote[0].id);
      }
      AppStorage.setOrCreate(AppStateKeys.RELAY_STATUS, t('已同步其他设备的完整笔记'));
      await ConfirmedNoteStore.syncFromSessions(merged);
      await this.backfillConfirmedMaterials(merged);
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'applyRemoteSessions failed');
    }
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
      // @SuppressWarnings syscap
      // setWindowSystemBarProperties 在 2in1 上不可用；已由 try/catch + catch 日志兜底，不影响其他设备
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

    // 把完整笔记同步发布到分布式数据对象，供目标端在超限或实时同步时拉取
    const syncSessionId: string = DistributedSyncService.publishSync(this.context, pkg.sessionsJson);
    if (syncSessionId.length > 0) {
      pkg.distributedSessionId = syncSessionId;
    }
    // 笔记超过 100KB 且没有可用的跨设备同步会话时，明确拒绝而不是静默丢失完整笔记
    if (pkg.trimmed && pkg.distributedSessionId.length === 0) {
      hilog.warn(DOMAIN, TAG, 'onContinue reject: oversized package without datasync session');
      // 给用户留下面向原因的提示：onContinue 内无法弹授权框，回到应用后可在接力页看到
      AppStorage.setOrCreate(AppStateKeys.RELAY_STATUS,
        t('笔记超过 100KB 且未授予跨设备同步权限，请先在接力页完成授权后再发起接续'));
      return AbilityConstant.OnContinueResult.REJECT;
    }
    // 超限时 toWantJson 会剔除 sessionsJson，保证 wantParam 整体 < 100KB
    wantParam['relayPackage'] = RelayService.toWantJson(pkg);
    wantParam['activeSessionId'] = activeId;
    wantParam['sessionTitle'] = pkg.sessionTitle;
    hilog.info(DOMAIN, TAG, 'onContinue AGREE, bytes=%{public}d, trimmed=%{public}s, sync=%{public}s',
      pkg.byteSize, pkg.trimmed ? 'true' : 'false', pkg.distributedSessionId.length > 0 ? 'true' : 'false');
    return AbilityConstant.OnContinueResult.AGREE;
  }

  // 热启动时接收接续数据
  onNewWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, TAG, 'onNewWant, launchReason=%{public}d', launchParam.launchReason);
    this.restoreFromWant(want, launchParam);
    // 热启动接续可能新写入待订阅会话，需在此处触发订阅（首次 loadContent 不会再次执行）
    this.trySubscribePendingSyncIfLoaded();
  }

  onForeground(): void {
    hilog.info(DOMAIN, TAG, 'onForeground');
    // 若此前因未授权/未连接遗留了待订阅会话，回到前台时在有权限的前提下重试
    if (this.contentLoaded && this.dataInitialized &&
      (AppStorage.get<string>('flownote_pending_dosync') ?? '').length > 0 &&
      DistributedSyncService.hasPermission(this.context)) {
      this.trySubscribePendingSyncIfLoaded();
    }
  }

  onBackground(): void {
    hilog.info(DOMAIN, TAG, 'onBackground');
  }

  onDestroy(): void {
    DistributedSyncService.resetAll();
    hilog.info(DOMAIN, TAG, 'onDestroy');
  }
}
