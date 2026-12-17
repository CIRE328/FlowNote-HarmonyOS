import type { StudySession } from "@bundle:com.flownote.learning/entry/ets/model/DataModels";
import { GoalPeriod, GoalStore, emptyPlanResult } from "@bundle:com.flownote.learning/entry/ets/model/GoalStore";
import type { StudyGoal, StudyPlan, PlanResult } from "@bundle:com.flownote.learning/entry/ets/model/GoalStore";
import { SceneUtil } from "@bundle:com.flownote.learning/entry/ets/model/DataModels";
import { CloudLLMService } from "@bundle:com.flownote.learning/entry/ets/model/CloudLLMService";
import type { LLMResult } from "@bundle:com.flownote.learning/entry/ets/model/CloudLLMService";
import { LLMConfigService } from "@bundle:com.flownote.learning/entry/ets/model/LLMConfigService";
import type { LLMConfig } from "@bundle:com.flownote.learning/entry/ets/model/LLMConfigService";
import { ProfileSnapshotStore } from "@bundle:com.flownote.learning/entry/ets/model/ProfileSnapshotStore";
import type { LearnerProfile } from './LearnerProfile';
import { PromptBuilder } from "@bundle:com.flownote.learning/entry/ets/model/PromptBuilder";
import type { PromptBundle } from "@bundle:com.flownote.learning/entry/ets/model/PromptBuilder";
export class GoalPlanService {
    static async generate(goal: StudyGoal, sessions: StudySession[], config: LLMConfig): Promise<PlanResult> {
        const empty: PlanResult = emptyPlanResult();
        const profile: LearnerProfile = await ProfileSnapshotStore.resolve(sessions);
        const goalText: string = GoalPlanService.describeGoal(goal);
        const bundle: PromptBundle = PromptBuilder.goalPlan(goalText, profile);
        const canCloud: boolean = config.enabled && LLMConfigService.ready(config);
        if (!canCloud) {
            const fallback: PlanResult = GoalPlanService.localTemplate(goal, bundle, config.enabled ? '云端配置不完整' : '云端大模型已关闭');
            await GoalPlanService.persist(fallback);
            return fallback;
        }
        const result: LLMResult = await CloudLLMService.chat(bundle.messages, config);
        if (!result.ok) {
            const fallback: PlanResult = GoalPlanService.localTemplate(goal, bundle, result.error);
            await GoalPlanService.persist(fallback);
            return fallback;
        }
        if (result.content.trim().length === 0) {
            const fallback: PlanResult = GoalPlanService.localTemplate(goal, bundle, '云端返回内容为空');
            await GoalPlanService.persist(fallback);
            return fallback;
        }
        const plan: StudyPlan = {
            id: 'plan-' + Date.now().toString(),
            goalId: goal.id,
            goalTitle: goal.title,
            content: result.content.trim(),
            generatedAt: Date.now(),
            source: '云端生成',
            degraded: false,
            citation: bundle.citation,
            usedDimensions: bundle.usedDimensions,
            webUsed: false
        };
        await GoalStore.addPlan(plan);
        return {
            ok: true, plan: plan, source: '云端生成', degraded: false, error: ''
        };
    }
    private static async persist(result: PlanResult): Promise<void> {
        if (result.plan !== null) {
            await GoalStore.addPlan(result.plan);
        }
    }
    private static describeGoal(goal: StudyGoal): string {
        const scene: string = goal.scene === 'all' ? '课堂内与课下都要覆盖'
            : SceneUtil.label(goal.scene) + '为主';
        return '目标：' + goal.title + '；周期：' + GoalPeriod.label(goal.period) +
            '；科目：' + (goal.course.length > 0 ? goal.course : '未指定') +
            '；每周期可投入 ' + goal.minutesPerPeriod.toString() + ' 分钟；场景：' + scene +
            (goal.note.length > 0 ? '；补充要求：' + goal.note : '');
    }
    // 端侧规则降级：确定性模板，明确非 AI 生成
    private static localTemplate(goal: StudyGoal, bundle: PromptBundle, reason: string): PlanResult {
        const period: string = GoalPeriod.label(goal.period);
        const course: string = goal.course.length > 0 ? goal.course : '当前课程';
        const scene: string = goal.scene === 'all' ? '课堂内与课下' : SceneUtil.label(goal.scene);
        const half: number = Math.max(10, Math.floor(goal.minutesPerPeriod / 2));
        const lines: string[] = [];
        lines.push('【端侧模板 · 降级结果，非 AI 生成】');
        lines.push('原因：' + reason + '。以下为按目标参数生成的通用框架，不含个性化推理。');
        lines.push('');
        lines.push('【课堂内】');
        lines.push('1. 课前用 5 分钟浏览「' + course + '」本次要点，带着问题听课（依据：课程分布）。');
        lines.push('2. 课上对没听懂处即时标记存疑，课后在笔记页逐条确认（约 ' +
            half.toString() + ' 分钟）。');
        lines.push('');
        lines.push('【课下】');
        lines.push('1. ' + period + '安排 ' + half.toString() + ' 分钟复习已确认记录与错题卡（依据：薄弱环节）。');
        lines.push('2. 用一次自测检验掌握度，把「需巩固」的项目留到下一周期（依据：掌握度）。');
        lines.push('');
        lines.push('说明：场景口径为「' + scene + '」。开启并配置云端大模型后可生成结合画像的个性化计划。');
        const plan: StudyPlan = {
            id: 'plan-local-' + Date.now().toString(),
            goalId: goal.id,
            goalTitle: goal.title,
            content: lines.join('\n'),
            generatedAt: Date.now(),
            source: '端侧模板（降级）',
            degraded: true,
            citation: bundle.citation,
            usedDimensions: bundle.usedDimensions,
            webUsed: false
        };
        return {
            ok: true, plan: plan, source: '端侧模板（降级）', degraded: true,
            error: '云端未参与：' + reason
        };
    }
}
