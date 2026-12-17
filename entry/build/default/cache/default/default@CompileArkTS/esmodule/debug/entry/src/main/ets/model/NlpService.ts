import textProcessing from "@hms:ai.nlp.textProcessing";
import { EntityType } from "@hms:ai.nlp.textProcessing";
import type { BusinessError } from "@ohos:base";
// 单条文本的分析结果
export interface NlpAnalysis {
    ok: boolean; // 端侧 NLP 是否真实可用
    terms: string[]; // 术语（按权重降序，最多 6 个）
    tags: string[]; // 展示用标签（实体优先，其次术语，最多 4 个）
    entityCount: number; // 抽到的实体数
    wordCount: number; // 分词得到的词数
    reason: string; // 处理说明（数据诚实）
}
// 词条打分用的中间结构
interface TermCandidate {
    word: string;
    score: number;
}
// 无信息量的高频泛词，不作为术语
const STOP_WORDS: string[] = [
    '这个', '那个', '这样', '那样', '这些', '那些', '什么', '怎么', '为什么',
    '我们', '你们', '他们', '自己', '大家', '同学', '老师',
    '可以', '应该', '需要', '然后', '因为', '所以', '但是', '如果', '虽然',
    '就是', '不是', '没有', '一个', '一些', '一下', '时候', '东西', '问题',
    '地方', '方面', '情况', '内容', '部分', '方式', '方法', '过程', '结果'
];
export class NlpService {
    // 初始化只做一次；失败后不再反复重试，避免每次点击都等超时
    private static inited: boolean = false;
    private static available: boolean = true;
    private static initPromise: Promise<boolean> | null = null;
    // 端侧 NLP 是否可用（供界面提示）
    static isAvailable(): boolean {
        return NlpService.available;
    }
    // 懒初始化：多处并发调用时复用同一个 Promise
    private static async ensureInit(): Promise<boolean> {
        if (NlpService.inited) {
            return NlpService.available;
        }
        if (!NlpService.available) {
            return false;
        }
        if (NlpService.initPromise !== null) {
            return NlpService.initPromise;
        }
        NlpService.initPromise = NlpService.doInit();
        return NlpService.initPromise;
    }
    private static async doInit(): Promise<boolean> {
        // 该能力并非所有设备都具备（模拟器、低版本设备可能没有），先做能力探测
        if (!canIUse('SystemCapability.AI.NaturalLanguage.TextProcessing')) {
            console.warn('[FlowNote] NLP syscap not supported on this device');
            NlpService.available = false;
            return false;
        }
        try {
            const ok: boolean = await textProcessing.init();
            NlpService.inited = true;
            NlpService.available = ok;
            if (!ok) {
                console.warn('[FlowNote] NLP init returned false');
            }
            return ok;
        }
        catch (error) {
            const e = error as BusinessError;
            console.warn(`[FlowNote] NLP init failed: ${e.code}, ${e.message}`);
            NlpService.available = false;
            return false;
        }
    }
    // 分析一段文本：分词抽取术语 + 实体抽取
    static async analyze(text: string): Promise<NlpAnalysis> {
        const empty: NlpAnalysis = {
            ok: false, terms: [], tags: [], entityCount: 0, wordCount: 0,
            reason: '端侧语言模型不可用'
        };
        const trimmed: string = text.trim();
        if (trimmed.length < 2) {
            empty.reason = '文本过短，无需分析';
            return empty;
        }
        const ready: boolean = await NlpService.ensureInit();
        if (!ready) {
            return empty;
        }
        // 1) 分词 + 词性标注 -> 术语候选
        let terms: string[] = [];
        let wordCount: number = 0;
        try {
            const segments: textProcessing.WordSegment[] = await textProcessing.getWordSegment(trimmed);
            wordCount = segments.length;
            terms = NlpService.pickTerms(segments);
        }
        catch (error) {
            const e = error as BusinessError;
            console.warn(`[FlowNote] wordSegment failed: ${e.code}, ${e.message}`);
            NlpService.available = false;
            empty.reason = `分词失败（${e.code}），已降级为规则整理`;
            return empty;
        }
        // 2) 实体抽取（失败不影响术语结果）
        let entityTags: string[] = [];
        let entityCount: number = 0;
        try {
            const config: textProcessing.EntityConfig = {
                entityTypes: [EntityType.DATETIME, EntityType.LOCATION, EntityType.NAME, EntityType.URL]
            };
            const entities: textProcessing.Entity[] = await textProcessing.getEntity(trimmed, config);
            entityCount = entities.length;
            for (const entity of entities) {
                const label: string = NlpService.entityLabel(entity.type);
                const value: string = entity.text.trim();
                if (label.length > 0 && value.length > 0) {
                    const tagged: string = `${label}·${value}`;
                    if (entityTags.indexOf(tagged) < 0) {
                        entityTags.push(tagged);
                    }
                }
            }
        }
        catch (error) {
            const e = error as BusinessError;
            console.warn(`[FlowNote] getEntity failed: ${e.code}, ${e.message}`);
        }
        // 3) 标签：实体优先（语义明确），再用术语补足，最多 4 个
        const tags: string[] = [];
        for (const item of entityTags) {
            if (tags.length >= 4) {
                break;
            }
            tags.push(item);
        }
        for (const item of terms) {
            if (tags.length >= 4) {
                break;
            }
            if (tags.indexOf(item) < 0) {
                tags.push(item);
            }
        }
        const reason: string = terms.length > 0
            ? `端侧分词 ${wordCount} 词，抽出 ${terms.length} 个术语、${entityCount} 个实体`
            : `端侧分词 ${wordCount} 词，未抽到高权重术语`;
        return {
            ok: true,
            terms: terms,
            tags: tags,
            entityCount: entityCount,
            wordCount: wordCount,
            reason: reason
        };
    }
    // 从分词结果里挑出术语：按词性与长度打分，去重后取前 6
    private static pickTerms(segments: textProcessing.WordSegment[]): string[] {
        const candidates: TermCandidate[] = [];
        const seen: string[] = [];
        for (const seg of segments) {
            const word: string = seg.word.trim();
            if (!NlpService.isMeaningfulWord(word)) {
                continue;
            }
            if (STOP_WORDS.indexOf(word) >= 0) {
                continue;
            }
            if (seen.indexOf(word) >= 0) {
                continue;
            }
            const base: number = NlpService.posWeight(seg.wordTag);
            if (base <= 0) {
                continue;
            }
            // 长词信息量更大：3 字及以上额外加权
            const lengthBonus: number = word.length >= 3 ? 2 : 0;
            candidates.push({ word: word, score: base + lengthBonus });
            seen.push(word);
        }
        candidates.sort((a: TermCandidate, b: TermCandidate) => {
            if (b.score !== a.score) {
                return b.score - a.score;
            }
            return b.word.length - a.word.length;
        });
        const result: string[] = [];
        for (const item of candidates) {
            if (result.length >= 6) {
                break;
            }
            result.push(item.word);
        }
        return result;
    }
    // 词性权重：只有名词性/动词性/形容词性词才可能成为术语
    private static posWeight(tag: string): number {
        if (tag === 'nz') {
            return 5; // 其他专名
        }
        if (tag === 'nr' || tag === 'ns' || tag === 'nt') {
            return 4; // 人名 / 地名 / 机构名
        }
        if (tag === 'n' || tag === 'vn' || tag === 'an') {
            return 3; // 普通名词 / 名动词 / 名形词
        }
        if (tag === 'i' || tag === 'l') {
            return 2; // 成语 / 习用语
        }
        if (tag === 'v' || tag === 'a') {
            return 1; // 动词 / 形容词
        }
        return 0; // 虚词、代词、数词、量词、标点等一律排除
    }
    // 至少含一个中文或英文字母，且长度 >= 2
    private static isMeaningfulWord(word: string): boolean {
        if (word.length < 2) {
            return false;
        }
        for (let i = 0; i < word.length; i++) {
            const code: number = word.charCodeAt(i);
            const isChinese: boolean = code >= 0x4E00 && code <= 0x9FFF;
            const isUpper: boolean = code >= 0x41 && code <= 0x5A;
            const isLower: boolean = code >= 0x61 && code <= 0x7A;
            if (isChinese || isUpper || isLower) {
                return true;
            }
        }
        return false;
    }
    private static entityLabel(type: EntityType): string {
        if (type === EntityType.DATETIME) {
            return '时间';
        }
        if (type === EntityType.LOCATION) {
            return '地点';
        }
        if (type === EntityType.NAME) {
            return '人物';
        }
        if (type === EntityType.URL) {
            return '链接';
        }
        return '';
    }
    // 释放引擎（应用退出前调用，非必需）
    static async release(): Promise<void> {
        if (!NlpService.inited) {
            return;
        }
        try {
            await textProcessing.release();
        }
        catch (error) {
            const e = error as BusinessError;
            console.warn(`[FlowNote] NLP release failed: ${e.code}`);
        }
        NlpService.inited = false;
    }
}
