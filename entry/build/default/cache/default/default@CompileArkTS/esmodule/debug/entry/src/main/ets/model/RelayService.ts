import util from "@ohos:util";
import type { StudySession } from './DataModels';
import { StorageService, KEY_RELAY_PACKAGE, KEY_RELAY_LOG } from "@bundle:com.flownote.learning/entry/ets/model/StorageService";
import { DeviceCategory, DeviceOverride } from "@bundle:com.flownote.learning/entry/ets/model/DeviceTypeService";
import type { DeviceProfile } from "@bundle:com.flownote.learning/entry/ets/model/DeviceTypeService";
export const RELAY_LIMIT_BYTES: number = 100 * 1024; // 官方 100KB 限制
// 接力包：一次任务迁移的完整快照
export class RelayPackage {
    version: number = 1;
    packageId: string = '';
    createdAt: number = 0;
    sessionId: string = '';
    sessionTitle: string = '';
    course: string = '';
    noteCount: number = 0;
    doubtCount: number = 0;
    fromCategory: string = DeviceCategory.PHONE;
    fromRawType: string = '';
    fromFoldable: boolean = false;
    fromFoldLabel: string = '';
    fromOverride: string = DeviceOverride.AUTO;
    toCategory: string = DeviceCategory.TABLET;
    sessionsJson: string = ''; // 完整会话（含全部笔记与校验状态）
    byteSize: number = 0; // sessionsJson 的 UTF-8 字节数
    trimmed: boolean = false; // 是否因超 100KB 被降级为仅 ID
    scrollOffset: number = 0; // 源端笔记页的阅读位置，用于目标端恢复视口
    distributedSessionId: string = ''; // 分布式数据对象会话 ID（双设备实时同步用）
    note: string = ''; // 处理说明
}
// 接力日志条目
@Observed
export class RelayLogItem {
    time: string = '';
    from: string = '';
    to: string = '';
    mode: string = ''; // 系统接续 / 应用内接力 / 本机接收
    noteCount: number = 0;
    byteSize: number = 0;
    result: string = '';
}
export class RelayService {
    // 精确计算 UTF-8 字节数（util.TextEncoder，@kit.ArkTS）
    static byteSize(text: string): number {
        try {
            const encoder = new util.TextEncoder();
            return encoder.encode(text).length;
        }
        catch (err) {
            // 兜底：中文按 3 字节保守估算
            return text.length * 3;
        }
    }
    // 依据当前设备自动推荐接力目标：
    //   手机 -> 平板（大屏整理笔记）
    //   平板 -> 手机（碎片时间回顾）
    //   电脑 -> 手机（离开桌面后继续在手机采集/回顾）
    static suggestTarget(from: DeviceCategory): DeviceCategory {
        if (from === DeviceCategory.PHONE) {
            return DeviceCategory.TABLET;
        }
        if (from === DeviceCategory.TABLET) {
            return DeviceCategory.PHONE;
        }
        return DeviceCategory.PHONE;
    }
    // 构建接力包
    static build(sessions: StudySession[], activeId: string, profile: DeviceProfile, effectiveFrom: DeviceCategory, override: DeviceOverride, target: DeviceCategory): RelayPackage {
        const pkg = new RelayPackage();
        pkg.packageId = 'relay_' + Date.now().toString();
        pkg.createdAt = Date.now();
        pkg.fromCategory = effectiveFrom;
        pkg.fromRawType = profile.rawType;
        pkg.fromFoldable = profile.isFoldable;
        pkg.fromFoldLabel = profile.foldLabel;
        pkg.fromOverride = override;
        pkg.toCategory = target;
        // 记录源端笔记页的阅读位置（由 NotesPage 滚动时写入 AppStorage）
        const offset = AppStorage.get<number>('flownote_notes_offset');
        pkg.scrollOffset = offset !== undefined && offset > 0 ? offset : 0;
        const session = RelayService.findSession(sessions, activeId);
        if (session !== null) {
            pkg.sessionId = session.id;
            pkg.sessionTitle = session.title;
            pkg.course = session.course;
            pkg.noteCount = session.noteCount();
            pkg.doubtCount = session.doubtCount();
        }
        const fullJson: string = StorageService.encodeSessions(sessions);
        const fullBytes: number = RelayService.byteSize(fullJson);
        if (fullBytes > RELAY_LIMIT_BYTES) {
            // 超 100KB：按官方建议降级，只传会话 ID + 摘要，提示改用分布式数据对象
            pkg.sessionsJson = '';
            pkg.byteSize = RelayService.byteSize(pkg.sessionId);
            pkg.trimmed = true;
            pkg.note = '数据超过 100KB，已按官方约束降级为仅传递会话 ID 与摘要；' +
                '完整笔记需接入分布式数据对象（distributedDataObject）迁移。';
        }
        else {
            pkg.sessionsJson = fullJson;
            pkg.byteSize = fullBytes;
            pkg.trimmed = false;
            pkg.note = '完整会话与笔记已打包（' + fullBytes + ' 字节，< 100KB 限制）。' +
                '媒体素材仅保留来源路径，文件本体不随包迁移。';
        }
        return pkg;
    }
    static toJson(pkg: RelayPackage): string {
        return JSON.stringify(pkg);
    }
    static fromJson(json: string): RelayPackage | null {
        if (json.length === 0) {
            return null;
        }
        try {
            const raw = JSON.parse(json) as RelayPackage;
            if (typeof raw.version !== 'number' || typeof raw.sessionId !== 'string') {
                return null;
            }
            // 重建为真实实例（ArkTS 严格模式：避免直接把 JSON 普通对象当作 class 用）
            const pkg = new RelayPackage();
            pkg.version = raw.version;
            pkg.packageId = raw.packageId;
            pkg.createdAt = raw.createdAt;
            pkg.sessionId = raw.sessionId;
            pkg.sessionTitle = raw.sessionTitle;
            pkg.course = raw.course;
            pkg.noteCount = raw.noteCount;
            pkg.doubtCount = raw.doubtCount;
            pkg.fromCategory = raw.fromCategory;
            pkg.fromRawType = raw.fromRawType;
            pkg.fromFoldable = raw.fromFoldable;
            pkg.fromFoldLabel = raw.fromFoldLabel;
            pkg.fromOverride = raw.fromOverride;
            pkg.toCategory = raw.toCategory;
            pkg.sessionsJson = raw.sessionsJson;
            pkg.byteSize = raw.byteSize;
            pkg.trimmed = raw.trimmed;
            pkg.scrollOffset = raw.scrollOffset !== undefined ? raw.scrollOffset : 0;
            pkg.distributedSessionId = raw.distributedSessionId ?? '';
            pkg.note = raw.note;
            return pkg;
        }
        catch (err) {
            return null;
        }
    }
    // 源端：持久化接力包（应用内发起接力时保留一份，供本机接收 / 断点恢复）
    static async savePackage(pkg: RelayPackage): Promise<void> {
        await StorageService.putString(KEY_RELAY_PACKAGE, RelayService.toJson(pkg));
    }
    static async loadPackage(): Promise<RelayPackage | null> {
        const json = await StorageService.getString(KEY_RELAY_PACKAGE, '');
        return RelayService.fromJson(json);
    }
    // 目标端：从接力包恢复会话数据。返回 null 表示该包被降级（仅 ID），需依赖本地已有数据。
    static restoreSessions(pkg: RelayPackage): StudySession[] | null {
        if (pkg.trimmed || pkg.sessionsJson.length === 0) {
            return null;
        }
        try {
            return StorageService.decodeSessions(pkg.sessionsJson);
        }
        catch (err) {
            return null;
        }
    }
    private static findSession(sessions: StudySession[], activeId: string): StudySession | null {
        for (const s of sessions) {
            if (s.id === activeId) {
                return s;
            }
        }
        return sessions.length > 0 ? sessions[0] : null;
    }
    // ===== 接力日志 =====
    static formatTime(ts: number): string {
        const d = new Date(ts);
        const pad = (n: number): string => (n < 10 ? '0' + n.toString() : n.toString());
        return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())} ` +
            `${pad(d.getHours())}:${pad(d.getMinutes())}:${pad(d.getSeconds())}`;
    }
    // 把 JSON 里的普通对象重建为 RelayLogItem 实例（ArkTS 严格模式下更稳妥）
    private static toLogItems(json: string): RelayLogItem[] {
        const raws = JSON.parse(json) as RelayLogItem[];
        const result: RelayLogItem[] = [];
        for (const raw of raws) {
            const item = new RelayLogItem();
            item.time = raw.time;
            item.from = raw.from;
            item.to = raw.to;
            item.mode = raw.mode;
            item.noteCount = raw.noteCount;
            item.byteSize = raw.byteSize;
            item.result = raw.result;
            result.push(item);
        }
        return result;
    }
    static async appendLog(item: RelayLogItem): Promise<void> {
        const json = await StorageService.getString(KEY_RELAY_LOG, '[]');
        let logs: RelayLogItem[] = [];
        try {
            logs = RelayService.toLogItems(json);
        }
        catch (err) {
            logs = [];
        }
        logs.unshift(item);
        if (logs.length > 20) {
            logs = logs.slice(0, 20);
        }
        await StorageService.putString(KEY_RELAY_LOG, JSON.stringify(logs));
    }
    static async loadLogs(): Promise<RelayLogItem[]> {
        const json = await StorageService.getString(KEY_RELAY_LOG, '[]');
        try {
            return RelayService.toLogItems(json);
        }
        catch (err) {
            return [];
        }
    }
}
