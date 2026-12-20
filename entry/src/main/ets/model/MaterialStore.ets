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

// 资料语言（需求 6：跨越语言障碍的轻量支撑）
export class MaterialLang {
  static readonly ZH: string = 'zh';
  static readonly EN: string = 'en';
  static readonly OTHER: string = 'other';

  static label(v: string): string {
    if (v === MaterialLang.EN) {
      return '外文';
    }
    if (v === MaterialLang.OTHER) {
      return '其他语种';
    }
    return '中文';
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
      return '图片识别';
    }
    if (v === MaterialOrigin.ASR) {
      return '语音转写';
    }
    if (v === MaterialOrigin.IMPORT) {
      return '文件导入';
    }
    if (v === MaterialOrigin.HANDWRITING) {
      return '手写笔记';
    }
    return '手动录入';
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
}

const KEY_ITEMS: string = 'flownote_materials_json';
const KEY_CATEGORIES: string = 'flownote_material_cats_json';
const KEY_VERSION: string = 'flownote_materials_version';

export class MaterialStore {

  static async all(): Promise<MaterialItem[]> {
    const json: string = await StorageService.getString(KEY_ITEMS, '');
    if (json.length === 0) {
      return [];
    }
    try {
      const raw: MaterialItem[] = JSON.parse(json) as MaterialItem[];
      const result: MaterialItem[] = [];
      for (const m of raw) {
        result.push({
          id: m.id,
          title: m.title,
          content: m.content,
          course: m.course,
          scene: m.scene,
          lang: m.lang,
          origin: m.origin,
          category: m.category,
          summary: m.summary,
          mediaUri: m.mediaUri ?? '',
          createdAt: m.createdAt
        });
      }
      return result;
    } catch (error) {
      return [];
    }
  }

  static async add(item: MaterialItem): Promise<void> {
    const list: MaterialItem[] = await MaterialStore.all();
    list.push(item);
    await StorageService.putString(KEY_ITEMS, JSON.stringify(list));
    await MaterialStore.bumpVersion();
  }

  // 笔记确认入库/修正时，确保资料库中存在对应条目；已存在则同步最新正文
  static async ensureFromNote(note: NoteItem, course: string, scene: string): Promise<void> {
    const list: MaterialItem[] = await MaterialStore.all();
    for (const m of list) {
      if (m.id === note.id) {
        if (m.content !== note.text) {
          await MaterialStore.update({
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
          });
        }
        return;
      }
    }
    const hasImage: boolean = note.mediaType === MediaType.IMAGE && note.mediaUri.length > 0;
    await MaterialStore.add({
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
  static async update(item: MaterialItem): Promise<void> {
    const list: MaterialItem[] = await MaterialStore.all();
    const next: MaterialItem[] = [];
    for (const m of list) {
      if (m.id === item.id) {
        next.push(item);
      } else {
        next.push(m);
      }
    }
    await StorageService.putString(KEY_ITEMS, JSON.stringify(next));
    await MaterialStore.bumpVersion();
  }

  // 批量写回分类结果：把每个分类下的 itemIds 对应资料的 category 更新
  static async applyCategories(categories: MaterialCategory[]): Promise<void> {
    const list: MaterialItem[] = await MaterialStore.all();
    const next: MaterialItem[] = [];
    for (const m of list) {
      let cat: string = m.category;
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
    await StorageService.putString(KEY_ITEMS, JSON.stringify(next));
    await StorageService.putString(KEY_CATEGORIES, JSON.stringify(categories));
    await MaterialStore.bumpVersion();
  }

  static async categories(): Promise<MaterialCategory[]> {
    const json: string = await StorageService.getString(KEY_CATEGORIES, '');
    if (json.length === 0) {
      return [];
    }
    try {
      return JSON.parse(json) as MaterialCategory[];
    } catch (error) {
      return [];
    }
  }

  static async remove(id: string): Promise<void> {
    const list: MaterialItem[] = await MaterialStore.all();
    const next: MaterialItem[] = [];
    for (const m of list) {
      if (m.id !== id) {
        next.push(m);
      }
    }
    await StorageService.putString(KEY_ITEMS, JSON.stringify(next));
    await MaterialStore.bumpVersion();
  }

  static async clear(): Promise<void> {
    await StorageService.putString(KEY_ITEMS, '');
    await StorageService.putString(KEY_CATEGORIES, '');
    await MaterialStore.bumpVersion();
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

  private static async bumpVersion(): Promise<void> {
    const v: number = await MaterialStore.version();
    await StorageService.putString(KEY_VERSION, (v + 1).toString());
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
