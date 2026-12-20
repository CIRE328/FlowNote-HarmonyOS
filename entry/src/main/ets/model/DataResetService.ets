// DataResetService.ets
// 数据清除的两档语义，与「设置」页的两个按钮一一对应：
//   1) clearLearningData：只清学习过程数据 —— 笔记（含已确认入库库）、接力包与接力日志、复习掌握度；
//   2) clearAllInformation：清空本机 Preferences —— 在上述基础上再清资料库、目标与计划、
//      学习者画像快照与校准、云端大模型与检索配置、设备校正设置。
// 约束：两档都只操作本机存储，不发起任何网络请求，也不影响云端账号内的数据。

import { common } from '@kit.AbilityKit';
import { StorageService, KEY_RELAY_PACKAGE, KEY_RELAY_LOG } from './StorageService';
import { ConfirmedNoteStore } from './ConfirmedNoteStore';
import { ProfileSnapshotStore } from './ProfileSnapshotStore';
import { SecretStore, SECRET_ALIAS_LLM_KEY, SECRET_ALIAS_SEARCH_KEY } from './SecretStore';
import { MaterialStore } from './MaterialStore';
import { DeviceService } from './DeviceService';

// 复习页的掌握度与桌面卡片待复习数（键定义在 ReviewPage，此处集中清除）
const KEY_REVIEW_MASTERY: string = 'review_mastery';
const KEY_REVIEW_SCHEDULE: string = 'review_schedule_v1';
const KEY_WIDGET_PENDING: string = 'widget_pending_count';

export class DataResetService {

  // 仅删除笔记、接力记录与复习进度；保留资料库、目标与计划、画像校准、云端配置与设备设置
  static async clearLearningData(context?: common.Context): Promise<boolean> {
    try {
      let allOk: boolean = true;
      // 笔记镜像进资料库的条目必须一并移除，否则「删除笔记」后资料库仍保留原文，
      // 跨设备接力时的资料找回还会把它们重新还原成笔记
      const sessions = await StorageService.loadSessions();
      const records = await ConfirmedNoteStore.all();
      const noteIds: string[] = [];
      const mediaUris: string[] = [];
      for (const session of sessions) {
        for (const note of session.notes) {
          noteIds.push(note.id);
          if (note.mediaUri.length > 0) {
            mediaUris.push(note.mediaUri);
          }
        }
      }
      for (const record of records) {
        if (noteIds.indexOf(record.noteId) < 0) {
          noteIds.push(record.noteId);
        }
      }
      await MaterialStore.removeMany(noteIds).then((removedOk: boolean) => {
        if (!removedOk) {
          allOk = false;
        }
      });
      if (context !== undefined && mediaUris.length > 0) {
        DeviceService.removeSandboxMediaList(mediaUris, context.filesDir);
      }

      if (!(await StorageService.saveSessionsChecked([]))) {
        allOk = false;
      }
      // 已确认入库记录单独落库，必须同步清空，否则笔记页仍显示「已入库」
      if (!(await ConfirmedNoteStore.clear())) {
        allOk = false;
      }
      if (!(await StorageService.putStringChecked(KEY_RELAY_PACKAGE, ''))) {
        allOk = false;
      }
      if (!(await StorageService.putStringChecked(KEY_RELAY_LOG, ''))) {
        allOk = false;
      }
      if (!(await StorageService.putStringChecked(KEY_REVIEW_MASTERY, ''))) {
        allOk = false;
      }
      if (!(await StorageService.putStringChecked(KEY_REVIEW_SCHEDULE, ''))) {
        allOk = false;
      }
      if (!(await StorageService.putStringChecked(KEY_WIDGET_PENDING, '0'))) {
        allOk = false;
      }
      // 画像快照由上述数据统计得出，笔记清空后必须作废，否则画像仍是旧值；
      // 下次进入画像页会按剩余数据（资料、校准）重新统计，用户校准本身保留。
      if (!(await ProfileSnapshotStore.clear())) {
        allOk = false;
      }
      return allOk;
    } catch (error) {
      console.error('[FlowNote] clearLearningData failed');
      return false;
    }
  }

  // 清除本机全部信息（清空 Preferences 文件 + 删除系统安全存储中的 API 密钥）
  static async clearAllInformation(context?: common.Context): Promise<boolean> {
    if (context !== undefined) {
      // 清空存储前先回收笔记与资料引用的沙箱媒体文件，避免残留占用空间
      try {
        const mediaUris: string[] = [];
        const sessions = await StorageService.loadSessions();
        for (const session of sessions) {
          for (const note of session.notes) {
            if (note.mediaUri.length > 0) {
              mediaUris.push(note.mediaUri);
            }
          }
        }
        const materials = await MaterialStore.all();
        for (const m of materials) {
          if (m.mediaUri.length > 0) {
            mediaUris.push(m.mediaUri);
          }
        }
        DeviceService.removeSandboxMediaList(mediaUris, context.filesDir);
      } catch (error) {
        // 媒体清理失败不阻断主流程
      }
    }
    await SecretStore.remove(SECRET_ALIAS_LLM_KEY);
    await SecretStore.remove(SECRET_ALIAS_SEARCH_KEY);
    const ok: boolean = await StorageService.clearAll();
    // 清空后由调用方重启应用：语言、外观等设置随存储清空，下次启动按默认值加载
    return ok;
  }
}
