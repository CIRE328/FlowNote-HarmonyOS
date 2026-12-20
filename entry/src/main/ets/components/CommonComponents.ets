// CommonComponents.ets
// 复用型 UI 组件：状态标签、笔记卡片。

import { Theme } from './Theme';
import { NoteItem, VerifyState, MediaType, NoteSource } from '../model/DataModels';

// 校验状态标签：已核对/已修正/待确认/未核对
@Component
export struct VerifyTag {
  @Prop state: VerifyState;

  build() {
    Text(this.label())
      .fontSize(Theme.FS_TINY)
      .fontColor(this.color())
      .backgroundColor(this.bg())
      .padding({ left: 8, right: 8, top: 2, bottom: 2 })
      .borderRadius(Theme.RADIUS_SM)
  }

  private label(): string {
    if (this.state === VerifyState.CONFIRMED) {
      return '已核对';
    }
    if (this.state === VerifyState.CORRECTED) {
      return '已修正';
    }
    if (this.state === VerifyState.DOUBT) {
      return '待确认';
    }
    return '未核对';
  }

  private color(): ResourceColor {
    if (this.state === VerifyState.CONFIRMED || this.state === VerifyState.CORRECTED) {
      return Theme.SUCCESS;
    }
    if (this.state === VerifyState.DOUBT) {
      return Theme.WARNING;
    }
    return Theme.TEXT_HINT;
  }

  private bg(): ResourceColor {
    if (this.state === VerifyState.CONFIRMED || this.state === VerifyState.CORRECTED) {
      return Theme.SUCCESS_LIGHT;
    }
    if (this.state === VerifyState.DOUBT) {
      return Theme.WARNING_LIGHT;
    }
    return Theme.BG;
  }
}

// 单个笔记卡片：展示正文、时间码、来源标注、置信度、术语标签、校验状态、修正历史
@Component
export struct NoteCard {
  // 使用 @ObjectLink 观察 NoteItem 的属性变化（确认/修正后原地更新状态能即时刷新）
  @ObjectLink note: NoteItem;
  @Prop index: number;
  @Prop inDb: boolean = false;         // 是否已进入「已确认记录数据库」
  @Prop sceneLabel: string = '课堂';   // 需求 4：课堂 / 课下
  onConfirm?: () => void;
  onCorrect?: () => void;
  onRevoke?: () => void;      // 撤销入库（用户可控）
  onOpenImage?: () => void;   // 点击图片查看大图
  onSpeak?: () => void;       // 朗读这条笔记（TTS）
  onDoubt?: () => void;       // 结合画像主动发现疑难点（云端生成）
  onDelete?: () => void;      // 删除这条笔记
  @State showHistory: boolean = false;

  // 已入库状态同时参考笔记自身状态（@ObjectLink 可响应确认/修正/撤销的即时变化）
  private isInDb(): boolean {
    return this.inDb || this.note.verify === VerifyState.CONFIRMED ||
      this.note.verify === VerifyState.CORRECTED;
  }

  build() {
    Column() {
      Row() {
        Text(`#${this.index + 1}  ${this.note.sourceLabel()}`)
          .fontSize(Theme.FS_TINY)
          .fontColor(Theme.PRIMARY)
          .fontWeight(FontWeight.Medium)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        Text(this.sceneLabel)
          .fontSize(Theme.FS_TINY)
          .fontColor(Theme.ACCENT)
          .backgroundColor(Theme.ACCENT_LIGHT)
          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
          .borderRadius(Theme.RADIUS_SM)
          .margin({ left: 6 })
        Text(this.note.timeText())
          .fontSize(Theme.FS_TINY)
          .fontColor(Theme.TEXT_HINT)
          .margin({ left: 6, right: 6 })
        VerifyTag({ state: this.note.verify })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .margin({ bottom: Theme.SP_SM })

      // 真实素材展示：图片缩略图（可点击查看）/ 语音朗读入口
      if (this.note.mediaType === MediaType.IMAGE && this.note.mediaUri.length > 0) {
        Stack({ alignContent: Alignment.BottomEnd }) {
          Image(this.note.mediaUri)
            .width('100%')
            .height(150)
            .objectFit(ImageFit.Cover)
            .borderRadius(Theme.RADIUS_MD)
          Text('点击查看')
            .fontSize(Theme.FS_TINY)
            .fontColor(Color.White)
            .backgroundColor(Theme.MASK)
            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
            .borderRadius(Theme.RADIUS_SM)
            .margin({ right: 6, bottom: 6 })
        }
        .width('100%')
        .borderRadius(Theme.RADIUS_MD)
        .onClick(() => { if (this.onOpenImage) { this.onOpenImage(); } })
        .margin({ bottom: Theme.SP_SM })
      }
      if (this.note.mediaType === MediaType.AUDIO && this.note.mediaUri.length > 0) {
        Row() {
          Text('音频')
            .fontSize(Theme.FS_TINY)
            .fontColor(Theme.ON_PRIMARY)
            .backgroundColor(Theme.ACCENT)
            .padding({ left: 8, right: 8, top: 2, bottom: 2 })
            .borderRadius(Theme.RADIUS_SM)
          Text('▶ 朗读这条')
            .fontSize(Theme.FS_TINY)
            .fontColor(Theme.PRIMARY)
            .margin({ left: 8 })
            .onClick(() => { if (this.onSpeak) { this.onSpeak(); } })
        }
        .width('100%')
        .margin({ bottom: Theme.SP_SM })
      }

      // 跨语言：译文笔记做「原文 · 译文」双栏对照阅读，而不是两条孤立记录
      if (this.note.source === NoteSource.TRANSLATION && this.note.originalText.length > 0 &&
        this.note.originalText !== this.note.text) {
        Column() {
          Row() {
            Text('原文 · 译文对照阅读')
              .fontSize(Theme.FS_TINY)
              .fontColor(Theme.PRIMARY)
              .fontWeight(FontWeight.Bold)
            Blank()
            Text('云端翻译 · 待核对')
              .fontSize(Theme.FS_TINY)
              .fontColor(Theme.WARNING)
          }
          .width('100%')
          .margin({ bottom: 6 })

          Row() {
            Column() {
              Text('原文')
                .fontSize(Theme.FS_TINY)
                .fontColor(Theme.TEXT_HINT)
              Text(this.note.originalText)
                .fontSize(Theme.FS_SMALL)
                .fontColor(Theme.TEXT)
                .width('100%')
                .margin({ top: 4 })
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
            .padding(Theme.SP_SM)
            .backgroundColor(Theme.BG)
            .borderRadius(Theme.RADIUS_MD)

            Blank().width(8)

            Column() {
              Text('译文')
                .fontSize(Theme.FS_TINY)
                .fontColor(Theme.TEXT_HINT)
              Text(this.note.text)
                .fontSize(Theme.FS_SMALL)
                .fontColor(Theme.TEXT)
                .width('100%')
                .margin({ top: 4 })
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
            .padding(Theme.SP_SM)
            .backgroundColor(Theme.PRIMARY_LIGHT)
            .borderRadius(Theme.RADIUS_MD)
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)
        }
        .width('100%')
      } else {
        Text(this.note.text)
          .fontSize(Theme.FS_BODY)
          .fontColor(Theme.TEXT)
          .lineHeight(21)
          .width('100%')
          .textAlign(TextAlign.Start)
      }

      // 术语 / 实体标签：由端侧 NLP 分词与实体抽取产出
      if (this.note.hasTags()) {
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(this.note.tagList(), (tag: string, i: number) => {
            Text(tag)
              .fontSize(Theme.FS_TINY)
              .fontColor(Theme.ACCENT)
              .backgroundColor(Theme.ACCENT_LIGHT)
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .borderRadius(Theme.RADIUS_SM)
              .margin({ right: 6, bottom: 4 })
          }, (tag: string, i: number) => tag + '_' + i.toString())
        }
        .width('100%')
        .margin({ top: 8 })
      }

      Row() {
        Text(`来源：${this.note.sourceRef}`)
          .fontSize(Theme.FS_TINY)
          .fontColor(Theme.TEXT_HINT)
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(`置信度 ${this.note.confidencePercent()}%`)
          .fontSize(Theme.FS_TINY)
          .fontColor(this.note.confidence >= 0.75 ? Theme.SUCCESS : Theme.WARNING)
          .margin({ left: 8 })
      }
      .width('100%')
      .margin({ top: Theme.SP_SM })

      // 修正留痕
      if (this.note.hasHistory()) {
        Row() {
          Text(`已修正 ${this.note.historyLines().length} 次`)
            .fontSize(Theme.FS_TINY)
            .fontColor(Theme.SUCCESS)
          Text(this.showHistory ? '收起' : '查看')
            .fontSize(Theme.FS_TINY)
            .fontColor(Theme.PRIMARY)
            .margin({ left: 6 })
        }
        .width('100%')
        .margin({ top: 6 })
        .onClick(() => { this.showHistory = !this.showHistory; })

        if (this.showHistory) {
          Column() {
            ForEach(this.note.historyLines(), (line: string, i: number) => {
              Text(line)
                .fontSize(Theme.FS_TINY)
                .fontColor(Theme.TEXT_SECONDARY)
                .width('100%')
                .margin({ top: 2 })
            }, (line: string, i: number) => i.toString() + '_' + line)
          }
          .width('100%')
          .padding(Theme.SP_SM)
          .backgroundColor(Theme.BG)
          .borderRadius(Theme.RADIUS_MD)
          .margin({ top: 4 })
        }
      }

      // 需求 5：每条记录都保留「确认无误 / 我要修正」
      Row() {
        Button(this.isInDb() ? '已入库' : '确认无误并入库')
          .fontSize(Theme.FS_SMALL)
          .height(34)
          .layoutWeight(1)
          .fontColor(this.isInDb() ? Theme.TEXT_HINT : Theme.ON_PRIMARY)
          .backgroundColor(this.isInDb() ? Theme.BG : Theme.SUCCESS)
          .borderRadius(Theme.RADIUS_MD)
          .onClick(() => { if (this.onConfirm) { this.onConfirm(); } })
        Blank().width(8)
        Button('我要修正')
          .fontSize(Theme.FS_SMALL)
          .height(34)
          .layoutWeight(1)
          .fontColor(Theme.WARNING)
          .backgroundColor(Theme.WARNING_LIGHT)
          .borderRadius(Theme.RADIUS_MD)
          .onClick(() => { if (this.onCorrect) { this.onCorrect(); } })
      }
      .width('100%')
      .margin({ top: Theme.SP_MD })

      if (this.isInDb()) {
        Row() {
          Text('✓ 已入库 · 参与画像')
            .fontSize(Theme.FS_TINY)
            .fontColor(Theme.SUCCESS)
            .layoutWeight(1)
          Text('撤销入库')
            .fontSize(Theme.FS_TINY)
            .fontColor(Theme.PRIMARY)
            .onClick(() => { if (this.onRevoke) { this.onRevoke(); } })
        }
        .width('100%')
        .margin({ top: Theme.SP_SM })
      }

      // AI 主动发现疑难点：结合用户画像，由云端生成、用户确认
      Button('结合画像找疑点')
        .fontSize(Theme.FS_SMALL)
        .height(34)
        .width('100%')
        .backgroundColor(Theme.ACCENT_LIGHT)
        .fontColor(Theme.ACCENT)
        .borderRadius(Theme.RADIUS_MD)
        .onClick(() => { if (this.onDoubt) { this.onDoubt(); } })
        .margin({ top: Theme.SP_SM })

      // 删除这条笔记（已入库时不可删除，需先撤销入库）
      if (!this.isInDb()) {
        Button('删除笔记')
          .fontSize(Theme.FS_SMALL)
          .height(34)
          .width('100%')
          .fontColor(Theme.DANGER)
          .backgroundColor(Theme.DANGER_LIGHT)
          .borderRadius(Theme.RADIUS_MD)
          .onClick(() => { if (this.onDelete) { this.onDelete(); } })
          .margin({ top: Theme.SP_SM })
      }
    }
    .width('100%')
    .padding(Theme.SP_LG)
    .backgroundColor(Theme.CARD)
    .borderRadius(Theme.RADIUS_LG)
    .margin({ bottom: Theme.SP_MD })
  }
}
