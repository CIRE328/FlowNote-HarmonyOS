// GoalStore.ets
// 「定期目标与学习计划」：需求 3 的数据层。
//
// 【定位】用户设置周期性学习目标（周期 / 科目 / 场景 / 每日时长 / 备注），
//   由云端大模型结合本地画像生成符合个人的计划；计划文本与引用维度一起保存在本机，
//   可回看历史、可标记完成。
// 【数据诚实】计划生成失败或未配置云端时明确降级，不填充假计划；
//   计划里标注「云端生成」与引用了哪些画像维度。

import { StorageService } from './StorageService';
import { t } from './I18nService';

export class GoalPeriod {
  static readonly DAILY: string = 'daily';
  static readonly WEEKLY: string = 'weekly';
  static readonly MONTHLY: string = 'monthly';

  static label(v: string): string {
    if (v === GoalPeriod.WEEKLY) {
      return t('每周');
    }
    if (v === GoalPeriod.MONTHLY) {
      return t('每月');
    }
    return t('每天');
  }

  static all(): string[] {
    return [GoalPeriod.DAILY, GoalPeriod.WEEKLY, GoalPeriod.MONTHLY];
  }
}

export interface StudyGoal {
  id: string;
  title: string;
  course: string;
  scene: string;          // StudyScene；'all' 表示不限场景
  period: string;         // GoalPeriod
  minutesPerPeriod: number;
  note: string;
  createdAt: number;
  done: boolean;
}

export interface StudyPlan {
  id: string;
  goalId: string;
  goalTitle: string;
  content: string;        // 云端生成的计划正文
  generatedAt: number;
  source: string;         // '云端生成' / '本地排期算法'
  degraded: boolean;
  citation: string;
  usedDimensions: string[];
  webUsed: boolean;
}

export interface PlanResult {
  ok: boolean;
  plan: StudyPlan | null;
  source: string;
  degraded: boolean;
  error: string;
  cancelled?: boolean;
}

const KEY_GOALS: string = 'flownote_goals_json';
const KEY_PLANS: string = 'flownote_plans_json';

export class GoalStore {
  // 写操作串行队列，避免并发读-改-写互相覆盖
  private static writeChain: Promise<void> = Promise.resolve();

  private static enqueue(task: () => Promise<void>): Promise<void> {
    const next: Promise<void> = GoalStore.writeChain.then(task, task);
    GoalStore.writeChain = next.then(() => {}, () => {});
    return next;
  }

  static async goals(): Promise<StudyGoal[]> {
    const json: string = await StorageService.getString(KEY_GOALS, '');
    if (json.length === 0) {
      return [];
    }
    try {
      const list: StudyGoal[] = JSON.parse(json) as StudyGoal[];
      return Array.isArray(list) ? list : [];
    } catch (error) {
      await StorageService.putString('flownote_goals_corrupt', json);
      return [];
    }
  }

  static addGoal(goal: StudyGoal): Promise<boolean> {
    let ok: boolean = false;
    return GoalStore.enqueue(async () => {
      const list: StudyGoal[] = await GoalStore.goals();
      list.push(goal);
      ok = await StorageService.putStringChecked(KEY_GOALS, JSON.stringify(list));
    }).then(() => ok);
  }

  static updateGoal(goal: StudyGoal): Promise<boolean> {
    let ok: boolean = false;
    return GoalStore.enqueue(async () => {
      const list: StudyGoal[] = await GoalStore.goals();
      const next: StudyGoal[] = [];
      for (const g of list) {
        if (g.id === goal.id) {
          next.push(goal);
        } else {
          next.push(g);
        }
      }
      ok = await StorageService.putStringChecked(KEY_GOALS, JSON.stringify(next));
    }).then(() => ok);
  }

  static removeGoal(id: string): Promise<boolean> {
    let ok: boolean = false;
    return GoalStore.enqueue(async () => {
      const list: StudyGoal[] = await GoalStore.goals();
      const next: StudyGoal[] = [];
      for (const g of list) {
        if (g.id !== id) {
          next.push(g);
        }
      }
      const goalsOk: boolean =
        await StorageService.putStringChecked(KEY_GOALS, JSON.stringify(next));
      // 同步清理该目标的历史计划，避免留下孤儿计划
      const planList: StudyPlan[] = await GoalStore.plans();
      const nextPlans: StudyPlan[] = [];
      for (const p of planList) {
        if (p.goalId !== id) {
          nextPlans.push(p);
        }
      }
      const plansOk: boolean =
        await StorageService.putStringChecked(KEY_PLANS, JSON.stringify(nextPlans));
      ok = goalsOk && plansOk;
    }).then(() => ok);
  }

  static async plans(): Promise<StudyPlan[]> {
    const json: string = await StorageService.getString(KEY_PLANS, '');
    if (json.length === 0) {
      return [];
    }
    try {
      const list: StudyPlan[] = JSON.parse(json) as StudyPlan[];
      return Array.isArray(list) ? list : [];
    } catch (error) {
      await StorageService.putString('flownote_plans_corrupt', json);
      return [];
    }
  }

  static addPlan(plan: StudyPlan): Promise<boolean> {
    let ok: boolean = false;
    return GoalStore.enqueue(async () => {
      const list: StudyPlan[] = await GoalStore.plans();
      const others: StudyPlan[] = [];
      const same: StudyPlan[] = [];
      for (const p of list) {
        if (p.goalId === plan.goalId) {
          same.push(p);
        } else {
          others.push(p);
        }
      }
      // 同一目标按生成时间倒序只保留最近 4 份，加上新计划共 5 份
      same.sort((a: StudyPlan, b: StudyPlan) => b.generatedAt - a.generatedAt);
      const kept: StudyPlan[] = same.slice(0, 4);
      const next: StudyPlan[] = others.concat(kept);
      next.push(plan);
      ok = await StorageService.putStringChecked(KEY_PLANS, JSON.stringify(next));
    }).then(() => ok);
  }

  static async latestPlan(goalId: string): Promise<StudyPlan | null> {
    const list: StudyPlan[] = await GoalStore.plans();
    let found: StudyPlan | null = null;
    for (const p of list) {
      if (p.goalId === goalId) {
        if (found === null || p.generatedAt > found.generatedAt) {
          found = p;
        }
      }
    }
    return found;
  }

  static clearPlans(): Promise<boolean> {
    let ok: boolean = false;
    return GoalStore.enqueue(async () => {
      ok = await StorageService.putStringChecked(KEY_PLANS, '');
    }).then(() => ok);
  }
}

export function emptyPlanResult(): PlanResult {
  return { ok: false, plan: null, source: '', degraded: false, error: '' };
}
