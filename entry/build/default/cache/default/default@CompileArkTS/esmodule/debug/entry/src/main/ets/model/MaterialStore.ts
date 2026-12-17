import { StudyScene } from "@bundle:com.flownote.learning/entry/ets/model/DataModels";
import { StorageService } from "@bundle:com.flownote.learning/entry/ets/model/StorageService";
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
        return '手动录入';
    }
}
export interface MaterialItem {
    id: string;
    title: string;
    content: string;
    course: string;
    scene: string; // StudyScene
    lang: string; // MaterialLang
    origin: string; // MaterialOrigin
    category: string; // 整理后的分类，用户可修改；空串表示未分类
    summary: string; // 云端生成的中文摘要/术语对照（需求 6），可为空
    createdAt: number;
}
export interface MaterialCategory {
    name: string;
    itemIds: string[];
    reason: string; // 云端给出的分类依据（结合画像）
}
export interface OrganizeResult {
    ok: boolean;
    categories: MaterialCategory[];
    webUsed: boolean; // 是否真的使用了联网检索
    webSources: string[]; // 检索结果标题/URL（若有）
    foreignNotes: string[]; // 外文资料的中文摘要 / 术语对照（需求 6）
    source: string; // '云端生成' / '端侧规则（降级）'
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
            return JSON.parse(json) as MaterialItem[];
        }
        catch (error) {
            return [];
        }
    }
    static async add(item: MaterialItem): Promise<void> {
        const list: MaterialItem[] = await MaterialStore.all();
        list.push(item);
        await StorageService.putString(KEY_ITEMS, JSON.stringify(list));
        await MaterialStore.bumpVersion();
    }
    // 用户修改标题/分类/课程/场景/语言后保存（需求 2「允许用户修改」）
    static async update(item: MaterialItem): Promise<void> {
        const list: MaterialItem[] = await MaterialStore.all();
        const next: MaterialItem[] = [];
        for (const m of list) {
            if (m.id === item.id) {
                next.push(item);
            }
            else {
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
        }
        catch (error) {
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
            }
            else if (m.lang === MaterialLang.OTHER) {
                result.other++;
            }
            else {
                result.zh++;
            }
            if (m.scene === StudyScene.AFTER_CLASS) {
                result.afterClass++;
            }
            else {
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
                }
                else {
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
        source: '',
        degraded: false,
        citation: '',
        usedDimensions: [],
        error: ''
    };
}
