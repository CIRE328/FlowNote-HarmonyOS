import { StorageService } from "@bundle:com.flownote.learning/entry/ets/model/StorageService";
export class GoalPeriod {
    static readonly DAILY: string = 'daily';
    static readonly WEEKLY: string = 'weekly';
    static readonly MONTHLY: string = 'monthly';
    static label(v: string): string {
        if (v === GoalPeriod.WEEKLY) {
            return '每周';
        }
        if (v === GoalPeriod.MONTHLY) {
            return '每月';
        }
        return '每天';
    }
    static all(): string[] {
        return [GoalPeriod.DAILY, GoalPeriod.WEEKLY, GoalPeriod.MONTHLY];
    }
}
export interface StudyGoal {
    id: string;
    title: string;
    course: string;
    scene: string; // StudyScene；'all' 表示不限场景
    period: string; // GoalPeriod
    minutesPerPeriod: number;
    note: string;
    createdAt: number;
    done: boolean;
}
export interface StudyPlan {
    id: string;
    goalId: string;
    goalTitle: string;
    content: string; // 云端生成的计划正文
    generatedAt: number;
    source: string; // '云端生成' / '端侧模板（降级）'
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
}
const KEY_GOALS: string = 'flownote_goals_json';
const KEY_PLANS: string = 'flownote_plans_json';
export class GoalStore {
    static async goals(): Promise<StudyGoal[]> {
        const json: string = await StorageService.getString(KEY_GOALS, '');
        if (json.length === 0) {
            return [];
        }
        try {
            return JSON.parse(json) as StudyGoal[];
        }
        catch (error) {
            return [];
        }
    }
    static async addGoal(goal: StudyGoal): Promise<void> {
        const list: StudyGoal[] = await GoalStore.goals();
        list.push(goal);
        await StorageService.putString(KEY_GOALS, JSON.stringify(list));
    }
    static async updateGoal(goal: StudyGoal): Promise<void> {
        const list: StudyGoal[] = await GoalStore.goals();
        const next: StudyGoal[] = [];
        for (const g of list) {
            if (g.id === goal.id) {
                next.push(goal);
            }
            else {
                next.push(g);
            }
        }
        await StorageService.putString(KEY_GOALS, JSON.stringify(next));
    }
    static async removeGoal(id: string): Promise<void> {
        const list: StudyGoal[] = await GoalStore.goals();
        const next: StudyGoal[] = [];
        for (const g of list) {
            if (g.id !== id) {
                next.push(g);
            }
        }
        await StorageService.putString(KEY_GOALS, JSON.stringify(next));
    }
    static async plans(): Promise<StudyPlan[]> {
        const json: string = await StorageService.getString(KEY_PLANS, '');
        if (json.length === 0) {
            return [];
        }
        try {
            return JSON.parse(json) as StudyPlan[];
        }
        catch (error) {
            return [];
        }
    }
    static async addPlan(plan: StudyPlan): Promise<void> {
        const list: StudyPlan[] = await GoalStore.plans();
        // 同一目标只保留最近 5 份计划，避免无限增长
        const next: StudyPlan[] = [];
        let sameGoal: number = 0;
        for (const p of list) {
            if (p.goalId === plan.goalId) {
                sameGoal++;
                if (sameGoal >= 5) {
                    continue;
                }
            }
            next.push(p);
        }
        next.push(plan);
        await StorageService.putString(KEY_PLANS, JSON.stringify(next));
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
    static async clearPlans(): Promise<void> {
        await StorageService.putString(KEY_PLANS, '');
    }
}
export function emptyPlanResult(): PlanResult {
    return { ok: false, plan: null, source: '', degraded: false, error: '' };
}
