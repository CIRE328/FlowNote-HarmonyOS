// GoalPanel.ets
// 需求 3：设置定期目标 → 云端大模型结合本地画像生成符合个人的学习计划。
// 需求 4：目标自带场景（课堂 / 课下 / 全部），计划正文明确分课堂内与课下两段。
//
// 【数据诚实】计划标注「云端生成 / 本地排期算法」与引用维度；
//   本地排期算法为确定性规则，界面明确告知原因。
// 【用户可控】目标可新增、标记完成、删除；计划可回看历史。

import { StudySession, StudyScene, SceneUtil } from '../model/DataModels';
import { Theme } from './Theme';
import { StudyGoal, StudyPlan, PlanResult, GoalPeriod, GoalStore,
         emptyPlanResult } from '../model/GoalStore';
import { GoalPlanService } from '../model/GoalPlanService';
import { LLMConfigService, LLMConfig } from '../model/LLMConfigService';
import { CloudLLMService } from '../model/CloudLLMService';
import { promptAction } from '@kit.ArkUI';

@Component
export struct GoalPanel {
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

  aboutToAppear(): void {
    this.loadGoals();
  }

  aboutToDisappear(): void {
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
      promptAction.showToast({ message: '请填写目标名称', duration: 1800 });
      return;
    }
    const minutes: number = parseInt(this.goalMinutes, 10);
    if (isNaN(minutes) || minutes < 10 || minutes > 2000) {
      promptAction.showToast({ message: '每周期投入分钟数需为 10~2000 的数字', duration: 2200 });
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
      await GoalStore.addGoal(goal);
      this.goalTitle = '';
      this.goalCourse = '';
      this.goalNote = '';
      this.goalShowAdd = false;
      await this.loadGoals();
      promptAction.showToast({ message: '目标已保存', duration: 1800 });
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
    await GoalStore.updateGoal(updated);
    await this.loadGoals();
  }

  private confirmRemoveGoal(goal: StudyGoal): void {
    AlertDialog.show({
      title: '删除目标',
      message: '删除「' + goal.title + '」将同时移除它的历史计划，确定删除吗？',
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: '取消',
        action: () => {}
      },
      secondaryButton: {
        value: '删除',
        fontColor: Theme.DANGER,
        action: () => { this.removeGoal(goal.id); }
      }
    });
  }

  private async removeGoal(id: string): Promise<void> {
    await GoalStore.removeGoal(id);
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
    this.goalBusyId = goal.id;
    this.goalResultGoalId = goal.id;
    this.goalExpandedId = goal.id;
    this.goalResult = emptyPlanResult();
    promptAction.showToast({ message: '正在结合画像生成计划…', duration: 1500 });
    try {
      const config: LLMConfig = await LLMConfigService.load();
      CloudLLMService.resetCancel('goal-plan');
      const result: PlanResult = await GoalPlanService.generate(goal, this.sessions, config, 'goal-plan');
      this.goalResult = result;
      await this.loadGoals();
    } catch (error) {
      const failed: PlanResult = emptyPlanResult();
      failed.error = '生成失败，请重试';
      this.goalResult = failed;
    } finally {
      this.goalBusyId = '';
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
        Text('我的目标（' + this.goalItems.length.toString() + '）')
          .fontSize(Theme.FS_BODY).fontWeight(FontWeight.Medium)
          .fontColor(Theme.TEXT).layoutWeight(1)
        Text(this.goalShowAdd ? '收起' : '+ 新目标')
          .fontSize(Theme.FS_SMALL).fontColor(Theme.PRIMARY)
          .padding({ left: 12, right: 12, top: 6, bottom: 6 })
          .backgroundColor(Theme.PRIMARY_LIGHT)
          .borderRadius(Theme.RADIUS_MD)
          .onClick(() => { this.goalShowAdd = !this.goalShowAdd; })
      }
      .width('100%').alignItems(VerticalAlign.Center).margin({ bottom: Theme.SP_MD })

      if (this.goalShowAdd) {
        Column() {
          TextInput({ placeholder: '目标，例如：掌握定积分的应用', text: this.goalTitle })
            .width('100%').height(40).fontSize(Theme.FS_SMALL)
            .backgroundColor(Theme.INPUT_BG).borderRadius(Theme.RADIUS_MD)
            .onChange((v: string) => { this.goalTitle = v; })
          TextInput({ placeholder: '科目（留空用当前会话课程）', text: this.goalCourse })
            .width('100%').height(40).fontSize(Theme.FS_SMALL)
            .backgroundColor(Theme.INPUT_BG).borderRadius(Theme.RADIUS_MD)
            .margin({ top: 6 })
            .onChange((v: string) => { this.goalCourse = v; })
          Text('周期')
            .fontSize(Theme.FS_TINY).fontColor(Theme.TEXT_HINT)
            .width('100%').margin({ top: 8 })
          Row() {
            this.periodChip('每天', GoalPeriod.DAILY)
            this.periodChip('每周', GoalPeriod.WEEKLY)
            this.periodChip('每月', GoalPeriod.MONTHLY)
          }
          .width('100%').margin({ top: 4 })
          Text('场景')
            .fontSize(Theme.FS_TINY).fontColor(Theme.TEXT_HINT)
            .width('100%').margin({ top: 8 })
          Row() {
            this.sceneChip('不限', 'all')
            this.sceneChip('课堂', StudyScene.IN_CLASS)
            this.sceneChip('课下', StudyScene.AFTER_CLASS)
          }
          .width('100%').margin({ top: 4 })
          TextInput({ placeholder: '每周期可投入分钟数', text: this.goalMinutes })
            .width('100%').height(40).fontSize(Theme.FS_SMALL)
            .backgroundColor(Theme.INPUT_BG).borderRadius(Theme.RADIUS_MD)
            .margin({ top: 8 })
            .onChange((v: string) => { this.goalMinutes = v; })
          TextInput({ placeholder: '补充要求（可选）', text: this.goalNote })
            .width('100%').height(40).fontSize(Theme.FS_SMALL)
            .backgroundColor(Theme.INPUT_BG).borderRadius(Theme.RADIUS_MD)
            .margin({ top: 6 })
            .onChange((v: string) => { this.goalNote = v; })
          Button('保存目标')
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
        Text('还没有目标，点「+ 新目标」添加')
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
          }
          .width('100%')
          Text(GoalPeriod.label(goal.period) + ' · ' + goal.course + ' · ' +
            (goal.scene === 'all' ? '课堂内+课下' : SceneUtil.label(goal.scene)) +
            ' · 每周期 ' + goal.minutesPerPeriod.toString() + ' 分钟')
            .fontSize(Theme.FS_TINY).fontColor(Theme.TEXT_SECONDARY)
            .width('100%').margin({ top: 4 })
          if (goal.note.length > 0) {
            Text('备注：' + goal.note)
              .fontSize(Theme.FS_TINY).fontColor(Theme.TEXT_HINT)
              .width('100%').margin({ top: 2 })
          }
          Row() {
            Button(this.goalBusyId === goal.id ? '生成中…' : '按画像生成计划')
              .fontSize(Theme.FS_TINY).height(32).layoutWeight(1)
              .fontColor(Theme.ON_PRIMARY)
              .backgroundColor(this.goalBusyId === goal.id ? Theme.TEXT_HINT : Theme.PRIMARY)
              .borderRadius(Theme.RADIUS_MD)
              .enabled(this.goalBusyId.length === 0)
              .onClick(() => { this.generate(goal); })
            Blank().width(6)
            Button(goal.done ? '标记未完成' : '标记完成')
              .fontSize(Theme.FS_TINY).height(32).layoutWeight(1)
              .backgroundColor(Theme.SUCCESS_LIGHT).fontColor(Theme.SUCCESS)
              .borderRadius(Theme.RADIUS_MD)
              .onClick(() => { this.toggleDone(goal); })
            Blank().width(6)
            Button('删除')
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
                    Text(p.source.length > 0 ? p.source : (p.degraded ? '本地排期算法' : '云端生成'))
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
                Text('暂无计划，点上方按钮生成。')
                  .fontSize(Theme.FS_TINY).fontColor(Theme.TEXT_HINT)
                  .width('100%').margin({ top: 6 })
              }
            }
            .width('100%').margin({ top: Theme.SP_SM })
          } else if (this.plansOf(goal.id).length > 0) {
            Text('已有 ' + this.plansOf(goal.id).length.toString() + ' 份计划，点击标题查看')
              .fontSize(Theme.FS_TINY).fontColor(Theme.PRIMARY)
              .width('100%').margin({ top: 6 })
              .onClick(() => { this.goalExpandedId = goal.id; })
          }
        }
        .width('100%').padding(Theme.SP_LG)
        .backgroundColor(Theme.CARD).borderRadius(Theme.RADIUS_LG)
        .margin({ bottom: Theme.SP_SM })
      }, (goal: StudyGoal) => goal.id)
    }
    .width('100%')
  }

  @Builder
  periodChip(label: string, value: string) {
    Text(label)
      .fontSize(Theme.FS_TINY)
      .fontColor(this.goalPeriod === value ? Theme.ON_PRIMARY : Theme.TEXT_SECONDARY)
      .backgroundColor(this.goalPeriod === value ? Theme.PRIMARY : Theme.BG)
      .padding({ left: 12, right: 12, top: 5, bottom: 5 })
      .borderRadius(Theme.RADIUS_SM).margin({ right: 8 })
      .onClick(() => { this.goalPeriod = value; })
  }

  @Builder
  sceneChip(label: string, value: string) {
    Text(label)
      .fontSize(Theme.FS_TINY)
      .fontColor(this.goalScene === value ? Theme.ON_PRIMARY : Theme.TEXT_SECONDARY)
      .backgroundColor(this.goalScene === value ? Theme.PRIMARY : Theme.BG)
      .padding({ left: 12, right: 12, top: 5, bottom: 5 })
      .borderRadius(Theme.RADIUS_SM).margin({ right: 8 })
      .onClick(() => { this.goalScene = value; })
  }
}
