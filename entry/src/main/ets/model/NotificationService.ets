// NotificationService.ets
// 系统通知服务：复习提醒（用户可在复习页关闭）。
// 属于"用户可控"的落地：关闭开关后不再发布任何提醒。

import { notificationManager } from '@kit.NotificationKit';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { t } from './I18nService';

const REVIEW_NOTIFICATION_ID: number = 1001;

export class NotificationService {

  // 确保通知权限（首次会弹系统授权框）
  static async ensureEnabled(context: common.UIAbilityContext): Promise<boolean> {
    try {
      const enabled: boolean = await notificationManager.isNotificationEnabled();
      if (enabled) {
        return true;
      }
      await notificationManager.requestEnableNotification(context);
      return await notificationManager.isNotificationEnabled();
    } catch (error) {
      const e = error as BusinessError;
      console.warn(`[FlowNote] notification enable failed: ${e.code}, ${e.message}`);
      return false;
    }
  }

  // 发布复习提醒：count 为待复习卡片数
  static async publishReviewReminder(count: number): Promise<boolean> {
    try {
      const request: notificationManager.NotificationRequest = {
        id: REVIEW_NOTIFICATION_ID,
        content: {
          notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
          normal: {
            title: t('复习提醒'),
            text: t('你有 {0} 张复习卡待巩固', count.toString()),
            additionalText: t('FlowNote · 接力式 AI 学习流')
          }
        }
      };
      await notificationManager.publish(request);
      return true;
    } catch (error) {
      const e = error as BusinessError;
      console.warn(`[FlowNote] publish notification failed: ${e.code}, ${e.message}`);
      return false;
    }
  }

  // 取消提醒
  static async cancelReviewReminder(): Promise<void> {
    try {
      await notificationManager.cancel(REVIEW_NOTIFICATION_ID);
    } catch (error) {
      // 无通知时取消会失败，忽略
    }
  }
}
