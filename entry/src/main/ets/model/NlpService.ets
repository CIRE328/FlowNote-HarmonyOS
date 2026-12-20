// NlpService.ets
// 端侧自然语言处理：中文分词 + 实体抽取。
//
// 【这是什么】华为 Natural Language Kit（@kit.NaturalLanguageKit）的 textProcessing，
// 系统能力 SystemCapability.AI.NaturalLanguage.TextProcessing，API 12 起提供，
// 模型在设备上推理、无需联网、无需权限。它不是规则匹配——分词与实体识别都由端侧模型完成。
//
// 【提供两个能力】
//   1. getWordSegment(text)  中文分词 + 词性标注（wordTag，北大词性集）
//   2. getEntity(text, cfg)  实体抽取（时间/地点/人物/链接等）
//
// 【本项目怎么用】
//   - 用词性过滤出名词性短语作为「术语」，给每条笔记做术语索引与标签
//   - 用实体抽取补充「时间/地点/人物」类标签
//   - 复习卡出题优先使用真实术语，而不是截取首句
//
// 【降级策略】端侧模型不可用（模拟器、低版本设备、服务异常）时返回 ok=false，
// 由调用方降级为规则整理，并在界面如实说明，绝不假装成功。

import { t } from './I18nService';
import { textProcessing, EntityType } from '@kit.NaturalLanguageKit';
import { BusinessError, SuppressWarnings, SuppressWarningsType } from '@kit.BasicServicesKit';

// 单条文本的分析结果
export interface NlpAnalysis {
  ok: boolean;          // 端侧 NLP 是否真实可用
  terms: string[];      // 术语（按权重降序，最多 6 个）
  tags: string[];       // 展示用标签（实体优先，其次术语，最多 4 个）
  entityCount: number;  // 抽到的实体数
  wordCount: number;    // 分词得到的词数
  reason: string;       // 处理说明（数据诚实）
}

// 全量切词结果（TF-IDF 等端侧统计用）
export interface TokenResult {
  ok: boolean;          // textProcessing 是否真实参与；false 表示已回退正则切词
  tokens: string[];     // 保留重复词的词序列
  reason: string;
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
  '地方', '方面', '情况', '内容', '部分', '方式', '方法', '过程', '结果',
  // 英文停用词（英文笔记回退切词与术语过滤使用）
  'the', 'and', 'for', 'with', 'that', 'this', 'these', 'those', 'from', 'have', 'has', 'had',
  'are', 'was', 'were', 'will', 'would', 'can', 'could', 'should', 'about', 'into', 'over',
  'under', 'than', 'then', 'when', 'where', 'which', 'what', 'who', 'how', 'why', 'not', 'but',
  'you', 'your', 'they', 'them', 'their', 'its', 'our', 'we', 'use', 'used', 'using', 'also',
  'such', 'there', 'here', 'more', 'most', 'some', 'any', 'all', 'one', 'two', 'each', 'other'
];

@SuppressWarnings({ rules: [SuppressWarningsType.SYSCAP] })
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
    } catch (error) {
      const e = error as BusinessError;
      console.warn(`[FlowNote] NLP init failed: ${e.code}, ${e.message}`);
      NlpService.available = false;
      return false;
    }
  }

  // 分析一段文本：分词抽取术语 + 实体抽取
  // referenceTimestamp 可选：笔记采集时间（毫秒时间戳），用于解析「明天/昨天」等相对时间实体
  static async analyze(text: string, referenceTimestamp?: number): Promise<NlpAnalysis> {
    const empty: NlpAnalysis = {
      ok: false, terms: [], tags: [], entityCount: 0, wordCount: 0,
      reason: t("端侧语言模型不可用")
    };
    const trimmed: string = text.trim();
    if (trimmed.length < 2) {
      empty.reason = t("文本过短，无需分析");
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
    } catch (error) {
      const e = error as BusinessError;
      console.warn(`[FlowNote] wordSegment failed: ${e.code}, ${e.message}`);
      // 单次调用失败仅本次降级，不把 NlpService.available 永久置为 false；
      // 只有系统不支持或 init 失败才永久降级（见 doInit）。
      empty.reason = t('分词失败（{0}），本次已降级为规则整理', e.code.toString());
      return empty;
    }

    // 2) 实体抽取（失败不影响术语结果）
    let entityTags: string[] = [];
    let entityCount: number = 0;
    try {
      const config: textProcessing.EntityConfig = {
        entityTypes: [EntityType.DATETIME, EntityType.LOCATION, EntityType.NAME, EntityType.URL]
      };
      // API 26.0.0 新增：传入参考时间戳，准确解析相对时间实体
      if (referenceTimestamp !== undefined && referenceTimestamp > 0) {
        config.timestamp = referenceTimestamp;
      }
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
    } catch (error) {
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
      ? t('端侧分词 {0} 词，抽出 {1} 个术语、{2} 个实体', wordCount.toString(),
        terms.length.toString(), entityCount.toString())
      : t('端侧分词 {0} 词，未抽到高权重术语', wordCount.toString());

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
      return 5;   // 其他专名
    }
    if (tag === 'nr' || tag === 'ns' || tag === 'nt') {
      return 4;   // 人名 / 地名 / 机构名
    }
    if (tag === 'n' || tag === 'vn' || tag === 'an') {
      return 3;   // 普通名词 / 名动词 / 名形词
    }
    if (tag === 'i' || tag === 'l') {
      return 2;   // 成语 / 习用语
    }
    if (tag === 'v' || tag === 'a') {
      return 1;   // 动词 / 形容词
    }
    return 0;     // 虚词、代词、数词、量词、标点等一律排除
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

  // 全量切词（供 TF-IDF 等端侧统计使用）：保留重复词以统计词频。
  // textProcessing 不可用时回退正则切词 + 停用词过滤，ok=false 表示已回退。
  static async tokens(text: string): Promise<TokenResult> {
    const trimmed: string = text.trim();
    if (trimmed.length < 2) {
      return { ok: false, tokens: [], reason: t("文本过短") };
    }
    const ready: boolean = await NlpService.ensureInit();
    if (ready) {
      try {
        const segments: textProcessing.WordSegment[] = await textProcessing.getWordSegment(trimmed);
        const tokens: string[] = [];
        for (const seg of segments) {
          const word: string = seg.word.trim();
          if (!NlpService.isMeaningfulWord(word)) {
            continue;
          }
          if (STOP_WORDS.indexOf(word) >= 0) {
            continue;
          }
          if (NlpService.posWeight(seg.wordTag) <= 0) {
            continue;
          }
          tokens.push(word);
        }
        if (tokens.length > 0) {
          return { ok: true, tokens: tokens, reason: t("端侧 textProcessing 分词 ") + tokens.length.toString() + t(" 词") };
        }
      } catch (error) {
        const e = error as BusinessError;
        console.warn(`[FlowNote] wordSegment(tokens) failed: ${e.code}, ${e.message}`);
      }
    }
    return {
      ok: false,
      tokens: NlpService.fallbackTokens(trimmed),
      reason: t("端侧分词不可用，回退正则切词 + 停用词")
    };
  }

  // 回退切词：英文单词直接保留；中文连续串按 2 字滑窗切成 bigram
  private static fallbackTokens(text: string): string[] {
    const tokens: string[] = [];
    const parts: string[] = text.split(/[\s,，。；;、！!？?：:（）()\[\]【】"'“”‘’]+/);
    for (const part of parts) {
      if (part.length === 0) {
        continue;
      }
      let i: number = 0;
      while (i < part.length) {
        const code: number = part.charCodeAt(i);
        const isChinese: boolean = code >= 0x4E00 && code <= 0x9FFF;
        if (isChinese) {
          let j: number = i;
          while (j < part.length && part.charCodeAt(j) >= 0x4E00 && part.charCodeAt(j) <= 0x9FFF) {
            j++;
          }
          const run: string = part.substring(i, j);
          if (run.length <= 2) {
            if (run.length === 2 && STOP_WORDS.indexOf(run) < 0) {
              tokens.push(run);
            }
          } else {
            for (let k = 0; k + 2 <= run.length; k++) {
              const gram: string = run.substring(k, k + 2);
              if (STOP_WORDS.indexOf(gram) < 0) {
                tokens.push(gram);
              }
            }
          }
          i = j;
        } else {
          let j: number = i;
          while (j < part.length && part.charCodeAt(j) < 0x4E00) {
            j++;
          }
          const word: string = part.substring(i, j).replace(/[^A-Za-z0-9_-]/g, '').toLowerCase();
          if (word.length >= 2 && STOP_WORDS.indexOf(word) < 0) {
            tokens.push(word);
          }
          i = j;
        }
      }
    }
    return tokens;
  }

  // 释放引擎（应用退出前调用，非必需）
  static async release(): Promise<void> {
    if (!NlpService.inited) {
      return;
    }
    try {
      await textProcessing.release();
    } catch (error) {
      const e = error as BusinessError;
      console.warn(`[FlowNote] NLP release failed: ${e.code}`);
    }
    NlpService.inited = false;
  }
}
