// WidgetCard.ets
// 元服务桌面卡片：展示待复习数量，点击直接进入应用。
// 数据由 EntryFormAbility 通过 formBindingData 注入（reviewCount）。

import { Theme } from '../../components/Theme';

const widgetStorage: LocalStorage = new LocalStorage();

@Entry(widgetStorage)
@Component
struct WidgetCard {
  // 由 FormExtensionAbility 注入的待复习数量与界面语言
  @LocalStorageProp('reviewCount') reviewCount: string = '0';
  @LocalStorageProp('lang') lang: string = 'zh-CN';

  private tr(zh: string, en: string): string {
    return this.lang === 'en-US' ? en : zh;
  }

  build() {
    FormLink({ action: 'router', abilityName: 'EntryAbility' }) {
      Column() {
        Row() {
          Text('FlowNote')
            .fontSize(14)
            .fontWeight(FontWeight.Bold)
            .fontColor(Theme.ON_PRIMARY)
          Blank()
          Text(this.tr('复习', 'Review'))
            .fontSize(10)
            .fontColor(Theme.ON_PRIMARY)
            .opacity(0.82)
        }
        .width('100%')

        Blank()

        Column() {
          Text(this.reviewCount)
            .fontSize(34)
            .fontWeight(FontWeight.Bold)
            .fontColor(Theme.ON_PRIMARY)
          Text(this.tr('张待复习', 'due'))
            .fontSize(11)
            .fontColor(Theme.ON_PRIMARY)
            .opacity(0.82)
            .margin({ top: 2 })
        }
        .alignItems(HorizontalAlign.Start)

        Blank()

        Text(this.tr('点击继续学习 →', 'Tap to continue →'))
          .fontSize(10)
          .fontColor(Theme.ON_PRIMARY)
          .opacity(0.7)
          .width('100%')
      }
      .width('100%')
      .height('100%')
      .padding(12)
      .backgroundColor(Theme.PRIMARY)
      .borderRadius(Theme.RADIUS_LG)
    }
  }
}
