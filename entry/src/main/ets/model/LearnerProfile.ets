// LearnerProfile.ets
// 学习者画像：数据模型、本机持久化、用户校准、反馈回流。
//
// 【定位】画像完全由端侧既有数据统计得出，不依赖任何语言模型；
//   云端大模型只接收一份「可解释的结构化画像」，不接收原始笔记全文。
// 【数据诚实】VARK 学习偏向是「由记录方式推断」的值，必须标注 inferred=true
//   并提供用户校准入口；其余维度均为直接计数。
// 【用户可控】可覆盖 VARK、可清除校准、可重置画像；
//   「有用/无用」反馈会回流调整维度权重，形成闭环。

import { StorageService } from './StorageService';
import { t } from './I18nService';

// 画像维度键（用于引用标注与饼图切换）
export class ProfileDim {
  static readonly VARK: string = 'vark';
  static readonly COURSE: string = 'course';
  static readonly TERM: string = 'term';
  static readonly WEAK: string = 'weak';
  static readonly MASTERY: string = 'mastery';
  static readonly TIME: string = 'time';
  static readonly SCENE: string = 'scene';        // 课堂 / 课下（需求 4）
  static readonly MATERIAL: string = 'material';  // 上传资料偏好（需求 1/6）

  static all(): string[] {
    return [ProfileDim.VARK, ProfileDim.COURSE, ProfileDim.TERM,
      ProfileDim.WEAK, ProfileDim.MASTERY, ProfileDim.TIME,
      ProfileDim.SCENE, ProfileDim.MATERIAL];
  }

  static label(key: string): string {
    if (key === ProfileDim.VARK) {
      return t('学习偏向');
    }
    if (key === ProfileDim.COURSE) {
      return t('课程分布');
    }
    if (key === ProfileDim.TERM) {
      return t('知识点热度');
    }
    if (key === ProfileDim.WEAK) {
      return t('薄弱环节');
    }
    if (key === ProfileDim.MASTERY) {
      return t('掌握度');
    }
    if (key === ProfileDim.TIME) {
      return t('学习时段');
    }
    if (key === ProfileDim.SCENE) {
      return t('课堂/课下');
    }
    if (key === ProfileDim.MATERIAL) {
      return t('资料偏好');
    }
    return key;
  }
}

// 饼图扇区
export interface ProfileSlice {
  label: string;
  count: number;
  ratio: number;   // 0~1
}

// 单个画像维度
export interface ProfileDimension {
  key: string;
  label: string;
  slices: ProfileSlice[];
  inferred: boolean;   // 是否为推断值
  evidence: string;    // 数据口径说明（可点击查看）
  weight: number;      // 反馈回流后的权重，默认 1
}

// 完整画像
export interface LearnerProfile {
  generatedAt: number;
  sessionCount: number;
  noteCount: number;
  dimensions: ProfileDimension[];
  varkOverride: string;    // '' 表示未校准
  feedback: Record<string, number>;  // 维度 -> 有用次数 - 无用次数
  sampleEnough: boolean;   // 样本是否足够（用于冷启动降级提示）
  summary: string;         // 一句话画像摘要
  confirmedNoteCount: number;  // 已确认入库记录数（需求 5 数据库）
  materialCount: number;       // 上传资料数（需求 1）
  compact: string;             // 紧凑上下文文本：每次调用大模型直接读取，避免重算全量（需求 1）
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
      const parsed: Record<string, number> | null =
        JSON.parse(json) as Record<string, number> | null;
      if (parsed !== null && typeof parsed === 'object' && !Array.isArray(parsed)) {
        return parsed;
      }
      return {};
    } catch (error) {
      return {};
    }
  }

  static async saveFeedback(map: Record<string, number>): Promise<boolean> {
    return await StorageService.putStringChecked(KEY_PROFILE_FEEDBACK, JSON.stringify(map));
  }

  static async loadOverride(): Promise<string> {
    return await StorageService.getString(KEY_PROFILE_OVERRIDE, '');
  }

  static async saveOverride(value: string): Promise<boolean> {
    return await StorageService.putStringChecked(KEY_PROFILE_OVERRIDE, value);
  }

  // 用户采纳/忽略疑点 或 对规划回答点「有用/无用」→ 回流校准
  // useful=true 加 1，false 减 1；权重下限 0.5 上限 2，避免极端漂移
  static async recordFeedback(dimKey: string, useful: boolean): Promise<boolean> {
    const map: Record<string, number> = await LearnerProfileStore.loadFeedback();
    const hadKey: boolean = map[dimKey] !== undefined;
    const prevValue: number = map[dimKey] !== undefined ? map[dimKey] : 0;
    let next: number = prevValue + (useful ? 1 : -1);
    if (next < -4) {
      next = -4;
    }
    if (next > 4) {
      next = 4;
    }
    map[dimKey] = next;
    const saved: boolean = await LearnerProfileStore.saveFeedback(map);
    if (!saved) {
      return false;
    }
    const versionSaved: boolean = await LearnerProfileStore.bumpCalVersion();
    if (!versionSaved) {
      // 版本号写入失败时恢复旧反馈值（未存在的键恢复为 0，权重等价于未记录），避免半写入
      map[dimKey] = hadKey ? prevValue : 0;
      await LearnerProfileStore.saveFeedback(map);
      return false;
    }
    return true;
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
  static async reset(): Promise<boolean> {
    const feedbackOk: boolean = await StorageService.putStringChecked(KEY_PROFILE_FEEDBACK, '');
    const overrideOk: boolean = await StorageService.putStringChecked(KEY_PROFILE_OVERRIDE, '');
    if (!feedbackOk || !overrideOk) {
      return false;
    }
    return await LearnerProfileStore.bumpCalVersion();
  }

  // 校准版本号：画像快照据此判断是否需要重算
  static async calVersion(): Promise<number> {
    const raw: string = await StorageService.getString(KEY_PROFILE_CAL_VERSION, '0');
    const n: number = parseInt(raw, 10);
    return isNaN(n) ? 0 : n;
  }

  private static async bumpCalVersion(): Promise<boolean> {
    const v: number = await LearnerProfileStore.calVersion();
    return await StorageService.putStringChecked(KEY_PROFILE_CAL_VERSION, (v + 1).toString());
  }

  // 用户校准偏向也要让快照失效
  static async saveOverrideWithVersion(value: string): Promise<boolean> {
    const saved: boolean = await LearnerProfileStore.saveOverride(value);
    if (!saved) {
      return false;
    }
    return await LearnerProfileStore.bumpCalVersion();
  }
}
