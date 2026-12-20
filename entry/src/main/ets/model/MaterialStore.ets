// MaterialStore.ets
// 「用户资料库」：需求 1（上传资料参与画像）、需求 2（资料整理）、需求 6（外文资料）的共同底座。
//
// 【定位】用户上传/粘贴/导入的学习资料（讲义、论文、外文教材摘录等）以纯文本形式
//   保存在本机；整理后的分类结果也写回本库，用户可随时修改。
// 【数据诚实】资料库支持粘贴纯文本，也支持从文件导入 PDF / Word / PPT / TXT / MD：
//   文档由 DocumentParseService 端侧解析为文字后落入本库（扫描件/图片内文字无法提取），
//   界面与帮助里如实说明，不假称支持任意格式上传。
// 【画像参与】资料的分类与语言分布会作为画像维度与紧凑上下文的一部分，
//   与「已确认笔记」共同推测用户画像（需求 1 的循环起点）。

import { StudyScene, NoteItem, NoteSource, MediaType } from './DataModels';
import { StorageService } from './StorageService';
import { t } from './I18nService';

// 资料语言（需求 6：跨越语言障碍的轻量支撑）
export class MaterialLang {
  static readonly ZH: string = 'zh';
  static readonly EN: string = 'en';
  static readonly OTHER: string = 'other';

  static label(v: string): string {
    if (v === MaterialLang.EN) {
      return t('外文');
    }
    if (v === MaterialLang.OTHER) {
      return t('其他语种');
    }
    return t('中文');
  }
}

// 资料来源方式
export class MaterialOrigin {
  static readonly PASTE: string = 'paste';
  static readonly OCR: string = 'ocr';
  static readonly ASR: string = 'asr';
  static readonly IMPORT: string = 'import';
  static readonly HANDWRITING: string = 'handwriting';

  static label(v: string): string {
    if (v === MaterialOrigin.OCR) {
      return t('图片识别');
    }
    if (v === MaterialOrigin.ASR) {
      return t('语音转写');
    }
    if (v === MaterialOrigin.IMPORT) {
      return t('文件导入');
    }
    if (v === MaterialOrigin.HANDWRITING) {
      return t('手写笔记');
    }
    return t('手动录入');
  }
}

export interface MaterialItem {
  id: string;
  title: string;
  content: string;
  course: string;
  scene: string;          // StudyScene
  lang: string;           // MaterialLang
  origin: string;         // MaterialOrigin
  category: string;       // 整理后的分类，用户可修改；空串表示未分类
  summary: string;        // 云端生成的中文摘要/术语对照（需求 6），可为空
  mediaUri: string;       // 手写笔记图片 uri，其他资料为空串
  createdAt: number;
}

export interface MaterialCategory {
  name: string;
  itemIds: string[];
  reason: string;         // 云端给出的分类依据（结合画像）
}

// 单条资料的完整快照（含分类快照），用于删除/撤销失败时精确回滚
export interface MaterialBackup {
  item: MaterialItem | null;
  categories: MaterialCategory[];
}

export interface OrganizeResult {
  ok: boolean;
  categories: MaterialCategory[];
  webUsed: boolean;       // 是否真的使用了联网检索
  webSources: string[];   // 检索结果标题/URL（若有）
  foreignNotes: string[]; // 外文资料的中文摘要 / 术语对照（需求 6）
  summaries: string[];    // 长文本端侧抽取式摘要（本地能力）
  duplicateHints: string[]; // 疑似重复资料提示
  source: string;         // '云端生成' / '端侧关键词聚簇/抽取式摘要'
  degraded: boolean;
  citation: string;
  usedDimensions: string[];
  error: string;
  cancelled?: boolean;
}

const KEY_ITEMS: string = 'flownote_materials_json';
const KEY_CATEGORIES: string = 'flownote_material_cats_json';
const KEY_VERSION: string = 'flownote_materials_version';

export class MaterialStore {
  // 资料库写操作串行队列：避免"读-改-写"并发时后写覆盖先写
  private static writeChain: Promise<void> = Promise.resolve();

  private static enqueue(task: () => Promise<void>): Promise<void> {
    const next: Promise<void> = MaterialStore.writeChain.then(task, task);
    MaterialStore.writeChain = next.then(() => {}, () => {});
    return next;
  }

  static async all(): Promise<MaterialItem[]> {
    const json: string = await StorageService.getString(KEY_ITEMS, '');
    if (json.length === 0) {
      return [];
    }
    try {
      const rawList: (MaterialItem | null)[] = JSON.parse(json) as (MaterialItem | null)[];
      if (!Array.isArray(rawList)) {
        await StorageService.putString('flownote_materials_corrupt', json);
        return [];
      }
      const result: MaterialItem[] = [];
      for (const m of rawList) {
        if (m === null || m === undefined || typeof m !== 'object') {
          continue;
        }
        result.push({
          id: typeof m.id === 'string' ? m.id : '',
          title: typeof m.title === 'string' ? m.title : '',
          content: typeof m.content === 'string' ? m.content : '',
          course: typeof m.course === 'string' ? m.course : '',
          scene: typeof m.scene === 'string' ? m.scene : '',
          lang: typeof m.lang === 'string' ? m.lang : MaterialLang.ZH,
          origin: typeof m.origin === 'string' ? m.origin : MaterialOrigin.PASTE,
          category: typeof m.category === 'string' ? m.category : '',
          summary: typeof m.summary === 'string' ? m.summary : '',
          mediaUri: typeof m.mediaUri === 'string' ? m.mediaUri : '',
          createdAt: typeof m.createdAt === 'number' ? m.createdAt : 0
        });
      }
      return result;
    } catch (error) {
      // 解析失败时保留原始资料库备份，避免后续写入直接覆盖
      await StorageService.putString('flownote_materials_corrupt', json);
      return [];
    }
  }

  private static async addUnlocked(item: MaterialItem): Promise<boolean> {
    const list: MaterialItem[] = await MaterialStore.all();
    list.push(item);
    const itemsOk: boolean = await StorageService.putStringChecked(KEY_ITEMS, JSON.stringify(list));
    if (!itemsOk) {
      return false;
    }
    return await MaterialStore.bumpVersion();
  }

  static add(item: MaterialItem): Promise<boolean> {
    let ok: boolean = false;
    return MaterialStore.enqueue(async () => {
      ok = await MaterialStore.addUnlocked(item);
    }).then(() => ok);
  }

  // 笔记确认入库/修正时，确保资料库中存在对应条目；已存在则同步最新正文
  static ensureFromNote(note: NoteItem, course: string, scene: string): Promise<boolean> {
    let ok: boolean = false;
    return MaterialStore.enqueue(async () => {
      const list: MaterialItem[] = await MaterialStore.all();
      for (let i = 0; i < list.length; i++) {
        const m: MaterialItem = list[i];
        if (m.id === note.id) {
          if (m.content !== note.text) {
            list[i] = {
              id: m.id,
              title: m.title,
              content: note.text,
              course: m.course,
              scene: m.scene,
              lang: m.lang,
              origin: m.origin,
              category: m.category,
              summary: m.summary,
              mediaUri: m.mediaUri,
              createdAt: m.createdAt
            };
            const itemsOk: boolean =
              await StorageService.putStringChecked(KEY_ITEMS, JSON.stringify(list));
            ok = itemsOk && await MaterialStore.bumpVersion();
          } else {
            ok = true;
          }
          return;
        }
      }
      const hasImage: boolean = note.mediaType === MediaType.IMAGE && note.mediaUri.length > 0;
      ok = await MaterialStore.addUnlocked({
        id: note.id,
        title: note.sourceLabel() + ' · ' + note.timeText(),
        content: note.text,
        course: course.trim(),
        scene: scene === StudyScene.AFTER_CLASS ? StudyScene.AFTER_CLASS : StudyScene.IN_CLASS,
        lang: MaterialLang.ZH,
        origin: MaterialStore.originForNoteSource(note.source),
        category: '',
        summary: '',
        mediaUri: hasImage ? note.mediaUri : '',
        createdAt: Date.now()
      });
    }).then(() => ok);
  }

  private static originForNoteSource(source: NoteSource): string {
    if (source === NoteSource.OCR) {
      return MaterialOrigin.OCR;
    }
    if (source === NoteSource.AUDIO || source === NoteSource.RECORDING) {
      return MaterialOrigin.ASR;
    }
    if (source === NoteSource.DOCUMENT || source === NoteSource.MEDIA) {
      return MaterialOrigin.IMPORT;
    }
    if (source === NoteSource.HANDWRITING) {
      return MaterialOrigin.HANDWRITING;
    }
    return MaterialOrigin.PASTE;
  }

  // 用户修改标题/分类/课程/场景/语言后保存（需求 2「允许用户修改」）
  static update(item: MaterialItem): Promise<boolean> {
    let ok: boolean = false;
    return MaterialStore.enqueue(async () => {
      const list: MaterialItem[] = await MaterialStore.all();
      const next: MaterialItem[] = [];
      for (const m of list) {
        if (m.id === item.id) {
          next.push(item);
        } else {
          next.push(m);
        }
      }
      const itemsOk: boolean = await StorageService.putStringChecked(KEY_ITEMS, JSON.stringify(next));
      ok = itemsOk && await MaterialStore.bumpVersion();
    }).then(() => ok);
  }

  // 批量写回分类结果：把每个分类下的 itemIds 对应资料的 category 更新
  // 未出现在任何分类中的资料视为「未分类」，清空旧分类，保证「移出分类」真正生效
  static applyCategories(categories: MaterialCategory[]): Promise<boolean> {
    let ok: boolean = false;
    return MaterialStore.enqueue(async () => {
      const list: MaterialItem[] = await MaterialStore.all();
      const next: MaterialItem[] = [];
      for (const m of list) {
        let cat: string = '';
        for (const c of categories) {
          for (const id of c.itemIds) {
            if (id === m.id) {
              cat = c.name;
            }
          }
        }
        next.push({
          id: m.id,
          title: m.title,
          content: m.content,
          course: m.course,
          scene: m.scene,
          lang: m.lang,
          origin: m.origin,
          category: cat,
          summary: m.summary,
          mediaUri: m.mediaUri ?? '',
          createdAt: m.createdAt
        });
      }
      const itemsOk: boolean = await StorageService.putStringChecked(KEY_ITEMS, JSON.stringify(next));
      const catsOk: boolean =
        await StorageService.putStringChecked(KEY_CATEGORIES, JSON.stringify(categories));
      ok = itemsOk && catsOk && await MaterialStore.bumpVersion();
    }).then(() => ok);
  }

  static async categories(): Promise<MaterialCategory[]> {
    const json: string = await StorageService.getString(KEY_CATEGORIES, '');
    if (json.length === 0) {
      return [];
    }
    try {
      const rawList: (MaterialCategory | null)[] = JSON.parse(json) as (MaterialCategory | null)[];
      if (!Array.isArray(rawList)) {
        return [];
      }
      const result: MaterialCategory[] = [];
      for (const c of rawList) {
        if (c === null || c === undefined || typeof c !== 'object') {
          continue;
        }
        result.push({
          name: typeof c.name === 'string' ? c.name : '',
          itemIds: Array.isArray(c.itemIds) ? c.itemIds : [],
          reason: typeof c.reason === 'string' ? c.reason : ''
        });
      }
      return result;
    } catch (error) {
      return [];
    }
  }

  // 失败回滚用：读取单条资料及其分类列表的完整快照
  static async snapshot(id: string): Promise<MaterialBackup> {
    const list: MaterialItem[] = await MaterialStore.all();
    let item: MaterialItem | null = null;
    for (const m of list) {
      if (m.id === id) {
        item = m;
        break;
      }
    }
    const categories: MaterialCategory[] = await MaterialStore.categories();
    return { item: item, categories: categories };
  }

  // 失败回滚用：恢复原资料条目与分类引用；没有旧条目时确保该 id 被移除
  static restoreSnapshot(id: string, backup: MaterialBackup): Promise<boolean> {
    let ok: boolean = false;
    return MaterialStore.enqueue(async () => {
      const list: MaterialItem[] = await MaterialStore.all();
      const next: MaterialItem[] = [];
      let existing: boolean = false;
      for (const m of list) {
        if (m.id === id) {
          existing = true;
          if (backup.item !== null) {
            next.push(backup.item);
          }
        } else {
          next.push(m);
        }
      }
      if (!existing && backup.item !== null) {
        next.push(backup.item);
      }
      const itemsOk: boolean = await StorageService.putStringChecked(KEY_ITEMS, JSON.stringify(next));
      const catsOk: boolean =
        await StorageService.putStringChecked(KEY_CATEGORIES, JSON.stringify(backup.categories));
      ok = itemsOk && catsOk && await MaterialStore.bumpVersion();
    }).then(() => ok);
  }

  static remove(id: string): Promise<boolean> {
    return MaterialStore.removeMany([id]);
  }

  // 批量删除资料，并同步清理已保存分类中的失效 itemId；所有写操作都检查落盘结果
  static removeMany(ids: string[]): Promise<boolean> {
    if (ids.length === 0) {
      return Promise.resolve(true);
    }
    let ok: boolean = false;
    return MaterialStore.enqueue(async () => {
      const list: MaterialItem[] = await MaterialStore.all();
      const next: MaterialItem[] = [];
      for (const m of list) {
        if (ids.indexOf(m.id) < 0) {
          next.push(m);
        }
      }
      const itemsOk: boolean = await StorageService.putStringChecked(KEY_ITEMS, JSON.stringify(next));
      // 清理分类中指向已删除资料的 id
      let catsOk: boolean = true;
      const cats: MaterialCategory[] = await MaterialStore.categories();
      if (cats.length > 0) {
        const nextCats: MaterialCategory[] = [];
        let changed: boolean = false;
        for (const c of cats) {
          const keepIds: string[] = [];
          for (const id of c.itemIds) {
            if (ids.indexOf(id) < 0) {
              keepIds.push(id);
            } else {
              changed = true;
            }
          }
          if (keepIds.length > 0) {
            nextCats.push({ name: c.name, itemIds: keepIds, reason: c.reason });
          } else {
            changed = true;
          }
        }
        if (changed) {
          catsOk = await StorageService.putStringChecked(KEY_CATEGORIES, JSON.stringify(nextCats));
        }
      }
      let versionOk: boolean = true;
      if (itemsOk && catsOk) {
        const v: number = await MaterialStore.version();
        versionOk = await StorageService.putStringChecked(KEY_VERSION, (v + 1).toString());
      }
      ok = itemsOk && catsOk && versionOk;
    }).then(() => ok);
  }

  static clear(): Promise<boolean> {
    let ok: boolean = false;
    return MaterialStore.enqueue(async () => {
      const itemsOk: boolean = await StorageService.putStringChecked(KEY_ITEMS, '');
      const catsOk: boolean = await StorageService.putStringChecked(KEY_CATEGORIES, '');
      ok = itemsOk && catsOk && await MaterialStore.bumpVersion();
    }).then(() => ok);
  }

  // 按场景/语言统计，供画像引擎使用
  static async stats(): Promise<MaterialStats> {
    const list: MaterialItem[] = await MaterialStore.all();
    const result: MaterialStats = {
      total: list.length,
      zh: 0,
      en: 0,
      other: 0,
      inClass: 0,
      afterClass: 0,
      categorized: 0,
      topCategories: []
    };
    const catCount: CatCount[] = [];
    for (const m of list) {
      if (m.lang === MaterialLang.EN) {
        result.en++;
      } else if (m.lang === MaterialLang.OTHER) {
        result.other++;
      } else {
        result.zh++;
      }
      if (m.scene === StudyScene.AFTER_CLASS) {
        result.afterClass++;
      } else {
        result.inClass++;
      }
      if (m.category.length > 0) {
        result.categorized++;
        let hit: CatCount | null = null;
        for (const c of catCount) {
          if (c.name === m.category) {
            hit = c;
            break;
          }
        }
        if (hit === null) {
          catCount.push({ name: m.category, count: 1 });
        } else {
          hit.count++;
        }
      }
    }
    catCount.sort((a: CatCount, b: CatCount) => b.count - a.count);
    for (const c of catCount) {
      if (result.topCategories.length < 6) {
        result.topCategories.push(c.name);
      }
    }
    return result;
  }

  static async version(): Promise<number> {
    const raw: string = await StorageService.getString(KEY_VERSION, '0');
    const n: number = parseInt(raw, 10);
    return isNaN(n) ? 0 : n;
  }

  private static async bumpVersion(): Promise<boolean> {
    const v: number = await MaterialStore.version();
    return await StorageService.putStringChecked(KEY_VERSION, (v + 1).toString());
  }
}

interface CatCount {
  name: string;
  count: number;
}

export interface MaterialStats {
  total: number;
  zh: number;
  en: number;
  other: number;
  inClass: number;
  afterClass: number;
  categorized: number;
  topCategories: string[];
}

export function emptyOrganizeResult(): OrganizeResult {
  return {
    ok: false,
    categories: [],
    webUsed: false,
    webSources: [],
    foreignNotes: [],
    summaries: [],
    duplicateHints: [],
    source: '',
    degraded: false,
    citation: '',
    usedDimensions: [],
    error: ''
  };
}
