// RelayPage.ets
// 环节 3：跨设备接力。
// 主界面只保留核心操作；设备识别与手动校正已移入「设置」，相关说明移入「功能说明」。

import { t } from '../model/I18nService';
import { StudySession } from '../model/DataModels';
import { StorageService, KEY_RELAY_PACKAGE } from '../model/StorageService';
import { ConfirmedNoteStore } from '../model/ConfirmedNoteStore';
import { DeviceTypeService, DeviceCategory, DeviceOverride } from '../model/DeviceTypeService';
import {
  RelayService, RelayLogItem, RELAY_LIMIT_BYTES, RelayLogMode, RelayLogResult
} from '../model/RelayService';
import { DistributedSyncService } from '../model/DistributedSyncService';
import { AppStateKeys } from '../model/AppState';
import { Theme } from '../components/Theme';
import { showToast, hostAbilityContext } from '../components/SafeUi';

@Component
export struct RelayPage {
  @StorageProp('flownote_lang') language: string = 'zh-CN';
  @StorageLink('flownote_sessions') sessions: StudySession[] = [];
  @StorageLink('flownote_active_id') activeId: string = '';
  // 全屏沉浸式布局：页面内容需要避开悬浮顶栏与底部胶囊 Tab 栏
  @StorageLink('flownote_avoid_top_px') avoidTopPx: number = 0;
  @StorageLink('flownote_avoid_bottom_px') avoidBottomPx: number = 0;
  @StorageLink('flownote_continue_device') continueDevice: string = '';
  @StorageLink('flownote_relay_status') relayStatus: string = '';
  @StorageLink('flownote_device_category') @Watch('onDeviceChanged') deviceCategory: string = DeviceCategory.PHONE;
  // 设置页执行清除后自增，触发接力日志与接力包信息重新读取
  @StorageLink('flownote_data_rev') @Watch('onDataReset') dataRev: number = 0;

  @State target: DeviceCategory = DeviceCategory.TABLET;
  @State logs: RelayLogItem[] = [];
  @State packageInfo: string = '';
  @State showAllLogs: boolean = false;
  // 发起/接收操作互斥，防止连续点击造成重复接管与并发写
  @State relayBusy: boolean = false;
  // 本页持有的分布式订阅会话，用于页面销毁时注销
  private subscribedSessionId: string = '';
  private destroyed: boolean = false;
  onGoReview?: () => void;

  aboutToAppear(): void {
    this.destroyed = false;
    // 目标设备按当前生效设备自动推荐
    this.target = RelayService.suggestTarget(this.effective());
    this.refreshLogs();
    this.refreshPackageInfo();
  }

  aboutToDisappear(): void {
    this.destroyed = true;
    // 页面销毁时注销本页建立的分布式订阅，避免监听器与共享对象泄漏
    if (this.subscribedSessionId.length > 0) {
      DistributedSyncService.unsubscribe(this.subscribedSessionId);
      this.subscribedSessionId = '';
    }
  }

  // 设备类别变化（如设置页手动覆盖）时重新推荐目标设备
  onDeviceChanged(): void {
    this.target = RelayService.suggestTarget(this.effective());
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
      return new StudySession('', t("本机暂无会话"), '', 0, '');
    }
    return this.sessions[0];
  }

  private async startRelay(): Promise<void> {
    if (this.relayBusy) {
      return;
    }
    if (this.sessions.length === 0) {
      showToast(this.getUIContext(), { message: t("本机暂无会话，无法发起接力"), duration: 1800 });
      return;
    }
    this.relayBusy = true;
    let published: boolean = false;
    let packageSaved: boolean = false;
    try {
      // 读取用户在「设置」中选择的设备覆盖值，随接力包一并记录
      const ovStr: string =
        (AppStorage.get<string>('flownote_device_override') as string) ?? DeviceOverride.AUTO;
      const pkg = RelayService.build(
        this.sessions, this.activeId, DeviceTypeService.detect(), this.effective(),
        DeviceTypeService.parseOverride(ovStr), this.target
      );

      // 完整笔记（含超过 100KB 的场景）始终尝试发布到分布式数据对象，双设备组网时实时同步；
      // 失败时仍可通过本地接力包 + 系统接续（未超限时）完成接续
      let distOk: boolean = false;
      if (pkg.sessionsJson.length > 0) {
        const context = hostAbilityContext(this.getUIContext());
        if (context !== null) {
          const granted = await DistributedSyncService.ensurePermission(context);
          if (granted) {
            const sid = await DistributedSyncService.publish(context, pkg.sessionsJson);
            if (sid.length > 0) {
              pkg.distributedSessionId = sid;
              distOk = true;
              published = true;
            }
          }
        } else {
          console.warn('[FlowNote] host context unavailable, skip distributed publish');
        }
      }
      const pkgSaved: boolean = await RelayService.savePackage(pkg);
      if (!pkgSaved) {
        // 接力包未落盘：释放已发布的共享对象，避免残留无效的分布式会话
        if (published) {
          DistributedSyncService.releasePublisher();
        }
        showToast(this.getUIContext(), { message: t("发起接力失败，请稍后重试"), duration: 2200 });
        return;
      }
      packageSaved = true;

      const toLabel = DeviceTypeService.categoryLabel(this.target);
      let status: string = t("已打包，待在{0}接续", t(toLabel)) + (distOk ? t("（已开启跨设备同步）") : '');
      if (pkg.trimmed && !distOk) {
        status = t("已打包（本机可接收）；笔记超 100KB，跨设备需授权跨设备同步");
      }
      this.relayStatus = status;
      this.continueDevice = '';
      AppStorage.setOrCreate(AppStateKeys.RELAY_STATUS, this.relayStatus);

      const log = new RelayLogItem();
      log.time = RelayService.formatTime(Date.now());
      // 日志字段存语言无关代码（设备类别 / 模式 / 结果），展示时按当前语言翻译
      log.from = this.effective();
      log.to = this.target;
      log.mode = RelayLogMode.SEND;
      log.noteCount = pkg.noteCount;
      log.byteSize = pkg.byteSize;
      log.result = pkg.trimmed ? RelayLogResult.TRIMMED : RelayLogResult.PACKED;
      await RelayService.appendLog(log);

      await this.refreshLogs();
      await this.refreshPackageInfo();
      showToast(this.getUIContext(), { message: t("接力包已生成"), duration: 1800 });
    } catch (error) {
      console.warn('[FlowNote] startRelay failed');
      if (published && !packageSaved) {
        DistributedSyncService.releasePublisher();
      }
      showToast(this.getUIContext(), { message: t("发起接力失败，请稍后重试"), duration: 2200 });
    } finally {
      this.relayBusy = false;
    }
  }

  private async receiveRelay(): Promise<void> {
    if (this.relayBusy) {
      return;
    }
    this.relayBusy = true;
    try {
      await this.doReceiveRelay();
    } catch (error) {
      console.warn('[FlowNote] receiveRelay failed');
      showToast(this.getUIContext(), { message: t("接收接力失败，请稍后重试"), duration: 2200 });
    } finally {
      this.relayBusy = false;
    }
  }

  private async doReceiveRelay(): Promise<void> {
    const pkg = await RelayService.loadPackage();
    if (pkg === null) {
      showToast(this.getUIContext(), { message: t("请先发起接力，或接力包已过期"), duration: 1800 });
      return;
    }
    const actualLabel = DeviceTypeService.categoryLabel(this.effective());
    const fromLabel = DeviceTypeService.categoryLabel(DeviceTypeService.parseCategory(pkg.fromCategory));
    let restored: StudySession[] | null = null;
    let restoredOk: boolean = false;
    let packageCleared: boolean = true;
    try {
      restored = RelayService.restoreSessions(pkg);
      // 合并恢复：保留本机已有会话与本地独有笔记，避免直接覆盖造成数据丢失
      if (restored !== null && restored.length > 0) {
        const merged: StudySession[] = RelayService.mergeSessions(this.sessions, restored, actualLabel);
        // 先确认真正落盘成功，再更新内存状态并提示成功，避免“显示恢复成功但重启后丢失”
        const saved: boolean = await StorageService.saveSessionsChecked(merged);
        if (!saved) {
          this.relayStatus = t("接收失败：保存到本机失败，请稍后重试");
          AppStorage.setOrCreate(AppStateKeys.RELAY_STATUS, this.relayStatus);
          showToast(this.getUIContext(), { message: this.relayStatus, duration: 2400 });
          return;
        }
        this.sessions = merged;
        const synced: boolean = await ConfirmedNoteStore.syncFromSessions(merged);
        if (!synced) {
          console.warn('[FlowNote] sync confirmed notes failed after relay receive');
        }
        // 成功接收后消费接力包，避免旧包在有效期内被反复恢复覆盖本地新内容
        const cleared: boolean = await StorageService.putStringChecked(KEY_RELAY_PACKAGE, '');
        if (!cleared) {
          packageCleared = false;
          console.warn('[FlowNote] clear relay package failed after receive');
        }
        restoredOk = true;
      }
    } catch (err) {
      // 数据版本不兼容或字段异常时终止本次接收，避免页面卡在无反馈状态
      console.warn('[FlowNote] receiveRelay parse/merge failed');
      showToast(this.getUIContext(), { message: t("接力包数据异常，无法恢复，请重新发起接力"), duration: 2400 });
      return;
    }
    // 只有本机存在该会话时才切换，避免 activeId 悬空导致界面展示无关会话
    if (RelayService.hasSession(this.sessions, pkg.sessionId)) {
      this.activeId = pkg.sessionId;
    }

    // 仅同类设备（本机闭环/同形态）恢复像素滚动位置；跨设备屏幕尺寸不同，避免跳到错误位置
    if (pkg.scrollOffset > 0 && fromLabel === actualLabel) {
      this.applyPendingScroll(pkg.scrollOffset);
    }

    // 若接力包携带分布式会话，订阅远端最新数据（双设备组网时生效）
    let distAttempted: boolean = false;
    let distOk: boolean = false;
    if (pkg.distributedSessionId.length > 0) {
      distAttempted = true;
      const context = hostAbilityContext(this.getUIContext());
      if (context !== null) {
        const targetSessionId: string = pkg.sessionId;
        // 先注销本页之前建立的订阅，避免切到新会话后旧监听残留
        if (this.subscribedSessionId.length > 0 &&
          this.subscribedSessionId !== pkg.distributedSessionId) {
          DistributedSyncService.unsubscribe(this.subscribedSessionId);
          this.subscribedSessionId = '';
        }
        distOk = await DistributedSyncService.subscribe(context, pkg.distributedSessionId,
          (payload: string) => {
            this.applyRemotePayload(payload, targetSessionId, actualLabel);
          });
        if (distOk) {
          if (this.destroyed) {
            // 订阅期间页面已销毁：立即注销，避免监听器与共享对象泄漏
            DistributedSyncService.unsubscribe(pkg.distributedSessionId);
            this.subscribedSessionId = '';
          } else {
            this.subscribedSessionId = pkg.distributedSessionId;
          }
        }
      } else {
        console.warn('[FlowNote] host context unavailable, skip distributed subscribe');
      }
    }

    this.continueDevice = t("已在{0}接续", t(actualLabel));
    let status: string = '';
    if (restoredOk) {
      if (packageCleared) {
        status = t("已恢复 ") + pkg.noteCount.toString() + t(" 条笔记");
      } else {
        status = t("已恢复 {0} 条笔记，但接力包清除失败，请重新发起接力",
          pkg.noteCount.toString());
      }
    } else if (distOk) {
      status = t("仅恢复会话标识，等待其他设备同步完整笔记");
    } else if (distAttempted) {
      status = t("仅恢复会话标识（跨设备同步未连接）");
    } else {
      status = t("仅恢复会话标识（接力包未携带完整笔记）");
    }
    this.relayStatus = status;
    AppStorage.setOrCreate(AppStateKeys.RELAY_STATUS, this.relayStatus);

    const log = new RelayLogItem();
    log.time = RelayService.formatTime(Date.now());
    log.from = DeviceTypeService.parseCategory(pkg.fromCategory);
    log.to = this.effective();
    log.mode = RelayLogMode.RECEIVE;
    log.noteCount = pkg.noteCount;
    log.byteSize = pkg.byteSize;
    log.result = restoredOk ? RelayLogResult.RESTORED
      : (distOk ? RelayLogResult.WAITING_SYNC : RelayLogResult.ID_ONLY);
    await RelayService.appendLog(log);

    await this.refreshLogs();
    await this.refreshPackageInfo();
    showToast(this.getUIContext(), { message: this.relayStatus, duration: 1800 });
  }

  // 恢复阅读位置：先归零再写入，保证连续两次相同偏移也能触发笔记页的 @Watch
  private applyPendingScroll(offset: number): void {
    AppStorage.setOrCreate('flownote_pending_scroll', 0);
    AppStorage.setOrCreate('flownote_pending_scroll', offset);
  }

  // 订阅回调：收到其他设备的最新会话数据后先落盘成功，再更新内存与提示
  private async applyRemotePayload(payload: string, targetSessionId: string,
                                   deviceLabel: string): Promise<void> {
    let remote: StudySession[] | null = null;
    let merged: StudySession[] = [];
    try {
      remote = RelayService.decodeSessions(payload);
      if (remote === null || remote.length === 0) {
        return;
      }
      merged = RelayService.mergeSessions(this.sessions, remote, deviceLabel);
    } catch (err) {
      console.warn('[FlowNote] applyRemotePayload failed');
      return;
    }
    try {
      const saved: boolean = await StorageService.saveSessionsChecked(merged);
      if (!saved) {
        showToast(this.getUIContext(), { message: t("同步数据保存失败，重启后可能丢失"), duration: 2400 });
        return;
      }
      this.sessions = merged;
      if (RelayService.hasSession(merged, targetSessionId)) {
        this.activeId = targetSessionId;
      }
      try {
        const synced: boolean = await ConfirmedNoteStore.syncFromSessions(merged);
        if (!synced) {
          console.warn('[FlowNote] sync confirmed notes failed after remote sync');
        }
      } catch (syncError) {
        console.warn('[FlowNote] sync confirmed notes failed');
      }
      const status: string = t("已同步其他设备的最新笔记");
      this.relayStatus = status;
      AppStorage.setOrCreate(AppStateKeys.RELAY_STATUS, status);
      showToast(this.getUIContext(), { message: status, duration: 1800 });
    } catch (err) {
      console.warn('[FlowNote] applyRemotePayload save failed');
    }
  }

  private async refreshLogs(): Promise<void> {
    this.logs = await RelayService.loadLogs();
    this.logs = [...this.logs];
  }

  private async refreshPackageInfo(): Promise<void> {
    const pkg = await RelayService.loadPackage();
    if (pkg === null) {
      this.packageInfo = '';
      return;
    }
    const percent = Math.round(pkg.byteSize / RELAY_LIMIT_BYTES * 100);
    if (pkg.trimmed) {
      this.packageInfo = t('接力包 {0} 条 · {1}B（超出 100KB，跨设备经分布式同步）',
        pkg.noteCount.toString(), pkg.byteSize.toString());
    } else {
      this.packageInfo = t('接力包 {0} 条 · {1}B（占 100KB 的 {2}%）',
        pkg.noteCount.toString(), pkg.byteSize.toString(), percent.toString());
    }
  }

  private deviceIcon(category: DeviceCategory): Resource {
    if (category === DeviceCategory.TABLET) {
      return $r('sys.symbol.pad');
    }
    if (category === DeviceCategory.PC) {
      return $r('sys.symbol.desktop');
    }
    return $r('sys.symbol.phone');
  }

  private visibleLogs(): RelayLogItem[] {
    if (this.showAllLogs || this.logs.length <= 3) {
      return this.logs;
    }
    return this.logs.slice(0, 3);
  }

  build() {
    Scroll() {
      Column() {
        // 当前任务卡
        Column() {
          Row() {
            Text(this.currentSession().course.length > 0 ? this.currentSession().course : t("当前会话"))
              .fontSize(Theme.FS_TINY)
              .fontColor(Theme.PRIMARY)
              .backgroundColor(Theme.PRIMARY_LIGHT)
              .padding({ left: 8, right: 8, top: 3, bottom: 3 })
              .borderRadius(Theme.RADIUS_SM)
            Blank()
            if (this.continueDevice.length > 0) {
              Row() {
                SymbolGlyph($r('sys.symbol.checkmark_circle'))
                  .fontSize(13)
                  .fontColor([Theme.SUCCESS])
                Text(this.continueDevice)
                  .fontSize(Theme.FS_TINY)
                  .fontColor(Theme.SUCCESS)
                  .margin({ left: 4 })
              }
              .alignItems(VerticalAlign.Center)
            }
          }
          .width('100%')
          .margin({ bottom: Theme.SP_SM })

          Text(this.currentSession().title)
            .fontSize(Theme.FS_H2)
            .fontWeight(FontWeight.Bold)
            .fontColor(Theme.TEXT)
            .width('100%')

          Row() {
            Text(t("笔记 ") + this.currentSession().noteCount().toString())
              .fontSize(Theme.FS_SMALL)
              .fontColor(Theme.TEXT_SECONDARY)
            Text(' · ')
              .fontSize(Theme.FS_SMALL)
              .fontColor(Theme.TEXT_HINT)
            Text(t("存疑 ") + this.currentSession().doubtCount().toString())
              .fontSize(Theme.FS_SMALL)
              .fontColor(Theme.WARNING)
          }
          .width('100%')
          .margin({ top: Theme.SP_SM })
        }
        .width('100%')
        .padding(Theme.SP_LG)
        .backgroundColor(Theme.CARD)
        .borderRadius(Theme.RADIUS_LG)
        .margin({ bottom: Theme.SP_MD })

        // 接力方向（当前 -> 目标）
        Row() {
          Column() {
            SymbolGlyph(this.deviceIcon(this.effective()))
              .fontSize(30)
              .fontColor([Theme.PRIMARY])
            Text(t(DeviceTypeService.categoryLabel(this.effective())))
              .fontSize(Theme.FS_SMALL)
              .fontColor(Theme.TEXT)
              .margin({ top: 6 })
          }
          .layoutWeight(1)

          SymbolGlyph($r('sys.symbol.arrow_right'))
            .fontSize(22)
            .fontColor([Theme.TEXT_HINT])

          Column() {
            SymbolGlyph(this.deviceIcon(this.target))
              .fontSize(30)
              .fontColor([Theme.ACCENT])
            Text(t(DeviceTypeService.categoryLabel(this.target)))
              .fontSize(Theme.FS_SMALL)
              .fontColor(Theme.TEXT)
              .margin({ top: 6 })
          }
          .layoutWeight(1)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .padding({ top: Theme.SP_LG, bottom: Theme.SP_LG })
        .backgroundColor(Theme.CARD)
        .borderRadius(Theme.RADIUS_LG)
        .margin({ bottom: Theme.SP_MD })

        // 目标设备分段选择
        Row() {
          this.targetButton(t("手机"), DeviceCategory.PHONE)
          this.targetButton(t("平板"), DeviceCategory.TABLET)
          this.targetButton(t("电脑"), DeviceCategory.PC)
        }
        .width('100%')
        .padding(4)
        .backgroundColor(Theme.CARD)
        .borderRadius(Theme.RADIUS_MD)
        .margin({ bottom: Theme.SP_MD })

        Button(t("发起接力"))
          .width('100%')
          .height(46)
          .fontSize(Theme.FS_BODY)
          .fontWeight(FontWeight.Medium)
          .fontColor(Theme.ON_PRIMARY)
          .backgroundColor(Theme.PRIMARY)
          .borderRadius(Theme.RADIUS_MD)
          .enabled(!this.relayBusy)
          .onClick(() => { this.startRelay(); })
          .margin({ bottom: Theme.SP_SM })

        Button(t("接收接力"))
          .width('100%')
          .height(46)
          .fontSize(Theme.FS_BODY)
          .fontWeight(FontWeight.Medium)
          .fontColor(Theme.ACCENT)
          .backgroundColor(Theme.ACCENT_LIGHT)
          .borderRadius(Theme.RADIUS_MD)
          .enabled(!this.relayBusy)
          .onClick(() => { this.receiveRelay(); })
          .margin({ bottom: Theme.SP_SM })

        Text(t("接力内容源自笔记页面所选内容"))
          .fontSize(Theme.FS_TINY)
          .fontColor(Theme.TEXT_HINT)
          .width('100%')
          .textAlign(TextAlign.Center)
          .margin({ bottom: Theme.SP_MD })

        // 状态反馈（有内容才显示，避免空占位）
        if (this.continueDevice.length > 0 || this.relayStatus.length > 0 || this.packageInfo.length > 0) {
          Column() {
            if (this.relayStatus.length > 0) {
              Text(this.relayStatus)
                .fontSize(Theme.FS_SMALL)
                .fontColor(Theme.PRIMARY)
                .width('100%')
            }
            if (this.packageInfo.length > 0) {
              Text(this.packageInfo)
                .fontSize(Theme.FS_SMALL)
                .fontColor(Theme.TEXT_SECONDARY)
                .width('100%')
                .margin({ top: 2 })
            }
          }
          .width('100%')
          .padding(Theme.SP_MD)
          .backgroundColor(Theme.PRIMARY_LIGHT)
          .borderRadius(Theme.RADIUS_MD)
          .margin({ bottom: Theme.SP_MD })
        }

        // 接力记录（默认折叠最近 3 条）
        if (this.logs.length > 0) {
          Column() {
            Row() {
              Text(t("接力记录"))
                .fontSize(Theme.FS_BODY)
                .fontWeight(FontWeight.Medium)
                .fontColor(Theme.TEXT)
                .layoutWeight(1)
              if (this.logs.length > 3) {
                Button(this.showAllLogs ? t("收起") : t("全部 ") + this.logs.length.toString() + t(" 条"))
                  .fontSize(Theme.FS_SMALL)
                  .fontColor(Theme.PRIMARY)
                  .backgroundColor(Color.Transparent)
                  .height(28)
                  .padding({ left: 8, right: 8 })
                  .borderRadius(Theme.RADIUS_SM)
                  .onClick(() => { this.showAllLogs = !this.showAllLogs; })
              }
            }
            .width('100%')
            .margin({ bottom: Theme.SP_SM })

            ForEach(this.visibleLogs(), (item: RelayLogItem, index: number) => {
              Row() {
                Text(RelayService.logModeLabel(item.mode))
                  .fontSize(Theme.FS_TINY)
                  .fontColor(Theme.ON_PRIMARY)
                  .backgroundColor(RelayService.isReceiveLog(item.mode) ? Theme.PRIMARY : Theme.ACCENT)
                  .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                  .borderRadius(Theme.RADIUS_SM)
                Text(`${RelayService.logDeviceLabel(item.from)} → ${RelayService.logDeviceLabel(item.to)} · ${item.noteCount}` + t(" 条") + ` · ${item.byteSize}B`)
                  .fontSize(Theme.FS_SMALL)
                  .fontColor(Theme.TEXT_SECONDARY)
                  .layoutWeight(1)
                  .margin({ left: 8 })
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Text(item.time)
                  .fontSize(Theme.FS_TINY)
                  .fontColor(Theme.TEXT_HINT)
                  .margin({ left: 6 })
              }
              .width('100%')
              .padding({ top: 7, bottom: 7 })
              .border({ width: { bottom: 0.5 }, color: Theme.DIVIDER })
            }, (item: RelayLogItem, index: number) => item.time + '_' + index.toString())
          }
          .width('100%')
          .padding(Theme.SP_LG)
          .backgroundColor(Theme.CARD)
          .borderRadius(Theme.RADIUS_LG)
          .margin({ bottom: Theme.SP_MD })
        }
      }
      .width('100%')
      .padding({
        left: Theme.SP_LG, right: Theme.SP_LG,
        top: this.getUIContext().px2vp(this.avoidTopPx) + Theme.HEADER_HEIGHT + Theme.HEADER_FADE + Theme.SP_MD,
        bottom: this.getUIContext().px2vp(this.avoidBottomPx) + Theme.TAB_BAR_HEIGHT + Theme.TAB_BAR_MARGIN + Theme.SP_MD
      })
    }
    .opacity(this.language.length >= 0 ? 1 : 1)
    .width('100%')
    .height('100%')
    .backgroundColor(Theme.BG)
    // 官方原生弹簧边缘效果：上下滑到尽头时内容拉伸并回弹
    .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
  }

  @Builder
  targetButton(label: string, value: DeviceCategory) {
    Button(label)
      .fontSize(Theme.FS_SMALL)
      .fontWeight(this.target === value ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(this.target === value ? Theme.ON_PRIMARY : Theme.TEXT_SECONDARY)
      .layoutWeight(1)
      .height(36)
      .padding(0)
      .backgroundColor(this.target === value ? Theme.PRIMARY : Color.Transparent)
      .borderRadius(Theme.RADIUS_SM)
      .animation({ duration: 220, curve: Curve.EaseOut })
      .onClick(() => { this.target = value; })
  }
}
