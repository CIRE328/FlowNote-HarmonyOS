// LibraryPage.ets
// 第 6 个 Tab「资料」：资料整理 / 目标与计划 两个子视图。
// 说明性文字统一收进左上角菜单「功能说明」。

import { t } from '../model/I18nService';
import { Theme } from '../components/Theme';
import { MaterialPanel } from '../components/MaterialPanel';
import { GoalPanel } from '../components/GoalPanel';

@Component
export struct LibraryPage {
  @StorageProp('flownote_lang') language: string = 'zh-CN';
  @State libTab: number = 0;
  // 全屏沉浸式布局：页面内容需要避开悬浮顶栏与底部胶囊 Tab 栏
  @StorageLink('flownote_avoid_top_px') avoidTopPx: number = 0;
  @StorageLink('flownote_avoid_bottom_px') avoidBottomPx: number = 0;

  build() {
    Scroll() {
      Column() {
        // 原生风格分段切换
        Row() {
          this.tabButton(0, t("资料整理"), $r('sys.symbol.folder'))
          this.tabButton(1, t("目标与计划"), $r('sys.symbol.flag'))
        }
        .width('100%')
        .padding(4)
        .backgroundColor(Theme.CARD)
        .borderRadius(Theme.RADIUS_MD)
        .margin({ bottom: Theme.SP_MD })

        if (this.libTab === 0) {
          MaterialPanel()
        } else {
          GoalPanel()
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
  tabButton(index: number, label: string, icon: Resource) {
    Row() {
      SymbolGlyph(icon)
        .fontSize(16)
        .fontColor([this.libTab === index ? Theme.ON_PRIMARY : Theme.TEXT_SECONDARY])
      Text(label)
        .fontSize(Theme.FS_SMALL)
        .fontWeight(this.libTab === index ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(this.libTab === index ? Theme.ON_PRIMARY : Theme.TEXT_SECONDARY)
        .margin({ left: 6 })
    }
    .layoutWeight(1)
    .height(38)
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .backgroundColor(this.libTab === index ? Theme.PRIMARY : Color.Transparent)
    .borderRadius(Theme.RADIUS_SM)
    .animation({ duration: 220, curve: Curve.EaseOut })
    .onClick(() => { this.libTab = index; })
  }
}
