// EntryFormAbility.ets
// 元服务卡片提供方：创建卡片时注入待复习数量，并支持异步刷新为真实值。
// 待复习数由主应用在复习页写入 Preferences 的 'widget_pending_count' 键。

import { formBindingData, FormExtensionAbility, formInfo, formProvider } from '@kit.FormKit';
import { Want } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { BusinessError } from '@kit.BasicServicesKit';
import { StudySession, ReviewCard } from '../model/DataModels';
import { StorageService } from '../model/StorageService';
import { AIService } from '../model/AIService';
import { ReviewScheduler, ReviewSchedule } from '../model/ReviewScheduler';

const STORE_NAME: string = 'flownote_store';
const KEY_PENDING: string = 'widget_pending_count';
const KEY_SESSIONS: string = 'sessions_json';
const KEY_SCHEDULE: string = 'review_schedule_v1';

// 卡片数据契约（ArkTS 要求对象字面量对应显式声明的接口）
interface ReviewFormData {
  reviewCount: string;
  lang: string;
}

export default class EntryFormAbility extends FormExtensionAbility {

  onAddForm(want: Want): formBindingData.FormBindingData {
    // 先返回默认数据，保证卡片立即显示
    const defaultData: ReviewFormData = { reviewCount: '0', lang: 'zh-CN' };
    // 异步读取真实待复习数并刷新
    this.refreshCount(want);
    return formBindingData.createFormBindingData(defaultData);
  }

  // 读取 Preferences 中的待复习数，刷新卡片
  private async refreshCount(want: Want): Promise<void> {
    try {
      const formId: string = want.parameters?.[formInfo.FormParam.IDENTITY_KEY] as string;
      if (formId === undefined || formId.length === 0) {
        return;
      }
      const count: number = await this.readPending();
      const lang: string = await this.readLang();
      const data: ReviewFormData = { reviewCount: count.toString(), lang: lang };
      await formProvider.updateForm(formId, formBindingData.createFormBindingData(data));
    } catch (error) {
      const e = error as BusinessError;
      console.warn(`[FlowNote] form refresh failed: ${e.code}, ${e.message}`);
    }
  }

  // 打开 Preferences 前清理进程内缓存，避免卡片进程复用时读到主应用更新前的旧值
  private async openStore(): Promise<preferences.Preferences | null> {
    try {
      await preferences.removePreferencesFromCache(this.context, STORE_NAME);
    } catch (cacheError) {
      // 清理缓存失败时仍尝试读取
    }
    try {
      return await preferences.getPreferences(this.context, STORE_NAME);
    } catch (error) {
      return null;
    }
  }

  // 读取真实待复习数量：优先按本机会话与复习排程实时计算，避免仅依赖复习页写入的缓存
  private async readPending(): Promise<number> {
    try {
      const store: preferences.Preferences | null = await this.openStore();
      if (store === null) {
        return 0;
      }
      const sessionsJson: string = await store.get(KEY_SESSIONS, '') as string;
      if (sessionsJson.length > 0) {
        const sessions: StudySession[] = StorageService.decodeSessions(sessionsJson);
        const cards: ReviewCard[] = [];
        for (const s of sessions) {
          const list: ReviewCard[] = AIService.generateReviewCards(s.notes);
          for (const c of list) {
            cards.push(c);
          }
        }
        const schedRaw: string = await store.get(KEY_SCHEDULE, '') as string;
        let schedules: Record<string, ReviewSchedule> = {};
        if (schedRaw.length > 0) {
          try {
            schedules = JSON.parse(schedRaw) as Record<string, ReviewSchedule>;
          } catch (parseError) {
            schedules = {};
          }
        }
        const now: number = Date.now();
        let count: number = 0;
        for (const card of cards) {
          const sch: ReviewSchedule | undefined = schedules[card.id];
          const dueAt: number = sch !== undefined && sch !== null ? sch.dueAt : 0;
          if (ReviewScheduler.isDue(dueAt, now)) {
            count++;
          }
        }
        return count;
      }
      const raw: string = await store.get(KEY_PENDING, '0') as string;
      const value: number = Number.parseInt(raw, 10);
      return Number.isNaN(value) ? 0 : value;
    } catch (error) {
      return 0;
    }
  }

  // 读取主应用保存的界面语言，供卡片同步显示语言
  private async readLang(): Promise<string> {
    try {
      const store: preferences.Preferences | null = await this.openStore();
      if (store === null) {
        return 'zh-CN';
      }
      const lang: string = await store.get('language', 'zh-CN') as string;
      return lang === 'en-US' ? 'en-US' : 'zh-CN';
    } catch (error) {
      return 'zh-CN';
    }
  }

  onUpdateForm(formId: string): void {
    // 定时刷新时重新读取待复习数
    this.updateById(formId);
  }

  private async updateById(formId: string): Promise<void> {
    try {
      const count: number = await this.readPending();
      const lang: string = await this.readLang();
      const data: ReviewFormData = { reviewCount: count.toString(), lang: lang };
      await formProvider.updateForm(formId, formBindingData.createFormBindingData(data));
    } catch (error) {
      // 忽略刷新失败
    }
  }

  onFormEvent(formId: string, message: string): void {
    // 卡片内交互事件（本卡片使用 FormLink 跳转，无需处理）
  }

  onRemoveForm(formId: string): void {
    // 卡片被移除，无需额外清理
  }

  onAcquireFormState(want: Want): formInfo.FormState {
    return formInfo.FormState.READY;
  }
}
