// DoubtPanel.ets
// 疑难点确认面板：展示「云端生成 / 端侧规则降级」的疑点建议，由用户逐条采纳或忽略。
//
// 【数据诚实】面板顶部明确标注来源与引用了哪些画像维度；
//   每条疑点都显示原文片段（quote），因为它已通过原文定位校验。
// 【完整闭环】采纳 → 笔记标记「待确认」+ 修正留痕 → 复习页生成错题卡；
//   忽略 → 反馈回流降低对应画像维度权重。

import { t } from '../model/I18nService';
import { Theme } from './Theme';
import { DoubtItem, DoubtResult } from '../model/DoubtDiscoveryService';
import { ProfileDim } from '../model/LearnerProfile';

@Component
export struct DoubtPanel {
  @StorageProp('flownote_lang') language: string = 'zh-CN';
  @Prop @Watch('onResultChange') result: DoubtResult = DoubtPanel.emptyResult();
  onDecide?: (item: DoubtItem, adopt: boolean) => void;
  onClose?: () => void;
  @State handledIds: string[] = [];

  // 父组件下发新一轮疑点结果时清空已处理记录，避免残留状态影响展示
  onResultChange(): void {
    this.handledIds = [];
  }

  static emptyResult(): DoubtResult {
    return {
      ok: false,
      items: [],
      source: '',
      citation: '',
      usedDimensions: [],
      degraded: false,
      error: ''
    };
  }

  private isHandled(id: string): boolean {
    return this.handledIds.indexOf(id) >= 0;
  }

  private markHandled(id: string): void {
    if (this.handledIds.indexOf(id) < 0) {
      const next: string[] = [];
      for (const item of this.handledIds) {
        next.push(item);
      }
      next.push(id);
      this.handledIds = next;
    }
  }

  private pendingCount(): number {
    let n: number = 0;
    for (const item of this.result.items) {
      if (!this.isHandled(item.id)) {
        n++;
      }
    }
    return n;
  }

  build() {
    Column() {
      // 标题栏
      Row() {
        Text(t("疑难点建议"))
          .fontSize(Theme.FS_H2)
          .fontWeight(FontWeight.Bold)
          .fontColor(Theme.TEXT)
          .layoutWeight(1)
        if (this.onClose) {
          Button(t("关闭"))
            .fontSize(Theme.FS_TINY)
            .fontColor(Theme.TEXT_SECONDARY)
            .backgroundColor(Theme.CARD)
            .height(28)
            .padding({ left: 10, right: 10 })
            .borderRadius(Theme.RADIUS_SM)
            .onClick(() => { if (this.onClose) { this.onClose(); } })
        }
      }
      .width('100%')
      .margin({ top: Theme.SP_MD, bottom: Theme.SP_SM })

      // 来源标注（数据诚实）
      Column() {
        Row() {
          Text(this.result.source.length > 0 ? this.result.source
            : (this.result.degraded ? t("端侧规则与学习统计") : t("云端生成 · AI 推断")))
            .fontSize(Theme.FS_TINY)
            .fontColor(this.result.degraded ? Theme.WARNING : Theme.PRIMARY)
            .fontWeight(FontWeight.Bold)
          Blank()
          Text(t("待处理 ") + this.pendingCount().toString() + t(" 条"))
            .fontSize(Theme.FS_TINY)
            .fontColor(Theme.TEXT_HINT)
        }
        .width('100%')
        Text(this.result.citation)
          .fontSize(Theme.FS_TINY)
          .fontColor(Theme.TEXT_SECONDARY)
          .width('100%')
          .margin({ top: 4 })
        if (this.result.error.length > 0) {
          Text(this.result.error)
            .fontSize(Theme.FS_TINY)
            .fontColor(this.result.degraded ? Theme.WARNING : Theme.DANGER)
            .width('100%')
            .margin({ top: 4 })
        }
      }
      .width('100%')
      .padding(Theme.SP_MD)
      .backgroundColor(this.result.degraded ? Theme.WARNING_LIGHT : Theme.PRIMARY_LIGHT)
      .borderRadius(Theme.RADIUS_MD)
      .margin({ bottom: Theme.SP_MD })

      if (this.result.items.length === 0) {
        Text(t("未发现可定位到原文的疑点。可稍后重试，或直接在笔记页手动标记。"))
          .fontSize(Theme.FS_SMALL)
          .fontColor(Theme.TEXT_SECONDARY)
          .width('100%')
          .margin({ top: Theme.SP_LG, bottom: Theme.SP_LG })
      }

      Scroll() {
        Column() {
          ForEach(this.result.items, (item: DoubtItem) => {
            if (!this.isHandled(item.id)) {
              Column() {
                // 原文片段：已通过原文定位校验
                Text('"' + item.quote + '"')
                  .fontSize(Theme.FS_BODY)
                  .fontColor(Theme.TEXT)
                  .fontWeight(FontWeight.Medium)
                  .width('100%')
                  .backgroundColor(Theme.ACCENT_LIGHT)
                  .padding(Theme.SP_SM)
                  .borderRadius(Theme.RADIUS_MD)

                Row() {
                  Text(t("依据维度：") + ProfileDim.label(item.dimension))
                    .fontSize(Theme.FS_TINY)
                    .fontColor(Theme.ACCENT)
                }
                .width('100%')
                .margin({ top: Theme.SP_SM })

                Text(item.reason)
                  .fontSize(Theme.FS_SMALL)
                  .fontColor(Theme.TEXT_SECONDARY)
                  .width('100%')
                  .margin({ top: 4 })

                Text(t("建议：") + item.suggestion)
                  .fontSize(Theme.FS_SMALL)
                  .fontColor(Theme.TEXT_SECONDARY)
                  .width('100%')
                  .margin({ top: 4 })

                Row() {
                  Button(t("忽略"))
                    .fontSize(Theme.FS_TINY)
                    .height(30)
                    .layoutWeight(1)
                    .backgroundColor(Theme.CARD)
                    .fontColor(Theme.TEXT_SECONDARY)
                    .border({ width: 1, color: Theme.DIVIDER })
                    .borderRadius(Theme.RADIUS_MD)
                    .onClick(() => {
                      this.markHandled(item.id);
                      if (this.onDecide) {
                        this.onDecide(item, false);
                      }
                    })
                  Blank().width(8)
                  Button(t("采纳 · 标记待确认"))
                    .fontSize(Theme.FS_TINY)
                    .height(30)
                    .layoutWeight(1)
                    .fontColor(Theme.ON_PRIMARY)
                    .backgroundColor(Theme.WARNING)
                    .borderRadius(Theme.RADIUS_MD)
                    .onClick(() => {
                      this.markHandled(item.id);
                      if (this.onDecide) {
                        this.onDecide(item, true);
                      }
                    })
                }
                .width('100%')
                .margin({ top: Theme.SP_MD })
              }
              .width('100%')
              .padding(Theme.SP_MD)
              .backgroundColor(Theme.CARD)
              .borderRadius(Theme.RADIUS_LG)
              .border({ width: 1, color: Theme.DIVIDER })
              .margin({ bottom: Theme.SP_MD })
            }
          }, (item: DoubtItem) => item.id)
        }
        .width('100%')
      }
      .layoutWeight(1)
      .width('100%')
    }
    .opacity(this.language.length >= 0 ? 1 : 1)
    .width('100%')
    .height('100%')
    .padding({ left: Theme.SP_LG, right: Theme.SP_LG, bottom: Theme.SP_LG })
    .backgroundColor(Theme.CARD)
  }
}
