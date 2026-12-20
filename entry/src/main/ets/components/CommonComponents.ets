// CommonComponents.ets
// 复用型 UI 组件：状态标签、笔记卡片。

import { t } from '../model/I18nService';
import { Theme } from './Theme';
import { NoteItem, VerifyState, MediaType, NoteSource } from '../model/DataModels';

// 校验状态标签：已核对/已修正/待确认/未核对（纯展示，使用 @Builder 减少自定义组件节点）
function verifyTagLabel(state: VerifyState): string {
  if (state === VerifyState.CONFIRMED) {
    return t("已核对");
  }
  if (state === VerifyState.CORRECTED) {
    return t("已修正");
  }
  if (state === VerifyState.DOUBT) {
    return t("待确认");
  }
  return t("未核对");
}

function verifyTagColor(state: VerifyState): ResourceColor {
  if (state === VerifyState.CONFIRMED || state === VerifyState.CORRECTED) {
    return Theme.SUCCESS;
  }
  if (state === VerifyState.DOUBT) {
    return Theme.WARNING;
  }
  return Theme.TEXT_HINT;
}

function verifyTagBg(state: VerifyState): ResourceColor {
  if (state === VerifyState.CONFIRMED || state === VerifyState.CORRECTED) {
    return Theme.SUCCESS_LIGHT;
  }
  if (state === VerifyState.DOUBT) {
    return Theme.WARNING_LIGHT;
  }
  return Theme.BG;
}

// 单个笔记卡片：展示正文、时间码、来源标注、置信度、术语标签、校验状态、修正历史
@Component
export struct NoteCard {
  @StorageProp('flownote_lang') language: string = 'zh-CN';
  // 使用 @ObjectLink 观察 NoteItem 的属性变化（确认/修正后原地更新状态能即时刷新）
  @ObjectLink @Watch('onNoteChanged') note: NoteItem;
  @Prop index: number;
  @Prop inDb: boolean = false;         // 是否已进入「已确认记录数据库」
  @Prop sceneLabel: string = '';       // 需求 4：课堂 / 课下
  onConfirm?: () => void;
  onCorrect?: () => void;
  onRevoke?: () => void;      // 撤销入库（用户可控）
  onOpenImage?: () => void;   // 点击图片查看大图
  onSpeak?: () => void;       // 朗读这条笔记（TTS）
  onPlayAudio?: () => void;   // 播放笔记附带的音频文件
  onDoubt?: () => void;       // 结合画像主动发现疑难点（云端生成）
  onDelete?: () => void;      // 删除这条笔记
  @State showHistory: boolean = false;
  // 图片文件失效（如跨设备接力后未随包迁移）时显示占位，而不是空白
  @State imageError: boolean = false;
  private lastMediaUri: string = '';

  aboutToAppear(): void {
    this.lastMediaUri = this.note.mediaUri;
  }

  onNoteChanged(): void {
    if (this.note.mediaUri !== this.lastMediaUri) {
      this.lastMediaUri = this.note.mediaUri;
      this.imageError = false;
    }
  }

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
        Text(this.sceneLabel.length > 0 ? this.sceneLabel : t("课堂"))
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
        Text(verifyTagLabel(this.note.verify))
          .fontSize(Theme.FS_TINY)
          .fontColor(verifyTagColor(this.note.verify))
          .backgroundColor(verifyTagBg(this.note.verify))
          .padding({ left: 8, right: 8, top: 2, bottom: 2 })
          .opacity(this.language.length >= 0 ? 1 : 1)
          .borderRadius(Theme.RADIUS_SM)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .margin({ bottom: Theme.SP_SM })

      // 真实素材展示：图片缩略图（可点击查看）/ 音频播放与朗读
      if (this.note.mediaType === MediaType.IMAGE && this.note.mediaUri.length > 0) {
        if (this.imageError) {
          Row() {
            SymbolGlyph($r('sys.symbol.exclamationmark_triangle'))
              .fontSize(14)
              .fontColor([Theme.TEXT_HINT])
            Text(t("图片文件缺失或未随接力迁移，已无法预览"))
              .fontSize(Theme.FS_TINY)
              .fontColor(Theme.TEXT_HINT)
              .margin({ left: 6 })
              .layoutWeight(1)
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
          .padding(Theme.SP_SM)
          .backgroundColor(Theme.BG)
          .borderRadius(Theme.RADIUS_MD)
          .margin({ bottom: Theme.SP_SM })
        } else {
          Stack({ alignContent: Alignment.BottomEnd }) {
            Image(this.note.mediaUri)
              .width('100%')
              .height(150)
              .objectFit(ImageFit.Cover)
              .borderRadius(Theme.RADIUS_MD)
              .onError(() => { this.imageError = true; })
            Text(t("点击查看"))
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
      }
      if (this.note.mediaType === MediaType.AUDIO && this.note.mediaUri.length > 0) {
        Row() {
          Text(t("音频"))
            .fontSize(Theme.FS_TINY)
            .fontColor(Theme.ON_PRIMARY)
            .backgroundColor(Theme.ACCENT)
            .padding({ left: 8, right: 8, top: 2, bottom: 2 })
            .borderRadius(Theme.RADIUS_SM)
          Button(t("▶ 播放音频"))
            .fontSize(Theme.FS_TINY)
            .fontColor(Theme.PRIMARY)
            .backgroundColor(Theme.PRIMARY_LIGHT)
            .height(26)
            .padding({ left: 10, right: 10 })
            .borderRadius(Theme.RADIUS_SM)
            .margin({ left: 8 })
            .onClick(() => { if (this.onPlayAudio) { this.onPlayAudio(); } })
          Button(t("朗读文字"))
            .fontSize(Theme.FS_TINY)
            .fontColor(Theme.ACCENT)
            .backgroundColor(Theme.ACCENT_LIGHT)
            .height(26)
            .padding({ left: 10, right: 10 })
            .borderRadius(Theme.RADIUS_SM)
            .margin({ left: 6 })
            .onClick(() => { if (this.onSpeak) { this.onSpeak(); } })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .margin({ bottom: Theme.SP_SM })
      }
      // 非音频附件的文字笔记（如语音转写、手动记录、译文等）也提供端侧朗读入口
      if (!(this.note.mediaType === MediaType.AUDIO && this.note.mediaUri.length > 0) &&
        this.note.text.trim().length > 0) {
        Row() {
          Button(t("朗读文字"))
            .fontSize(Theme.FS_TINY)
            .fontColor(Theme.ACCENT)
            .backgroundColor(Theme.ACCENT_LIGHT)
            .height(26)
            .padding({ left: 10, right: 10 })
            .borderRadius(Theme.RADIUS_SM)
            .onClick(() => { if (this.onSpeak) { this.onSpeak(); } })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .margin({ bottom: Theme.SP_SM })
      }
      if (this.note.mediaType === MediaType.VIDEO && this.note.mediaUri.length > 0) {
        Row() {
          Text(t("视频"))
            .fontSize(Theme.FS_TINY)
            .fontColor(Theme.ON_PRIMARY)
            .backgroundColor(Theme.ACCENT)
            .padding({ left: 8, right: 8, top: 2, bottom: 2 })
            .borderRadius(Theme.RADIUS_SM)
          Text(t("视频文件已保存在本机，当前版本暂不支持在笔记内播放"))
            .fontSize(Theme.FS_TINY)
            .fontColor(Theme.TEXT_HINT)
            .layoutWeight(1)
            .margin({ left: 8 })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .margin({ bottom: Theme.SP_SM })
      }

      // 跨语言：译文笔记做「原文 · 译文」双栏对照阅读，而不是两条孤立记录
      if (this.note.source === NoteSource.TRANSLATION && this.note.originalText.length > 0 &&
        this.note.originalText !== this.note.text) {
        Column() {
          Row() {
            Text(t("原文 · 译文对照阅读"))
              .fontSize(Theme.FS_TINY)
              .fontColor(Theme.PRIMARY)
              .fontWeight(FontWeight.Bold)
            Blank()
            Text(t("云端翻译 · 待核对"))
              .fontSize(Theme.FS_TINY)
              .fontColor(Theme.WARNING)
          }
          .width('100%')
          .margin({ bottom: 6 })

          Row() {
            Column() {
              Text(t("原文"))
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
              Text(t("译文"))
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
        Text(t("来源：") + this.note.sourceRef)
          .fontSize(Theme.FS_TINY)
          .fontColor(Theme.TEXT_HINT)
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(t("置信度 ") + this.note.confidencePercent().toString() + '%')
          .fontSize(Theme.FS_TINY)
          .fontColor(this.note.confidence >= 0.75 ? Theme.SUCCESS : Theme.WARNING)
          .margin({ left: 8 })
      }
      .width('100%')
      .margin({ top: Theme.SP_SM })

      // 修正留痕
      if (this.note.hasHistory()) {
        Row() {
          Text(t("已修正") + ' ' + this.note.historyLines().length.toString() + ' ' + t("次"))
            .fontSize(Theme.FS_TINY)
            .fontColor(Theme.SUCCESS)
            .layoutWeight(1)
          Button(this.showHistory ? t("收起") : t("查看"))
            .fontSize(Theme.FS_TINY)
            .fontColor(Theme.PRIMARY)
            .backgroundColor(Theme.PRIMARY_LIGHT)
            .height(26)
            .padding({ left: 10, right: 10 })
            .borderRadius(Theme.RADIUS_SM)
            .onClick(() => { this.showHistory = !this.showHistory; })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .margin({ top: 6 })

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
        Button(this.isInDb() ? t("已入库") : t("确认无误并入库"))
          .fontSize(Theme.FS_SMALL)
          .height(34)
          .layoutWeight(1)
          .fontColor(this.isInDb() ? Theme.TEXT_HINT : Theme.ON_PRIMARY)
          .backgroundColor(this.isInDb() ? Theme.BG : Theme.SUCCESS)
          .borderRadius(Theme.RADIUS_MD)
          .onClick(() => { if (this.onConfirm) { this.onConfirm(); } })
        Blank().width(8)
        Button(t("我要修正"))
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
          Text(t("✓ 已入库 · 参与画像"))
            .fontSize(Theme.FS_TINY)
            .fontColor(Theme.SUCCESS)
            .layoutWeight(1)
          Button(t("撤销入库"))
            .fontSize(Theme.FS_TINY)
            .fontColor(Theme.PRIMARY)
            .backgroundColor(Theme.PRIMARY_LIGHT)
            .height(26)
            .padding({ left: 10, right: 10 })
            .borderRadius(Theme.RADIUS_SM)
            .onClick(() => { if (this.onRevoke) { this.onRevoke(); } })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .margin({ top: Theme.SP_SM })
      }

      // AI 主动发现疑难点：结合用户画像，由云端生成、用户确认
      Button(t("结合画像找疑点"))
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
        Button(t("删除笔记"))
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
    .opacity(this.language.length >= 0 ? 1 : 1)
    .width('100%')
    .padding(Theme.SP_LG)
    .backgroundColor(Theme.CARD)
    .borderRadius(Theme.RADIUS_LG)
    .margin({ bottom: Theme.SP_MD })
  }
}
