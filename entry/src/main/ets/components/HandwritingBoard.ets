// HandwritingBoard.ets
// 手写批注画板：手指/手写笔绘制，支持多颜色画笔与橡皮擦，
// 保存为 PNG 存入应用沙箱并生成笔记。
// 对应赛题"触控手写"的移动端优势；保存的图片会作为一条手写笔记进入采集流。

import { t } from '../model/I18nService';
import { Theme } from './Theme';
import { fileIo } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { showToast, hostAbilityContext } from './SafeUi';


@Component
export struct HandwritingBoard {
  @StorageProp('flownote_lang') language: string = 'zh-CN';
  onSave?: (uri: string) => void;
  onCancel?: () => void;
  // 全屏内容覆盖层需自行避开状态栏与底部手势条
  @StorageLink('flownote_avoid_top_px') avoidTopPx: number = 0;
  @StorageLink('flownote_avoid_bottom_px') avoidBottomPx: number = 0;

  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  private destroyed: boolean = false;
  private drawing: boolean = false;
  private activeTouchId: number = -1;
  private lastX: number = 0;
  private lastY: number = 0;
  private penColors: string[] = ['#212121', '#E53935', '#1E88E5', '#43A047', '#FB8C00'];

  @State hasInk: boolean = false;
  @State saving: boolean = false;
  @State penColor: string = '#212121';
  @State eraserOn: boolean = false;

  aboutToDisappear(): void {
    this.destroyed = true;
  }

  private applyPenStyle(): void {
    this.ctx.lineCap = 'round';
    this.ctx.lineJoin = 'round';
    if (this.eraserOn) {
      // 使用 destination-out 真正擦除像素；导出时再铺白底，避免擦除处变成透明
      this.ctx.globalCompositeOperation = 'destination-out';
      this.ctx.strokeStyle = '#000000';
      this.ctx.lineWidth = 20;
    } else {
      this.ctx.globalCompositeOperation = 'source-over';
      this.ctx.strokeStyle = this.penColor;
      this.ctx.lineWidth = 3;
    }
  }

  private selectPen(color: string): void {
    this.penColor = color;
    this.eraserOn = false;
    this.applyPenStyle();
  }

  private toggleEraser(): void {
    this.eraserOn = !this.eraserOn;
    this.applyPenStyle();
  }

  private clearAll(): void {
    this.ctx.clearRect(0, 0, 10000, 10000);
    this.hasInk = false;
  }

  private confirmClear(): void {
    if (!this.hasInk) {
      return;
    }
    this.getUIContext().showAlertDialog({
      title: t("清除画板"),
      message: t("将清除当前全部手写内容，确定清除吗？"),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: t("取消"),
        action: () => {}
      },
      secondaryButton: {
        value: t("清除"),
        fontColor: Theme.DANGER,
        action: () => { this.clearAll(); }
      }
    });
  }

  private findTouch(list: TouchObject[], id: number): TouchObject | null {
    for (const touch of list) {
      if (touch.id === id) {
        return touch;
      }
    }
    return null;
  }

  private handleTouch(event: TouchEvent): void {
    if (event.type === TouchType.Down) {
      if (event.changedTouches.length === 0) {
        return;
      }
      const touch: TouchObject = event.changedTouches[0];
      this.activeTouchId = touch.id;
      this.lastX = touch.x;
      this.lastY = touch.y;
      this.applyPenStyle();
      this.ctx.beginPath();
      this.ctx.moveTo(touch.x, touch.y);
      this.drawing = true;
      this.hasInk = true;
      return;
    }
    if (event.type === TouchType.Move) {
      if (!this.drawing || this.activeTouchId < 0) {
        return;
      }
      const touch: TouchObject | null = this.findTouch(event.touches, this.activeTouchId);
      if (touch === null) {
        return;
      }
      // 每次只描上一位置到当前位置的新线段，避免重复描整条路径导致掉帧
      this.ctx.beginPath();
      this.ctx.moveTo(this.lastX, this.lastY);
      this.ctx.lineTo(touch.x, touch.y);
      this.ctx.stroke();
      this.lastX = touch.x;
      this.lastY = touch.y;
      return;
    }
    if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      if (this.activeTouchId < 0 || this.findTouch(event.changedTouches, this.activeTouchId) !== null) {
        this.drawing = false;
        this.activeTouchId = -1;
      }
    }
  }

  // 导出为 PNG 文件，返回可被 Image 组件使用的 uri
  private async save(): Promise<void> {
    if (this.saving) {
      return;
    }
    if (!this.hasInk) {
      showToast(this.getUIContext(), { message: t("还没有书写内容"), duration: 1600 });
      return;
    }
    this.saving = true;
    let path: string = '';
    try {
      // 导出前在底层铺白色背景，避免 PNG 透明背景在深色卡片上显示异常；
      // 先用 getImageData 备份在屏像素，导出后无论成功失败都还原，避免永久改写画板
      const canvasWidth: number = this.ctx.width;
      const canvasHeight: number = this.ctx.height;
      if (canvasWidth <= 0 || canvasHeight <= 0) {
        showToast(this.getUIContext(), { message: t("画布尚未就绪，请重试"), duration: 1800 });
        return;
      }
      const snapshot: ImageData = this.ctx.getImageData(0, 0, canvasWidth, canvasHeight);
      let dataUrl: string = '';
      try {
        this.ctx.save();
        this.ctx.globalCompositeOperation = 'destination-over';
        this.ctx.fillStyle = '#FFFFFF';
        this.ctx.fillRect(0, 0, canvasWidth, canvasHeight);
        dataUrl = this.ctx.toDataURL('image/png');
      } finally {
        this.ctx.restore();
        this.ctx.putImageData(snapshot, 0, 0);
      }
      const commaIndex: number = dataUrl.indexOf(',');
      const base64: string = commaIndex >= 0 ? dataUrl.substring(commaIndex + 1) : dataUrl;
      const helper = new util.Base64Helper();
      const bytes: Uint8Array = helper.decodeSync(base64);
      const buffer: ArrayBuffer = bytes.buffer.slice(
        bytes.byteOffset, bytes.byteOffset + bytes.byteLength
      );

      const context = hostAbilityContext(this.getUIContext());
      if (context === null) {
        showToast(this.getUIContext(), { message: t("页面上下文不可用，请重试"), duration: 2200 });
        return;
      }
      path = context.filesDir + '/handwriting_' + Date.now().toString() + '_' +
        Math.floor(Math.random() * 100000).toString() + '.png';
      const file: fileIo.File = await fileIo.open(path, fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE);
      try {
        await fileIo.write(file.fd, buffer);
      } finally {
        try { await fileIo.close(file); } catch (closeError) { /* 忽略 */ }
      }

      if (this.destroyed) {
        try { await fileIo.unlink(path); } catch (cleanupError) { /* 忽略清理失败 */ }
        return;
      }

      if (this.onSave) {
        this.onSave('file://' + path);
      }
    } catch (error) {
      const e = error as BusinessError;
      if (path.length > 0) {
        try { await fileIo.unlink(path); } catch (cleanupError) { /* 忽略清理失败 */ }
      }
      if (!this.destroyed) {
        showToast(this.getUIContext(), { message: t("保存失败：") + e.message, duration: 2200 });
      }
    } finally {
      if (!this.destroyed) {
        this.saving = false;
      }
    }
  }

  build() {
    Column() {
      // 顶部操作栏
      Row() {
        Text(t("手写批注"))
          .fontSize(Theme.FS_H2)
          .fontWeight(FontWeight.Bold)
          .fontColor(Theme.TEXT)
        Blank()
        Button(t("清除"))
          .fontSize(Theme.FS_SMALL)
          .fontColor(Theme.WARNING)
          .backgroundColor(Theme.WARNING_LIGHT)
          .height(30).padding({ left: 10, right: 10 })
          .borderRadius(Theme.RADIUS_SM)
          .onClick(() => this.confirmClear())
        Button(t("取消"))
          .fontSize(Theme.FS_SMALL)
          .fontColor(Theme.TEXT_SECONDARY)
          .backgroundColor(Theme.CARD)
          .height(30).padding({ left: 10, right: 10 })
          .borderRadius(Theme.RADIUS_SM)
          .margin({ left: 8 })
          .onClick(() => { if (this.onCancel) { this.onCancel(); } })
      }
      .width('100%')
      .margin({ bottom: Theme.SP_SM })

      // 画笔颜色与橡皮擦工具栏
      Row() {
        Text(t("画笔"))
          .fontSize(Theme.FS_TINY)
          .fontColor(Theme.TEXT_SECONDARY)
          .margin({ right: 6 })
        ForEach(this.penColors, (color: string) => {
          Row()
            .width(24)
            .height(24)
            .backgroundColor(color)
            .borderRadius(Theme.RADIUS_MD)
            .border({
              width: this.penColor === color && !this.eraserOn ? 2 : 1,
              color: this.penColor === color && !this.eraserOn ? Theme.PRIMARY : Theme.DIVIDER
            })
            .margin({ right: 8 })
            .onClick(() => { this.selectPen(color); })
        }, (color: string) => color)
        Blank()
        Button(t("橡皮"))
          .fontSize(Theme.FS_TINY)
          .fontColor(this.eraserOn ? Theme.WARNING : Theme.TEXT_SECONDARY)
          .fontWeight(this.eraserOn ? FontWeight.Medium : FontWeight.Normal)
          .height(30)
          .padding({ left: 12, right: 12 })
          .backgroundColor(this.eraserOn ? Theme.WARNING_LIGHT : Theme.CARD)
          .borderRadius(Theme.RADIUS_SM)
          .onClick(() => { this.toggleEraser(); })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .margin({ bottom: Theme.SP_SM })

      // 画布
      Canvas(this.ctx)
        .width('100%')
        .layoutWeight(1)
        .backgroundColor(Color.White)
        .borderRadius(Theme.RADIUS_MD)
        .onReady(() => { this.applyPenStyle(); })
        .onTouch((event: TouchEvent) => { this.handleTouch(event); })

      Button(this.saving ? t("保存中…") : t("保存为笔记"))
        .width('100%')
        .height(46)
        .fontSize(Theme.FS_BODY)
        .fontWeight(FontWeight.Medium)
        .fontColor(Theme.ON_PRIMARY)
        .backgroundColor(Theme.PRIMARY)
        .borderRadius(Theme.RADIUS_MD)
        .enabled(!this.saving)
        .onClick(() => { this.save(); })
        .margin({ top: Theme.SP_MD })
    }
    .enabled(!this.saving)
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
