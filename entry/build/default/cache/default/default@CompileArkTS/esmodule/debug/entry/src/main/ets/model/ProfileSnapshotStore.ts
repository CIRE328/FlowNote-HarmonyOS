import type { StudySession } from './DataModels';
import { StorageService } from "@bundle:com.flownote.learning/entry/ets/model/StorageService";
import type { LearnerProfile } from "@bundle:com.flownote.learning/entry/ets/model/LearnerProfile";
import { LearnerProfileStore } from "@bundle:com.flownote.learning/entry/ets/model/LearnerProfile";
import { ConfirmedNoteStore } from "@bundle:com.flownote.learning/entry/ets/model/ConfirmedNoteStore";
import { MaterialStore } from "@bundle:com.flownote.learning/entry/ets/model/MaterialStore";
import { ProfileEngine } from "@bundle:com.flownote.learning/entry/ets/model/ProfileEngine";
const KEY_SNAPSHOT: string = 'flownote_profile_snapshot_json';
const KEY_SIGNATURE: string = 'flownote_profile_signature';
export interface SnapshotInfo {
    exists: boolean;
    generatedAt: number;
    signature: string;
    compactLength: number;
}
export class ProfileSnapshotStore {
    // 当前数据版本签名：任一来源变化都会让快照失效
    static async currentSignature(): Promise<string> {
        const c: number = await ConfirmedNoteStore.version();
        const m: number = await MaterialStore.version();
        const k: number = await LearnerProfileStore.calVersion();
        const r: string = await StorageService.getString('review_mastery', '');
        // 掌握度没有独立版本号：直接把内容纳入签名，
        // 避免「值变化但 JSON 长度不变」时漏掉重算（如 level 0→1 长度相同）
        return c.toString() + '-' + m.toString() + '-' + k.toString() + '-' + r;
    }
    // 读取本地快照（不重算）；不存在返回 null
    static async load(): Promise<LearnerProfile | null> {
        const json: string = await StorageService.getString(KEY_SNAPSHOT, '');
        if (json.length === 0) {
            return null;
        }
        try {
            const parsed: LearnerProfile = JSON.parse(json) as LearnerProfile;
            // 兼容 1.2.0 快照（没有 compact / 计数字段）
            if (parsed.compact === undefined || parsed.compact.length === 0) {
                parsed.compact = ProfileEngine.compact(parsed);
            }
            if (parsed.confirmedNoteCount === undefined) {
                parsed.confirmedNoteCount = parsed.noteCount;
            }
            if (parsed.materialCount === undefined) {
                parsed.materialCount = 0;
            }
            return parsed;
        }
        catch (error) {
            return null;
        }
    }
    // 每次云端调用统一入口：签名一致直接读本地快照，否则重算并落盘
    static async resolve(sessions: StudySession[]): Promise<LearnerProfile> {
        const signature: string = await ProfileSnapshotStore.currentSignature();
        const saved: string = await StorageService.getString(KEY_SIGNATURE, '');
        const snapshot: LearnerProfile | null = await ProfileSnapshotStore.load();
        if (snapshot !== null && saved === signature) {
            return snapshot; // 命中本地画像，无需重算、无需重新注入全量数据
        }
        return await ProfileSnapshotStore.refresh(sessions);
    }
    // 强制重算并落盘（用户点「刷新画像」或数据变化后调用）
    static async refresh(sessions: StudySession[]): Promise<LearnerProfile> {
        const profile: LearnerProfile = await ProfileEngine.build(sessions);
        await StorageService.putString(KEY_SNAPSHOT, JSON.stringify(profile));
        await StorageService.putString(KEY_SIGNATURE, await ProfileSnapshotStore.currentSignature());
        return profile;
    }
    static async info(): Promise<SnapshotInfo> {
        const snapshot: LearnerProfile | null = await ProfileSnapshotStore.load();
        const signature: string = await StorageService.getString(KEY_SIGNATURE, '');
        if (snapshot === null) {
            return { exists: false, generatedAt: 0, signature: signature, compactLength: 0 };
        }
        return {
            exists: true,
            generatedAt: snapshot.generatedAt,
            signature: signature,
            compactLength: snapshot.compact.length
        };
    }
    static async clear(): Promise<void> {
        await StorageService.putString(KEY_SNAPSHOT, '');
        await StorageService.putString(KEY_SIGNATURE, '');
    }
}
