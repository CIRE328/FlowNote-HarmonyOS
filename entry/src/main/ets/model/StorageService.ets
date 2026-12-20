// StorageService.ets
// 本地持久化服务：使用 @ohos.data.preferences 保存学习会话。
// 说明：Preferences 适合保存结构化数据；这里把会话序列化为 JSON 字符串存储，
// 读取时再反序列化为带方法的类实例（通过重新构造）。

import { preferences } from '@kit.ArkData';
import { BusinessError } from '@kit.BasicServicesKit';
import { common } from '@kit.AbilityKit';
import { StudySession, NoteItem, NoteSource, VerifyState, MediaType, StudyScene, SceneUtil } from './DataModels';

const STORE_NAME: string = 'flownote_store';
const KEY_SESSIONS: string = 'sessions_json';

// 接力功能使用的键（应用接续 / 设备覆盖 / 接力包 / 接力日志）
export const KEY_DEVICE_OVERRIDE: string = 'device_override';
export const KEY_RELAY_PACKAGE: string = 'relay_package_json';
export const KEY_RELAY_LOG: string = 'relay_log_json';
// 外观模式：system / light / dark
export const KEY_THEME_MODE: string = 'theme_mode';
// 界面语言：zh-CN / en-US
export const KEY_LANGUAGE: string = 'language';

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
  doubtAdopted?: boolean;
}

interface RawSession {
  id: string;
  title: string;
  course: string;
  createdAt: number;
  device: string;
  scene: string;
  notes: RawNote[];
}

export class StorageService {
  private static dataStore: preferences.Preferences | null = null;
  // 测试用写入失败模拟：仅让写入路径返回 false，不触碰真实数据与密钥
  private static simulateWriteFailure: boolean = false;
  // 所有写操作串行执行，避免连续保存时旧快照后落盘覆盖新数据
  private static writeChain: Promise<void> = Promise.resolve();

  static setSimulateWriteFailure(enabled: boolean): void {
    StorageService.simulateWriteFailure = enabled;
  }

  private static enqueueWrite(task: () => Promise<void>): Promise<void> {
    const next: Promise<void> = StorageService.writeChain.then(task, task);
    StorageService.writeChain = next.then(() => {}, () => {});
    return next;
  }

  // 初始化：获取 Preferences 实例。需在 UIAbility 的 onCreate 中调用。
  static async init(context: common.Context): Promise<void> {
    try {
      StorageService.dataStore = await preferences.getPreferences(context, STORE_NAME);
    } catch (error) {
      const err = error as BusinessError;
      console.error(`[FlowNote] init preferences failed: ${err.code}, ${err.message}`);
    }
  }

  // 加载全部会话；如果没有数据则返回空数组
  static async loadSessions(): Promise<StudySession[]> {
    if (StorageService.dataStore === null) {
      return [];
    }
    let json: string = '';
    try {
      json = await StorageService.dataStore.get(KEY_SESSIONS, '') as string;
      if (json.length === 0) {
        return [];
      }
      const rawList: RawSession[] = JSON.parse(json) as RawSession[];
      return StorageService.deserialize(rawList);
    } catch (error) {
      const err = error as BusinessError;
      console.error(`[FlowNote] load sessions failed: ${err.code}, ${err.message}`);
      // 解析失败时保留原始数据备份，避免下一次保存把损坏但可人工恢复的数据直接覆盖
      if (json.length > 0) {
        try {
          await StorageService.dataStore.put('sessions_json_corrupt', json);
          await StorageService.dataStore.flush();
        } catch (backupError) {
          console.error('[FlowNote] backup corrupt sessions failed');
        }
      }
      return [];
    }
  }

  // 保存全部会话（快照在调用时生成，写入按调用顺序串行落盘）
  static saveSessions(sessions: StudySession[]): Promise<void> {
    return StorageService.saveSessionsChecked(sessions).then(() => {});
  }

  // 与 saveSessions 相同，但返回是否真正落盘成功，供需要如实反馈的调用方（如接力接收）判断
  static saveSessionsChecked(sessions: StudySession[]): Promise<boolean> {
    let snapshot: string = '';
    try {
      snapshot = JSON.stringify(StorageService.serialize(sessions));
    } catch (error) {
      console.error('[FlowNote] serialize sessions failed');
      return Promise.resolve(false);
    }
    let ok: boolean = false;
    return StorageService.enqueueWrite(async () => {
      if (StorageService.dataStore === null || StorageService.simulateWriteFailure) {
        return;
      }
      try {
        await StorageService.dataStore.put(KEY_SESSIONS, snapshot);
        await StorageService.dataStore.flush();
        ok = true;
      } catch (error) {
        const err = error as BusinessError;
        console.error(`[FlowNote] save sessions failed: ${err.code}, ${err.message}`);
      }
    }).then(() => ok);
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
  static putString(key: string, value: string): Promise<void> {
    return StorageService.putStringChecked(key, value).then(() => {});
  }

  // 与 putString 相同，但返回是否真正写入成功，供需要如实反馈保存结果的调用方判断
  static putStringChecked(key: string, value: string): Promise<boolean> {
    let ok: boolean = false;
    return StorageService.enqueueWrite(async () => {
      if (StorageService.dataStore === null || StorageService.simulateWriteFailure) {
        return;
      }
      try {
        await StorageService.dataStore.put(key, value);
        await StorageService.dataStore.flush();
        ok = true;
      } catch (error) {
        const err = error as BusinessError;
        console.error(`[FlowNote] putString failed: ${err.code}, ${err.message}`);
      }
    }).then(() => ok);
  }

  static async getString(key: string, defaultValue: string = ''): Promise<string> {
    if (StorageService.dataStore === null) {
      return defaultValue;
    }
    try {
      return await StorageService.dataStore.get(key, defaultValue) as string;
    } catch (error) {
      const err = error as BusinessError;
      console.error(`[FlowNote] getString failed: ${err.code}, ${err.message}`);
      return defaultValue;
    }
  }

  // 清除全部本地数据（会话、接力包、日志、掌握度、覆盖设置等）
  static async clearAll(): Promise<boolean> {
    let ok: boolean = false;
    await StorageService.enqueueWrite(async () => {
      if (StorageService.dataStore === null || StorageService.simulateWriteFailure) {
        return;
      }
      try {
        await StorageService.dataStore.clear();
        await StorageService.dataStore.flush();
        ok = true;
      } catch (error) {
        const err = error as BusinessError;
        console.error(`[FlowNote] clearAll failed: ${err.code}, ${err.message}`);
      }
    });
    return ok;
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
          tags: note.tags,
          doubtAdopted: note.doubtAdopted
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
    if (!Array.isArray(rawList)) {
      return result;
    }
    for (const raw of rawList) {
      try {
        if (raw == null || typeof raw.id !== 'string') {
          continue;
        }
        const session = new StudySession(
          raw.id,
          typeof raw.title === 'string' ? raw.title : '',
          typeof raw.course === 'string' ? raw.course : '',
          typeof raw.createdAt === 'number' && isFinite(raw.createdAt) ? raw.createdAt : 0,
          typeof raw.device === 'string' ? raw.device : '');
        // 场景缺失/非法时统一归一化，避免下游读取 undefined
        session.scene = SceneUtil.normalize(typeof raw.scene === 'string' ? raw.scene : '');
        const rawNotes: RawNote[] = Array.isArray(raw.notes) ? raw.notes : [];
        for (const rawNote of rawNotes) {
          if (rawNote == null || typeof rawNote !== 'object' || typeof rawNote.id !== 'string') {
            continue;
          }
          const source: NoteSource = StorageService.parseSource(
            typeof rawNote.source === 'string' ? rawNote.source : undefined);
          const timestamp: number = typeof rawNote.timestamp === 'number' &&
            isFinite(rawNote.timestamp) && rawNote.timestamp >= 0 ? rawNote.timestamp : 0;
          const confidence: number = typeof rawNote.confidence === 'number' &&
            isFinite(rawNote.confidence) && rawNote.confidence >= 0 && rawNote.confidence <= 1
            ? rawNote.confidence : 0.95;
          const note = new NoteItem(
            rawNote.id,
            typeof rawNote.text === 'string' ? rawNote.text : '',
            source,
            typeof rawNote.sourceRef === 'string' ? rawNote.sourceRef : '',
            timestamp,
            confidence
          );
          note.originalText = typeof rawNote.originalText === 'string'
            ? rawNote.originalText : note.text;
          // 校验状态缺失/非法时保留构造函数按置信度给出的默认值
          const verify: VerifyState | null = StorageService.parseVerify(
            typeof rawNote.verify === 'string' ? rawNote.verify : undefined);
          if (verify !== null) {
            note.verify = verify;
          }
          note.mediaUri = typeof rawNote.mediaUri === 'string' ? rawNote.mediaUri : '';
          note.mediaType = StorageService.parseMediaType(
            typeof rawNote.mediaType === 'string' ? rawNote.mediaType : undefined);
          note.editHistory = typeof rawNote.editHistory === 'string' ? rawNote.editHistory : '';
          note.tags = typeof rawNote.tags === 'string' ? rawNote.tags : '';
          note.doubtAdopted = rawNote.doubtAdopted === true;
          session.notes.push(note);
        }
        result.push(session);
      } catch (error) {
        console.error('[FlowNote] skip corrupt session during deserialize');
      }
    }
    return result;
  }

  private static parseSource(raw: string | undefined): NoteSource {
    switch (raw) {
      case 'audio':
        return NoteSource.AUDIO;
      case 'ocr':
        return NoteSource.OCR;
      case 'handwriting':
        return NoteSource.HANDWRITING;
      case 'manual':
        return NoteSource.MANUAL;
      case 'photo':
        return NoteSource.PHOTO;
      case 'recording':
        return NoteSource.RECORDING;
      case 'document':
        return NoteSource.DOCUMENT;
      case 'media':
        return NoteSource.MEDIA;
      case 'translation':
        return NoteSource.TRANSLATION;
      default:
        return NoteSource.HANDWRITING;
    }
  }

  private static parseVerify(raw: string | undefined): VerifyState | null {
    switch (raw) {
      case 'confirmed':
        return VerifyState.CONFIRMED;
      case 'corrected':
        return VerifyState.CORRECTED;
      case 'doubt':
        return VerifyState.DOUBT;
      case 'unchecked':
        return VerifyState.UNCHECKED;
      default:
        return null;
    }
  }

  private static parseMediaType(raw: string | undefined): MediaType {
    switch (raw) {
      case 'image':
        return MediaType.IMAGE;
      case 'audio':
        return MediaType.AUDIO;
      case 'video':
        return MediaType.VIDEO;
      case 'document':
        return MediaType.DOCUMENT;
      default:
        return MediaType.NONE;
    }
  }
}
