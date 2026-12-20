// GoalPanel.ets
// 需求 3：设置定期目标 → 云端大模型结合本地画像生成符合个人的学习计划。
// 需求 4：目标自带场景（课堂 / 课下 / 全部），计划正文明确分课堂内与课下两段。
//
// 【数据诚实】计划标注「云端生成 / 本地排期算法」与引用维度；
//   本地排期算法为确定性规则，界面明确告知原因。
// 【用户可控】目标可新增、标记完成、删除；计划可回看历史。

import { t } from '../model/I18nService';
import { StudySession, StudyScene, SceneUtil } from '../model/DataModels';
import { Theme } from './Theme';
import { StudyGoal, StudyPlan, PlanResult, GoalPeriod, GoalStore,
         emptyPlanResult } from '../model/GoalStore';
import { GoalPlanService } from '../model/GoalPlanService';
import { LLMConfigService, LLMConfig } from '../model/LLMConfigService';
import { CloudLLMService } from '../model/CloudLLMService';
import { showToast } from './SafeUi';

@Component
export struct GoalPanel {
  @StorageProp('flownote_lang') language: string = 'zh-CN';
  @StorageLink('flownote_sessions') sessions: StudySession[] = [];
  @StorageLink('flownote_active_id') activeId: string = '';
  // 设置页执行清除后自增，触发目标与计划重新读取
  @StorageLink('flownote_data_rev') @Watch('onDataReset') dataRev: number = 0;

  @State goalItems: StudyGoal[] = [];
  @State goalPlans: StudyPlan[] = [];
  @State goalShowAdd: boolean = false;
  @State goalTitle: string = '';
  @State goalCourse: string = '';
  @State goalPeriod: string = GoalPeriod.WEEKLY;
  @State goalScene: string = 'all';
  @State goalMinutes: string = '120';
  @State goalNote: string = '';
  @State goalBusyId: string = '';
  @State goalResult: PlanResult = emptyPlanResult();
  @State goalResultGoalId: string = '';
  @State goalExpandedId: string = '';
  // 生成请求序号：仅最新一次请求的结果允许写回界面（组件销毁/取消后旧结果丢弃）
  private goalSeq: number = 0;

  aboutToAppear(): void {
    this.loadGoals();
  }

  aboutToDisappear(): void {
    this.goalSeq++;
    CloudLLMService.cancel('goal-plan');
  }

  // 设置页清除数据后，重新读取目标与计划
  onDataReset(): void {
    this.loadGoals();
  }

  private async loadGoals(): Promise<void> {
    this.goalItems = await GoalStore.goals();
    this.goalPlans = await GoalStore.plans();
  }

  private currentCourse(): string {
    for (const s of this.sessions) {
      if (s.id === this.activeId) {
        return s.course;
      }
    }
    return this.sessions.length > 0 ? this.sessions[0].course : '';
  }

  private adding: boolean = false;

  private async addGoal(): Promise<void> {
    if (this.adding) {
      return;
    }
    if (this.goalTitle.trim().length === 0) {
      showToast(this.getUIContext(), { message: t("请填写目标名称"), duration: 1800 });
      return;
    }
    const rawMinutes: string = this.goalMinutes.trim();
    if (!/^\d+$/.test(rawMinutes)) {
      showToast(this.getUIContext(), { message: t("每周期投入分钟数需为 10~2000 的整数"), duration: 2200 });
      return;
    }
    const minutes: number = parseInt(rawMinutes, 10);
    if (isNaN(minutes) || minutes < 10 || minutes > 2000) {
      showToast(this.getUIContext(), { message: t("每周期投入分钟数需为 10~2000 的整数"), duration: 2200 });
      return;
    }
    this.adding = true;
    try {
      const goal: StudyGoal = {
        id: 'goal-' + Date.now().toString() + '-' + Math.floor(Math.random() * 1000).toString(),
        title: this.goalTitle.trim(),
        course: this.goalCourse.trim().length > 0 ? this.goalCourse.trim() : this.currentCourse(),
        scene: this.goalScene,
        period: this.goalPeriod,
        minutesPerPeriod: minutes,
        note: this.goalNote.trim(),
        createdAt: Date.now(),
        done: false
      };
      const added: boolean = await GoalStore.addGoal(goal);
      if (!added) {
        showToast(this.getUIContext(), { message: t("目标保存失败，请重试"), duration: 1800 });
        return;
      }
      this.goalTitle = '';
      this.goalCourse = '';
      this.goalNote = '';
      this.goalShowAdd = false;
      await this.loadGoals();
      showToast(this.getUIContext(), { message: t("目标已保存"), duration: 1800 });
    } finally {
      this.adding = false;
    }
  }

  private async toggleDone(goal: StudyGoal): Promise<void> {
    const updated: StudyGoal = {
      id: goal.id, title: goal.title, course: goal.course, scene: goal.scene,
      period: goal.period, minutesPerPeriod: goal.minutesPerPeriod,
      note: goal.note, createdAt: goal.createdAt, done: !goal.done
    };
    const updatedOk: boolean = await GoalStore.updateGoal(updated);
    if (!updatedOk) {
      showToast(this.getUIContext(), { message: t("目标保存失败，请重试"), duration: 1800 });
    }
    await this.loadGoals();
  }

  private confirmRemoveGoal(goal: StudyGoal): void {
    this.getUIContext().showAlertDialog({
      title: t("删除目标"),
      message: t("删除「") + goal.title + t("」将同时移除它的历史计划，确定删除吗？"),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: t("取消"),
        action: () => {}
      },
      secondaryButton: {
        value: t("删除"),
        fontColor: Theme.DANGER,
        action: () => { this.removeGoal(goal.id); }
      }
    });
  }

  private async removeGoal(id: string): Promise<void> {
    if (this.goalBusyId === id) {
      // 删除目标时取消其进行中的计划生成，避免完成后继续写入已删除目标的计划
      this.goalSeq++;
      CloudLLMService.cancel('goal-plan');
      this.goalBusyId = '';
    }
    const removed: boolean = await GoalStore.removeGoal(id);
    if (!removed) {
      showToast(this.getUIContext(), { message: t("目标删除失败，请重试"), duration: 1800 });
      await this.loadGoals();
      return;
    }
    if (this.goalExpandedId === id) {
      this.goalExpandedId = '';
    }
    await this.loadGoals();
  }

  // 【需求 3 主流程】按画像生成计划
  private async generate(goal: StudyGoal): Promise<void> {
    if (this.goalBusyId.length > 0) {
      return;
    }
    const seq: number = this.goalSeq + 1;
    this.goalSeq = seq;
    this.goalBusyId = goal.id;
    this.goalResultGoalId = goal.id;
    this.goalExpandedId = goal.id;
    this.goalResult = emptyPlanResult();
    showToast(this.getUIContext(), { message: t("正在结合画像生成计划…"), duration: 1500 });
    try {
      const config: LLMConfig = await LLMConfigService.load();
      if (seq !== this.goalSeq) {
        return;
      }
      CloudLLMService.resetCancel('goal-plan');
      const result: PlanResult = await GoalPlanService.generate(goal, this.sessions, config, 'goal-plan');
      if (seq !== this.goalSeq) {
        return;
      }
      this.goalResult = result;
      await this.loadGoals();
    } catch (error) {
      if (seq !== this.goalSeq) {
        return;
      }
      const failed: PlanResult = emptyPlanResult();
      failed.error = t("生成失败，请重试");
      this.goalResult = failed;
    } finally {
      if (seq === this.goalSeq) {
        this.goalBusyId = '';
      }
    }
  }

  private plansOf(goalId: string): StudyPlan[] {
    const result: StudyPlan[] = [];
    for (const p of this.goalPlans) {
      if (p.goalId === goalId) {
        result.push(p);
      }
    }
    result.sort((a: StudyPlan, b: StudyPlan) => b.generatedAt - a.generatedAt);
    return result;
  }

  private dateText(ts: number): string {
    if (ts <= 0) {
      return '';
    }
    const d: Date = new Date(ts);
    const pad = (n: number): string => (n < 10 ? '0' + n.toString() : n.toString());
    return (d.getMonth() + 1).toString() + '/' + d.getDate().toString() + ' ' +
      pad(d.getHours()) + ':' + pad(d.getMinutes());
  }

  build() {
    Column() {
      Row() {
        Text(t("我的目标（") + this.goalItems.length.toString() + '）')
          .fontSize(Theme.FS_BODY).fontWeight(FontWeight.Medium)
          .fontColor(Theme.TEXT).layoutWeight(1)
        Button(this.goalShowAdd ? t("收起") : t("+ 新目标"))
          .fontSize(Theme.FS_SMALL).fontColor(Theme.PRIMARY)
          .height(32)
          .padding({ left: 12, right: 12 })
          .backgroundColor(Theme.PRIMARY_LIGHT)
          .borderRadius(Theme.RADIUS_MD)
          .onClick(() => { this.goalShowAdd = !this.goalShowAdd; })
      }
      .width('100%').alignItems(VerticalAlign.Center).margin({ bottom: Theme.SP_MD })

      if (this.goalShowAdd) {
        Column() {
          TextInput({ placeholder: t("目标，例如：掌握定积分的应用"), text: this.goalTitle })
            .width('100%').height(40).fontSize(Theme.FS_SMALL)
            .backgroundColor(Theme.INPUT_BG).borderRadius(Theme.RADIUS_MD)
            .onChange((v: string) => { this.goalTitle = v; })
          TextInput({ placeholder: t("科目（留空用当前会话课程）"), text: this.goalCourse })
            .width('100%').height(40).fontSize(Theme.FS_SMALL)
            .backgroundColor(Theme.INPUT_BG).borderRadius(Theme.RADIUS_MD)
            .margin({ top: 6 })
            .onChange((v: string) => { this.goalCourse = v; })
          Text(t("周期"))
            .fontSize(Theme.FS_TINY).fontColor(Theme.TEXT_HINT)
            .width('100%').margin({ top: 8 })
          Row() {
            this.periodChip(t("每天"), GoalPeriod.DAILY)
            this.periodChip(t("每周"), GoalPeriod.WEEKLY)
            this.periodChip(t("每月"), GoalPeriod.MONTHLY)
          }
          .width('100%').margin({ top: 4 })
          Text(t("场景"))
            .fontSize(Theme.FS_TINY).fontColor(Theme.TEXT_HINT)
            .width('100%').margin({ top: 8 })
          Row() {
            this.sceneChip(t("不限"), 'all')
            this.sceneChip(t("课堂"), StudyScene.IN_CLASS)
            this.sceneChip(t("课下"), StudyScene.AFTER_CLASS)
          }
          .width('100%').margin({ top: 4 })
          TextInput({ placeholder: t("每周期可投入分钟数"), text: this.goalMinutes })
            .width('100%').height(40).fontSize(Theme.FS_SMALL)
            .type(InputType.Number)
            .backgroundColor(Theme.INPUT_BG).borderRadius(Theme.RADIUS_MD)
            .margin({ top: 8 })
            .onChange((v: string) => { this.goalMinutes = v; })
          TextInput({ placeholder: t("补充要求（可选）"), text: this.goalNote })
            .width('100%').height(40).fontSize(Theme.FS_SMALL)
            .backgroundColor(Theme.INPUT_BG).borderRadius(Theme.RADIUS_MD)
            .margin({ top: 6 })
            .onChange((v: string) => { this.goalNote = v; })
          Button(t("保存目标"))
            .width('100%').height(40).fontSize(Theme.FS_SMALL)
            .backgroundColor(Theme.PRIMARY)
            .fontColor(Theme.ON_PRIMARY)
            .borderRadius(Theme.RADIUS_MD)
            .margin({ top: Theme.SP_MD })
            .onClick(() => { this.addGoal(); })
        }
        .width('100%').padding(Theme.SP_LG)
        .backgroundColor(Theme.CARD).borderRadius(Theme.RADIUS_LG)
        .margin({ bottom: Theme.SP_MD })
      }

      if (this.goalItems.length === 0) {
        Text(t("还没有目标，点「+ 新目标」添加"))
          .fontSize(Theme.FS_SMALL).fontColor(Theme.TEXT_HINT)
          .width('100%').textAlign(TextAlign.Center)
          .margin({ top: Theme.SP_LG, bottom: Theme.SP_LG })
      }

      ForEach(this.goalItems, (goal: StudyGoal) => {
        Column() {
          Row() {
            Text(goal.done ? '✓ ' : '') 
              .fontSize(Theme.FS_SMALL).fontColor(Theme.SUCCESS)
            Text(goal.title)
              .fontSize(Theme.FS_BODY).fontColor(Theme.TEXT)
              .fontWeight(FontWeight.Medium).layoutWeight(1)
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            if (this.plansOf(goal.id).length > 0) {
              SymbolGlyph($r('sys.symbol.chevron_right'))
                .fontSize(14)
                .fontColor([Theme.TEXT_HINT])
                .rotate({ angle: this.goalExpandedId === goal.id ? 90 : 0 })
                .animation({ duration: 220, curve: Curve.EaseInOut })
            }
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
          .onClick(() => {
            if (this.goalExpandedId === goal.id) {
              this.goalExpandedId = '';
            } else if (this.plansOf(goal.id).length > 0) {
              this.goalExpandedId = goal.id;
            }
          })
          Text(GoalPeriod.label(goal.period) + ' · ' + goal.course + ' · ' +
            (goal.scene === 'all' ? t("课堂内+课下") : SceneUtil.label(goal.scene)) +
            t(" · 每周期 ") + goal.minutesPerPeriod.toString() + t(" 分钟"))
            .fontSize(Theme.FS_TINY).fontColor(Theme.TEXT_SECONDARY)
            .width('100%').margin({ top: 4 })
          if (goal.note.length > 0) {
            Text(t("备注：") + goal.note)
              .fontSize(Theme.FS_TINY).fontColor(Theme.TEXT_HINT)
              .width('100%').margin({ top: 2 })
          }
          Row() {
            Button(this.goalBusyId === goal.id ? t("生成中…") : t("按画像生成计划"))
              .fontSize(Theme.FS_TINY).height(32).layoutWeight(1)
              .fontColor(Theme.ON_PRIMARY)
              .backgroundColor(this.goalBusyId === goal.id ? Theme.TEXT_HINT : Theme.PRIMARY)
              .borderRadius(Theme.RADIUS_MD)
              .enabled(this.goalBusyId.length === 0)
              .onClick(() => { this.generate(goal); })
            Blank().width(6)
            Button(goal.done ? t("标记未完成") : t("标记完成"))
              .fontSize(Theme.FS_TINY).height(32).layoutWeight(1)
              .backgroundColor(Theme.SUCCESS_LIGHT).fontColor(Theme.SUCCESS)
              .borderRadius(Theme.RADIUS_MD)
              .onClick(() => { this.toggleDone(goal); })
            Blank().width(6)
            Button(t("删除"))
              .fontSize(Theme.FS_TINY).height(32).layoutWeight(1)
              .backgroundColor(Theme.DANGER_LIGHT).fontColor(Theme.DANGER)
              .borderRadius(Theme.RADIUS_MD)
              .onClick(() => { this.confirmRemoveGoal(goal); })
          }
          .width('100%').margin({ top: Theme.SP_SM })

          // 历史计划（可回看）
          if (this.goalExpandedId === goal.id) {
            Column() {
              if (this.goalResultGoalId === goal.id && this.goalResult.error.length > 0) {
                Text(this.goalResult.error)
                  .fontSize(Theme.FS_TINY).fontColor(Theme.DANGER)
                  .width('100%').margin({ bottom: 6 })
              }
              ForEach(this.plansOf(goal.id), (p: StudyPlan) => {
                Column() {
                  Row() {
                    Text(p.source.length > 0 ? p.source : (p.degraded ? t("本地排期算法") : t("云端生成")))
                      .fontSize(Theme.FS_TINY)
                      .fontColor(p.degraded ? Theme.WARNING : Theme.PRIMARY)
                      .fontWeight(FontWeight.Bold).layoutWeight(1)
                    Text(this.dateText(p.generatedAt))
                      .fontSize(Theme.FS_TINY).fontColor(Theme.TEXT_HINT)
                  }
                  .width('100%')
                  Text(p.content)
                    .fontSize(Theme.FS_SMALL).fontColor(Theme.TEXT)
                    .width('100%').margin({ top: 6 })
                  Text(p.citation)
                    .fontSize(Theme.FS_TINY).fontColor(Theme.ACCENT)
                    .width('100%').margin({ top: 6 })
                }
                .width('100%').padding(Theme.SP_MD)
                .backgroundColor(Theme.INPUT_BG).borderRadius(Theme.RADIUS_MD)
                .margin({ top: 6 })
              }, (p: StudyPlan) => p.id)
              if (this.plansOf(goal.id).length === 0) {
                Text(t("暂无计划，点上方按钮生成。"))
                  .fontSize(Theme.FS_TINY).fontColor(Theme.TEXT_HINT)
                  .width('100%').margin({ top: 6 })
              }
            }
            .width('100%').margin({ top: Theme.SP_SM })
          } else if (this.plansOf(goal.id).length > 0) {
            Button(t("查看已有 ") + this.plansOf(goal.id).length.toString() + t(" 份计划"))
              .fontSize(Theme.FS_TINY).fontColor(Theme.PRIMARY)
              .backgroundColor(Theme.PRIMARY_LIGHT)
              .height(28).padding({ left: 10, right: 10 })
              .borderRadius(Theme.RADIUS_SM)
              .margin({ top: 8 })
              .onClick(() => { this.goalExpandedId = goal.id; })
          }
        }
        .width('100%').padding(Theme.SP_LG)
        .backgroundColor(Theme.CARD).borderRadius(Theme.RADIUS_LG)
        .margin({ bottom: Theme.SP_SM })
      }, (goal: StudyGoal) => goal.id)
    }
    .opacity(this.language.length >= 0 ? 1 : 1)
    .width('100%')
  }

  @Builder
  periodChip(label: string, value: string) {
    Button(label)
      .fontSize(Theme.FS_TINY)
      .fontColor(this.goalPeriod === value ? Theme.ON_PRIMARY : Theme.TEXT_SECONDARY)
      .backgroundColor(this.goalPeriod === value ? Theme.PRIMARY : Theme.BG)
      .height(30)
      .padding({ left: 12, right: 12 })
      .borderRadius(Theme.RADIUS_SM).margin({ right: 8 })
      .onClick(() => { this.goalPeriod = value; })
  }

  @Builder
  sceneChip(label: string, value: string) {
    Button(label)
      .fontSize(Theme.FS_TINY)
      .fontColor(this.goalScene === value ? Theme.ON_PRIMARY : Theme.TEXT_SECONDARY)
      .backgroundColor(this.goalScene === value ? Theme.PRIMARY : Theme.BG)
      .height(30)
      .padding({ left: 12, right: 12 })
      .borderRadius(Theme.RADIUS_SM).margin({ right: 8 })
      .onClick(() => { this.goalScene = value; })
  }
}
