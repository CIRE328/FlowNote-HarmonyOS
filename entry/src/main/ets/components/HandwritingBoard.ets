// HandwritingBoard.ets
// 手写批注画板：手指/手写笔绘制，保存为 PNG 存入应用沙箱并生成笔记。
// 对应赛题"触控手写"的移动端优势；保存的图片会作为一条手写笔记进入采集流。

import { Theme } from './Theme';
import { fileIo } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { promptAction } from '@kit.ArkUI';

@Component
export struct HandwritingBoard {
  onSave?: (uri: string) => void;
  onCancel?: () => void;
  // 全屏内容覆盖层需自行避开状态栏与底部手势条
  @StorageLink('flownote_avoid_top_px') avoidTopPx: number = 0;
  @StorageLink('flownote_avoid_bottom_px') avoidBottomPx: number = 0;

  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  private drawing: boolean = false;

  @State hasInk: boolean = false;
  @State saving: boolean = false;

  private setupPen(): void {
    this.ctx.lineWidth = 3;
    this.ctx.strokeStyle = '#212121';
    this.ctx.lineCap = 'round';
    this.ctx.lineJoin = 'round';
  }

  private clearAll(): void {
    this.ctx.clearRect(0, 0, 10000, 10000);
    this.hasInk = false;
  }

  private handleTouch(event: TouchEvent): void {
    if (event.touches.length === 0) {
      return;
    }
    const x: number = event.touches[0].x;
    const y: number = event.touches[0].y;
    if (event.type === TouchType.Down) {
      this.ctx.beginPath();
      this.ctx.moveTo(x, y);
      this.drawing = true;
      this.hasInk = true;
    } else if (event.type === TouchType.Move && this.drawing) {
      this.ctx.lineTo(x, y);
      this.ctx.stroke();
    } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      this.drawing = false;
    }
  }

  // 导出为 PNG 文件，返回可被 Image 组件使用的 uri
  private async save(): Promise<void> {
    if (!this.hasInk) {
      promptAction.showToast({ message: '还没有书写内容', duration: 1600 });
      return;
    }
    this.saving = true;
    try {
      const dataUrl: string = this.ctx.toDataURL('image/png');
      const commaIndex: number = dataUrl.indexOf(',');
      const base64: string = commaIndex >= 0 ? dataUrl.substring(commaIndex + 1) : dataUrl;
      const helper = new util.Base64Helper();
      const bytes: Uint8Array = helper.decodeSync(base64);
      const buffer: ArrayBuffer = bytes.buffer.slice(
        bytes.byteOffset, bytes.byteOffset + bytes.byteLength
      );

      const context = getContext(this) as common.UIAbilityContext;
      const path: string = context.filesDir + '/handwriting_' + Date.now().toString() + '.png';
      const file = fileIo.openSync(path, fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE);
      fileIo.writeSync(file.fd, buffer);
      fileIo.closeSync(file);

      if (this.onSave) {
        this.onSave('file://' + path);
      }
    } catch (error) {
      const e = error as BusinessError;
      promptAction.showToast({ message: '保存失败：' + e.message, duration: 2200 });
    }
    this.saving = false;
  }

  build() {
    Column() {
      // 顶部操作栏
      Row() {
        Text('手写批注')
          .fontSize(Theme.FS_H2)
          .fontWeight(FontWeight.Bold)
          .fontColor(Theme.TEXT)
        Blank()
        Text('清除')
          .fontSize(Theme.FS_SMALL)
          .fontColor(Theme.WARNING)
          .padding({ left: 8, right: 8, top: 4, bottom: 4 })
          .onClick(() => this.clearAll())
        Text('取消')
          .fontSize(Theme.FS_SMALL)
          .fontColor(Theme.TEXT_SECONDARY)
          .padding({ left: 8, right: 8, top: 4, bottom: 4 })
          .onClick(() => { if (this.onCancel) { this.onCancel(); } })
      }
      .width('100%')
      .margin({ bottom: Theme.SP_SM })

      // 画布
      Canvas(this.ctx)
        .width('100%')
        .layoutWeight(1)
        .backgroundColor(Color.White)
        .borderRadius(Theme.RADIUS_MD)
        .onReady(() => { this.setupPen(); })
        .onTouch((event: TouchEvent) => { this.handleTouch(event); })

      Button(this.saving ? '保存中…' : '保存为笔记')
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
    .width('100%')
    .height('100%')
    .padding({
      left: Theme.SP_LG,
      right: Theme.SP_LG,
      top: px2vp(this.avoidTopPx) + Theme.SP_LG,
      bottom: px2vp(this.avoidBottomPx) + Theme.SP_LG
    })
    .backgroundColor(Theme.BG)
  }
}
