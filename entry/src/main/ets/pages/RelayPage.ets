// RelayPage.ets
// 环节 3：跨设备接力。
// 主界面只保留核心操作；设备识别与手动校正已移入「设置」，相关说明移入「帮助」。
// 顶部仅用一行展示当前生效设备。

import { StudySession } from '../model/DataModels';
import { StorageService } from '../model/StorageService';
import { DeviceTypeService, DeviceCategory, DeviceOverride } from '../model/DeviceTypeService';
import { RelayService, RelayLogItem, RELAY_LIMIT_BYTES } from '../model/RelayService';
import { DistributedSyncService } from '../model/DistributedSyncService';
import { AppStateKeys } from '../model/AppState';
import { Theme } from '../components/Theme';
import { SectionTitle } from '../components/CommonComponents';
import { promptAction } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';

@Component
export struct RelayPage {
  @StorageLink('flownote_sessions') sessions: StudySession[] = [];
  @StorageLink('flownote_active_id') activeId: string = '';
  @StorageLink('flownote_continue_device') continueDevice: string = '';
  @StorageLink('flownote_relay_status') relayStatus: string = '';
  @StorageLink('flownote_device_category') deviceCategory: string = DeviceCategory.PHONE;
  // 设置页执行清除后自增，触发接力日志与接力包信息重新读取
  @StorageLink('flownote_data_rev') @Watch('onDataReset') dataRev: number = 0;

  @State target: DeviceCategory = DeviceCategory.TABLET;
  @State logs: RelayLogItem[] = [];
  @State packageInfo: string = '';
  onGoReview?: () => void;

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
    const ovStr: string =
      (AppStorage.get<string>('flownote_device_override') as string) ?? DeviceOverride.AUTO;
    const pkg = RelayService.build(
      this.sessions, this.activeId, DeviceTypeService.detect(), this.effective(),
      DeviceTypeService.parseOverride(ovStr), this.target
    );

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

  build() {
    Scroll() {
      Column() {
        SectionTitle({
          title: '跨设备接力',
          subtitle: '把学习任务迁移到更合适的设备继续'
        })

        // 任务卡片
        Column() {
          Row() {
            Text(this.currentSession().course)
              .fontSize(Theme.FS_TINY)
              .fontColor(Theme.PRIMARY)
              .backgroundColor(Theme.PRIMARY_LIGHT)
              .padding({ left: 8, right: 8, top: 3, bottom: 3 })
              .borderRadius(10)
            Blank()
            if (this.continueDevice.length > 0) {
              Text(this.continueDevice)
                .fontSize(Theme.FS_TINY)
                .fontColor(Theme.SUCCESS)
            }
          }
          .width('100%')
          .margin({ bottom: Theme.SP_SM })

          Text(this.currentSession().title)
            .fontSize(Theme.FS_H2)
            .fontWeight(FontWeight.Bold)
            .fontColor(Theme.TEXT)
            .width('100%')
            .textAlign(TextAlign.Start)

          Row() {
            Text('笔记 ' + this.currentSession().noteCount() + ' 条')
              .fontSize(Theme.FS_SMALL)
              .fontColor(Theme.TEXT_SECONDARY)
            Text(' · ')
              .fontSize(Theme.FS_SMALL)
              .fontColor(Theme.TEXT_HINT)
            Text('存疑 ' + this.currentSession().doubtCount() + ' 条')
              .fontSize(Theme.FS_SMALL)
              .fontColor(Theme.WARNING)
          }
          .width('100%')
          .margin({ top: Theme.SP_SM })
        }
        .width('100%')
        .padding(Theme.SP_LG)
        .backgroundColor(Theme.CARD)
        .borderRadius(12)
        .margin({ bottom: Theme.SP_MD })

        // 接力方向（当前 -> 目标）
        Row() {
          Column() {
            Text(DeviceTypeService.categorySymbol(this.effective()))
              .fontSize(28)
              .fontColor(Theme.PRIMARY)
            Text(DeviceTypeService.categoryLabel(this.effective()))
              .fontSize(Theme.FS_SMALL)
              .fontColor(Theme.TEXT)
              .margin({ top: 4 })
          }
          .layoutWeight(1)

          Text('→')
            .fontSize(24)
            .fontColor(Theme.TEXT_HINT)

          Column() {
            Text(DeviceTypeService.categorySymbol(this.target))
              .fontSize(28)
              .fontColor(Theme.ACCENT)
            Text(DeviceTypeService.categoryLabel(this.target))
              .fontSize(Theme.FS_SMALL)
              .fontColor(Theme.TEXT)
              .margin({ top: 4 })
          }
          .layoutWeight(1)
        }
        .width('100%')
        .padding({ top: Theme.SP_MD, bottom: Theme.SP_MD })
        .backgroundColor(Theme.CARD)
        .borderRadius(12)
        .margin({ bottom: Theme.SP_MD })

        // 目标设备
        Text('接力到')
          .fontSize(Theme.FS_SMALL)
          .fontColor(Theme.TEXT_SECONDARY)
          .width('100%')
          .margin({ bottom: Theme.SP_SM })
        Row() {
          this.targetButton('手机', DeviceCategory.PHONE)
          Blank().width(6)
          this.targetButton('平板', DeviceCategory.TABLET)
          Blank().width(6)
          this.targetButton('电脑', DeviceCategory.PC)
        }
        .width('100%')
        .margin({ bottom: Theme.SP_MD })

        Button('发起接力')
          .width('100%')
          .height(44)
          .fontSize(Theme.FS_BODY)
          .backgroundColor(Theme.ACCENT)
          .onClick(() => { this.startRelay(); })
          .margin({ bottom: Theme.SP_SM })

        Button('接收接力')
          .width('100%')
          .height(44)
          .fontSize(Theme.FS_BODY)
          .backgroundColor(Theme.PRIMARY)
          .onClick(() => { this.receiveRelay(); })
          .margin({ bottom: Theme.SP_SM })

        // 状态反馈（有内容才显示，避免空占位）
        if (this.continueDevice.length > 0 || this.relayStatus.length > 0 || this.packageInfo.length > 0) {
          Column() {
            if (this.continueDevice.length > 0) {
              Text(this.continueDevice)
                .fontSize(Theme.FS_SMALL)
                .fontColor(Theme.SUCCESS)
                .width('100%')
            }
            if (this.relayStatus.length > 0) {
              Text(this.relayStatus)
                .fontSize(Theme.FS_SMALL)
                .fontColor(Theme.ACCENT)
                .width('100%')
                .margin({ top: 2 })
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
          .borderRadius(8)
          .margin({ bottom: Theme.SP_LG })
        }

        // 接力记录
        if (this.logs.length > 0) {
          Text('接力记录')
            .fontSize(Theme.FS_BODY)
            .fontWeight(FontWeight.Medium)
            .fontColor(Theme.TEXT)
            .width('100%')
            .margin({ bottom: Theme.SP_SM })
          ForEach(this.logs, (item: RelayLogItem, index: number) => {
            Row() {
              Text(item.mode)
                .fontSize(Theme.FS_TINY)
                .fontColor(Color.White)
                .backgroundColor(item.mode === '接收接力' ? Theme.PRIMARY : Theme.ACCENT)
                .padding({ left: 6, right: 6, top: 1, bottom: 1 })
                .borderRadius(6)
              Text(`${item.from} → ${item.to} · ${item.noteCount} 条 · ${item.byteSize}B`)
                .fontSize(Theme.FS_SMALL)
                .fontColor(Theme.TEXT_SECONDARY)
                .layoutWeight(1)
                .margin({ left: 8 })
              Text(item.time)
                .fontSize(Theme.FS_TINY)
                .fontColor(Theme.TEXT_HINT)
            }
            .width('100%')
            .padding({ top: 6, bottom: 6 })
          }, (item: RelayLogItem, index: number) => item.time + '_' + index.toString())
        }

        Row() {
          Text('下一步：生成复习卡')
            .fontSize(Theme.FS_SMALL)
            .fontColor(Theme.PRIMARY)
            .onClick(() => { if (this.onGoReview) { this.onGoReview(); } })
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .margin({ top: Theme.SP_LG })
      }
      .width('100%')
      .padding(Theme.SP_LG)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Theme.BG)
  }

  @Builder
  targetButton(label: string, value: DeviceCategory) {
    Button(label)
      .fontSize(Theme.FS_SMALL)
      .layoutWeight(1)
      .height(38)
      .backgroundColor(this.target === value ? Theme.PRIMARY : Theme.CARD)
      .fontColor(this.target === value ? Color.White : Theme.TEXT_SECONDARY)
      .border({ width: 1, color: this.target === value ? Theme.PRIMARY : Theme.DIVIDER })
      .onClick(() => { this.target = value; })
  }
}
