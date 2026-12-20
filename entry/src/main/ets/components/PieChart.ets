// PieChart.ets
// Canvas 自绘饼图：零第三方依赖，与工程「零资源依赖」风格一致。
// 使用 CanvasRenderingContext2D.arc() 逐扇区绘制，支持点击查看该扇区来源。
// 【浅色主题】扇区使用品牌色系，背景与文字保持浅色/深色可读对比。

import { t } from '../model/I18nService';
import { Theme } from './Theme';
import { ProfileSlice } from '../model/LearnerProfile';
import { hostAbilityContext } from './SafeUi';

const CHART_SIZE: number = 240;
const RADIUS: number = 96;
const INNER_RADIUS: number = 48;
const CENTER: number = CHART_SIZE / 2;
const SLICE_COLORS: string[] = [
  '#4C8DFF', '#0AA396', '#ED6F21', '#7C4DFF', '#E84026', '#47B85C', '#8A94A6'
];
// Canvas 无法直接解析资源引用，绘制时从资源管理器解析当前主题的卡片底色
const RING_FALLBACK: string = '#FFFFFF';

@Component
export struct PieChart {
  @StorageProp('flownote_lang') language: string = 'zh-CN';
  @StorageProp('flownote_theme_mode') @Watch('onThemeModeChange') themeMode: string = 'system';
  @Prop @Watch('onSlicesChange') slices: ProfileSlice[] = [];
  @Prop centerLabel: string = '';
  @Prop @Watch('onRefreshChange') refreshKey: number = 0;
  onSliceTap?: (index: number) => void;

  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  private ready: boolean = false;

  private totalCount(): number {
    let total: number = 0;
    for (const s of this.slices) {
      total += s.count;
    }
    return total;
  }

  private colorAt(index: number): string {
    return SLICE_COLORS[index % SLICE_COLORS.length];
  }

  // 环形留白与扇区分隔线跟随主题卡片底色，避免深色模式下白底白字
  private ringColor(): string {
    try {
      const ctx = hostAbilityContext(this.getUIContext());
      if (ctx === null) {
        return RING_FALLBACK;
      }
      const argb: number = ctx.resourceManager.getColorSync($r('app.color.card').id);
      const rgb: number = argb & 0xFFFFFF;
      let hex: string = rgb.toString(16);
      while (hex.length < 6) {
        hex = '0' + hex;
      }
      return '#' + hex;
    } catch (error) {
      return RING_FALLBACK;
    }
  }

  // 切换维度 / 刷新画像时重绘（Canvas 不会随 @Prop 自动重画）
  onSlicesChange(): void {
    this.draw();
  }

  onRefreshChange(): void {
    this.draw();
  }

  // 外观模式切换后重新解析卡片底色并重绘分隔线/留白
  onThemeModeChange(): void {
    this.draw();
  }

  private draw(): void {
    if (!this.ready) {
      return;
    }
    this.ctx.clearRect(0, 0, CHART_SIZE, CHART_SIZE);
    const total: number = this.totalCount();
    if (total <= 0) {
      return;
    }
    const ring: string = this.ringColor();
    let start: number = -Math.PI / 2;
    for (let i = 0; i < this.slices.length; i++) {
      const sweep: number = (this.slices[i].count / total) * Math.PI * 2;
      const end: number = start + sweep;
      this.ctx.beginPath();
      this.ctx.moveTo(CENTER, CENTER);
      this.ctx.arc(CENTER, CENTER, RADIUS, start, end);
      this.ctx.closePath();
      this.ctx.fillStyle = this.colorAt(i);
      this.ctx.fill();
      // 扇区间留 1px 描边，提升可读性
      this.ctx.strokeStyle = ring;
      this.ctx.lineWidth = 1;
      this.ctx.stroke();
      start = end;
    }
    // 中心留白，形成环形，便于放置总量文字
    this.ctx.beginPath();
    this.ctx.arc(CENTER, CENTER, INNER_RADIUS, 0, Math.PI * 2);
    this.ctx.closePath();
    this.ctx.fillStyle = ring;
    this.ctx.fill();
  }

  // 点击命中检测：把坐标转成「自 12 点方向顺时针」的角度，判断落在哪个扇区
  private hitIndex(x: number, y: number): number {
    const dx: number = x - CENTER;
    const dy: number = y - CENTER;
    const distance: number = Math.sqrt(dx * dx + dy * dy);
    if (distance > RADIUS || distance < INNER_RADIUS) {
      return -1;
    }
    let angle: number = Math.atan2(dy, dx) + Math.PI / 2;
    if (angle < 0) {
      angle += Math.PI * 2;
    }
    const total: number = this.totalCount();
    if (total <= 0) {
      return -1;
    }
    let acc: number = 0;
    for (let i = 0; i < this.slices.length; i++) {
      acc += (this.slices[i].count / total) * Math.PI * 2;
      if (angle <= acc) {
        return i;
      }
    }
    return -1;
  }

  build() {
    Column() {
      Stack({ alignContent: Alignment.Center }) {
        Canvas(this.ctx)
          .width(CHART_SIZE)
          .height(CHART_SIZE)
          .onReady(() => {
            this.ready = true;
            this.draw();
          })
          .onClick((event: ClickEvent) => {
            const idx: number = this.hitIndex(event.x, event.y);
            if (idx >= 0 && this.onSliceTap) {
              this.onSliceTap(idx);
            }
          })
        Column() {
          Text(this.centerLabel)
            .fontSize(Theme.FS_SMALL)
            .fontWeight(FontWeight.Bold)
            .fontColor(Theme.TEXT)
            .textAlign(TextAlign.Center)
          Text(t("条记录"))
            .fontSize(Theme.FS_TINY)
            .fontColor(Theme.TEXT_HINT)
            .margin({ top: 2 })
        }
      }
      .width(CHART_SIZE)
      .height(CHART_SIZE)

      // 图例：色块 + 名称 + 占比
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(this.slices, (slice: ProfileSlice, index: number) => {
          Row() {
            Row()
              .width(10)
              .height(10)
              .backgroundColor(this.colorAt(index))
              .borderRadius(2)
            Text(slice.label)
              .fontSize(Theme.FS_TINY)
              .fontColor(Theme.TEXT_SECONDARY)
              .margin({ left: 4 })
            Text(Math.round(slice.ratio * 100).toString() + '%')
              .fontSize(Theme.FS_TINY)
              .fontColor(Theme.TEXT_HINT)
              .margin({ left: 4 })
          }
          .padding({ left: 6, right: 6, top: 4, bottom: 4 })
          .margin({ right: 8, bottom: 6 })
          .onClick(() => {
            if (this.onSliceTap) {
              this.onSliceTap(index);
            }
          })
        }, (slice: ProfileSlice, index: number) => slice.label + '_' + index.toString())
      }
      .width('100%')
      .margin({ top: Theme.SP_MD })
    }
    .opacity(this.language.length >= 0 ? 1 : 1)
    .width('100%')
    .alignItems(HorizontalAlign.Center)
  }
}
