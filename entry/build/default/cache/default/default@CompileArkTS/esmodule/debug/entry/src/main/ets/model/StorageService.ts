import preferences from "@ohos:data.preferences";
import type { BusinessError } from "@ohos:base";
import type common from "@ohos:app.ability.common";
import { StudySession, NoteItem, MediaType, StudyScene } from "@bundle:com.flownote.learning/entry/ets/model/DataModels";
import type { NoteSource, VerifyState } from "@bundle:com.flownote.learning/entry/ets/model/DataModels";
const STORE_NAME: string = 'flownote_store';
const KEY_SESSIONS: string = 'sessions_json';
// 接力功能使用的键（应用接续 / 设备覆盖 / 接力包 / 接力日志）
export const KEY_DEVICE_OVERRIDE: string = 'device_override';
export const KEY_RELAY_PACKAGE: string = 'relay_package_json';
export const KEY_RELAY_LOG: string = 'relay_log_json';
interface RawNote {
    id: string;
    text: string;
    originalText: string;
    source: string;
    sourceRef: string;
    timestamp: number;
    confidence: number;
    verify: string;
    mediaUri?: string;
    mediaType?: string;
    editHistory?: string;
    tags?: string;
}
interface RawSession {
    id: string;
    title: string;
    course: string;
    createdAt: number;
    device: string;
    scene?: string; // 可选：兼容 1.2.0 及更早版本保存的数据
    notes: RawNote[];
}
export class StorageService {
    private static dataStore: preferences.Preferences | null = null;
    // 初始化：获取 Preferences 实例。需在 UIAbility 的 onCreate 中调用。
    static async init(context: common.Context): Promise<void> {
        try {
            StorageService.dataStore = await preferences.getPreferences(context, STORE_NAME);
        }
        catch (error) {
            const err = error as BusinessError;
            console.error(`[FlowNote] init preferences failed: ${err.code}, ${err.message}`);
        }
    }
    // 加载全部会话；如果没有数据则返回空数组
    static async loadSessions(): Promise<StudySession[]> {
        if (StorageService.dataStore === null) {
            return [];
        }
        try {
            const json: string = await StorageService.dataStore.get(KEY_SESSIONS, '') as string;
            if (json.length === 0) {
                return [];
            }
            const rawList: RawSession[] = JSON.parse(json) as RawSession[];
            return StorageService.deserialize(rawList);
        }
        catch (error) {
            const err = error as BusinessError;
            console.error(`[FlowNote] load sessions failed: ${err.code}, ${err.message}`);
            return [];
        }
    }
    // 保存全部会话
    static async saveSessions(sessions: StudySession[]): Promise<void> {
        if (StorageService.dataStore === null) {
            return;
        }
        try {
            const rawList: RawSession[] = StorageService.serialize(sessions);
            await StorageService.dataStore.put(KEY_SESSIONS, JSON.stringify(rawList));
            await StorageService.dataStore.flush();
        }
        catch (error) {
            const err = error as BusinessError;
            console.error(`[FlowNote] save sessions failed: ${err.code}, ${err.message}`);
        }
    }
    // ===== 接力功能复用能力 =====
    // 暴露序列化/反序列化，让「应用内接力包」与「系统应用接续 wantParam」共用同一份转换逻辑。
    static encodeSessions(sessions: StudySession[]): string {
        return JSON.stringify(StorageService.serialize(sessions));
    }
    static decodeSessions(json: string): StudySession[] {
        const rawList: RawSession[] = JSON.parse(json) as RawSession[];
        return StorageService.deserialize(rawList);
    }
    // 通用字符串 KV（设备覆盖设置、接力包、接力日志）
    static async putString(key: string, value: string): Promise<void> {
        if (StorageService.dataStore === null) {
            return;
        }
        try {
            await StorageService.dataStore.put(key, value);
            await StorageService.dataStore.flush();
        }
        catch (error) {
            const err = error as BusinessError;
            console.error(`[FlowNote] putString failed: ${err.code}, ${err.message}`);
        }
    }
    static async getString(key: string, defaultValue: string = ''): Promise<string> {
        if (StorageService.dataStore === null) {
            return defaultValue;
        }
        try {
            return await StorageService.dataStore.get(key, defaultValue) as string;
        }
        catch (error) {
            const err = error as BusinessError;
            console.error(`[FlowNote] getString failed: ${err.code}, ${err.message}`);
            return defaultValue;
        }
    }
    // 清除全部本地数据（会话、接力包、日志、掌握度、覆盖设置等）
    static async clearAll(): Promise<boolean> {
        if (StorageService.dataStore === null) {
            return false;
        }
        try {
            await StorageService.dataStore.clear();
            await StorageService.dataStore.flush();
            return true;
        }
        catch (error) {
            const err = error as BusinessError;
            console.error(`[FlowNote] clearAll failed: ${err.code}, ${err.message}`);
            return false;
        }
    }
    private static serialize(sessions: StudySession[]): RawSession[] {
        const result: RawSession[] = [];
        for (const session of sessions) {
            const rawNotes: RawNote[] = [];
            for (const note of session.notes) {
                rawNotes.push({
                    id: note.id,
                    text: note.text,
                    originalText: note.originalText,
                    source: note.source,
                    sourceRef: note.sourceRef,
                    timestamp: note.timestamp,
                    confidence: note.confidence,
                    verify: note.verify,
                    mediaUri: note.mediaUri,
                    mediaType: note.mediaType,
                    editHistory: note.editHistory,
                    tags: note.tags
                });
            }
            result.push({
                id: session.id,
                title: session.title,
                course: session.course,
                createdAt: session.createdAt,
                device: session.device,
                scene: session.scene,
                notes: rawNotes
            });
        }
        return result;
    }
    private static deserialize(rawList: RawSession[]): StudySession[] {
        const result: StudySession[] = [];
        for (const raw of rawList) {
            const session = new StudySession(raw.id, raw.title, raw.course, raw.createdAt, raw.device);
            // 旧数据没有 scene 字段，按「课堂」兜底，保证接力包/偏好设置向后兼容
            session.scene = raw.scene === StudyScene.AFTER_CLASS
                ? StudyScene.AFTER_CLASS : StudyScene.IN_CLASS;
            for (const rawNote of raw.notes) {
                const note = new NoteItem(rawNote.id, rawNote.text, rawNote.source as NoteSource, rawNote.sourceRef, rawNote.timestamp, rawNote.confidence);
                note.originalText = rawNote.originalText;
                note.verify = rawNote.verify as VerifyState;
                note.mediaUri = rawNote.mediaUri ?? '';
                note.mediaType = (rawNote.mediaType as MediaType) ?? MediaType.NONE;
                note.editHistory = rawNote.editHistory ?? '';
                note.tags = rawNote.tags ?? '';
                session.notes.push(note);
            }
            result.push(session);
        }
        return result;
    }
}
