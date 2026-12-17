// ProfilePage.ets
// 第 5 个 Tab：学习者画像 + 可视化饼图 + 学习规划问答。
//
// 【端云分工】画像由端侧统计（ProfileEngine），规划回答由云端大模型生成（经 PromptBuilder 注入画像）。
// 【数据诚实】界面明确标注：画像为端侧统计、VARK 为推断值、回答为云端生成并列出引用维度与调用技能。
// 【用户可控】VARK 可校准、画像可重置、回答可点「有用/无用」回流调整权重。
// 【降级】云端未配置/失败时给出可读错误，不显示假回答。

import { StudySession } from '../model/DataModels';
import { Theme } from '../components/Theme';
import { SectionTitle } from '../components/CommonComponents';
import { PieChart } from '../components/PieChart';
import { ProfileSnapshotStore, SnapshotInfo } from '../model/ProfileSnapshotStore';
import {
  LearnerProfile, ProfileDim, ProfileDimension, ProfileSlice, LearnerProfileStore
} from '../model/LearnerProfile';
import { PromptBuilder, PromptBundle } from '../model/PromptBuilder';
import { LLMConfigService, LLMConfig } from '../model/LLMConfigService';
import { CloudLLMService, LLMResult } from '../model/CloudLLMService';
import { SkillOrchestrator } from '../model/SkillOrchestrator';
import { SkillContext, SkillRunResult } from '../model/EdgeSkill';
import { promptAction } from '@kit.ArkUI';

@Component
export struct ProfilePage {
  @StorageLink('flownote_sessions') sessions: StudySession[] = [];
  @StorageLink('flownote_active_id') activeId: string = '';
  // 设置页执行清除后自增，触发画像按最新数据重算
  @StorageLink('flownote_data_rev') @Watch('onDataReset') dataRev: number = 0;

  @State profile: LearnerProfile = ProfilePage.emptyProfile();
  @State dimIndex: number = 0;
  @State selectedSlice: number = -1;
  @State refreshKey: number = 0;
  @State question: string = '';
  @State answer: string = '';
  @State answerCitation: string = '';
  @State answerSkills: string = '';
  @State answerError: string = '';
  @State answering: boolean = false;
  @State feedbackText: string = '';
  @State lastDims: string[] = [];
  @State useSkills: boolean = true;
  // 需求 1：画像快照状态（是否命中本机缓存、生成时间、紧凑上下文长度）
  @State snapshotInfo: SnapshotInfo = {
    exists: false, generatedAt: 0, signature: '', compactLength: 0
  };

  static emptyProfile(): LearnerProfile {
    return {
      generatedAt: 0,
      sessionCount: 0,
      noteCount: 0,
      dimensions: [],
      varkOverride: '',
      feedback: {},
      sampleEnough: false,
      summary: '正在生成画像…',
      confirmedNoteCount: 0,
      materialCount: 0,
      compact: ''
    };
  }

  aboutToAppear(): void {
    this.reload();
  }

  // 设置页清除数据后，按剩余数据重新统计画像
  onDataReset(): void {
    this.reload();
  }

  // 需求 1：读取本地画像快照；数据变化时自动重算并落盘
  private async reload(): Promise<void> {
    const p: LearnerProfile = await ProfileSnapshotStore.resolve(this.sessions);
    this.profile = p;
    this.snapshotInfo = await ProfileSnapshotStore.info();
    this.selectedSlice = -1;
    this.refreshKey = this.refreshKey + 1;
  }

  // 用户主动「刷新画像」：强制重算并落盘
  private async forceRefresh(): Promise<void> {
    const p: LearnerProfile = await ProfileSnapshotStore.refresh(this.sessions);
    this.profile = p;
    this.snapshotInfo = await ProfileSnapshotStore.info();
    this.selectedSlice = -1;
    this.refreshKey = this.refreshKey + 1;
    promptAction.showToast({ message: '画像已重新统计并保存到本机', duration: 1800 });
  }

  private currentDim(): ProfileDimension | null {
    if (this.dimIndex < 0 || this.dimIndex >= this.profile.dimensions.length) {
      return null;
    }
    return this.profile.dimensions[this.dimIndex];
  }

  private currentSlices(): ProfileSlice[] {
    const dim: ProfileDimension | null = this.currentDim();
    return dim === null ? [] : dim.slices;
  }

  private sliceTotal(): number {
    let total: number = 0;
    for (const s of this.currentSlices()) {
      total += s.count;
    }
    return total;
  }

  private async setDim(index: number): Promise<void> {
    this.dimIndex = index;
    this.selectedSlice = -1;
    this.refreshKey = this.refreshKey + 1;
  }

  // 用户校准 VARK（推断值可修正）
  private async calibrate(vark: string): Promise<void> {
    await LearnerProfileStore.saveOverrideWithVersion(vark);
    await this.reload();
    promptAction.showToast({ message: '已校准学习偏向：' + vark, duration: 1800 });
  }

  private async resetProfile(): Promise<void> {
    await LearnerProfileStore.reset();
    await this.reload();
    promptAction.showToast({ message: '已重置画像校准与反馈', duration: 1800 });
  }

  // 学习规划问答：PromptBuilder 注入画像 → 云端生成；可选走 SkillOrchestrator 让云端调用端侧技能
  private async ask(): Promise<void> {
    const q: string = this.question.trim();
    if (q.length === 0) {
      promptAction.showToast({ message: '请输入你的学习规划问题', duration: 1800 });
      return;
    }
    if (this.answering) {
      return;
    }
    this.answering = true;
    this.answer = '';
    this.answerError = '';
    this.answerCitation = '';
    this.answerSkills = '';
    this.feedbackText = '';

    try {
      const config: LLMConfig = await LLMConfigService.load();
      // 需求 1：每次调用前都读取本地画像快照（签名变化会自动重算）
      const profile: LearnerProfile = await ProfileSnapshotStore.resolve(this.sessions);
      this.profile = profile;
      const bundle: PromptBundle = PromptBuilder.plan(q, profile);
      this.lastDims = bundle.usedDimensions;
      this.answerCitation = bundle.citation;

      if (this.useSkills) {
        const ctx: SkillContext = { sessions: this.sessions, activeId: this.activeId };
        const run: SkillRunResult = await SkillOrchestrator.run(
          PromptBuilder.planSystem(profile, bundle.usedDimensions), q, config, ctx
        );
        if (run.ok) {
          this.answer = run.answer;
          this.answerSkills = run.calledSkills.length > 0
            ? '本次调用端侧技能：' + run.calledSkills.join('、') +
              (run.degraded ? '（部分降级）' : '')
            : (run.degraded ? '模型未调用端侧技能，已降级为纯文本回答' : '本次未调用端侧技能');
        } else {
          this.answerError = run.error;
        }
      } else {
        const result: LLMResult = await CloudLLMService.chat(bundle.messages, config);
        if (result.ok) {
          this.answer = result.content;
          this.answerSkills = '本次未启用端侧技能编排';
        } else {
          this.answerError = result.error;
        }
      }
    } catch (error) {
      this.answerError = '请求异常，请稍后重试';
    } finally {
      this.answering = false;
    }
  }

  // 有用/无用反馈 → 回流校准被引用的画像维度权重
  private async giveFeedback(useful: boolean): Promise<void> {
    for (const key of this.lastDims) {
      await LearnerProfileStore.recordFeedback(key, useful);
    }
    this.feedbackText = useful ? '已记录：该建议有用，相关维度权重上调' :
      '已记录：该建议无用，相关维度权重下调';
    await this.reload();
  }

  build() {
    Scroll() {
      Column() {
        SectionTitle({
          title: '学习者画像',
          subtitle: '端侧统计生成 · 可解释 · 可校准 · 驱动个性化规划'
        })

        // ===== 概览卡 =====
        Column() {
          Row() {
            Text('画像摘要')
              .fontSize(Theme.FS_TINY)
              .fontColor(Theme.PRIMARY)
              .fontWeight(FontWeight.Bold)
            Blank()
            Text(this.profile.noteCount.toString() + ' 条笔记')
              .fontSize(Theme.FS_TINY)
              .fontColor(Theme.TEXT_HINT)
          }
          .width('100%')
          Text(this.profile.summary)
            .fontSize(Theme.FS_SMALL)
            .fontColor(Theme.TEXT)
            .width('100%')
            .margin({ top: 6 })
          Text('数据来源：仅统计「已确认入库」的记录与上传资料，VARK 为推断值。非云端生成。')
            .fontSize(Theme.FS_TINY)
            .fontColor(Theme.TEXT_HINT)
            .width('100%')
            .margin({ top: 6 })
          if (this.snapshotInfo.exists) {
            Text('画像快照已保存在本机 · 紧凑上下文 ' +
              this.snapshotInfo.compactLength.toString() + ' 字 · 每次调用直接读取，无需重传原始笔记')
              .fontSize(Theme.FS_TINY)
              .fontColor(Theme.SUCCESS)
              .width('100%')
              .margin({ top: 4 })
          }
          if (!this.profile.sampleEnough) {
            Text('样本不足 3 条（已确认记录 + 资料），画像与建议可能不稳定；请先在笔记页确认记录或上传资料。')
              .fontSize(Theme.FS_TINY)
              .fontColor(Theme.WARNING)
              .width('100%')
              .margin({ top: 4 })
          }
          Row() {
            Button('刷新画像')
              .fontSize(Theme.FS_TINY)
              .height(30)
              .layoutWeight(1)
              .backgroundColor(Theme.PRIMARY_LIGHT)
              .fontColor(Theme.PRIMARY)
              .onClick(() => { this.forceRefresh(); })
            Blank().width(8)
            Button('重置校准')
              .fontSize(Theme.FS_TINY)
              .height(30)
              .layoutWeight(1)
              .backgroundColor(Theme.CARD)
              .fontColor(Theme.DANGER)
              .border({ width: 1, color: Theme.DANGER })
              .onClick(() => { this.resetProfile(); })
          }
          .width('100%')
          .margin({ top: Theme.SP_MD })
        }
        .width('100%')
        .padding(Theme.SP_MD)
        .backgroundColor(Theme.PRIMARY_LIGHT)
        .borderRadius(12)
        .margin({ bottom: Theme.SP_LG })

        // ===== 维度切换 =====
        Text('画像维度（点击查看来源）')
          .fontSize(Theme.FS_BODY)
          .fontWeight(FontWeight.Medium)
          .fontColor(Theme.TEXT)
          .width('100%')
          .margin({ bottom: Theme.SP_SM })
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(this.profile.dimensions, (dim: ProfileDimension, index: number) => {
            Text(dim.label)
              .fontSize(Theme.FS_TINY)
              .fontColor(this.dimIndex === index ? Color.White : Theme.PRIMARY)
              .backgroundColor(this.dimIndex === index ? Theme.PRIMARY : Theme.PRIMARY_LIGHT)
              .padding({ left: 10, right: 10, top: 6, bottom: 6 })
              .borderRadius(14)
              .margin({ right: 8, bottom: 8 })
              .onClick(() => { this.setDim(index); })
          }, (dim: ProfileDimension) => dim.key)
        }
        .width('100%')
        .margin({ bottom: Theme.SP_MD })

        // ===== 饼图 =====
        if (this.currentDim() !== null) {
          Column() {
            Row() {
              Text(this.currentDim()!.label)
                .fontSize(Theme.FS_BODY)
                .fontWeight(FontWeight.Bold)
                .fontColor(Theme.TEXT)
              Blank()
              if (this.currentDim()!.inferred) {
                Text('推断值 · 可校准')
                  .fontSize(Theme.FS_TINY)
                  .fontColor(Theme.WARNING)
              } else {
                Text('直接统计')
                  .fontSize(Theme.FS_TINY)
                  .fontColor(Theme.SUCCESS)
              }
            }
            .width('100%')
            .margin({ bottom: Theme.SP_SM })

            if (this.currentSlices().length > 0) {
              PieChart({
                slices: this.currentSlices(),
                centerLabel: this.sliceTotal().toString(),
                refreshKey: this.refreshKey,
                onSliceTap: (index: number) => {
                  this.selectedSlice = index;
                }
              })
            } else {
              Text('该维度暂无数据')
                .fontSize(Theme.FS_SMALL)
                .fontColor(Theme.TEXT_HINT)
                .width('100%')
                .textAlign(TextAlign.Center)
                .margin({ top: 40, bottom: 40 })
            }

            // 点击扇区 -> 显示该切片来源
            if (this.selectedSlice >= 0 && this.selectedSlice < this.currentSlices().length) {
              Column() {
                Text('来源明细')
                  .fontSize(Theme.FS_TINY)
                  .fontColor(Theme.ACCENT)
                  .fontWeight(FontWeight.Bold)
                  .width('100%')
                Text(this.currentSlices()[this.selectedSlice].label + '：' +
                  this.currentSlices()[this.selectedSlice].count.toString() + ' 条，占 ' +
                  Math.round(this.currentSlices()[this.selectedSlice].ratio * 100).toString() + '%')
                  .fontSize(Theme.FS_SMALL)
                  .fontColor(Theme.TEXT)
                  .width('100%')
                  .margin({ top: 4 })
                Text('口径：' + this.currentDim()!.evidence)
                  .fontSize(Theme.FS_TINY)
                  .fontColor(Theme.TEXT_SECONDARY)
                  .width('100%')
                  .margin({ top: 4 })
              }
              .width('100%')
              .padding(Theme.SP_MD)
              .backgroundColor(Theme.ACCENT_LIGHT)
              .borderRadius(10)
              .margin({ top: Theme.SP_MD })
            }
          }
          .width('100%')
          .padding(Theme.SP_MD)
          .backgroundColor(Theme.CARD)
          .borderRadius(12)
          .border({ width: 1, color: Theme.DIVIDER })
          .margin({ bottom: Theme.SP_MD })

          // 口径说明（数据诚实）
          Column() {
            Text('数据口径 · ' + this.currentDim()!.label)
              .fontSize(Theme.FS_TINY)
              .fontColor(Theme.TEXT_SECONDARY)
              .fontWeight(FontWeight.Bold)
              .width('100%')
            Text(this.currentDim()!.evidence)
              .fontSize(Theme.FS_TINY)
              .fontColor(Theme.TEXT_HINT)
              .width('100%')
              .margin({ top: 4 })
          }
          .width('100%')
          .padding(Theme.SP_MD)
          .backgroundColor(Theme.BG)
          .borderRadius(8)
          .margin({ bottom: Theme.SP_LG })
        }

        // ===== VARK 校准（用户可控）=====
        Column() {
          Text('校准学习偏向')
            .fontSize(Theme.FS_BODY)
            .fontWeight(FontWeight.Medium)
            .fontColor(Theme.TEXT)
            .width('100%')
          Text('VARK 由记录方式推断，可能与真实偏好不符，可手动修正；校准只影响排序与注入，不改动原始证据。')
            .fontSize(Theme.FS_TINY)
            .fontColor(Theme.TEXT_HINT)
            .width('100%')
            .margin({ top: 4, bottom: Theme.SP_SM })
          Row() {
            this.calibrateButton('听觉型 A', 'A')
            Blank().width(6)
            this.calibrateButton('视觉型 V', 'V')
            Blank().width(6)
            this.calibrateButton('读写型 R', 'R')
          }
          .width('100%')
          Text('当前：' + (this.profile.varkOverride.length > 0
            ? '已校准为 ' + this.profile.varkOverride : '跟随推断值'))
            .fontSize(Theme.FS_TINY)
            .fontColor(Theme.PRIMARY)
            .width('100%')
            .margin({ top: Theme.SP_SM })
        }
        .width('100%')
        .padding(Theme.SP_MD)
        .backgroundColor(Theme.CARD)
        .borderRadius(12)
        .border({ width: 1, color: Theme.DIVIDER })
        .margin({ bottom: Theme.SP_LG })

        Divider().color(Theme.DIVIDER).margin({ bottom: Theme.SP_LG })

        // ===== 学习规划问答 =====
        SectionTitle({
          title: '学习规划问答',
          subtitle: '云端生成 · 依据上方画像 · 回答标注引用维度'
        })

        Row() {
          Column() {
            Text('启用端侧技能辅助')
              .fontSize(Theme.FS_SMALL)
              .fontColor(Theme.TEXT)
            Text('允许云端决定调用端侧 OCR / 分词 / 统计等技能')
              .fontSize(Theme.FS_TINY)
              .fontColor(Theme.TEXT_HINT)
              .margin({ top: 2 })
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
          Toggle({ type: ToggleType.Switch, isOn: this.useSkills })
            .onChange((isOn: boolean) => { this.useSkills = isOn; })
        }
        .width('100%')
        .margin({ bottom: Theme.SP_MD })

        TextInput({ placeholder: '例如：我该怎么安排本周复习？/ 我适合用什么方式学这门课？', text: this.question })
          .width('100%')
          .height(44)
          .fontSize(Theme.FS_BODY)
          .backgroundColor(Theme.CARD)
          .borderRadius(8)
          .onChange((value: string) => { this.question = value; })
          .margin({ bottom: Theme.SP_SM })

        Button(this.answering ? '生成中…' : '生成规划建议')
          .width('100%')
          .height(42)
          .fontSize(Theme.FS_BODY)
          .backgroundColor(this.answering ? Theme.TEXT_HINT : Theme.PRIMARY)
          .enabled(!this.answering)
          .onClick(() => { this.ask(); })
          .margin({ bottom: Theme.SP_MD })

        if (this.answerCitation.length > 0) {
          Text(this.answerCitation)
            .fontSize(Theme.FS_TINY)
            .fontColor(Theme.ACCENT)
            .width('100%')
            .margin({ bottom: 6 })
        }

        if (this.answerError.length > 0) {
          Column() {
            Text('云端生成失败')
              .fontSize(Theme.FS_TINY)
              .fontColor(Theme.DANGER)
              .fontWeight(FontWeight.Bold)
              .width('100%')
            Text(this.answerError)
              .fontSize(Theme.FS_SMALL)
              .fontColor(Theme.DANGER)
              .width('100%')
              .margin({ top: 4 })
            Text('请到左上角菜单「大模型」检查配置，或关闭技能辅助后重试。')
              .fontSize(Theme.FS_TINY)
              .fontColor(Theme.TEXT_HINT)
              .width('100%')
              .margin({ top: 4 })
          }
          .width('100%')
          .padding(Theme.SP_MD)
          .backgroundColor('#FFEBEE')
          .borderRadius(10)
          .margin({ bottom: Theme.SP_MD })
        }

        if (this.answer.length > 0) {
          Column() {
            Row() {
              Text('云端生成 · AI 建议')
                .fontSize(Theme.FS_TINY)
                .fontColor(Theme.PRIMARY)
                .fontWeight(FontWeight.Bold)
              Blank()
              Text('非端侧推理')
                .fontSize(Theme.FS_TINY)
                .fontColor(Theme.TEXT_HINT)
            }
            .width('100%')
            Text(this.answer)
              .fontSize(Theme.FS_SMALL)
              .fontColor(Theme.TEXT)
              .width('100%')
              .margin({ top: 8 })
            if (this.answerSkills.length > 0) {
              Text(this.answerSkills)
                .fontSize(Theme.FS_TINY)
                .fontColor(Theme.ACCENT)
                .width('100%')
                .margin({ top: 8 })
            }
            Row() {
              Button('有用')
                .fontSize(Theme.FS_TINY)
                .height(30)
                .layoutWeight(1)
                .backgroundColor(Theme.SUCCESS)
                .onClick(() => { this.giveFeedback(true); })
              Blank().width(8)
              Button('无用')
                .fontSize(Theme.FS_TINY)
                .height(30)
                .layoutWeight(1)
                .backgroundColor(Theme.CARD)
                .fontColor(Theme.TEXT_SECONDARY)
                .border({ width: 1, color: Theme.DIVIDER })
                .onClick(() => { this.giveFeedback(false); })
            }
            .width('100%')
            .margin({ top: Theme.SP_MD })
            if (this.feedbackText.length > 0) {
              Text(this.feedbackText)
                .fontSize(Theme.FS_TINY)
                .fontColor(Theme.SUCCESS)
                .width('100%')
                .margin({ top: 6 })
            }
          }
          .width('100%')
          .padding(Theme.SP_MD)
          .backgroundColor(Theme.CARD)
          .borderRadius(12)
          .border({ width: 1, color: Theme.DIVIDER })
          .margin({ bottom: Theme.SP_MD })
        }

        Text('提示：回答由你自行配置的云端 API 生成；画像仅以聚合形式注入，原始笔记不会随问答上传。')
          .fontSize(Theme.FS_TINY)
          .fontColor(Theme.TEXT_HINT)
          .width('100%')
          .margin({ bottom: Theme.SP_XL })
      }
      .width('100%')
      .padding(Theme.SP_LG)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Theme.BG)
  }

  @Builder
  calibrateButton(label: string, value: string) {
    Button(label)
      .fontSize(Theme.FS_TINY)
      .height(32)
      .layoutWeight(1)
      .backgroundColor(this.profile.varkOverride === value ? Theme.PRIMARY : Theme.CARD)
      .fontColor(this.profile.varkOverride === value ? Color.White : Theme.TEXT_SECONDARY)
      .border({ width: 1, color: this.profile.varkOverride === value ? Theme.PRIMARY : Theme.DIVIDER })
      .onClick(() => { this.calibrate(value); })
  }
}
