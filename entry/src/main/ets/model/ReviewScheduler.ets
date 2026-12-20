// ReviewScheduler.ets
// 间隔重复与自动排程（简化 SM-2 / Anki 风格，纯本地规则，无云端参与）。
//
// 规则：
//  - 用户点「已掌握」（质量 4）：首次 1 天，第二次 3 天，之后按 round(上次间隔 × ease) 递增，
//    ease 每次 +0.1（上限 2.8）；
//  - 用户点「需巩固」（质量 2）：lapses+1、连续答对次数清零、ease -0.2（下限 1.3），
//    1 小时后重新到期（当天可再次复习）；
//  - 新卡（无排程记录）视为「今日到期」。
// 每次反馈自动计算下次到期时间并持久化到 Preferences（键 review_schedule_v1）。

import { StorageService } from './StorageService';
import { t } from './I18nService';

export interface ReviewSchedule {
  cardId: string;
  repetitions: number;   // 连续答对次数
  intervalDays: number;  // 当前间隔（天）
  ease: number;          // 难度因子
  dueAt: number;         // 下次到期时间（毫秒时间戳；0 表示新卡/立即到期）
  lastReviewedAt: number;
  lapses: number;        // 遗忘次数
}

const KEY_SCHEDULE: string = 'review_schedule_v1';
const DAY_MS: number = 24 * 60 * 60 * 1000;
const HOUR_MS: number = 60 * 60 * 1000;

export class ReviewScheduler {

  static emptySchedule(cardId: string): ReviewSchedule {
    return {
      cardId: cardId, repetitions: 0, intervalDays: 0, ease: 2.5,
      dueAt: 0, lastReviewedAt: 0, lapses: 0
    };
  }

  static async loadAll(): Promise<Record<string, ReviewSchedule>> {
    const json: string = await StorageService.getString(KEY_SCHEDULE, '');
    if (json.length === 0) {
      return {};
    }
    try {
      const parsed: Record<string, ReviewSchedule> | null =
        JSON.parse(json) as Record<string, ReviewSchedule> | null;
      if (parsed !== null && typeof parsed === 'object' && !Array.isArray(parsed)) {
        return parsed;
      }
      return {};
    } catch (error) {
      return {};
    }
  }

  static async saveAll(map: Record<string, ReviewSchedule>): Promise<boolean> {
    return await StorageService.putStringChecked(KEY_SCHEDULE, JSON.stringify(map));
  }

  static async clear(): Promise<boolean> {
    return await StorageService.putStringChecked(KEY_SCHEDULE, '');
  }

  // 根据本次反馈（quality<3 为「需巩固」，>=3 为「已掌握」）计算新的排程
  static grade(cardId: string, prev: ReviewSchedule | null, quality: number,
               now: number): ReviewSchedule {
    const base: ReviewSchedule = prev !== null ? prev : ReviewScheduler.emptySchedule(cardId);
    let repetitions: number = base.repetitions;
    let intervalDays: number = base.intervalDays;
    let ease: number = base.ease > 0 ? base.ease : 2.5;
    let lapses: number = base.lapses;
    let dueAt: number = now;

    if (quality < 3) {
      lapses += 1;
      repetitions = 0;
      intervalDays = 0;
      ease = Math.max(1.3, ease - 0.2);
      dueAt = now + HOUR_MS;          // 需巩固：1 小时后重新到期
    } else {
      ease = Math.min(2.8, ease + 0.1);
      if (repetitions === 0) {
        intervalDays = 1;
      } else if (repetitions === 1) {
        intervalDays = 3;
      } else {
        intervalDays = Math.max(1, Math.round(intervalDays * ease));
      }
      repetitions += 1;
      dueAt = now + intervalDays * DAY_MS;
    }

    return {
      cardId: cardId,
      repetitions: repetitions,
      intervalDays: intervalDays,
      ease: ease,
      dueAt: dueAt,
      lastReviewedAt: now,
      lapses: lapses
    };
  }

  // 是否到期：新卡（无记录或 dueAt=0）视为到期
  static isDue(dueAt: number, now: number): boolean {
    return dueAt <= 0 || dueAt <= now;
  }

  // 下次复习时间的人性化文案
  static dueText(dueAt: number, now: number): string {
    if (dueAt <= 0) {
      return t('今日待复习');
    }
    const diff: number = dueAt - now;
    if (diff <= 0) {
      return t('已到期');
    }
    const hours: number = Math.ceil(diff / HOUR_MS);
    if (hours <= 1) {
      return t('1 小时内');
    }
    if (hours <= 24) {
      return t('{0} 小时后', hours.toString());
    }
    const days: number = Math.round(diff / DAY_MS);
    return t('{0} 天后', days.toString());
  }

  // 间隔文案（如「间隔 3 天」）
  static intervalText(schedule: ReviewSchedule | null): string {
    if (schedule === null || schedule.intervalDays <= 0) {
      return t('新卡');
    }
    if (schedule.intervalDays === 1) {
      return t('间隔 1 天');
    }
    return t('间隔 {0} 天', schedule.intervalDays.toString());
  }
}
