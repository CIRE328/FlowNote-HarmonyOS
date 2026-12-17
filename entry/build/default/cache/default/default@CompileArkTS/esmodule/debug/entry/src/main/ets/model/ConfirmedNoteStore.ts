import { VerifyState, StudyScene } from "@bundle:com.flownote.learning/entry/ets/model/DataModels";
import type { NoteItem } from "@bundle:com.flownote.learning/entry/ets/model/DataModels";
import { StorageService } from "@bundle:com.flownote.learning/entry/ets/model/StorageService";
export interface ConfirmedRecord {
    noteId: string;
    sessionId: string;
    course: string;
    scene: string; // StudyScene 值：课堂 / 课下
    source: string; // NoteSource 值：用于 VARK 推断
    tags: string; // 端侧 NLP 术语标签，TAG_SEP 分隔
    confidence: number;
    corrected: boolean; // 是否经历过用户修正
    hadDoubt: boolean; // 是否曾被标为待确认（疑难点采纳）
    createdAt: number; // 笔记原始时间（会话相对毫秒，转成绝对时间存）
    confirmedAt: number; // 入库时间
    textExcerpt: string; // 仅保存短摘录，供资料整理引用，不复制全文
}
const KEY_DB: string = 'flownote_confirmed_db_json';
const KEY_VERSION: string = 'flownote_confirmed_db_version';
const EXCERPT_MAX: number = 60;
export class ConfirmedNoteStore {
    static async all(): Promise<ConfirmedRecord[]> {
        const json: string = await StorageService.getString(KEY_DB, '');
        if (json.length === 0) {
            return [];
        }
        try {
            const list: ConfirmedRecord[] = JSON.parse(json) as ConfirmedRecord[];
            return list;
        }
        catch (error) {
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
    // 由一条已确认/已修正的笔记构造证据记录并入库（同 id 覆盖）
    static async put(note: NoteItem, sessionId: string, course: string, scene: string, sessionCreatedAt: number): Promise<void> {
        const list: ConfirmedRecord[] = await ConfirmedNoteStore.all();
        const excerpt: string = note.text.length > EXCERPT_MAX
            ? note.text.substring(0, EXCERPT_MAX) : note.text;
        const record: ConfirmedRecord = {
            noteId: note.id,
            sessionId: sessionId,
            course: course.trim().length > 0 ? course.trim() : '未命名课程',
            scene: scene === StudyScene.AFTER_CLASS ? StudyScene.AFTER_CLASS : StudyScene.IN_CLASS,
            source: note.source,
            tags: note.tags,
            confidence: note.confidence,
            corrected: note.hasHistory(),
            // 疑点采纳会在 editHistory 留痕；用户随后确认入库时 verify 已变 CONFIRMED，
            // 因此用留痕判定「曾被 AI 标为疑点」，避免该证据丢失
            hadDoubt: note.verify === VerifyState.DOUBT ||
                note.editHistory.indexOf('【AI 疑点') >= 0,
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
            }
            else {
                next.push(r);
            }
        }
        if (!replaced) {
            next.push(record);
        }
        await StorageService.putString(KEY_DB, JSON.stringify(next));
        await ConfirmedNoteStore.bumpVersion();
    }
    static async remove(noteId: string): Promise<void> {
        const list: ConfirmedRecord[] = await ConfirmedNoteStore.all();
        const next: ConfirmedRecord[] = [];
        for (const r of list) {
            if (r.noteId !== noteId) {
                next.push(r);
            }
        }
        await StorageService.putString(KEY_DB, JSON.stringify(next));
        await ConfirmedNoteStore.bumpVersion();
    }
    static async clear(): Promise<void> {
        await StorageService.putString(KEY_DB, '');
        await ConfirmedNoteStore.bumpVersion();
    }
    // 版本戳：画像快照据此判断是否需要重算（避免每次调用都全量统计，减少上下文开销）
    static async version(): Promise<number> {
        const raw: string = await StorageService.getString(KEY_VERSION, '0');
        const n: number = parseInt(raw, 10);
        return isNaN(n) ? 0 : n;
    }
    private static async bumpVersion(): Promise<void> {
        const v: number = await ConfirmedNoteStore.version();
        await StorageService.putString(KEY_VERSION, (v + 1).toString());
    }
}
