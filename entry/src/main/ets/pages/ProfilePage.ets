// ProfilePage.ets
// 第 5 个 Tab：学习者画像 + 可视化饼图 + 学习规划问答。
// 主界面只保留核心操作；口径与能力边界说明统一收进「功能说明」。

import { t } from '../model/I18nService';
import { StudySession } from '../model/DataModels';
import { Theme } from '../components/Theme';
import { PieChart } from '../components/PieChart';
import { ProfileSnapshotStore, SnapshotInfo } from '../model/ProfileSnapshotStore';
import {
  LearnerProfile, ProfileDimension, ProfileSlice, LearnerProfileStore
} from '../model/LearnerProfile';
import { PromptBuilder, PromptBundle } from '../model/PromptBuilder';
import { LLMConfigService, LLMConfig } from '../model/LLMConfigService';
import { CloudLLMService, LLMResult } from '../model/CloudLLMService';
import { SkillOrchestrator, SkillRunOptions } from '../model/SkillOrchestrator';
import { SkillContext, SkillRunResult } from '../model/EdgeSkill';
import { showToast } from '../components/SafeUi';


// 每次问答使用独立的取消键，避免上一轮与新一轮共享同一 key 时互相清掉取消标记
const QA_CANCEL_PREFIX: string = 'profile_qa_';

@Component
export struct ProfilePage {
  @StorageProp('flownote_lang') language: string = 'zh-CN';
  @StorageLink('flownote_sessions') sessions: StudySession[] = [];
  @StorageLink('flownote_active_id') activeId: string = '';
  // 全屏沉浸式布局：页面内容需要避开悬浮顶栏与底部胶囊 Tab 栏
  @StorageLink('flownote_avoid_top_px') avoidTopPx: number = 0;
  @StorageLink('flownote_avoid_bottom_px') avoidBottomPx: number = 0;
  // 设置页执行清除后自增，触发画像按最新数据重算
  @StorageLink('flownote_data_rev') @Watch('onDataReset') dataRev: number = 0;
  // 每次切换到画像页时由首页自增，触发画像自动刷新
  @StorageLink('flownote_profile_enter_rev') @Watch('onProfileEnter') profileEnterRev: number = 0;

  @State profile: LearnerProfile = ProfilePage.emptyProfile();
  @State dimIndex: number = 0;
  @State selectedSlice: number = -1;
  @State showEvidence: boolean = false;
  @State refreshKey: number = 0;
  @State question: string = '';
  @State answer: string = '';
  @State answerCitation: string = '';
  @State answerSkills: string = '';
  @State answerError: string = '';
  @State answering: boolean = false;
  @State answerStage: string = '';
  @State feedbackText: string = '';
  @State feedbackDone: boolean = false;
  @State profileBusy: boolean = false;
  @State feedbackBusy: boolean = false;
  @State lastDims: string[] = [];
  @State useSkills: boolean = true;
  // 问答请求序号：仅最新一次发起的结果允许写回界面
  private qaSeq: number = 0;
  private qaCancelKey: string = '';
  // 画像加载请求序号：仅最新一次加载结果允许写回界面
  private profileLoadSeq: number = 0;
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
      summary: t("正在生成画像…"),
      confirmedNoteCount: 0,
      materialCount: 0,
      compact: ''
    };
  }

  aboutToAppear(): void {
    this.reload();
  }

  // 页面销毁时中断仍在进行的问答请求，不在后台继续跑完
  aboutToDisappear(): void {
    this.qaSeq++;
    if (this.qaCancelKey.length > 0) {
      CloudLLMService.cancel(this.qaCancelKey);
      this.qaCancelKey = '';
    }
  }

  // 设置页清除数据后，按剩余数据重新统计画像
  onDataReset(): void {
    this.reload();
  }

  // 切换到画像页时自动重算一次，无需手动点击刷新
  onProfileEnter(): void {
    if (this.profileEnterRev > 0) {
      this.autoRefresh();
    }
  }

  private async autoRefresh(): Promise<void> {
    const seq: number = ++this.profileLoadSeq;
    const p: LearnerProfile = await ProfileSnapshotStore.refresh(this.sessions);
    if (seq !== this.profileLoadSeq) {
      return;
    }
    const info: SnapshotInfo = await ProfileSnapshotStore.info();
    if (seq !== this.profileLoadSeq) {
      return;
    }
    this.profile = p;
    this.snapshotInfo = info;
    this.selectedSlice = -1;
    this.showEvidence = false;
    this.refreshKey = this.refreshKey + 1;
  }

  // 需求 1：读取本地画像快照；数据变化时自动重算并落盘
  private async reload(): Promise<void> {
    const seq: number = ++this.profileLoadSeq;
    const p: LearnerProfile = await ProfileSnapshotStore.resolve(this.sessions);
    if (seq !== this.profileLoadSeq) {
      return;
    }
    const info: SnapshotInfo = await ProfileSnapshotStore.info();
    if (seq !== this.profileLoadSeq) {
      return;
    }
    this.profile = p;
    this.snapshotInfo = info;
    this.selectedSlice = -1;
    this.showEvidence = false;
    this.refreshKey = this.refreshKey + 1;
  }

  // 用户主动「刷新画像」：强制重算并落盘
  private async forceRefresh(): Promise<void> {
    const seq: number = ++this.profileLoadSeq;
    const p: LearnerProfile = await ProfileSnapshotStore.refresh(this.sessions);
    if (seq !== this.profileLoadSeq) {
      return;
    }
    const info: SnapshotInfo = await ProfileSnapshotStore.info();
    if (seq !== this.profileLoadSeq) {
      return;
    }
    this.profile = p;
    this.snapshotInfo = info;
    this.selectedSlice = -1;
    this.showEvidence = false;
    this.refreshKey = this.refreshKey + 1;
    showToast(this.getUIContext(), { message: t("画像已重新统计并保存到本机"), duration: 1800 });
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
    this.showEvidence = false;
    this.refreshKey = this.refreshKey + 1;
  }

  // 用户校准 VARK（推断值可修正）
  private async calibrate(vark: string): Promise<void> {
    if (this.profileBusy) {
      return;
    }
    this.profileBusy = true;
    try {
      const saved: boolean = await LearnerProfileStore.saveOverrideWithVersion(vark);
      if (!saved) {
        throw new Error('save override failed');
      }
      await this.reload();
      showToast(this.getUIContext(), { message: t("已校准学习偏向：") + vark, duration: 1800 });
    } catch (error) {
      showToast(this.getUIContext(), { message: t("校准失败，请重试"), duration: 1800 });
    } finally {
      this.profileBusy = false;
    }
  }

  private confirmResetProfile(): void {
    this.getUIContext().showAlertDialog({
      title: t("重置校准"),
      message: t("将清除学习偏向校准与全部画像反馈并重新统计，确定重置吗？"),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: t("取消"),
        action: () => {}
      },
      secondaryButton: {
        value: t("重置"),
        fontColor: Theme.DANGER,
        action: () => { this.resetProfile(); }
      }
    });
  }

  private async resetProfile(): Promise<void> {
    if (this.profileBusy) {
      return;
    }
    this.profileBusy = true;
    try {
      const resetOk: boolean = await LearnerProfileStore.reset();
      if (!resetOk) {
        throw new Error('reset profile failed');
      }
      await this.reload();
      showToast(this.getUIContext(), { message: t("已重置画像校准与反馈"), duration: 1800 });
    } catch (error) {
      showToast(this.getUIContext(), { message: t("重置失败，请重试"), duration: 1800 });
    } finally {
      this.profileBusy = false;
    }
  }

  // 学习规划问答：PromptBuilder 注入画像 → 云端生成；可选走 SkillOrchestrator 让云端调用端侧技能
  // 【取消/重发】再次发起会中断上一轮仍在进行的请求，旧结果不再写回界面
  private async ask(): Promise<void> {
    const q: string = this.question.trim();
    if (q.length === 0) {
      showToast(this.getUIContext(), { message: t("请输入你的学习规划问题"), duration: 1800 });
      return;
    }
    if (this.qaCancelKey.length > 0) {
      CloudLLMService.cancel(this.qaCancelKey);
    }
    const seq: number = this.qaSeq + 1;
    this.qaSeq = seq;
    const cancelKey: string = QA_CANCEL_PREFIX + seq.toString();
    this.qaCancelKey = cancelKey;
    this.answering = true;
    this.answerStage = '';
    this.answer = '';
    this.answerError = '';
    this.answerCitation = '';
    this.answerSkills = '';
    this.feedbackText = '';
    this.feedbackDone = false;

    try {
      const config: LLMConfig = await LLMConfigService.load();
      if (seq !== this.qaSeq) {
        return;
      }
      if (!LLMConfigService.isFeatureEnabled(config, 'profileQA')) {
        const reason: string = !config.enabled
          ? t("云端大模型已关闭")
          : (!LLMConfigService.ready(config)
            ? t("云端配置不完整")
            : t("画像问答与技能编排已在「详细功能设置」中关闭"));
        showToast(this.getUIContext(), { message: reason + t("，无法发起问答"), duration: 2400 });
        return;
      }
      // 需求 1：每次调用前都读取本地画像快照（签名变化会自动重算）
      const profile: LearnerProfile = await ProfileSnapshotStore.resolve(this.sessions);
      if (seq !== this.qaSeq) {
        return;
      }
      this.profile = profile;
      const bundle: PromptBundle = PromptBuilder.plan(q, profile);
      this.lastDims = bundle.usedDimensions;
      this.answerCitation = bundle.citation;

      if (this.useSkills) {
        const ctx: SkillContext = { sessions: this.sessions, activeId: this.activeId };
        const options: SkillRunOptions = {
          onProgress: (stage: string): void => {
            if (seq === this.qaSeq) {
              this.answerStage = stage;
            }
          },
          cancelKey: cancelKey,
          // 朗读等有副作用的端侧技能执行前必须由用户确认
          confirmSideEffect: async (skillName: string, title: string): Promise<boolean> => {
            try {
              const res = await this.getUIContext().getPromptAction().showDialog({
                title: t("确认执行端侧技能"),
                message: t("模型请求调用「") + title + '」（' + skillName + t("），该操作会在本机产生实际动作。是否允许执行？"),
                buttons: [
                  { text: t("拒绝"), color: Theme.TEXT_SECONDARY },
                  { text: t("允许"), color: Theme.PRIMARY }
                ]
              });
              return res.index === 1;
            } catch (error) {
              return false;
            }
          }
        };
        const run: SkillRunResult = await SkillOrchestrator.run(
          PromptBuilder.planSystem(profile, bundle.usedDimensions), q, config, ctx, options
        );
        if (seq !== this.qaSeq) {
          return;
        }
        if (run.ok) {
          this.answer = run.answer;
          this.answerSkills = run.calledSkills.length > 0
            ? t("本次调用端侧技能：") + run.calledSkills.join('、') +
              (run.degraded ? t("（部分降级）") : '')
            : (run.degraded ? t("模型未调用端侧技能，已降级为纯文本回答") : t("本次未调用端侧技能"));
        } else {
          this.answerError = run.error;
        }
      } else {
        const result: LLMResult = await CloudLLMService.chat(
          bundle.messages, config, false, [], cancelKey
        );
        if (seq !== this.qaSeq) {
          return;
        }
        if (result.ok) {
          this.answer = result.content;
          this.answerSkills = t("本次未启用端侧技能编排");
        } else {
          this.answerError = result.error;
        }
      }
    } catch (error) {
      if (seq === this.qaSeq) {
        this.answerError = t("请求异常，请稍后重试");
      }
    } finally {
      if (seq === this.qaSeq) {
        this.answering = false;
        this.answerStage = '';
      }
    }
  }

  // 取消正在进行的问答请求：仅中断当前请求，不重新发起
  private cancelAsk(): void {
    if (!this.answering) {
      return;
    }
    this.qaSeq++;
    if (this.qaCancelKey.length > 0) {
      CloudLLMService.cancel(this.qaCancelKey);
      this.qaCancelKey = '';
    }
    this.answering = false;
    this.answerStage = '';
    this.answerError = '';
    showToast(this.getUIContext(), { message: t("已取消本次提问"), duration: 1600 });
  }

  // 有用/无用反馈 → 回流校准被引用的画像维度权重（每次回答只记录一次，避免连点叠加权重）
  private async giveFeedback(useful: boolean): Promise<void> {
    if (this.feedbackDone) {
      showToast(this.getUIContext(), { message: t("本次回答已反馈"), duration: 1500 });
      return;
    }
    if (this.feedbackBusy) {
      return;
    }
    if (this.lastDims.length === 0) {
      this.feedbackDone = true;
      this.feedbackText = t("本次回答未引用画像维度，未调整权重");
      return;
    }
    this.feedbackBusy = true;
    const applied: string[] = [];
    try {
      for (const key of this.lastDims) {
        const saved: boolean = await LearnerProfileStore.recordFeedback(key, useful);
        if (!saved) {
          throw new Error('record feedback failed');
        }
        applied.push(key);
      }
      // 全部写入成功后才标记已反馈，避免保存失败时无法重试
      this.feedbackDone = true;
      this.feedbackText = useful ? t("已记录：该建议有用，相关维度权重上调") :
        t("已记录：该建议无用，相关维度权重下调");
      await this.reload();
    } catch (error) {
      // 中途失败时回滚已写入的维度反馈，避免部分生效
      for (const key of applied) {
        await LearnerProfileStore.recordFeedback(key, !useful);
      }
      showToast(this.getUIContext(), { message: t("反馈记录失败，请重试"), duration: 1800 });
    } finally {
      this.feedbackBusy = false;
    }
  }

  build() {
    Scroll() {
      Column() {
        // ===== 概览卡 =====
        Column() {
          Row() {
            Text(t("画像摘要"))
              .fontSize(Theme.FS_TINY)
              .fontColor(Theme.PRIMARY)
              .fontWeight(FontWeight.Bold)
            Blank()
            Text(t("已确认 ") + this.profile.confirmedNoteCount.toString() + t(" · 资料 ") +
              this.profile.materialCount.toString())
              .fontSize(Theme.FS_TINY)
              .fontColor(Theme.TEXT_HINT)
          }
          .width('100%')

          Text(this.profile.summary)
            .fontSize(Theme.FS_BODY)
            .fontColor(Theme.TEXT)
            .lineHeight(21)
            .width('100%')
            .margin({ top: 8 })

          if (!this.profile.sampleEnough) {
            Row() {
              SymbolGlyph($r('sys.symbol.exclamationmark_triangle'))
                .fontSize(14)
                .fontColor([Theme.WARNING])
              Text(t("样本不足 3 条，画像仅供参考"))
                .fontSize(Theme.FS_TINY)
                .fontColor(Theme.WARNING)
                .margin({ left: 6 })
            }
            .alignItems(VerticalAlign.Center)
            .padding({ left: 8, right: 8, top: 5, bottom: 5 })
            .backgroundColor(Theme.WARNING_LIGHT)
            .borderRadius(Theme.RADIUS_MD)
            .margin({ top: Theme.SP_SM })
          }

          Row() {
            Button(t("刷新画像"))
              .fontSize(Theme.FS_SMALL)
              .height(34)
              .layoutWeight(1)
              .fontColor(Theme.PRIMARY)
              .backgroundColor(Theme.PRIMARY_LIGHT)
              .borderRadius(Theme.RADIUS_MD)
              .onClick(() => { this.forceRefresh(); })
            Blank().width(8)
            Button(t("重置校准"))
              .fontSize(Theme.FS_SMALL)
              .height(34)
              .layoutWeight(1)
              .fontColor(Theme.DANGER)
              .backgroundColor(Theme.CARD)
              .border({ width: 1, color: Theme.DIVIDER })
              .borderRadius(Theme.RADIUS_MD)
              .onClick(() => { this.confirmResetProfile(); })
          }
          .width('100%')
          .margin({ top: Theme.SP_MD })
        }
        .width('100%')
        .padding(Theme.SP_LG)
        .backgroundColor(Theme.CARD)
        .borderRadius(Theme.RADIUS_LG)
        .margin({ bottom: Theme.SP_MD })

        // ===== 维度切换 =====
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(this.profile.dimensions, (dim: ProfileDimension, index: number) => {
            Button(dim.label)
              .fontSize(Theme.FS_SMALL)
              .fontColor(this.dimIndex === index ? Theme.ON_PRIMARY : Theme.TEXT_SECONDARY)
              .backgroundColor(this.dimIndex === index ? Theme.PRIMARY : Theme.CARD)
              .height(32)
              .padding({ left: 12, right: 12 })
              .borderRadius(Theme.RADIUS_SM)
              .margin({ right: 8, bottom: 8 })
              .animation({ duration: 200, curve: Curve.EaseOut })
              .onClick(() => { this.setDim(index); })
          }, (dim: ProfileDimension) => dim.key)
        }
        .width('100%')
        .margin({ bottom: Theme.SP_SM })

        // ===== 饼图 =====
        if (this.currentDim() !== null) {
          Column() {
            Row() {
              Text(this.currentDim()!.label)
                .fontSize(Theme.FS_H2)
                .fontWeight(FontWeight.Bold)
                .fontColor(Theme.TEXT)
              Blank()
              if (this.currentDim()!.inferred) {
                Text(t("推断值 · 可校准"))
                  .fontSize(Theme.FS_TINY)
                  .fontColor(Theme.WARNING)
                  .backgroundColor(Theme.WARNING_LIGHT)
                  .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                  .borderRadius(Theme.RADIUS_SM)
              } else {
                Text(t("直接统计"))
                  .fontSize(Theme.FS_TINY)
                  .fontColor(Theme.SUCCESS)
                  .backgroundColor(Theme.SUCCESS_LIGHT)
                  .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                  .borderRadius(Theme.RADIUS_SM)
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
              Text(t("该维度暂无数据"))
                .fontSize(Theme.FS_SMALL)
                .fontColor(Theme.TEXT_HINT)
                .width('100%')
                .textAlign(TextAlign.Center)
                .margin({ top: 40, bottom: 40 })
            }

            // 点击扇区 -> 显示该切片来源
            if (this.selectedSlice >= 0 && this.selectedSlice < this.currentSlices().length) {
              Column() {
                Text(t("来源明细"))
                  .fontSize(Theme.FS_TINY)
                  .fontColor(Theme.ACCENT)
                  .fontWeight(FontWeight.Bold)
                  .width('100%')
                Text(this.currentSlices()[this.selectedSlice].label + '：' +
                  this.currentSlices()[this.selectedSlice].count.toString() + t(" 条，占 ") +
                  Math.round(this.currentSlices()[this.selectedSlice].ratio * 100).toString() + '%')
                  .fontSize(Theme.FS_SMALL)
                  .fontColor(Theme.TEXT)
                  .width('100%')
                  .margin({ top: 4 })
                Text(t("口径：") + this.currentDim()!.evidence)
                  .fontSize(Theme.FS_TINY)
                  .fontColor(Theme.TEXT_SECONDARY)
                  .width('100%')
                  .margin({ top: 4 })
              }
              .width('100%')
              .padding(Theme.SP_MD)
              .backgroundColor(Theme.ACCENT_LIGHT)
              .borderRadius(Theme.RADIUS_MD)
              .margin({ top: Theme.SP_MD })
            } else {
              // 数据口径：默认折叠，点击展开
              Row() {
                Button(this.showEvidence ? t("收起数据口径") : t("查看数据口径"))
                  .fontSize(Theme.FS_TINY)
                  .fontColor(Theme.PRIMARY)
                  .backgroundColor(Theme.PRIMARY_LIGHT)
                  .height(28)
                  .padding({ left: 10, right: 10 })
                  .borderRadius(Theme.RADIUS_SM)
                  .onClick(() => { this.showEvidence = !this.showEvidence; })
                Blank()
                Text(t("点击扇区可查看来源"))
                  .fontSize(Theme.FS_TINY)
                  .fontColor(Theme.TEXT_HINT)
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)
              .margin({ top: Theme.SP_SM })

              if (this.showEvidence) {
                Text(this.currentDim()!.evidence)
                  .fontSize(Theme.FS_TINY)
                  .fontColor(Theme.TEXT_SECONDARY)
                  .lineHeight(17)
                  .width('100%')
                  .padding(Theme.SP_SM)
                  .backgroundColor(Theme.BG)
                  .borderRadius(Theme.RADIUS_MD)
                  .margin({ top: Theme.SP_SM })
              }
            }
          }
          .width('100%')
          .padding(Theme.SP_LG)
          .backgroundColor(Theme.CARD)
          .borderRadius(Theme.RADIUS_LG)
          .margin({ bottom: Theme.SP_MD })

          // ===== VARK 校准（用户可控）=====
          Column() {
            Row() {
              Text(t("校准学习偏向"))
                .fontSize(Theme.FS_BODY)
                .fontWeight(FontWeight.Medium)
                .fontColor(Theme.TEXT)
              Blank()
              Text(this.profile.varkOverride.length > 0
                ? t("已校准为 ") + this.profile.varkOverride : t("跟随推断值"))
                .fontSize(Theme.FS_TINY)
                .fontColor(Theme.PRIMARY)
            }
            .width('100%')
            .margin({ bottom: Theme.SP_SM })

            Row() {
              this.calibrateButton(t("听觉型 A"), 'A')
              Blank().width(6)
              this.calibrateButton(t("视觉型 V"), 'V')
              Blank().width(6)
              this.calibrateButton(t("读写型 R"), 'R')
            }
            .width('100%')
          }
          .width('100%')
          .padding(Theme.SP_LG)
          .backgroundColor(Theme.CARD)
          .borderRadius(Theme.RADIUS_LG)
          .margin({ bottom: Theme.SP_MD })
        }

        // ===== 学习规划问答 =====
        Row() {
          Text(t("学习规划问答"))
            .fontSize(Theme.FS_H2)
            .fontWeight(FontWeight.Bold)
            .fontColor(Theme.TEXT)
            .layoutWeight(1)
          Text(t("云端生成"))
            .fontSize(Theme.FS_TINY)
            .fontColor(Theme.PRIMARY)
            .backgroundColor(Theme.PRIMARY_LIGHT)
            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
            .borderRadius(Theme.RADIUS_SM)
        }
        .width('100%')
        .margin({ top: Theme.SP_SM, bottom: Theme.SP_MD })

        Row() {
          Text(t("启用端侧技能辅助"))
            .fontSize(Theme.FS_SMALL)
            .fontColor(Theme.TEXT)
            .layoutWeight(1)
          Toggle({ type: ToggleType.Switch, isOn: this.useSkills })
            .onChange((isOn: boolean) => { this.useSkills = isOn; })
        }
        .width('100%')
        .padding({ left: Theme.SP_LG, right: Theme.SP_LG, top: Theme.SP_SM, bottom: Theme.SP_SM })
        .backgroundColor(Theme.CARD)
        .borderRadius(Theme.RADIUS_MD)
        .margin({ bottom: Theme.SP_SM })

        TextInput({ placeholder: t("例如：我该怎么安排本周复习？"), text: this.question })
          .width('100%')
          .height(44)
          .fontSize(Theme.FS_BODY)
          .backgroundColor(Theme.CARD)
          .borderRadius(Theme.RADIUS_MD)
          .onChange((value: string) => { this.question = value; })
          .margin({ bottom: Theme.SP_SM })

        if (this.answering) {
          Row() {
            Button(t("重新生成"))
              .layoutWeight(1)
              .height(44)
              .fontSize(Theme.FS_BODY)
              .fontWeight(FontWeight.Medium)
              .backgroundColor(Theme.PRIMARY_LIGHT)
              .fontColor(Theme.PRIMARY)
              .borderRadius(Theme.RADIUS_MD)
              .onClick(() => { this.ask(); })
            Blank().width(8)
            Button(t("取消请求"))
              .width(104)
              .height(44)
              .fontSize(Theme.FS_BODY)
              .fontColor(Theme.DANGER)
              .backgroundColor(Theme.DANGER_LIGHT)
              .borderRadius(Theme.RADIUS_MD)
              .onClick(() => { this.cancelAsk(); })
          }
          .width('100%')
          .margin({ bottom: Theme.SP_MD })
        } else {
          Button(t("生成规划建议"))
            .width('100%')
            .height(44)
            .fontSize(Theme.FS_BODY)
            .fontWeight(FontWeight.Medium)
            .backgroundColor(Theme.PRIMARY)
            .fontColor(Theme.ON_PRIMARY)
            .borderRadius(Theme.RADIUS_MD)
            .onClick(() => { this.ask(); })
            .margin({ bottom: Theme.SP_MD })
        }

        if (this.answering && this.answerStage.length > 0) {
          Row() {
            LoadingProgress().width(14).height(14).color(Theme.PRIMARY)
            Text(this.answerStage)
              .fontSize(Theme.FS_TINY)
              .fontColor(Theme.TEXT_SECONDARY)
              .margin({ left: 6 })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
          .margin({ bottom: Theme.SP_SM })
        }

        if (this.answerCitation.length > 0) {
          Text(this.answerCitation)
            .fontSize(Theme.FS_TINY)
            .fontColor(Theme.ACCENT)
            .width('100%')
            .margin({ bottom: 6 })
        }

        if (this.answerError.length > 0) {
          Column() {
            Row() {
              SymbolGlyph($r('sys.symbol.exclamationmark_circle'))
                .fontSize(14)
                .fontColor([Theme.DANGER])
              Text(t("云端生成失败"))
                .fontSize(Theme.FS_TINY)
                .fontColor(Theme.DANGER)
                .fontWeight(FontWeight.Bold)
                .margin({ left: 6 })
            }
            .alignItems(VerticalAlign.Center)
            .width('100%')
            Text(this.answerError)
              .fontSize(Theme.FS_SMALL)
              .fontColor(Theme.DANGER)
              .width('100%')
              .margin({ top: 4 })
            Text(t("请到左上角菜单「设置 → 在线大模型」检查配置后重试"))
              .fontSize(Theme.FS_TINY)
              .fontColor(Theme.TEXT_HINT)
              .width('100%')
              .margin({ top: 4 })
          }
          .width('100%')
          .padding(Theme.SP_MD)
          .backgroundColor(Theme.DANGER_LIGHT)
          .borderRadius(Theme.RADIUS_MD)
          .margin({ bottom: Theme.SP_MD })
        }

        if (this.answer.length > 0) {
          Column() {
            Row() {
              Text(t("云端生成 · AI 建议"))
                .fontSize(Theme.FS_TINY)
                .fontColor(Theme.PRIMARY)
                .fontWeight(FontWeight.Bold)
              Blank()
              Text(t("非端侧推理"))
                .fontSize(Theme.FS_TINY)
                .fontColor(Theme.TEXT_HINT)
            }
            .width('100%')
            Text(this.answer)
              .fontSize(Theme.FS_BODY)
              .fontColor(Theme.TEXT)
              .lineHeight(22)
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
              Button(this.feedbackDone ? t("已反馈") : t("有用"))
                .fontSize(Theme.FS_SMALL)
                .height(34)
                .layoutWeight(1)
                .fontColor(this.feedbackDone ? Theme.TEXT_HINT : Theme.ON_PRIMARY)
                .backgroundColor(this.feedbackDone ? Theme.BG : Theme.SUCCESS)
                .borderRadius(Theme.RADIUS_MD)
                .enabled(!this.feedbackDone)
                .onClick(() => { this.giveFeedback(true); })
              Blank().width(8)
              Button(t("无用"))
                .fontSize(Theme.FS_SMALL)
                .height(34)
                .layoutWeight(1)
                .fontColor(Theme.TEXT_SECONDARY)
                .backgroundColor(Theme.BG)
                .borderRadius(Theme.RADIUS_MD)
                .enabled(!this.feedbackDone)
                .opacity(this.feedbackDone ? 0.5 : 1)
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
          .padding(Theme.SP_LG)
          .backgroundColor(Theme.CARD)
          .borderRadius(Theme.RADIUS_LG)
          .margin({ bottom: Theme.SP_MD })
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
  calibrateButton(label: string, value: string) {
    Button(label)
      .fontSize(Theme.FS_SMALL)
      .fontColor(this.profile.varkOverride === value ? Theme.ON_PRIMARY : Theme.TEXT_SECONDARY)
      .backgroundColor(this.profile.varkOverride === value ? Theme.PRIMARY : Theme.BG)
      .height(34)
      .padding(0)
      .layoutWeight(1)
      .borderRadius(Theme.RADIUS_MD)
      .animation({ duration: 200, curve: Curve.EaseOut })
      .onClick(() => { this.calibrate(value); })
  }
}
