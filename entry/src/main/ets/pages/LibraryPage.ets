// LibraryPage.ets
// 第 6 个 Tab「资料」：把需求 2（资料整理）、需求 3（定期目标与计划）、
// 需求 6（外文资料中文摘要/术语对照）集中在一个界面，用顶部子切换组织。
//
// 【数据诚实】所有云端输出由子组件标注来源与降级状态；
//   本页只负责导航与说明，不产生任何 AI 内容。

import { Theme } from '../components/Theme';
import { SectionTitle } from '../components/CommonComponents';
import { MaterialPanel } from '../components/MaterialPanel';
import { GoalPanel } from '../components/GoalPanel';

@Component
export struct LibraryPage {
  @State libTab: number = 0;

  build() {
    Scroll() {
      Column() {
        SectionTitle({
          title: '资料与目标',
          subtitle: '上传资料 · 按画像整理 · 设定周期目标并生成计划'
        })

        Row() {
          this.tabButton(0, '资料整理')
          Blank().width(8)
          this.tabButton(1, '目标与计划')
        }
        .width('100%')
        .margin({ bottom: Theme.SP_LG })

        if (this.libTab === 0) {
          MaterialPanel()
        } else {
          GoalPanel()
        }

        Text('说明：资料库支持粘贴纯文本，也支持从文件导入 PDF / Word / PPT / TXT / MD 并由端侧解析成文本落入资料库' +
          '（扫描件、图片内文字无法提取，不会假称已支持）。资料整理默认使用内置搜索（必应 RSS），也可自配检索端点。' +
          '课程视频与讲座音频可在采集页导入，云端大模型支持转写接口时可自动转写，不支持时会弹窗提示并暂不开放该功能。' +
          '外文资料的中文摘要与术语对照由云端大模型生成，仅供参考、未经事实核验。')
          .fontSize(Theme.FS_TINY)
          .fontColor(Theme.TEXT_HINT)
          .width('100%')
          .margin({ top: Theme.SP_LG, bottom: Theme.SP_XL })
      }
      .width('100%')
      .padding(Theme.SP_LG)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Theme.BG)
  }

  @Builder
  tabButton(index: number, label: string) {
    Text(label)
      .fontSize(Theme.FS_SMALL)
      .fontColor(this.libTab === index ? Color.White : Theme.PRIMARY)
      .backgroundColor(this.libTab === index ? Theme.PRIMARY : Theme.PRIMARY_LIGHT)
      .padding({ left: 14, right: 14, top: 8, bottom: 8 })
      .borderRadius(16)
      .layoutWeight(1)
      .textAlign(TextAlign.Center)
      .onClick(() => { this.libTab = index; })
  }
}
