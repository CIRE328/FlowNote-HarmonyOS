// MaterialOrganizeService.ets
// 需求 2：大模型结合用户画像与「可选联网检索」做资料整理，按偏好分门别类。
// 需求 6：对外文资料额外生成中文摘要与关键术语对照。
//
// 【数据诚实】
//   1) 结构化 JSON 输出，itemIds 必须来自给定资料清单，逐条校验，禁止编造资料；
//   2) 未配置检索端点 / 检索失败 → 明确标注「未联网」，不假称搜索过；
//   3) 云端不可用 → 使用端侧本地能力：NlpService 分词（失败回退正则切词+停用词）
//      + TF-IDF 简化关键词权重 + 余弦/Jaccard 相似度聚簇归类 + 长文本抽取式摘要，
//      标注「端侧关键词聚簇/抽取式摘要」，并提示疑似重复资料；
//   4) 分类结果不自动生效，必须经用户在界面确认/修改后才写回资料库（用户可控）。
// 【需求 1 闭环】整理结果写回资料库后，画像快照签名变化，下次调用自动重算画像。

import { StudySession } from './DataModels';
import { MaterialItem, OrganizeResult, MaterialLang, emptyOrganizeResult } from './MaterialStore';
import { CloudLLMService, LLMResult } from './CloudLLMService';
import { LLMConfig, LLMConfigService } from './LLMConfigService';
import { ProfileSnapshotStore } from './ProfileSnapshotStore';
import { LearnerProfile, ProfileDim } from './LearnerProfile';
import { PromptBuilder, PromptBundle } from './PromptBuilder';
import { WebSearchService, WebSearchOutcome } from './WebSearchService';
import { NlpService, TokenResult } from './NlpService';
import { t, currentLanguage, LANG_EN } from './I18nService';

// 云端返回结构（字段可能缺失，逐项校验）
interface RawCategory {
  name?: string;
  itemIds?: string[];
  reason?: string;
}

interface RawForeignTerm {
  en?: string;
  zh?: string;
}

interface RawForeign {
  itemId?: string;
  zhSummary?: string;
  terms?: RawForeignTerm[];
}

interface RawOrganizePayload {
  categories?: RawCategory[];
  foreign?: RawForeign[];
  webUsed?: boolean;
  sources?: string[];
}

// 端侧 TF-IDF 文档向量
interface DocVec {
  index: number;
  item: MaterialItem;
  tokens: string[];
  weights: Record<string, number>;
  keywords: string[];
  norm: number;
}

interface KeyWeight {
  key: string;
  weight: number;
}

interface SentenceScore {
  text: string;
  index: number;
  score: number;
}

const KEY_TOP_N: number = 5;
const CLUSTER_COSINE: number = 0.20;
const CLUSTER_JACCARD: number = 0.30;
const DUP_COSINE: number = 0.68;
const DUP_JACCARD: number = 0.60;

export class MaterialOrganizeService {

  // 分类名长度上限与 PromptBuilder 中英文约束保持一致（中文 10 字，英文 40 字符）
  private static maxCategoryNameLength(): number {
    return currentLanguage() === LANG_EN ? 40 : 10;
  }

  static async organize(materials: MaterialItem[], sessions: StudySession[],
                        config: LLMConfig, cancelKey: string = ''): Promise<OrganizeResult> {
    const empty: OrganizeResult = emptyOrganizeResult();
    if (materials.length === 0) {
      empty.error = t('资料库为空，请先添加资料');
      return empty;
    }

    // 需求 1：每次调用都读取本地画像快照（命中则无需重算，减少上下文开销）
    const profile: LearnerProfile = await ProfileSnapshotStore.resolve(sessions);
    const dims: string[] = [ProfileDim.VARK, ProfileDim.COURSE, ProfileDim.TERM,
      ProfileDim.SCENE, ProfileDim.MATERIAL];
    const citation: string = PromptBuilder.citation(dims);

    // 只发送标题 + 短摘录 + 语言标记，不发送资料全文
    const materialsText: string = MaterialOrganizeService.describeMaterials(materials);

    const canCloud: boolean = LLMConfigService.isFeatureEnabled(config, 'materialOrganize');
    if (!canCloud) {
      let reason: string = t('资料整理的云端调用已在详细功能设置中关闭');
      if (!config.enabled) {
        reason = t('云端大模型已关闭');
      } else if (!LLMConfigService.ready(config)) {
        reason = t('云端配置不完整');
      }
      // 功能关闭/云端不可用时不发起联网检索，直接走端侧本地整理
      return await MaterialOrganizeService.localFallback(materials, profile, citation, dims,
        reason, t('未联网：') + reason);
    }

    // 需求 2：可选联网检索。关键词由用户资料标题组成，不上传笔记全文
    const query: string = MaterialOrganizeService.buildQuery(materials, profile);
    const isCancelled = (): boolean => cancelKey.length > 0 &&
      CloudLLMService.isCancelled(cancelKey);
    const search: WebSearchOutcome = await WebSearchService.search(query, isCancelled);
    if (cancelKey.length > 0 && CloudLLMService.isCancelled(cancelKey)) {
      const canceled: OrganizeResult = emptyOrganizeResult();
      canceled.error = t('请求已取消');
      canceled.cancelled = true;
      return canceled;
    }
    const webContext: string = WebSearchService.toContext(search);

    const bundle: PromptBundle = PromptBuilder.organize(materialsText, webContext, profile);
    const result: LLMResult = await CloudLLMService.chat(
      bundle.messages, config, true, [], cancelKey
    );
    if (cancelKey.length > 0 &&
      (CloudLLMService.isCancelled(cancelKey) ||
        (result.cancelled === true) || (!result.ok && result.error === t('请求已取消')))) {
      const canceled: OrganizeResult = emptyOrganizeResult();
      canceled.error = t('请求已取消');
      canceled.cancelled = true;
      return canceled;
    }
    if (!result.ok) {
      return await MaterialOrganizeService.localFallback(materials, profile, citation, dims,
        result.error, search.reason);
    }

    const parsed: OrganizeResult = MaterialOrganizeService.parse(result.content, materials,
      citation, bundle.usedDimensions);
    if (!parsed.ok) {
      // 模型返回非法 JSON：改用端侧整理并如实标注，而不是把空分类标成云端结果
      return await MaterialOrganizeService.localFallback(materials, profile, citation, dims,
        t('模型返回内容无法解析'), search.reason);
    }
    // 联网状态以「本机是否真的检索到结果」为准，不采信模型自报，杜绝假联网
    parsed.webUsed = search.ok && search.hits.length > 0;
    parsed.webSources = [];
    if (parsed.webUsed) {
      for (const hit of search.hits) {
        parsed.webSources.push(hit.title.length > 0 ? hit.title : hit.url);
      }
      parsed.webSources.push(t('检索说明：') + search.reason);
    } else {
      parsed.webSources.push(search.reason);
    }
    return parsed;
  }

  // 资料清单描述（限制长度，防止 token 失控）
  private static describeMaterials(materials: MaterialItem[]): string {
    let text: string = '';
    let i: number = 0;
    for (const m of materials) {
      i++;
      if (i > 20) {
        text = text + '…（其余资料已省略以控制长度）\n';
        break;
      }
      const excerpt: string = m.content.length > 80
        ? m.content.substring(0, 80) : m.content;
      const lang: string = MaterialLang.label(m.lang);
      text = text + '- id=' + m.id + ' | 标题：' + m.title +
        ' | 课程：' + (m.course.length > 0 ? m.course : '未填') +
        ' | 场景：' + (m.scene === 'after_class' ? '课下' : '课堂') +
        ' | 语言：' + lang +
        ' | 摘录：' + excerpt + '\n';
    }
    return text;
  }

  private static buildQuery(materials: MaterialItem[], profile: LearnerProfile): string {
    const parts: string[] = [];
    for (const m of materials) {
      if (parts.length >= 4) {
        break;
      }
      if (m.title.length > 0) {
        parts.push(m.title);
      }
    }
    for (const d of profile.dimensions) {
      if (d.key === ProfileDim.COURSE && d.slices.length > 0) {
        parts.push(d.slices[0].label);
        break;
      }
    }
    return parts.join(' ');
  }

  // 解析 + 严格校验：id 必须存在、每份资料只归一类、未归类进「未分类」
  static parse(raw: string, materials: MaterialItem[], citation: string,
               dims: string[]): OrganizeResult {
    const result: OrganizeResult = emptyOrganizeResult();
    result.ok = true;
    result.source = t('云端生成');
    result.citation = citation;
    result.usedDimensions = dims;

    const cleaned: string = MaterialOrganizeService.cleanJson(raw);
    let payload: RawOrganizePayload;
    try {
      payload = JSON.parse(cleaned) as RawOrganizePayload;
    } catch (error) {
      result.ok = false;
      result.degraded = true;
      result.source = t('端侧关键词聚簇/抽取式摘要');
      result.error = t('模型返回不是合法 JSON，已改用端侧规则分类');
      return MaterialOrganizeService.fillUncategorized(result, materials);
    }

    if (payload === null || typeof payload !== 'object') {
      result.ok = false;
      result.degraded = true;
      result.source = t('端侧关键词聚簇/抽取式摘要');
      result.error = t('模型返回结构异常，已改用端侧规则分类');
      return MaterialOrganizeService.fillUncategorized(result, materials);
    }

    const knownIds: string[] = [];
    for (const m of materials) {
      knownIds.push(m.id);
    }
    const used: string[] = [];

    if (Array.isArray(payload.categories)) {
      let count: number = 0;
      for (const c of payload.categories) {
        if (count >= 6) {
          break;
        }
        if (c === null || typeof c !== 'object') {
          continue;
        }
        const name: string = typeof c.name === 'string' ? c.name.trim() : '';
        if (name.length === 0) {
          continue;
        }
        const ids: string[] = [];
        if (Array.isArray(c.itemIds)) {
          for (const id of c.itemIds) {
            if (typeof id !== 'string') {
              continue;
            }
            // 只接受真实存在的 id，且不允许重复归类
            if (knownIds.indexOf(id) >= 0 && used.indexOf(id) < 0 && ids.indexOf(id) < 0) {
              ids.push(id);
              used.push(id);
            }
          }
        }
        if (ids.length === 0) {
          continue;   // 空分类不展示
        }
        const reason: string = typeof c.reason === 'string' ? c.reason.trim() : '';
        const maxNameLen: number = MaterialOrganizeService.maxCategoryNameLength();
        result.categories.push({
          name: name.length > maxNameLen ? name.substring(0, maxNameLen) : name,
          itemIds: ids,
          reason: reason.length > 0 ? reason : t('云端按画像偏好归类')
        });
        count++;
      }
    }

    // 需求 6：外文资料的中文摘要与术语对照，只接受真实 id
    if (Array.isArray(payload.foreign)) {
      for (const f of payload.foreign) {
        if (result.foreignNotes.length >= 6) {
          break;
        }
        if (f === null || typeof f !== 'object') {
          continue;
        }
        const id: string = typeof f.itemId === 'string' ? f.itemId : '';
        if (knownIds.indexOf(id) < 0) {
          continue;
        }
        const zh: string = typeof f.zhSummary === 'string' ? f.zhSummary.trim() : '';
        if (zh.length === 0) {
          continue;
        }
        let line: string = t('【外文资料摘要 · 云端生成】') + id + '：' +
          (zh.length > 160 ? zh.substring(0, 160) : zh);
        if (Array.isArray(f.terms)) {
          const pairs: string[] = [];
          let termIdx: number = 0;
          for (const term of f.terms) {
            if (termIdx >= 3) {
              break;
            }
            if (term === null || typeof term !== 'object') {
              continue;
            }
            const en: string = typeof term.en === 'string' ? term.en.trim() : '';
            const cn: string = typeof term.zh === 'string' ? term.zh.trim() : '';
            if (en.length > 0 && cn.length > 0) {
              pairs.push(en + ' → ' + cn);
              termIdx++;
            }
          }
          if (pairs.length > 0) {
            line = line + '\n' + t('术语对照：') + pairs.join(t('；'));
          }
        }
        result.foreignNotes.push(line);
      }
    }

    // 未归类的资料统一进「未分类」，保证每份资料都有归属、结果可核验
    return MaterialOrganizeService.fillUncategorized(result, materials);
  }

  private static fillUncategorized(result: OrganizeResult,
                                   materials: MaterialItem[]): OrganizeResult {
    const used: string[] = [];
    for (const c of result.categories) {
      for (const id of c.itemIds) {
        used.push(id);
      }
    }
    const rest: string[] = [];
    for (const m of materials) {
      if (used.indexOf(m.id) < 0) {
        rest.push(m.id);
      }
    }
    if (rest.length > 0) {
      result.categories.push({
        name: '未分类',
        itemIds: rest,
        reason: t('模型未归类或返回了无效 id，由本机兜底归入「未分类」')
      });
    }
    return result;
  }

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
    const start: number = text.indexOf('{');
    const end: number = text.lastIndexOf('}');
    if (start >= 0 && end > start) {
      return text.substring(start, end + 1);
    }
    return text.trim();
  }

  // ============ 端侧本地：TF-IDF + 相似度聚簇 + 抽取式摘要 ============

  // 文档词频
  private static termCounts(tokens: string[]): Record<string, number> {
    const counts: Record<string, number> = {};
    for (const t of tokens) {
      const prev: number = counts[t] !== undefined ? counts[t] : 0;
      counts[t] = prev + 1;
    }
    return counts;
  }

  // 计算 TF-IDF 向量、范数、关键词
  private static buildDocVecs(materials: MaterialItem[], tokensList: string[][]): DocVec[] {
    const n: number = materials.length;
    const df: Record<string, number> = {};
    const countsList: Record<string, number>[] = [];
    for (let i = 0; i < n; i++) {
      const counts: Record<string, number> = MaterialOrganizeService.termCounts(tokensList[i]);
      countsList.push(counts);
      for (const key of Object.keys(counts)) {
        const prev: number = df[key] !== undefined ? df[key] : 0;
        df[key] = prev + 1;
      }
    }
    const docs: DocVec[] = [];
    for (let i = 0; i < n; i++) {
      const tokens: string[] = tokensList[i];
      const total: number = tokens.length > 0 ? tokens.length : 1;
      const counts: Record<string, number> = countsList[i];
      const weights: Record<string, number> = {};
      const pairs: KeyWeight[] = [];
      let normSq: number = 0;
      for (const key of Object.keys(counts)) {
        const d: number = df[key] !== undefined ? df[key] : 1;
        const idf: number = Math.log((n + 1) / (d + 1)) + 1;
        const tf: number = counts[key] / total;
        const w: number = tf * idf;
        weights[key] = w;
        normSq += w * w;
        pairs.push({ key: key, weight: w });
      }
      pairs.sort((a: KeyWeight, b: KeyWeight) => {
        if (b.weight !== a.weight) {
          return b.weight - a.weight;
        }
        return a.key.length - b.key.length;
      });
      const keywords: string[] = [];
      for (const p of pairs) {
        if (keywords.length >= KEY_TOP_N) {
          break;
        }
        keywords.push(p.key);
      }
      docs.push({
        index: i,
        item: materials[i],
        tokens: tokens,
        weights: weights,
        keywords: keywords,
        norm: Math.sqrt(normSq)
      });
    }
    return docs;
  }

  private static cosine(a: DocVec, b: DocVec): number {
    if (a.norm <= 0 || b.norm <= 0) {
      return 0;
    }
    let dot: number = 0;
    for (const key of Object.keys(a.weights)) {
      const bw: number | undefined = b.weights[key];
      if (bw !== undefined) {
        dot += a.weights[key] * bw;
      }
    }
    return dot / (a.norm * b.norm);
  }

  private static jaccard(a: DocVec, b: DocVec): number {
    if (a.tokens.length === 0 || b.tokens.length === 0) {
      return 0;
    }
    const setA: string[] = [];
    for (const t of a.tokens) {
      if (setA.indexOf(t) < 0) {
        setA.push(t);
      }
    }
    const setB: string[] = [];
    for (const t of b.tokens) {
      if (setB.indexOf(t) < 0) {
        setB.push(t);
      }
    }
    let inter: number = 0;
    for (const t of setA) {
      if (setB.indexOf(t) >= 0) {
        inter++;
      }
    }
    const union: number = setA.length + setB.length - inter;
    return union > 0 ? inter / union : 0;
  }

  private static findRoot(parent: number[], x: number): number {
    let cur: number = x;
    while (parent[cur] !== cur) {
      parent[cur] = parent[parent[cur]];
      cur = parent[cur];
    }
    return cur;
  }

  private static union(parent: number[], a: number, b: number): void {
    const ra: number = MaterialOrganizeService.findRoot(parent, a);
    const rb: number = MaterialOrganizeService.findRoot(parent, b);
    if (ra !== rb) {
      parent[rb] = ra;
    }
  }

  // 簇的代表关键词（簇内 TF-IDF 权重求和后的 top1）
  private static clusterKeyword(docs: DocVec[], members: number[]): string {
    const sum: Record<string, number> = {};
    for (const idx of members) {
      const d: DocVec = docs[idx];
      for (const key of Object.keys(d.weights)) {
        const prev: number = sum[key] !== undefined ? sum[key] : 0;
        sum[key] = prev + d.weights[key];
      }
    }
    const pairs: KeyWeight[] = [];
    for (const key of Object.keys(sum)) {
      pairs.push({ key: key, weight: sum[key] });
    }
    pairs.sort((a: KeyWeight, b: KeyWeight) => {
      if (b.weight !== a.weight) {
        return b.weight - a.weight;
      }
      return a.key.length - b.key.length;
    });
    return pairs.length > 0 ? pairs[0].key : '';
  }

  private static splitSentences(text: string): string[] {
    const result: string[] = [];
    const boundaries: string = '。！？；!?;\n';
    let start: number = 0;
    for (let i = 0; i < text.length; i++) {
      if (boundaries.indexOf(text.charAt(i)) >= 0) {
        const seg: string = text.substring(start, i + 1).trim();
        if (seg.length >= 2) {
          result.push(seg);
        }
        start = i + 1;
      }
    }
    const tail: string = text.substring(start).trim();
    if (tail.length >= 2) {
      result.push(tail);
    }
    return result;
  }

  // 抽取式摘要：关键词 TF-IDF 权重 + 首尾句加成，按原文顺序输出 2~3 句
  private static extractiveSummary(doc: DocVec): string {
    const content: string = doc.item.content.trim();
    if (content.length < 120) {
      return '';
    }
    const sentences: string[] = MaterialOrganizeService.splitSentences(content);
    if (sentences.length === 0) {
      return '';
    }
    const scored: SentenceScore[] = [];
    for (let i = 0; i < sentences.length; i++) {
      const s: string = sentences[i];
      const lower: string = s.toLowerCase();
      let kwScore: number = 0;
      for (const key of Object.keys(doc.weights)) {
        if (lower.indexOf(key.toLowerCase()) >= 0) {
          kwScore += doc.weights[key];
        }
      }
      let score: number = kwScore;
      if (i === 0) {
        score += kwScore * 0.30 + 0.10;   // 首句加成
      }
      if (i === sentences.length - 1) {
        score += kwScore * 0.15 + 0.05;   // 尾句加成
      }
      scored.push({ text: s, index: i, score: score });
    }
    const sorted: SentenceScore[] = [];
    for (const item of scored) {
      sorted.push(item);
    }
    sorted.sort((a: SentenceScore, b: SentenceScore) => {
      if (b.score !== a.score) {
        return b.score - a.score;
      }
      return a.index - b.index;
    });
    const want: number = sentences.length >= 3 ? 3 : sentences.length;
    const picked: SentenceScore[] = [];
    for (let i = 0; i < sorted.length && picked.length < want; i++) {
      picked.push(sorted[i]);
    }
    picked.sort((a: SentenceScore, b: SentenceScore) => a.index - b.index);
    const parts: string[] = [];
    for (const p of picked) {
      parts.push(p.text);
    }
    return parts.join('');
  }

  // 端侧本地整理：NlpService 分词 + TF-IDF + 余弦/Jaccard 聚簇 + 抽取式摘要
  private static async localFallback(materials: MaterialItem[], profile: LearnerProfile,
                                     citation: string, dims: string[], reason: string,
                                     webReason: string): Promise<OrganizeResult> {
    const result: OrganizeResult = emptyOrganizeResult();
    result.ok = true;
    result.source = t('端侧关键词聚簇/抽取式摘要');
    result.degraded = true;
    result.citation = citation;
    result.usedDimensions = dims;
    result.webUsed = false;
    result.webSources.push(webReason);

    // 1) 分词（textProcessing 优先，失败回退正则切词 + 停用词）
    const tokensList: string[][] = [];
    let nlpUsed: boolean = false;
    for (const m of materials) {
      const tr: TokenResult = await NlpService.tokens(m.title + ' ' + m.content);
      if (tr.ok) {
        nlpUsed = true;
      }
      tokensList.push(tr.tokens);
    }
    const docs: DocVec[] = MaterialOrganizeService.buildDocVecs(materials, tokensList);

    // 2) 相似度矩阵 + 并查集聚簇
    const n: number = docs.length;
    const parent: number[] = [];
    for (let i = 0; i < n; i++) {
      parent.push(i);
    }
    for (let i = 0; i < n; i++) {
      for (let j = i + 1; j < n; j++) {
        const cos: number = MaterialOrganizeService.cosine(docs[i], docs[j]);
        const jac: number = MaterialOrganizeService.jaccard(docs[i], docs[j]);
        if (cos >= CLUSTER_COSINE || jac >= CLUSTER_JACCARD) {
          MaterialOrganizeService.union(parent, i, j);
        }
      }
    }

    const groupMap: Record<string, number[]> = {};
    const groupKeys: string[] = [];
    for (let i = 0; i < n; i++) {
      const root: number = MaterialOrganizeService.findRoot(parent, i);
      const key: string = root.toString();
      if (groupMap[key] === undefined) {
        groupMap[key] = [];
        groupKeys.push(key);
      }
      groupMap[key].push(i);
    }
    const groups: number[][] = [];
    for (const key of groupKeys) {
      groups.push(groupMap[key]);
    }
    groups.sort((a: number[], b: number[]) => b.length - a.length);

    // 3) 归类：最多 6 类，超出并入「其他资料」
    const usedNames: string[] = [];
    const overflowIds: string[] = [];
    for (let g = 0; g < groups.length; g++) {
      const members: number[] = groups[g];
      const ids: string[] = [];
      for (const idx of members) {
        ids.push(docs[idx].item.id);
      }
      // itemIds 校验：只接受本批次真实存在的资料，且不允许重复归类
      const validIds: string[] = [];
      for (const id of ids) {
        let exists: boolean = false;
        for (const m of materials) {
          if (m.id === id) {
            exists = true;
            break;
          }
        }
        if (exists) {
          validIds.push(id);
        }
      }
      if (validIds.length === 0) {
        continue;
      }
      if (result.categories.length >= 6) {
        for (const id of validIds) {
          overflowIds.push(id);
        }
        continue;
      }
      const kw: string = MaterialOrganizeService.clusterKeyword(docs, members);
      let baseName: string = kw.length > 0 ? kw : '';
      if (baseName.length === 0) {
        const first: MaterialItem = docs[members[0]].item;
        baseName = first.course.trim().length > 0 ? first.course.trim() : t('资料主题');
      }
      const maxCatLen: number = MaterialOrganizeService.maxCategoryNameLength();
      let name: string = baseName.length > maxCatLen ? baseName.substring(0, maxCatLen) : baseName;
      let suffix: number = 2;
      while (usedNames.indexOf(name) >= 0) {
        const tail: string = '·' + suffix.toString();
        const keep: number = Math.max(1, maxCatLen - tail.length);
        name = (baseName.length > keep ? baseName.substring(0, keep) : baseName) + tail;
        suffix++;
      }
      usedNames.push(name);
      let catReason: string = t('端侧关键词聚簇：关键词「') +
        (docs[members[0]].keywords.join('、').length > 0
          ? docs[members[0]].keywords.join('、') : t('无')) + '」';
      if (members.length > 1) {
        catReason = catReason + t('；簇内 {0} 份资料 TF-IDF 余弦≥{1} 或 Jaccard≥{2}',
          members.length.toString(), CLUSTER_COSINE.toString(), CLUSTER_JACCARD.toString());
      } else {
        catReason = catReason + t('；未发现相似资料，单独成类');
      }
      result.categories.push({ name: name, itemIds: validIds, reason: catReason });
    }
    const otherName: string = t('其他资料');
    if (overflowIds.length > 0) {
      let merged: boolean = false;
      for (const c of result.categories) {
        if (c.name === otherName || c.name === '其他资料') {
          for (const id of overflowIds) {
            if (c.itemIds.indexOf(id) < 0) {
              c.itemIds.push(id);
            }
          }
          merged = true;
          break;
        }
      }
      if (!merged && result.categories.length < 6) {
        result.categories.push({
          name: otherName,
          itemIds: overflowIds,
          reason: t('超出 6 个分类上限，按端侧聚簇结果并入「其他资料」')
        });
        merged = true;
      }
      if (!merged && result.categories.length > 0) {
        // 已有 6 个分类时不再新增第 7 类，将溢出资料并入最后一个分类，保证总分类数 <= 6
        const last = result.categories[result.categories.length - 1];
        for (const id of overflowIds) {
          if (last.itemIds.indexOf(id) < 0) {
            last.itemIds.push(id);
          }
        }
        last.reason = last.reason + t('；另有超出上限的资料并入本类');
      }
    }

    // 4) 疑似重复资料提示
    for (let i = 0; i < n; i++) {
      if (result.duplicateHints.length >= 6) {
        break;
      }
      for (let j = i + 1; j < n; j++) {
        if (result.duplicateHints.length >= 6) {
          break;
        }
        const cos: number = MaterialOrganizeService.cosine(docs[i], docs[j]);
        const jac: number = MaterialOrganizeService.jaccard(docs[i], docs[j]);
        const sameTitle: boolean = docs[i].item.title.trim().length > 0 &&
          docs[i].item.title.trim() === docs[j].item.title.trim();
        if (sameTitle || cos >= DUP_COSINE || jac >= DUP_JACCARD) {
          const pct: number = Math.round(Math.max(cos, jac) * 100);
          const a: MaterialItem = docs[i].item;
          const b: MaterialItem = docs[j].item;
          result.duplicateHints.push(t('疑似重复资料：「') +
            (a.title.length > 14 ? a.title.substring(0, 14) + '…' : a.title) + t('」与「') +
            (b.title.length > 14 ? b.title.substring(0, 14) + '…' : b.title) +
            t('」相似度约 ') + pct.toString() + '%' +
            (sameTitle ? t('（标题相同）') : '') + t('，建议核对是否重复。'));
        }
      }
    }

    // 5) 长文本抽取式摘要
    for (const d of docs) {
      if (result.summaries.length >= 8) {
        break;
      }
      const summary: string = MaterialOrganizeService.extractiveSummary(d);
      if (summary.length > 0) {
        const title: string = d.item.title.length > 16
          ? d.item.title.substring(0, 16) + '…' : d.item.title;
        result.summaries.push(t('【长文本抽取式摘要 · ') + title + '】' + summary);
      }
    }

    // 6) 外文资料提示（不假称翻译，给出端侧可解释能力说明）
    const foreignIds: string[] = [];
    for (const m of materials) {
      if (m.lang === MaterialLang.EN || m.lang === MaterialLang.OTHER) {
        foreignIds.push(m.id);
      }
    }
    if (foreignIds.length > 0) {
      result.foreignNotes.push(t('检测到 {0} 份外文资料（id：{1}）。端侧不具备翻译能力，未生成中文译文；已提供端侧关键词与抽取式摘要，开启云端后可得到中文摘要与术语对照。',
        foreignIds.length.toString(), foreignIds.join('、')));
    }

    result.error = t('云端未参与：') + reason + t('。以下为端侧') +
      (nlpUsed ? t(' textProcessing 分词') : t('正则切词（textProcessing 不可用）')) +
      t(' + TF-IDF 关键词聚簇与抽取式摘要，非生成式 AI 归纳。');
    // 兜底：保证每份资料都有归属且 id 合法
    return MaterialOrganizeService.fillUncategorized(result, materials);
  }
}
