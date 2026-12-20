// CameraCapturePanel.ets
// 拍照识别取景面板：先显示实时相机预览，用户点击「确定拍照」后再真正拍照并返回 URI。
// 真机走标准 JPEG 拍照；模拟器虚拟相机无 JPEG 规格时由 DeviceService 自动降级抓取预览帧。

import { t } from '../model/I18nService';
import { Theme } from './Theme';
import { CaptureResult, DeviceService } from '../model/DeviceService';
import { showToast, hostAbilityContext } from './SafeUi';

@Component
export struct CameraCapturePanel {
  @StorageProp('flownote_lang') language: string = 'zh-CN';
  onCapture: (result: CaptureResult) => void = () => {};
  onCancel: () => void = () => {};
  // 全屏内容覆盖层需自行避开状态栏与底部手势条
  @StorageLink('flownote_avoid_top_px') avoidTopPx: number = 0;
  @StorageLink('flownote_avoid_bottom_px') avoidBottomPx: number = 0;

  @State previewReady: boolean = false;
  @State errorText: string = '';
  @State capturing: boolean = false;
  private xController: XComponentController = new XComponentController();
  private disposed: boolean = false;
  // 本面板持有的预览会话代次，异步关闭时只关闭自己的会话，避免误关新打开的预览
  private ownerToken: number = -1;

  aboutToAppear(): void {
    this.disposed = false;
  }

  aboutToDisappear(): void {
    this.disposed = true;
    this.closeOwnedPreview();
  }

  private async closeOwnedPreview(): Promise<void> {
    const token: number = this.ownerToken;
    this.ownerToken = -1;
    if (token >= 0) {
      await DeviceService.closeCameraPreviewIfToken(token);
    }
  }

  private async startPreview(): Promise<void> {
    this.errorText = '';
    this.previewReady = false;
    const surfaceId: string = this.xController.getXComponentSurfaceId();
    if (surfaceId.length === 0) {
      this.errorText = t("相机预览初始化失败");
      return;
    }
    const context = hostAbilityContext(this.getUIContext());
    if (context === null) {
      this.errorText = t("相机预览初始化失败");
      return;
    }
    const res = await DeviceService.startCameraPreview(context, surfaceId);
    if (this.disposed) {
      // 初始化完成前页面已关闭，立即释放本次成功启动的相机资源（不误关后续新会话）
      if (res.success && res.token !== undefined) {
        await DeviceService.closeCameraPreviewIfToken(res.token);
      }
      return;
    }
    if (!res.success) {
      this.errorText = res.message;
      return;
    }
    this.ownerToken = res.token !== undefined ? res.token : DeviceService.currentPreviewToken();
    this.previewReady = true;
  }

  private async confirmCapture(): Promise<void> {
    if (!this.previewReady || this.capturing) {
      return;
    }
    this.capturing = true;
    const context = hostAbilityContext(this.getUIContext());
    if (context === null) {
      this.capturing = false;
      showToast(this.getUIContext(), { message: t("页面上下文不可用，请重试"), duration: 2200 });
      return;
    }
    const result: CaptureResult = await DeviceService.captureCameraPreview(context);
    this.capturing = false;
    if (this.disposed) {
      await this.closeOwnedPreview();
      return;
    }
    if (!result.success) {
      showToast(this.getUIContext(), { message: result.message, duration: 2200 });
      return;
    }
    await this.closeOwnedPreview();
    this.previewReady = false;
    this.onCapture(result);
  }

  private async cancel(): Promise<void> {
    await this.closeOwnedPreview();
    this.onCancel();
  }

  build() {
    Column() {
      // 顶部操作栏
      Row() {
        Text(t("拍照识别"))
          .fontSize(Theme.FS_H2)
          .fontWeight(FontWeight.Bold)
          .fontColor(Theme.TEXT)
        Blank()
        Text(t("取消"))
          .fontSize(Theme.FS_SMALL)
          .fontColor(Theme.TEXT_SECONDARY)
          .padding({ left: 8, right: 8, top: 4, bottom: 4 })
          .onClick(() => { this.cancel(); })
      }
      .width('100%')
      .margin({ bottom: Theme.SP_SM })

      // 实时预览取景框
      Stack({ alignContent: Alignment.Center }) {
        XComponent({
          id: 'cameraPreview',
          type: XComponentType.SURFACE,
          controller: this.xController
        })
          .width('100%')
          .height('100%')
          .onLoad(() => { this.startPreview(); })

        if (!this.previewReady) {
          Column() {
            if (this.errorText.length > 0) {
              Text(this.errorText)
                .fontSize(Theme.FS_SMALL)
                .fontColor(Color.White)
                .textAlign(TextAlign.Center)
                .padding(Theme.SP_MD)
            } else {
              LoadingProgress()
                .width(32)
                .height(32)
                .color(Color.White)
              Text(t("正在打开相机…"))
                .fontSize(Theme.FS_SMALL)
                .fontColor(Color.White)
                .margin({ top: Theme.SP_SM })
            }
          }
          .width('100%')
          .height('100%')
          .justifyContent(FlexAlign.Center)
        }
      }
      .width('100%')
      .layoutWeight(1)
      .backgroundColor(Color.Black)
      .borderRadius(Theme.RADIUS_MD)
      .clip(true)

      Button(this.capturing ? t("拍照中…") : t("确定拍照"))
        .width('100%')
        .height(46)
        .fontSize(Theme.FS_BODY)
        .fontWeight(FontWeight.Medium)
        .fontColor(Theme.ON_PRIMARY)
        .backgroundColor(this.previewReady && !this.capturing ? Theme.PRIMARY : Theme.TEXT_HINT)
        .borderRadius(Theme.RADIUS_MD)
        .enabled(this.previewReady && !this.capturing)
        .onClick(() => { this.confirmCapture(); })
        .margin({ top: Theme.SP_MD })
    }
    .opacity(this.language.length >= 0 ? 1 : 1)
    .width('100%')
    .height('100%')
    .padding({
      left: Theme.SP_LG,
      right: Theme.SP_LG,
      top: this.getUIContext().px2vp(this.avoidTopPx) + Theme.SP_LG,
      bottom: this.getUIContext().px2vp(this.avoidBottomPx) + Theme.SP_LG
    })
    .backgroundColor(Theme.BG)
  }
}
