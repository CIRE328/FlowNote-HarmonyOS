import { StorageService, KEY_RELAY_PACKAGE, KEY_RELAY_LOG } from "@bundle:com.flownote.learning/entry/ets/model/StorageService";
import { ConfirmedNoteStore } from "@bundle:com.flownote.learning/entry/ets/model/ConfirmedNoteStore";
import { ProfileSnapshotStore } from "@bundle:com.flownote.learning/entry/ets/model/ProfileSnapshotStore";
// 复习页的掌握度与桌面卡片待复习数（键定义在 ReviewPage，此处集中清除）
const KEY_REVIEW_MASTERY: string = 'review_mastery';
const KEY_REVIEW_SCHEDULE: string = 'review_schedule_v1';
const KEY_WIDGET_PENDING: string = 'widget_pending_count';
export class DataResetService {
    // 仅删除笔记、接力记录与复习进度；保留资料库、目标与计划、画像校准、云端配置与设备设置
    static async clearLearningData(): Promise<boolean> {
        try {
            await StorageService.saveSessions([]);
            // 已确认入库记录单独落库，必须同步清空，否则笔记页仍显示「已入库」
            await ConfirmedNoteStore.clear();
            await StorageService.putString(KEY_RELAY_PACKAGE, '');
            await StorageService.putString(KEY_RELAY_LOG, '');
            await StorageService.putString(KEY_REVIEW_MASTERY, '');
            await StorageService.putString(KEY_REVIEW_SCHEDULE, '');
            await StorageService.putString(KEY_WIDGET_PENDING, '0');
            // 画像快照由上述数据统计得出，笔记清空后必须作废，否则画像仍是旧值；
            // 下次进入画像页会按剩余数据（资料、校准）重新统计，用户校准本身保留。
            await ProfileSnapshotStore.clear();
            return true;
        }
        catch (error) {
            console.error('[FlowNote] clearLearningData failed');
            return false;
        }
    }
    // 清除本机全部信息（等价于清空整个 Preferences 文件）
    static async clearAllInformation(): Promise<boolean> {
        return await StorageService.clearAll();
    }
}
