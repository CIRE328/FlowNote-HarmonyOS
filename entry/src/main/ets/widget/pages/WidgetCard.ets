// WidgetCard.ets
// 元服务桌面卡片：展示待复习数量，点击直接进入应用。
// 数据由 EntryFormAbility 通过 formBindingData 注入（reviewCount）。

@Entry
@Component
struct WidgetCard {
  // 由 FormExtensionAbility 注入的待复习数量
  @LocalStorageProp('reviewCount') reviewCount: string = '0';

  build() {
    FormLink({ action: 'router', abilityName: 'EntryAbility' }) {
      Column() {
        Row() {
          Text('FlowNote')
            .fontSize(14)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
          Blank()
          Text('复习')
            .fontSize(10)
            .fontColor('#BBDEFB')
        }
        .width('100%')

        Blank()

        Column() {
          Text(this.reviewCount)
            .fontSize(34)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
          Text('张待复习')
            .fontSize(11)
            .fontColor('#BBDEFB')
            .margin({ top: 2 })
        }
        .alignItems(HorizontalAlign.Start)

        Blank()

        Text('点击继续学习 →')
          .fontSize(10)
          .fontColor('#90CAF9')
          .width('100%')
      }
      .width('100%')
      .height('100%')
      .padding(12)
      .backgroundColor('#0D47A1')
      .borderRadius(16)
    }
  }
}
