// ConfirmedNoteStore.ets
// 「已确认记录数据库」：需求 5 的核心。
//
// 【定位】用户在笔记页点「确认无误」或「保存修正」后，这条记录才进入本库；
//   只有入库后的记录才参与用户画像统计。未确认、待确认、被忽略的记录不进入画像，
//   这样画像反映的始终是「用户认可的学习内容」，符合赛题「数据诚实」要求。
// 【本地持久化】全部保存在本机 Preferences，键 flownote_confirmed_db_json。
// 【画像闭环】入库/移除会由 ProfileSnapshotStore 监听版本变化，触发画像重算并落盘，
//   下次调用大模型时读取的就是更新后的画像 —— 形成「确认 → 画像 → 更准的疑点/规划」循环。
// 【去重】以 noteId 为唯一键，重复确认只更新不新增；修正后再次确认会覆盖证据字段。

import { t } from './I18nService';
import { StudySession, NoteItem, VerifyState, StudyScene } from './DataModels';
import { StorageService } from './StorageService';
import { MaterialStore } from './MaterialStore';

export interface ConfirmedRecord {
  noteId: string;
  sessionId: string;
  course: string;
  scene: string;         // StudyScene 值：课堂 / 课下
  source: string;        // NoteSource 值：用于 VARK 推断
  tags: string;          // 端侧 NLP 术语标签，TAG_SEP 分隔
  confidence: number;
  corrected: boolean;    // 是否经历过用户修正
  hadDoubt: boolean;     // 是否曾被标为待确认（疑难点采纳）
  createdAt: number;     // 笔记原始时间（会话相对毫秒，转成绝对时间存）
  confirmedAt: number;   // 入库时间
  textExcerpt: string;   // 仅保存短摘录，供资料整理引用，不复制全文
}

const KEY_DB: string = 'flownote_confirmed_db_json';
const KEY_VERSION: string = 'flownote_confirmed_db_version';
const EXCERPT_MAX: number = 60;

export class ConfirmedNoteStore {
  // 写操作串行队列，避免并发确认时读-改-写互相覆盖
  private static writeChain: Promise<void> = Promise.resolve();

  private static enqueue(task: () => Promise<void>): Promise<void> {
    const next: Promise<void> = ConfirmedNoteStore.writeChain.then(task, task);
    ConfirmedNoteStore.writeChain = next.then(() => {}, () => {});
    return next;
  }

  static async all(): Promise<ConfirmedRecord[]> {
    const json: string = await StorageService.getString(KEY_DB, '');
    if (json.length === 0) {
      return [];
    }
    try {
      const list: ConfirmedRecord[] = JSON.parse(json) as ConfirmedRecord[];
      return Array.isArray(list) ? list : [];
    } catch (error) {
      await StorageService.putString('flownote_confirmed_db_corrupt', json);
      return [];
    }
  }

  static async count(): Promise<number> {
    const list: ConfirmedRecord[] = await ConfirmedNoteStore.all();
    return list.length;
  }

  static async has(noteId: string): Promise<boolean> {
    const list: ConfirmedRecord[] = await ConfirmedNoteStore.all();
    for (const r of list) {
      if (r.noteId === noteId) {
        return true;
      }
    }
    return false;
  }

  static async get(noteId: string): Promise<ConfirmedRecord | null> {
    const list: ConfirmedRecord[] = await ConfirmedNoteStore.all();
    for (const r of list) {
      if (r.noteId === noteId) {
        return r;
      }
    }
    return null;
  }

  // 失败回滚用：按原样恢复旧记录（保留原 confirmedAt 等字段），不存在则新增
  static restore(record: ConfirmedRecord): Promise<boolean> {
    let ok: boolean = false;
    return ConfirmedNoteStore.enqueue(async () => {
      const list: ConfirmedRecord[] = await ConfirmedNoteStore.all();
      const next: ConfirmedRecord[] = [];
      let replaced: boolean = false;
      for (const r of list) {
        if (r.noteId === record.noteId) {
          next.push(record);
          replaced = true;
        } else {
          next.push(r);
        }
      }
      if (!replaced) {
        next.push(record);
      }
      const dbOk: boolean = await StorageService.putStringChecked(KEY_DB, JSON.stringify(next));
      if (!dbOk) {
        ok = false;
        return;
      }
      ok = await ConfirmedNoteStore.bumpVersion();
    }).then(() => ok);
  }

  private static async putUnlocked(note: NoteItem, sessionId: string, course: string,
                                   scene: string, sessionCreatedAt: number): Promise<boolean> {
    const list: ConfirmedRecord[] = await ConfirmedNoteStore.all();
    const excerpt: string = note.text.length > EXCERPT_MAX
      ? note.text.substring(0, EXCERPT_MAX) : note.text;
    const record: ConfirmedRecord = {
      noteId: note.id,
      sessionId: sessionId,
      course: course.trim().length > 0 ? course.trim() : t("未命名课程"),
      scene: scene === StudyScene.AFTER_CLASS ? StudyScene.AFTER_CLASS : StudyScene.IN_CLASS,
      source: note.source,
      tags: note.tags,
      confidence: note.confidence,
      corrected: note.hasHistory(),
      // 疑点采纳会写入语言无关标记 doubtAdopted 并在 editHistory 留痕；
      // 用户随后确认入库时 verify 已变 CONFIRMED，仍可据此保留「曾标为疑点」的证据。
      hadDoubt: note.verify === VerifyState.DOUBT || note.doubtAdopted,
      createdAt: sessionCreatedAt + note.timestamp,
      confirmedAt: Date.now(),
      textExcerpt: excerpt
    };
    const next: ConfirmedRecord[] = [];
    let replaced: boolean = false;
    for (const r of list) {
      if (r.noteId === note.id) {
        next.push(record);
        replaced = true;
      } else {
        next.push(r);
      }
    }
    if (!replaced) {
      next.push(record);
    }
    const dbOk: boolean = await StorageService.putStringChecked(KEY_DB, JSON.stringify(next));
    if (!dbOk) {
      return false;
    }
    return await ConfirmedNoteStore.bumpVersion();
  }

  // 由一条已确认/已修正的笔记构造证据记录并入库（同 id 覆盖）
  static put(note: NoteItem, sessionId: string, course: string,
             scene: string, sessionCreatedAt: number): Promise<boolean> {
    let ok: boolean = false;
    return ConfirmedNoteStore.enqueue(async () => {
      ok = await ConfirmedNoteStore.putUnlocked(note, sessionId, course, scene, sessionCreatedAt);
    }).then(() => ok);
  }

  static remove(noteId: string): Promise<boolean> {
    let ok: boolean = false;
    return ConfirmedNoteStore.enqueue(async () => {
      const list: ConfirmedRecord[] = await ConfirmedNoteStore.all();
      const next: ConfirmedRecord[] = [];
      for (const r of list) {
        if (r.noteId !== noteId) {
          next.push(r);
        }
      }
      const dbOk: boolean = await StorageService.putStringChecked(KEY_DB, JSON.stringify(next));
      if (!dbOk) {
        ok = false;
        return;
      }
      ok = await ConfirmedNoteStore.bumpVersion();
    }).then(() => ok);
  }

  static clear(): Promise<boolean> {
    let ok: boolean = false;
    return ConfirmedNoteStore.enqueue(async () => {
      const dbOk: boolean = await StorageService.putStringChecked(KEY_DB, '');
      const v: number = await ConfirmedNoteStore.version();
      const verOk: boolean = await StorageService.putStringChecked(KEY_VERSION, (v + 1).toString());
      ok = dbOk && verOk;
    }).then(() => ok);
  }

  // 接力/接续后补齐衍生数据：源端已确认的笔记在目标端补写入已确认记录与资料库
  static syncFromSessions(sessions: StudySession[]): Promise<boolean> {
    let allOk: boolean = true;
    return ConfirmedNoteStore.enqueue(async () => {
      const existing: ConfirmedRecord[] = await ConfirmedNoteStore.all();
      const existingIds: string[] = [];
      for (const r of existing) {
        existingIds.push(r.noteId);
      }
      for (const session of sessions) {
        for (const note of session.notes) {
          const inDbState: boolean = note.verify === VerifyState.CONFIRMED ||
            note.verify === VerifyState.CORRECTED;
          if (!inDbState || existingIds.indexOf(note.id) >= 0) {
            continue;
          }
          const putOk: boolean = await ConfirmedNoteStore.putUnlocked(note, session.id,
            session.course, session.scene, session.createdAt);
          const matOk: boolean = await MaterialStore.ensureFromNote(note, session.course,
            session.scene);
          if (!putOk || !matOk) {
            allOk = false;
          }
          existingIds.push(note.id);
        }
      }
    }).then(() => allOk);
  }

  // 版本戳：画像快照据此判断是否需要重算（避免每次调用都全量统计，减少上下文开销）
  static async version(): Promise<number> {
    const raw: string = await StorageService.getString(KEY_VERSION, '0');
    const n: number = parseInt(raw, 10);
    return isNaN(n) ? 0 : n;
  }

  private static async bumpVersion(): Promise<boolean> {
    const v: number = await ConfirmedNoteStore.version();
    return await StorageService.putStringChecked(KEY_VERSION, (v + 1).toString());
  }
}
