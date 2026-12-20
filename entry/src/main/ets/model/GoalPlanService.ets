// GoalPlanService.ets
// 需求 3：用户设置定期目标 → 云端大模型结合本地画像生成符合个人的学习计划。
// 需求 4：计划必须区分「课堂内」与「课下」，并在目标本身带场景时使用。
//
// 【数据诚实】未配置云端或调用失败时，改用确定性「本地排期算法」：
//   结合 GoalStore 目标参数（周期/时长/科目/场景）、ReviewScheduler 排程
//   （今日到期卡、高 lapses 遗忘卡）与 ProfileSnapshotStore 画像薄弱维度，
//   按时间预算拆分课堂内/课下任务，明确标注「本地排期算法」，不假装是 AI 生成。
// 【需求 1 闭环】每次生成都读取本地画像快照；生成后保存计划与引用维度，可回看。

import { StudySession, StudyScene, ReviewCard, VerifyState } from './DataModels';
import { StudyGoal, StudyPlan, PlanResult, GoalPeriod, GoalStore } from './GoalStore';
import { SceneUtil } from './DataModels';
import { CloudLLMService, LLMResult } from './CloudLLMService';
import { LLMConfig, LLMConfigService } from './LLMConfigService';
import { ProfileSnapshotStore } from './ProfileSnapshotStore';
import { LearnerProfile, ProfileDim } from './LearnerProfile';
import { PromptBuilder, PromptBundle } from './PromptBuilder';
import { AIService } from './AIService';
import { ReviewScheduler, ReviewSchedule } from './ReviewScheduler';
import { MaterialStore, MaterialItem } from './MaterialStore';
import { t } from './I18nService';

interface PlanTask {
  title: string;
  minutes: number;
  detail: string;
}

export class GoalPlanService {

  static async generate(goal: StudyGoal, sessions: StudySession[],
                        config: LLMConfig, cancelKey: string = ''): Promise<PlanResult> {
    const profile: LearnerProfile = await ProfileSnapshotStore.resolve(sessions);
    if (cancelKey.length > 0 && CloudLLMService.isCancelled(cancelKey)) {
      return { ok: false, plan: null, source: '', degraded: false, error: t('请求已取消'), cancelled: true };
    }
    const goalText: string = GoalPlanService.describeGoal(goal);
    const bundle: PromptBundle = PromptBuilder.goalPlan(goalText, profile);

    const canCloud: boolean = LLMConfigService.isFeatureEnabled(config, 'goalPlan');
    if (!canCloud) {
      let reason: string = t('目标与学习计划的云端调用已在详细功能设置中关闭');
      if (!config.enabled) {
        reason = t('云端大模型已关闭');
      } else if (!LLMConfigService.ready(config)) {
        reason = t('云端配置不完整');
      }
      const fallback: PlanResult = await GoalPlanService.localSchedule(goal, sessions, profile,
        reason);
      if (cancelKey.length > 0 && CloudLLMService.isCancelled(cancelKey)) {
        return { ok: false, plan: null, source: '', degraded: false, error: t('请求已取消'), cancelled: true };
      }
      return await GoalPlanService.persist(fallback);
    }

    const result: LLMResult = await CloudLLMService.chat(bundle.messages, config, false, [], cancelKey);
    if (!result.ok) {
      // 用户主动取消时不再生成降级计划
      if (result.cancelled === true ||
        (cancelKey.length > 0 && CloudLLMService.isCancelled(cancelKey))) {
        return { ok: false, plan: null, source: '', degraded: false, error: t('请求已取消'), cancelled: true };
      }
      const fallback: PlanResult = await GoalPlanService.localSchedule(goal, sessions, profile,
        result.error);
      if (cancelKey.length > 0 && CloudLLMService.isCancelled(cancelKey)) {
        return { ok: false, plan: null, source: '', degraded: false, error: t('请求已取消'), cancelled: true };
      }
      return await GoalPlanService.persist(fallback);
    }
    if (result.content.trim().length === 0) {
      const fallback: PlanResult = await GoalPlanService.localSchedule(goal, sessions, profile,
        t('云端返回内容为空'));
      if (cancelKey.length > 0 && CloudLLMService.isCancelled(cancelKey)) {
        return { ok: false, plan: null, source: '', degraded: false, error: t('请求已取消'), cancelled: true };
      }
      return await GoalPlanService.persist(fallback);
    }

    const plan: StudyPlan = {
      id: 'plan-' + Date.now().toString(),
      goalId: goal.id,
      goalTitle: goal.title,
      content: result.content.trim(),
      generatedAt: Date.now(),
      source: t('云端生成'),
      degraded: false,
      citation: bundle.citation,
      usedDimensions: bundle.usedDimensions,
      webUsed: false
    };
    const saved: boolean = await GoalStore.addPlan(plan);
    if (!saved) {
      return {
        ok: false, plan: null, source: t('云端生成'), degraded: false,
        error: t('计划保存失败，请重试')
      };
    }
    return {
      ok: true, plan: plan, source: t('云端生成'), degraded: false, error: ''
    };
  }

  private static async persist(result: PlanResult): Promise<PlanResult> {
    if (result.plan === null) {
      return result;
    }
    const saved: boolean = await GoalStore.addPlan(result.plan);
    if (!saved) {
      return {
        ok: false, plan: null, source: result.source, degraded: result.degraded,
        error: t('计划保存失败，请重试')
      };
    }
    return result;
  }

  private static describeGoal(goal: StudyGoal): string {
    const scene: string = goal.scene === 'all' ? t('课堂内与课下都要覆盖')
      : t('{0}为主', SceneUtil.label(goal.scene));
    return t('目标：') + goal.title + t('；周期：') + GoalPeriod.label(goal.period) +
      t('；科目：') + (goal.course.length > 0 ? goal.course : t('未指定')) +
      t('；每周期可投入 ') + goal.minutesPerPeriod.toString() + t(' 分钟；场景：') + scene +
      (goal.note.length > 0 ? t('；补充要求：') + goal.note : '');
  }

  // 与目标科目匹配的会话；未填科目或无匹配时使用全部会话
  private static matchedSessions(goal: StudyGoal, sessions: StudySession[]): StudySession[] {
    const course: string = goal.course.trim();
    if (course.length === 0) {
      return sessions;
    }
    const matched: StudySession[] = [];
    for (const s of sessions) {
      if (s.course.trim() === course) {
        matched.push(s);
      }
    }
    return matched.length > 0 ? matched : sessions;
  }

  // 按权重把总分钟数分配到各任务（最小分配 + 最大余数法），保证总和严格等于预算
  private static allocate(weights: number[], total: number): number[] {
    const out: number[] = [];
    for (let i = 0; i < weights.length; i++) {
      out.push(0);
    }
    if (total <= 0 || weights.length === 0) {
      return out;
    }
    const activeIndices: number[] = [];
    let weightSum: number = 0;
    for (let i = 0; i < weights.length; i++) {
      if (weights[i] > 0) {
        activeIndices.push(i);
        weightSum += weights[i];
      }
    }
    const activeCount: number = activeIndices.length;
    if (activeCount === 0 || weightSum <= 0) {
      return out;
    }
    // 预算不足以保证每项 1 分钟时，按权重从高到低优先分配 1 分钟，总和仍等于预算
    if (total < activeCount) {
      const sortedIdx: number[] = activeIndices.slice();
      sortedIdx.sort((a: number, b: number) => weights[b] - weights[a]);
      for (let k = 0; k < total; k++) {
        out[sortedIdx[k]] = 1;
      }
      return out;
    }
    const minEach: number = total >= activeCount * 5 ? 5 : 1;
    const remaining: number = total - minEach * activeCount;
    const fractional: number[] = [];
    const fracOrder: number[] = [];
    for (const i of activeIndices) {
      out[i] = minEach;
      fractional[i] = 0;
    }
    for (let i = 0; i < weights.length; i++) {
      if (weights[i] <= 0) {
        continue;
      }
      const raw: number = remaining * weights[i] / weightSum;
      const floor: number = Math.floor(raw);
      out[i] += floor;
      fractional[i] = raw - floor;
      fracOrder.push(i);
    }
    let used: number = 0;
    for (const i of activeIndices) {
      used += out[i];
    }
    // 剩余不足 1 分钟的余数按小数部分从大到小依次补 1，保证总和恰好等于 total
    fracOrder.sort((a: number, b: number) => fractional[b] - fractional[a]);
    let left: number = total - used;
    for (let k = 0; k < fracOrder.length && left > 0; k++) {
      out[fracOrder[k]] += 1;
      left--;
    }
    return out;
  }

  // 读取画像薄弱维度（低置信度 / 曾被标疑 / 曾修正）与掌握度中需巩固的数量
  private static weakSummary(profile: LearnerProfile): string {
    const parts: string[] = [];
    for (const d of profile.dimensions) {
      if (d.key === ProfileDim.WEAK) {
        for (const s of d.slices) {
          if (s.label !== t('直接确认') && s.count > 0 && parts.length < 2) {
            parts.push(s.label + ' ' + s.count.toString() + t(' 条'));
          }
        }
      }
    }
    return parts.join(t('、'));
  }

  private static masteryPending(profile: LearnerProfile): string {
    for (const d of profile.dimensions) {
      if (d.key === ProfileDim.MASTERY) {
        const parts: string[] = [];
        for (const s of d.slices) {
          if ((s.label.indexOf(t('未掌握')) >= 0 || s.label.indexOf(t('需巩固')) >= 0) && s.count > 0) {
            parts.push(s.label + ' ' + s.count.toString() + t(' 张'));
          }
        }
        return parts.join(t('、'));
      }
    }
    return '';
  }

  // 确定性本地排期算法（无生成式模型参与）
  private static async localSchedule(goal: StudyGoal, sessions: StudySession[],
                                     profile: LearnerProfile,
                                     reason: string): Promise<PlanResult> {
    const now: number = Date.now();
    const scoped: StudySession[] = GoalPlanService.matchedSessions(goal, sessions);

    // 1) ReviewScheduler：今日到期卡 + 高 lapses / 低 ease 遗忘卡
    const schedules: Record<string, ReviewSchedule> = await ReviewScheduler.loadAll();
    let dueCount: number = 0;
    let lapseCardCount: number = 0;
    let lapseTotal: number = 0;
    let lowEaseCount: number = 0;
    for (const s of scoped) {
      const cards: ReviewCard[] = AIService.generateReviewCards(s.notes);
      for (const card of cards) {
        const sch: ReviewSchedule | undefined = schedules[card.id];
        const dueAt: number = sch !== undefined && sch !== null ? sch.dueAt : 0;
        if (ReviewScheduler.isDue(dueAt, now)) {
          dueCount++;
        }
        if (sch !== undefined && sch !== null) {
          if (sch.lapses > 0) {
            lapseCardCount++;
            lapseTotal += sch.lapses;
          }
          if (sch.ease < 2.2) {
            lowEaseCount++;
          }
        }
      }
    }

    // 2) 未确认入库的笔记数
    let unconfirmedCount: number = 0;
    for (const s of scoped) {
      for (const note of s.notes) {
        if (note.verify !== VerifyState.CONFIRMED && note.verify !== VerifyState.CORRECTED) {
          unconfirmedCount++;
        }
      }
    }

    // 3) 近 7 天新增资料数（新资料阅读）
    const materials: MaterialItem[] = await MaterialStore.all();
    const weekAgo: number = now - 7 * 24 * 60 * 60 * 1000;
    let freshMaterials: number = 0;
    for (const m of materials) {
      if (m.createdAt >= weekAgo) {
        freshMaterials++;
      }
    }

    // 4) 时间预算拆分：按目标场景只在对应场景内排期；不限场景时同时给出课堂内与课下
    const totalMinutes: number = Math.max(10, goal.minutesPerPeriod);
    const includeIn: boolean = goal.scene !== StudyScene.AFTER_CLASS;
    const includeAfter: boolean = goal.scene !== StudyScene.IN_CLASS;
    let inRatio: number = 0.4;
    if (goal.scene === StudyScene.IN_CLASS) {
      inRatio = 1.0;
    } else if (goal.scene === StudyScene.AFTER_CLASS) {
      inRatio = 0.0;
    }
    let inMinutes: number = Math.round(totalMinutes * inRatio);
    if (includeIn && includeAfter) {
      if (inMinutes < 5) {
        inMinutes = 5;
      }
      if (totalMinutes - inMinutes < 5) {
        inMinutes = totalMinutes - 5;
      }
      if (inMinutes < 5) {
        inMinutes = 5;
      }
    }
    const afterMinutes: number = includeAfter ? (includeIn ? totalMinutes - inMinutes : totalMinutes) : 0;
    if (includeIn && !includeAfter) {
      inMinutes = totalMinutes;
    }

    // 课堂内：轻量采集 + 存疑标记
    const inWeights: number[] = [3, 2];
    const inAlloc: number[] = GoalPlanService.allocate(inWeights, inMinutes);
    const inTasks: PlanTask[] = [
      {
        title: t('轻量采集'),
        minutes: inAlloc[0],
        detail: t('课上只做低负担采集：拍照识别板书或开启语音转写，不逐字整理。')
      },
      {
        title: t('标记存疑'),
        minutes: inAlloc[1],
        detail: t('没听懂的地方随手记下或标为存疑，留到课下复核，不打断听课节奏。')
      }
    ];

    // 课下固定顺序：到期复习 → 遗忘疑点 → 未确认入库 → 新资料阅读
    const hasDue: boolean = dueCount > 0;
    const hasLapse: boolean = lapseCardCount > 0 || lowEaseCount > 0;
    const hasUnconfirmed: boolean = unconfirmedCount > 0;
    const hasReading: boolean = freshMaterials > 0;
    let afterTasks: PlanTask[] = [];

    if (!hasDue && !hasLapse && !hasUnconfirmed && !hasReading) {
      // 无数据时给出基础保底排期（仍为本地确定性规则）
      const baseWeights: number[] = [1, 1];
      const baseAlloc: number[] = GoalPlanService.allocate(baseWeights, afterMinutes);
      afterTasks = [
        {
          title: t('浏览已确认记录'),
          minutes: baseAlloc[0],
          detail: t('当前无到期卡、无遗忘记录与未确认笔记，先回看已确认入库内容。')
        },
        {
          title: t('预习或补充资料'),
          minutes: baseAlloc[1],
          detail: t('资料库暂无新增资料，可先阅读教材或导入新资料。')
        }
      ];
    } else {
      const weights: number[] = [
        hasDue ? dueCount : 0,
        hasLapse ? Math.max(lapseCardCount, lowEaseCount) : 0,
        hasUnconfirmed ? unconfirmedCount : 0,
        hasReading ? freshMaterials : 0
      ];
      const alloc: number[] = GoalPlanService.allocate(weights, afterMinutes);
      if (hasDue) {
        afterTasks.push({
          title: t('到期复习'),
          minutes: alloc[0],
          detail: t('按间隔重复排程完成今日到期的 {0} 张复习卡，优先处理已到期/新卡。', dueCount.toString())
        });
      }
      if (hasLapse) {
        let detail: string = t('重点重做遗忘卡：');
        if (lapseCardCount > 0) {
          detail = detail + t('{0} 张卡累计遗忘 {1} 次', lapseCardCount.toString(), lapseTotal.toString());
        }
        if (lowEaseCount > 0) {
          detail = detail + (lapseCardCount > 0 ? t('，') : '') +
            t('{0} 张卡难度因子低于 2.2', lowEaseCount.toString());
        }
        detail = detail + t('；逐张回看原文并口述答案。');
        afterTasks.push({
          title: t('遗忘疑点'),
          minutes: alloc[1],
          detail: detail
        });
      }
      if (hasUnconfirmed) {
        afterTasks.push({
          title: t('未确认入库'),
          minutes: alloc[2],
          detail: t('在笔记页逐条核对 {0} 条未确认/待确认记录，确认或修正后再入库。', unconfirmedCount.toString())
        });
      }
      if (hasReading) {
        afterTasks.push({
          title: t('新资料阅读'),
          minutes: alloc[3],
          detail: t('阅读近 7 天新增的 {0} 份资料，摘记要点后可加入资料库整理。', freshMaterials.toString())
        });
      }
    }

    const period: string = GoalPeriod.label(goal.period);
    const course: string = goal.course.length > 0 ? goal.course : t('当前课程');
    const sceneText: string = goal.scene === 'all' ? t('课堂内与课下')
      : SceneUtil.label(goal.scene);
    const weakText: string = GoalPlanService.weakSummary(profile);
    const masteryText: string = GoalPlanService.masteryPending(profile);

    const lines: string[] = [];
    lines.push(t('【本地排期算法 · 端侧确定性排期，非云端大模型生成】'));
    lines.push(t('原因：{0}。以下依据本机目标参数、复习排程与画像统计排期。', reason));
    lines.push('');
    lines.push(t('目标：') + goal.title + '（' + course + ' · ' + period + t(' · 场景：') + sceneText +
      t(' · 每周期 ') + totalMinutes.toString() + t(' 分钟）'));
    lines.push(t('排期依据：今日到期卡 ') + dueCount.toString() + t(' 张；遗忘卡 ') +
      lapseCardCount.toString() + t(' 张（累计遗忘 ') + lapseTotal.toString() +
      t(' 次）；低难度因子卡 ') + lowEaseCount.toString() + t(' 张；未确认笔记 ') +
      unconfirmedCount.toString() + t(' 条；近 7 天新增资料 ') + freshMaterials.toString() + t(' 份。'));
    lines.push(t('画像参考：薄弱环节 ') + (weakText.length > 0 ? weakText : t('暂无统计')) +
      (masteryText.length > 0 ? t('；掌握度待巩固 ') + masteryText : ''));

    if (includeIn) {
      lines.push('');
      lines.push(t('【课堂内】（约 {0} 分钟）', inMinutes.toString()));
      for (let i = 0; i < inTasks.length; i++) {
        const task: PlanTask = inTasks[i];
        lines.push((i + 1).toString() + '. ' + task.title + t('（约 ') + task.minutes.toString() +
          t(' 分钟）：') + task.detail);
      }
    }

    if (includeAfter) {
      lines.push('');
      lines.push(t('【课下】（约 {0} 分钟）', afterMinutes.toString()));
      for (let i = 0; i < afterTasks.length; i++) {
        const task: PlanTask = afterTasks[i];
        lines.push((i + 1).toString() + '. ' + task.title + t('（约 ') + task.minutes.toString() +
          t(' 分钟）：') + task.detail);
      }
    }

    lines.push('');
    lines.push(t('说明：以上为可解释的确定性排期，所有任务均来自本机数据；开启并配置云端大模型后可生成结合画像的个性化计划。'));

    const source: string = t('本地排期算法');
    const localDims: string[] = [ProfileDim.COURSE, ProfileDim.SCENE,
      ProfileDim.WEAK, ProfileDim.MASTERY];
    const plan: StudyPlan = {
      id: 'plan-local-' + Date.now().toString(),
      goalId: goal.id,
      goalTitle: goal.title,
      content: lines.join('\n'),
      generatedAt: now,
      source: source,
      degraded: true,
      citation: PromptBuilder.citation(localDims),
      usedDimensions: localDims,
      webUsed: false
    };
    return {
      ok: true, plan: plan, source: source, degraded: true,
      error: t('云端未参与：') + reason
    };
  }
}
