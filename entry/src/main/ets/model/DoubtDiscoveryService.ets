// DoubtDiscoveryService.ets
// 疑难点主动发现：用户上传一条记录后，云端大模型结合画像指出可能的疑难点，
// 由用户确认/忽略，结果回流校准画像并进入复习错题卡闭环。
//
// 【数据诚实 · 三条硬约束】
//   1) 输出必须是结构化 JSON，每条疑点 quote 必须是笔记原文的连续子串，
//      解析后逐条做 indexOf 校验，校验不通过直接丢弃（防幻觉、防凭空生成）；
//   2) 界面必须标注「云端生成 · AI 推断」以及引用了哪些画像维度；
//   3) 采纳/忽略都要回流校准画像权重（LearnerProfileStore.recordFeedback）。
//
// 【冷启动 / 端侧本地能力】云端未开启、配置不全或调用失败时，
//   使用「端侧规则与学习统计」多信号加权打分：
//   文本疑问/转折词 + OCR/ASR 低置信度与存疑标记 + textProcessing 术语在
//   ConfirmedNoteStore 中频次低/未确认 + ReviewScheduler 中 lapses>0 或 ease<2.2
//   的关联知识点；保留原文定位校验、去重与 Top N 排序，如实标注来源。

import { StudySession, NoteItem, VerifyState } from './DataModels';
import { CloudLLMService, LLMResult } from './CloudLLMService';
import { LLMConfig, LLMConfigService } from './LLMConfigService';
import { LearnerProfile, ProfileDim, LearnerProfileStore } from './LearnerProfile';
import { ProfileSnapshotStore } from './ProfileSnapshotStore';
import { PromptBuilder, PromptBundle } from './PromptBuilder';
import { NlpService, NlpAnalysis } from './NlpService';
import { ConfirmedNoteStore, ConfirmedRecord } from './ConfirmedNoteStore';
import { MaterialStore, MaterialBackup } from './MaterialStore';
import { StorageService } from './StorageService';
import { ReviewScheduler, ReviewSchedule } from './ReviewScheduler';
import { t } from './I18nService';

// 单条疑点建议
export interface DoubtItem {
  id: string;
  noteId: string;
  quote: string;
  reason: string;
  dimension: string;
  suggestion: string;
  accepted: boolean;   // 用户是否已处理（采纳或忽略）
  adopted: boolean;    // 是否采纳
}

export interface DoubtResult {
  ok: boolean;
  items: DoubtItem[];
  source: string;         // '云端生成' / '端侧规则与学习统计'
  citation: string;
  usedDimensions: string[];
  degraded: boolean;
  error: string;
  cancelled?: boolean;
}

// 云端返回的结构（字段可能缺失，逐项校验）
interface RawDoubtItem {
  quote?: string;
  reason?: string;
  dimension?: string;
  suggestion?: string;
}

interface RawDoubtPayload {
  items?: RawDoubtItem[];
}

interface SentenceSpan {
  text: string;
  start: number;
  end: number;
}

interface ScoredCandidate {
  quote: string;
  start: number;
  score: number;
  reasons: string[];
  hasTerm: boolean;
  hasWeak: boolean;
}

interface WeakTerm {
  term: string;
  lapses: number;
  lowEase: boolean;
}

const UNCERTAIN_WORDS: string[] = ['好像', '大概', '可能', '似乎', '不确定', '??', '？', '约', '或许'];
const QUESTION_WORDS: string[] = ['为什么', '怎么', '如何', '是否', '难道', '吗', '？', '?', '什么', '哪'];
const CONTRAST_WORDS: string[] = ['但是', '然而', '不过', '可是', '其实', '实际上', '相反', '反而', '却', '只是', '问题是', '容易混淆', '注意'];
// 英文笔记的本地降级词表（匹配时忽略大小写）
const UNCERTAIN_WORDS_EN: string[] = ['maybe', 'perhaps', 'probably', 'possibly', 'might', 'may be',
  'unsure', 'not sure', 'uncertain', 'i think', 'guess', '??', '?'];
const QUESTION_WORDS_EN: string[] = ['why', 'how', 'what', 'which', 'whether', 'is it', 'are there',
  'could it', 'should it', '?'];
const CONTRAST_WORDS_EN: string[] = ['but', 'however', 'although', 'though', 'actually', 'in fact',
  'on the other hand', 'instead', 'whereas', 'note that', 'careful', 'easily confused', 'it seems'];
const ALL_UNCERTAIN_WORDS: string[] = UNCERTAIN_WORDS.concat(UNCERTAIN_WORDS_EN);
const ALL_QUESTION_WORDS: string[] = QUESTION_WORDS.concat(QUESTION_WORDS_EN);
const ALL_CONTRAST_WORDS: string[] = CONTRAST_WORDS.concat(CONTRAST_WORDS_EN);
const TOP_N: number = 5;

export class DoubtDiscoveryService {

  // 对指定笔记做疑点发现
  static async discover(note: NoteItem, sessions: StudySession[],
                        config: LLMConfig, cancelKey: string = ''): Promise<DoubtResult> {
    // 需求 1：读取本地画像快照（命中则不重算），画像作用于疑点推测
    const profile: LearnerProfile = await ProfileSnapshotStore.resolve(sessions);
    const bundle: PromptBundle = PromptBuilder.doubt(note.text, profile);

    const canCloud: boolean = LLMConfigService.isFeatureEnabled(config, 'doubtDiscovery');
    if (!canCloud) {
      let reason: string = t('疑点发现的云端调用已在详细功能设置中关闭');
      if (!config.enabled) {
        reason = t('云端大模型已关闭');
      } else if (!LLMConfigService.ready(config)) {
        reason = t('云端配置不完整');
      }
      return await DoubtDiscoveryService.localFallback(note, sessions, profile, bundle, reason);
    }

    const result: LLMResult = await CloudLLMService.chat(bundle.messages, config, true, [], cancelKey);
    if (!result.ok) {
      // 用户主动取消时不再跑本地兜底，避免取消后仍弹出结果
      if (result.cancelled === true ||
        (cancelKey.length > 0 && CloudLLMService.isCancelled(cancelKey))) {
        return {
          ok: false, items: [], source: '', citation: '', usedDimensions: [],
          degraded: false, error: t('请求已取消'), cancelled: true
        };
      }
      return await DoubtDiscoveryService.localFallback(note, sessions, profile, bundle, result.error);
    }

    const items: DoubtItem[] = DoubtDiscoveryService.parse(result.content, note);
    return {
      ok: true,
      items: items,
      source: t('云端生成'),
      citation: bundle.citation,
      usedDimensions: bundle.usedDimensions,
      degraded: false,
      error: items.length === 0 ? t('模型未发现可定位到原文的疑点') : ''
    };
  }

  // 解析 + 原文定位校验
  static parse(raw: string, note: NoteItem): DoubtItem[] {
    const cleaned: string = DoubtDiscoveryService.cleanJson(raw);
    let payload: RawDoubtPayload;
    try {
      payload = JSON.parse(cleaned) as RawDoubtPayload;
    } catch (error) {
      return [];
    }
    // 模型返回结构可能不符合约定：逐层做类型守卫，避免抛异常导致整次发现失败
    if (payload === null || typeof payload !== 'object' || !Array.isArray(payload.items)) {
      return [];
    }

    const result: DoubtItem[] = [];
    let index: number = 0;
    for (const rawItem of payload.items) {
      if (result.length >= 3) {
        break;
      }
      if (rawItem === null || typeof rawItem !== 'object') {
        continue;
      }
      const quote: string = typeof rawItem.quote === 'string' ? rawItem.quote.trim() : '';
      const reason: string = typeof rawItem.reason === 'string' ? rawItem.reason.trim() : '';
      const suggestion: string = typeof rawItem.suggestion === 'string' ? rawItem.suggestion.trim() : '';
      // 硬校验：quote 必须是笔记原文连续子串，且长度 >= 2
      if (quote.length < 2 || note.text.indexOf(quote) < 0) {
        continue;
      }
      if (reason.length === 0) {
        continue;
      }
      let dim: string = typeof rawItem.dimension === 'string' ? rawItem.dimension.trim() : '';
      if (ProfileDim.all().indexOf(dim) < 0) {
        dim = ProfileDim.WEAK;
      }
      index++;
      result.push({
        id: 'doubt-' + Date.now().toString() + '-' + index.toString(),
        noteId: note.id,
        quote: quote,
        reason: reason,
        dimension: dim,
        suggestion: suggestion.length > 0 ? suggestion : t('回到来源位置核对，或请老师同学确认。'),
        accepted: false,
        adopted: false
      });
    }
    return result;
  }

  // 去掉模型可能附加的 Markdown 代码围栏
  private static cleanJson(raw: string): string {
    let text: string = raw.trim();
    if (text.startsWith('```')) {
      const firstNewline: number = text.indexOf('\n');
      if (firstNewline >= 0) {
        text = text.substring(firstNewline + 1);
      }
      const fence: number = text.lastIndexOf('```');
      if (fence >= 0) {
        text = text.substring(0, fence);
      }
    }
    // 截取首个 { 到最后一个 }，容忍前后多余说明
    const start: number = text.indexOf('{');
    const end: number = text.lastIndexOf('}');
    if (start >= 0 && end > start) {
      return text.substring(start, end + 1);
    }
    return text.trim();
  }

  // 按句切分，保留原文起止位置，保证 quote 可被 indexOf 校验（同时支持中英文标点）
  private static splitSentences(text: string): SentenceSpan[] {
    const spans: SentenceSpan[] = [];
    const boundaries: string = '。！？；!?;\n.';
    let start: number = 0;
    for (let i = 0; i < text.length; i++) {
      const ch: string = text.charAt(i);
      if (boundaries.indexOf(ch) >= 0) {
        DoubtDiscoveryService.pushSpan(spans, text, start, i + 1);
        start = i + 1;
      }
    }
    if (start < text.length) {
      DoubtDiscoveryService.pushSpan(spans, text, start, text.length);
    }
    return spans;
  }

  private static pushSpan(spans: SentenceSpan[], text: string, from: number, to: number): void {
    let s: number = from;
    let e: number = to;
    while (s < e && text.charAt(s).trim().length === 0) {
      s++;
    }
    while (e > s && text.charAt(e - 1).trim().length === 0) {
      e--;
    }
    if (e - s < 2) {
      return;
    }
    spans.push({ text: text.substring(s, e), start: s, end: e });
  }

  private static containsAny(text: string, words: string[]): string[] {
    const hits: string[] = [];
    const lower: string = text.toLowerCase();
    for (const w of words) {
      if ((text.indexOf(w) >= 0 || lower.indexOf(w.toLowerCase()) >= 0) && hits.indexOf(w) < 0) {
        hits.push(w);
      }
    }
    return hits;
  }

  // 从 textProcessing 抽取术语；不可用时回退到既有标签与正则候选
  private static async extractTerms(note: NoteItem): Promise<string[]> {
    const terms: string[] = [];
    const analysis: NlpAnalysis = await NlpService.analyze(note.text);
    if (analysis.ok) {
      for (const t of analysis.terms) {
        if (terms.indexOf(t) < 0) {
          terms.push(t);
        }
      }
    }
    for (const t of note.tagList()) {
      if (t.indexOf('·') >= 0) {
        continue;
      }
      if (terms.indexOf(t) < 0) {
        terms.push(t);
      }
    }
    if (terms.length === 0) {
      // 回退：抽取长度 2~6 的中文/英文连续片段作为候选术语
      const matches: RegExpMatchArray | null =
        note.text.match(/[\u4e00-\u9fff]{2,6}|[A-Za-z][A-Za-z0-9_-]{2,}/g);
      if (matches !== null) {
        for (const m of matches) {
          if (terms.indexOf(m) < 0 && terms.length < 8) {
            terms.push(m);
          }
        }
      }
    }
    return terms;
  }

  // 端侧规则与学习统计：多信号加权打分（确定性，无云端模型参与）
  private static async localFallback(note: NoteItem, sessions: StudySession[],
                                     profile: LearnerProfile, bundle: PromptBundle,
                                     reason: string): Promise<DoubtResult> {
    // 信号 1：术语在已确认库中的频次 / 本条是否已入库
    const records: ConfirmedRecord[] = await ConfirmedNoteStore.all();
    const termFreq: Record<string, number> = {};
    let noteConfirmed: boolean = false;
    for (const r of records) {
      if (r.noteId === note.id) {
        noteConfirmed = true;
      }
      if (r.tags.length === 0) {
        continue;
      }
      for (const raw of r.tags.split(';')) {
        const t: string = raw.trim();
        if (t.length === 0 || t.indexOf('·') >= 0) {
          continue;
        }
        const prev: number = termFreq[t] !== undefined ? termFreq[t] : 0;
        termFreq[t] = prev + 1;
      }
    }

    // 信号 2：ReviewScheduler 中 lapses>0 或 ease<2.2 的关联知识点
    const schedules: Record<string, ReviewSchedule> = await ReviewScheduler.loadAll();
    const weakTerms: WeakTerm[] = [];
    for (const s of sessions) {
      for (const n of s.notes) {
        const cardId: string = 'card-' + n.id;
        const sch: ReviewSchedule | undefined = schedules[cardId];
        if (sch === undefined || sch === null) {
          continue;
        }
        if (sch.lapses <= 0 && sch.ease >= 2.2) {
          continue;
        }
        for (const tag of n.tagList()) {
          if (tag.indexOf('·') >= 0) {
            continue;
          }
          let exists: boolean = false;
          for (const w of weakTerms) {
            if (w.term === tag) {
              w.lapses += sch.lapses;
              w.lowEase = w.lowEase || sch.ease < 2.2;
              exists = true;
              break;
            }
          }
          if (!exists) {
            weakTerms.push({ term: tag, lapses: sch.lapses, lowEase: sch.ease < 2.2 });
          }
        }
      }
    }

    const terms: string[] = await DoubtDiscoveryService.extractTerms(note);
    const spans: SentenceSpan[] = DoubtDiscoveryService.splitSentences(note.text);
    const candidates: ScoredCandidate[] = [];

    // 笔记级信号：OCR/ASR 低置信度 + 存疑标记 + 修正留痕
    const lowConfidence: boolean = note.confidence < 0.75;
    const doubtMarked: boolean = note.verify === VerifyState.DOUBT;
    const corrected: boolean = note.hasHistory();
    const noteLevelReasons: string[] = [];
    let noteLevelScore: number = 0;
    if (lowConfidence) {
      noteLevelScore += 0.5;
      noteLevelReasons.push(t('识别置信度 {0}% 低于 75%（+0.50）', note.confidencePercent().toString()));
    }
    if (doubtMarked) {
      noteLevelScore += 0.45;
      noteLevelReasons.push(t('该条已标记为存疑/待确认（+0.45）'));
    }
    if (corrected) {
      noteLevelScore += 0.15;
      noteLevelReasons.push(t('该条存在人工修正留痕（+0.15）'));
    }

    let bestSpanIndex: number = -1;
    let bestSpanScore: number = -1;

    for (let i = 0; i < spans.length; i++) {
      const span: SentenceSpan = spans[i];
      const reasons: string[] = [];
      let score: number = 0;
      let hasTerm: boolean = false;
      let hasWeak: boolean = false;

      // 文本疑问/转折/不确定词（中英文词表均参与，英文忽略大小写）
      const qHits: string[] = DoubtDiscoveryService.containsAny(span.text, ALL_QUESTION_WORDS);
      if (qHits.length > 0) {
        score += 0.45;
        reasons.push(t('疑问词「{0}」（+0.45）', qHits[0]));
      }
      const cHits: string[] = DoubtDiscoveryService.containsAny(span.text, ALL_CONTRAST_WORDS);
      if (cHits.length > 0) {
        score += 0.35;
        reasons.push(t('转折/提示词「{0}」（+0.35）', cHits[0]));
      }
      const uHits: string[] = DoubtDiscoveryService.containsAny(span.text, ALL_UNCERTAIN_WORDS);
      if (uHits.length > 0) {
        score += 0.30;
        reasons.push(t('不确定表述「{0}」（+0.30）', uHits[0]));
      }
      // 术语信号：textProcessing 抽出但已确认库频次低 / 本条未确认
      for (const term of terms) {
        if (span.text.indexOf(term) < 0) {
          continue;
        }
        const freq: number = termFreq[term] !== undefined ? termFreq[term] : 0;
        if (!noteConfirmed || freq <= 1) {
          let add: number = 0.30;
          let why: string = t('术语「{0}」在已确认库出现 {1} 次', term, freq.toString());
          if (!noteConfirmed) {
            why = why + t('且本条尚未确认入库');
            add += 0.10;
          }
          score += add;
          reasons.push(why + '（+' + add.toFixed(2) + '）');
          hasTerm = true;
        }
      }

      // 复习排程信号：关联知识点曾遗忘或难度因子偏低
      for (const wt of weakTerms) {
        if (span.text.indexOf(wt.term) < 0) {
          continue;
        }
        let add: number = 0.30;
        let why: string = t('关联知识点「{0}」', wt.term);
        if (wt.lapses > 0) {
          why = why + t('复习遗忘 {0} 次', wt.lapses.toString());
          if (wt.lapses > 1) {
            add += 0.10;
          }
        } else {
          why = why + t('难度因子低于 2.2');
        }
        score += add;
        reasons.push(why + '（+' + add.toFixed(2) + '）');
        hasWeak = true;
      }

      if (score > bestSpanScore) {
        bestSpanScore = score;
        bestSpanIndex = i;
      }
      if (score > 0) {
        candidates.push({
          quote: span.text,
          start: span.start,
          score: score,
          reasons: reasons,
          hasTerm: hasTerm,
          hasWeak: hasWeak
        });
      }
    }

    // 笔记级信号只加在文本信号最高的句子上，避免低置信度导致整篇泛化
    if (noteLevelScore > 0) {
      if (candidates.length > 0 && bestSpanIndex >= 0) {
        const bestQuote: string = spans[bestSpanIndex].text;
        for (const c of candidates) {
          if (c.quote === bestQuote) {
            c.score += noteLevelScore;
            for (const r of noteLevelReasons) {
              c.reasons.push(r);
            }
            break;
          }
        }
      } else if (spans.length > 0) {
        const span: SentenceSpan = spans[0];
        candidates.push({
          quote: span.text,
          start: span.start,
          score: noteLevelScore,
          reasons: noteLevelReasons,
          hasTerm: false,
          hasWeak: false
        });
      }
    }

    // 去重（同一 quote 合并原因，分数取较高值避免重复句分数膨胀）并按分数降序取 Top N
    const deduped: ScoredCandidate[] = [];
    for (const c of candidates) {
      let merged: boolean = false;
      for (const d of deduped) {
        if (d.quote === c.quote) {
          // 同一文本片段的分数代表同一组证据强度，不重复累加，避免重复普通句膨胀
          d.score = Math.max(d.score, c.score);
          for (const r of c.reasons) {
            if (d.reasons.indexOf(r) < 0) {
              d.reasons.push(r);
            }
          }
          d.hasTerm = d.hasTerm || c.hasTerm;
          d.hasWeak = d.hasWeak || c.hasWeak;
          merged = true;
          break;
        }
      }
      if (!merged) {
        deduped.push(c);
      }
    }
    deduped.sort((a: ScoredCandidate, b: ScoredCandidate) => {
      if (b.score !== a.score) {
        return b.score - a.score;
      }
      return a.start - b.start;
    });

    const items: DoubtItem[] = [];
    let index: number = 0;
    for (const c of deduped) {
      if (items.length >= TOP_N) {
        break;
      }
      // 原文定位校验：quote 必须能在原文中找到
      const pos: number = note.text.indexOf(c.quote);
      if (c.quote.length < 2 || pos < 0) {
        continue;
      }
      index++;
      let dim: string = ProfileDim.WEAK;
      if (c.hasWeak) {
        dim = ProfileDim.MASTERY;
      } else if (c.hasTerm) {
        dim = ProfileDim.TERM;
      }
      let suggestion: string = t('回到原文标注位置，结合教材/回放录音逐句核对。');
      if (c.hasWeak) {
        suggestion = t('该知识点在复习中反复遗忘，建议回看原文后重做对应复习卡。');
      } else if (c.hasTerm) {
        suggestion = t('核对术语写法与含义，确认无误后再入库，避免错误进入画像。');
      }
      items.push({
        id: 'local-' + Date.now().toString() + '-' + index.toString(),
        noteId: note.id,
        quote: c.quote,
        reason: t('命中信号：') + c.reasons.join(t('；')) + t('；综合得分 ') +
          c.score.toFixed(2) + t('（端侧规则与学习统计）'),
        dimension: dim,
        suggestion: suggestion,
        accepted: false,
        adopted: false
      });
    }

    const localDims: string[] = [];
    for (const d of bundle.usedDimensions) {
      localDims.push(d);
    }
    if (localDims.indexOf(ProfileDim.MASTERY) < 0) {
      localDims.push(ProfileDim.MASTERY);
    }
    return {
      ok: true,
      items: items,
      source: t('端侧规则与学习统计'),
      citation: PromptBuilder.citation(localDims),
      usedDimensions: localDims,
      degraded: true,
      error: t('云端未参与：') + reason + t('。以下为端侧多信号加权结果（非 AI 语义推断），') +
        (items.length === 0 ? t('未命中可定位的疑点信号。') : t('请核对后逐条采纳或忽略。'))
    };
  }

  // 回滚采纳已做的存储变更：按快照恢复确认库与资料库
  private static async restoreAdoptStores(noteId: string, prevConfirmed: ConfirmedRecord | null,
                                          prevMaterial: MaterialBackup | null): Promise<void> {
    try {
      if (prevConfirmed !== null) {
        await ConfirmedNoteStore.restore(prevConfirmed);
      } else {
        await ConfirmedNoteStore.remove(noteId);
      }
    } catch (rollbackError) {
      console.warn('[FlowNote] doubt confirmed rollback failed');
    }
    if (prevMaterial !== null) {
      try {
        await MaterialStore.restoreSnapshot(noteId, prevMaterial);
      } catch (rollbackError) {
        console.warn('[FlowNote] doubt material rollback failed');
      }
    }
  }

  // 用户确认：采纳 -> 把对应笔记标记为「待确认」，复习页据此生成错题卡
  // 同时把反馈回流到画像维度权重；任一步失败都回滚，避免部分生效或重复叠加反馈
  static async apply(item: DoubtItem, adopt: boolean,
                     sessions: StudySession[]): Promise<boolean> {
    // 先定位目标笔记，笔记不存在时不写反馈，避免对不存在对象产生副作用
    let target: NoteItem | null = null;
    for (const session of sessions) {
      for (const note of session.notes) {
        if (note.id === item.noteId) {
          target = note;
          break;
        }
      }
      if (target !== null) {
        break;
      }
    }
    if (target === null) {
      return false;
    }

    const prevVerify: VerifyState = target.verify;
    const prevDoubtAdopted: boolean = target.doubtAdopted;
    const prevHistory: string = target.editHistory;
    let prevConfirmed: ConfirmedRecord | null = null;
    let prevMaterial: MaterialBackup | null = null;
    let removedConfirmed: boolean = false;
    let removedMaterial: boolean = false;

    if (adopt) {
      // 已入库的笔记被采纳为疑点后，需同步移出已确认库，避免"已入库"与"待确认"状态不一致
      if (target.verify === VerifyState.CONFIRMED || target.verify === VerifyState.CORRECTED) {
        prevConfirmed = await ConfirmedNoteStore.get(target.id);
        prevMaterial = await MaterialStore.snapshot(target.id);
        const confirmedRemoved: boolean = await ConfirmedNoteStore.remove(target.id);
        if (!confirmedRemoved) {
          await DoubtDiscoveryService.restoreAdoptStores(target.id, prevConfirmed, prevMaterial);
          return false;
        }
        removedConfirmed = true;
        // 同步移除入库时的资料库镜像，避免资料库仍保留「已入库」内容
        const materialRemoved: boolean = await MaterialStore.remove(target.id);
        if (!materialRemoved) {
          await DoubtDiscoveryService.restoreAdoptStores(target.id, prevConfirmed, prevMaterial);
          return false;
        }
        removedMaterial = true;
      }
      target.verify = VerifyState.DOUBT;
      target.doubtAdopted = true;
      const line: string = t('【AI 疑点 · 用户采纳】') + '"' + item.quote + '" → ' + item.reason;
      target.editHistory = target.editHistory.length > 0
        ? target.editHistory + '\n' + line : line;
      // 会话落盘成功后再记录画像反馈；失败则回滚笔记状态与入库/资料库变更
      const saved: boolean = await StorageService.saveSessionsChecked(sessions);
      if (!saved) {
        target.verify = prevVerify;
        target.doubtAdopted = prevDoubtAdopted;
        target.editHistory = prevHistory;
        if (removedConfirmed || removedMaterial) {
          await DoubtDiscoveryService.restoreAdoptStores(target.id, prevConfirmed, prevMaterial);
        }
        return false;
      }
    }

    const feedbackOk: boolean = await LearnerProfileStore.recordFeedback(item.dimension, adopt);
    if (!feedbackOk) {
      if (adopt) {
        target.verify = prevVerify;
        target.doubtAdopted = prevDoubtAdopted;
        target.editHistory = prevHistory;
        if (removedConfirmed || removedMaterial) {
          await DoubtDiscoveryService.restoreAdoptStores(target.id, prevConfirmed, prevMaterial);
        }
        // 回滚已落盘的会话状态，避免重启后残留「待确认」
        await StorageService.saveSessionsChecked(sessions);
      }
      return false;
    }
    return true;
  }
}
