import { StorageService } from "@bundle:com.flownote.learning/entry/ets/model/StorageService";
// 画像维度键（用于引用标注与饼图切换）
export class ProfileDim {
    static readonly VARK: string = 'vark';
    static readonly COURSE: string = 'course';
    static readonly TERM: string = 'term';
    static readonly WEAK: string = 'weak';
    static readonly MASTERY: string = 'mastery';
    static readonly TIME: string = 'time';
    static readonly SCENE: string = 'scene'; // 课堂 / 课下（需求 4）
    static readonly MATERIAL: string = 'material'; // 上传资料偏好（需求 1/6）
    static all(): string[] {
        return [ProfileDim.VARK, ProfileDim.COURSE, ProfileDim.TERM,
            ProfileDim.WEAK, ProfileDim.MASTERY, ProfileDim.TIME,
            ProfileDim.SCENE, ProfileDim.MATERIAL];
    }
    static label(key: string): string {
        if (key === ProfileDim.VARK) {
            return '学习偏向';
        }
        if (key === ProfileDim.COURSE) {
            return '课程分布';
        }
        if (key === ProfileDim.TERM) {
            return '知识点热度';
        }
        if (key === ProfileDim.WEAK) {
            return '薄弱环节';
        }
        if (key === ProfileDim.MASTERY) {
            return '掌握度';
        }
        if (key === ProfileDim.TIME) {
            return '学习时段';
        }
        if (key === ProfileDim.SCENE) {
            return '课堂/课下';
        }
        if (key === ProfileDim.MATERIAL) {
            return '资料偏好';
        }
        return key;
    }
}
// 饼图扇区
export interface ProfileSlice {
    label: string;
    count: number;
    ratio: number; // 0~1
}
// 单个画像维度
export interface ProfileDimension {
    key: string;
    label: string;
    slices: ProfileSlice[];
    inferred: boolean; // 是否为推断值
    evidence: string; // 数据口径说明（可点击查看）
    weight: number; // 反馈回流后的权重，默认 1
}
// 完整画像
export interface LearnerProfile {
    generatedAt: number;
    sessionCount: number;
    noteCount: number;
    dimensions: ProfileDimension[];
    varkOverride: string; // '' 表示未校准
    feedback: Record<string, number>; // 维度 -> 有用次数 - 无用次数
    sampleEnough: boolean; // 样本是否足够（用于冷启动降级提示）
    summary: string; // 一句话画像摘要
    confirmedNoteCount: number; // 已确认入库记录数（需求 5 数据库）
    materialCount: number; // 上传资料数（需求 1）
    compact: string; // 紧凑上下文文本：每次调用大模型直接读取，避免重算全量（需求 1）
}
const KEY_PROFILE_FEEDBACK: string = 'profile_feedback_json';
const KEY_PROFILE_OVERRIDE: string = 'profile_vark_override';
const KEY_PROFILE_CAL_VERSION: string = 'profile_cal_version';
export class LearnerProfileStore {
    // 读取用户校准与反馈（画像本体由 ProfileSnapshotStore 落盘为快照，签名不变时直接复用，不重算）
    static async loadFeedback(): Promise<Record<string, number>> {
        const json: string = await StorageService.getString(KEY_PROFILE_FEEDBACK, '');
        if (json.length === 0) {
            return {};
        }
        try {
            return JSON.parse(json) as Record<string, number>;
        }
        catch (error) {
            return {};
        }
    }
    static async saveFeedback(map: Record<string, number>): Promise<void> {
        await StorageService.putString(KEY_PROFILE_FEEDBACK, JSON.stringify(map));
    }
    static async loadOverride(): Promise<string> {
        return await StorageService.getString(KEY_PROFILE_OVERRIDE, '');
    }
    static async saveOverride(value: string): Promise<void> {
        await StorageService.putString(KEY_PROFILE_OVERRIDE, value);
    }
    // 用户采纳/忽略疑点 或 对规划回答点「有用/无用」→ 回流校准
    // useful=true 加 1，false 减 1；权重下限 0.5 上限 2，避免极端漂移
    static async recordFeedback(dimKey: string, useful: boolean): Promise<void> {
        const map: Record<string, number> = await LearnerProfileStore.loadFeedback();
        const current: number = map[dimKey] !== undefined ? map[dimKey] : 0;
        let next: number = current + (useful ? 1 : -1);
        if (next < -4) {
            next = -4;
        }
        if (next > 4) {
            next = 4;
        }
        map[dimKey] = next;
        await LearnerProfileStore.saveFeedback(map);
        await LearnerProfileStore.bumpCalVersion();
    }
    // 反馈值映射为维度权重：1 + feedback * 0.1，钳制在 [0.5, 2]
    static weightOf(feedback: Record<string, number>, key: string): number {
        const f: number = feedback[key] !== undefined ? feedback[key] : 0;
        const w: number = 1 + f * 0.1;
        if (w < 0.5) {
            return 0.5;
        }
        if (w > 2) {
            return 2;
        }
        return w;
    }
    // 清除全部画像校准与反馈（用户可控）
    static async reset(): Promise<void> {
        await StorageService.putString(KEY_PROFILE_FEEDBACK, '');
        await StorageService.putString(KEY_PROFILE_OVERRIDE, '');
        await LearnerProfileStore.bumpCalVersion();
    }
    // 校准版本号：画像快照据此判断是否需要重算
    static async calVersion(): Promise<number> {
        const raw: string = await StorageService.getString(KEY_PROFILE_CAL_VERSION, '0');
        const n: number = parseInt(raw, 10);
        return isNaN(n) ? 0 : n;
    }
    private static async bumpCalVersion(): Promise<void> {
        const v: number = await LearnerProfileStore.calVersion();
        await StorageService.putString(KEY_PROFILE_CAL_VERSION, (v + 1).toString());
    }
    // 用户校准偏向也要让快照失效
    static async saveOverrideWithVersion(value: string): Promise<void> {
        await LearnerProfileStore.saveOverride(value);
        await LearnerProfileStore.bumpCalVersion();
    }
}
