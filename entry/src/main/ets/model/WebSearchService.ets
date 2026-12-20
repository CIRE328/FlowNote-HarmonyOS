// WebSearchService.ets
// 资料整理的联网检索能力（需求 2）：
//   - 默认使用「内置搜索」：直接请求必应 RSS（cn.bing.com / www.bing.com，无需 Key），
//     解析 <item> 的 title/link/description；
//   - 若用户自行配置了检索端点，则优先使用用户端点（GET ?q= 返回 JSON）；
//   - 内置搜索与自定义端点都失败时，明确返回「未联网检索」，整理结果如实标注。
//
// 【数据诚实】只有真正取回检索结果，才把结果作为「公开资料摘录」注入整理 Prompt，
//   并要求模型标注来源、禁止把检索结果当作用户自己的学习记录；失败不假称搜索过。
// 【隐私】检索关键词只来自用户主动输入的资料标题/主题，不上传原始笔记全文。

import { t } from './I18nService';
import { http } from '@kit.NetworkKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { StorageService } from './StorageService';
import { SecretStore, SECRET_ALIAS_SEARCH_KEY, SecretRead } from './SecretStore';

export interface WebSearchHit {
  title: string;
  url: string;
  snippet: string;
}

export interface WebSearchOutcome {
  ok: boolean;
  hits: WebSearchHit[];
  reason: string;      // 未联网 / 失败原因，界面如实展示
  endpoint: string;
}

export interface WebSearchTestResult {
  ok: boolean;
  latencyMs: number;
  message: string;
}

interface RawItem {
  title?: string;
  name?: string;
  url?: string;
  link?: string;
  snippet?: string;
  content?: string;
  description?: string;
}

interface RawPayload {
  results?: RawItem[];
  data?: RawItem[];
  items?: RawItem[];
  organic?: RawItem[];
}

const KEY_ENDPOINT: string = 'flownote_search_endpoint';
const MAX_HITS: number = 4;

export class WebSearchService {
  // 检索配置写入串行队列：避免并发保存交错导致回滚覆盖新值
  private static writeChain: Promise<void> = Promise.resolve();

  private static enqueue(task: () => Promise<void>): Promise<void> {
    const next: Promise<void> = WebSearchService.writeChain.then(task, task);
    WebSearchService.writeChain = next.then(() => {}, () => {});
    return next;
  }

  static async endpoint(): Promise<string> {
    return (await StorageService.getString(KEY_ENDPOINT, '')).trim();
  }

  static async apiKey(): Promise<string> {
    return (await SecretStore.get(SECRET_ALIAS_SEARCH_KEY)).trim();
  }

  // 检索端点同样必须使用 https://，避免密钥与检索词明文传输
  static isHttpsEndpoint(endpoint: string): boolean {
    return endpoint.trim().toLowerCase().startsWith('https://');
  }

  static configure(endpoint: string, apiKey: string): Promise<boolean> {
    let ok: boolean = false;
    return WebSearchService.enqueue(async () => {
      ok = await WebSearchService.doConfigure(endpoint, apiKey);
    }).then(() => ok);
  }

  private static async doConfigure(endpoint: string, apiKey: string): Promise<boolean> {
    const ep: string = endpoint.trim();
    if (ep.length > 0 && !WebSearchService.isHttpsEndpoint(ep)) {
      return false;
    }
    const previousKey: SecretRead = await SecretStore.readForRollback(SECRET_ALIAS_SEARCH_KEY);
    const previousEndpoint: string = await StorageService.getString(KEY_ENDPOINT, '');
    const keyOk: boolean = await SecretStore.put(SECRET_ALIAS_SEARCH_KEY, apiKey.trim());
    if (!keyOk) {
      return false;
    }
    const saved: boolean = await StorageService.putStringChecked(KEY_ENDPOINT, ep);
    if (!saved) {
      // 端点保存失败时回滚密钥与旧端点；旧密钥读取状态未知时不贸然覆盖/删除真实密钥
      if (previousKey.known) {
        await SecretStore.put(SECRET_ALIAS_SEARCH_KEY, previousKey.value);
      }
      await StorageService.putStringChecked(KEY_ENDPOINT, previousEndpoint);
      return false;
    }
    return true;
  }

  static clear(): Promise<boolean> {
    let ok: boolean = false;
    return WebSearchService.enqueue(async () => {
      const endpointCleared: boolean = await StorageService.putStringChecked(KEY_ENDPOINT, '');
      if (!endpointCleared) {
        return;
      }
      await SecretStore.remove(SECRET_ALIAS_SEARCH_KEY);
      ok = true;
    }).then(() => ok);
  }

  // 把命中结果拼成给大模型看的「公开资料摘录」，并明确标注来源
  static toContext(outcome: WebSearchOutcome): string {
    if (!outcome.ok || outcome.hits.length === 0) {
      return '';
    }
    let text: string = '';
    let i: number = 0;
    for (const hit of outcome.hits) {
      i++;
      const snippet: string = hit.snippet.length > 160
        ? hit.snippet.substring(0, 160) : hit.snippet;
      text = text + '[' + i.toString() + '] ' + hit.title +
        (hit.url.length > 0 ? '（' + hit.url + '）' : '') +
        (snippet.length > 0 ? '：' + snippet : '') + '\n';
    }
    return text;
  }

  // 连通性自检：用当前输入的端点与密钥发起一次探测检索；未填端点时测试内置必应搜索
  static async testConnection(endpoint: string, apiKey: string): Promise<WebSearchTestResult> {
    const started: number = Date.now();
    const ep: string = endpoint.trim();
    const key: string = apiKey.trim();
    if (ep.length > 0 && !WebSearchService.isHttpsEndpoint(ep)) {
      return {
        ok: false, latencyMs: 0,
        message: t("为了你的数据安全请配置服务地址为以https://开头")
      };
    }
    const probe: string = 'HarmonyOS';
    const outcome: WebSearchOutcome = ep.length > 0
      ? await WebSearchService.customSearch(probe, ep, key)
      : await WebSearchService.builtinSearch(probe);
    const latencyMs: number = Date.now() - started;
    if (outcome.ok) {
      return {
        ok: true,
        latencyMs: latencyMs,
        message: (ep.length > 0 ? t("自定义端点连接成功") : t("内置必应搜索可用")) +
          '（' + latencyMs.toString() + t(" ms，命中 ") + outcome.hits.length.toString() + t(" 条）")
      };
    }
    return {
      ok: false,
      latencyMs: latencyMs,
      message: (ep.length > 0 ? t("连接失败：") : t("内置搜索失败：")) + outcome.reason
    };
  }

  static async search(query: string, shouldCancel?: () => boolean): Promise<WebSearchOutcome> {
    const endpoint: string = await WebSearchService.endpoint();
    const q: string = query.trim();
    if (q.length === 0) {
      return { ok: false, hits: [], reason: t("检索关键词为空"), endpoint: endpoint };
    }
    if (shouldCancel !== undefined && shouldCancel()) {
      return { ok: false, hits: [], reason: t('请求已取消'), endpoint: endpoint };
    }
    // 未配置自定义端点时，走内置搜索（必应 RSS），用户无需配置即可联网检索
    if (endpoint.length === 0) {
      return await WebSearchService.builtinSearch(q, shouldCancel);
    }
    const key: string = await WebSearchService.apiKey();
    const custom: WebSearchOutcome = await WebSearchService.customSearch(q, endpoint, key);
    if (custom.ok) {
      return custom;
    }
    if (shouldCancel !== undefined && shouldCancel()) {
      return { ok: false, hits: [], reason: t('请求已取消'), endpoint: endpoint };
    }
    // 用户显式配置了自定义端点时，失败后不再静默改发到内置必应：
    // 避免把查询词发给用户未配置的第三方服务，与隐私预期不符
    return {
      ok: false, hits: [],
      reason: t("自定义端点不可用（") + custom.reason + t("），未自动回退内置必应搜索"),
      endpoint: endpoint
    };
  }

  // 自定义检索端点：GET ?q=关键词，兼容 results/data/items/organic 四种 JSON 结构
  private static async customSearch(q: string, endpoint: string, key: string): Promise<WebSearchOutcome> {
    if (!WebSearchService.isHttpsEndpoint(endpoint)) {
      return {
        ok: false, hits: [],
        reason: t("为了你的数据安全请配置服务地址为以https://开头"),
        endpoint: endpoint
      };
    }
    const separator: string = endpoint.indexOf('?') >= 0 ? '&' : '?';
    const url: string = endpoint + separator + 'q=' + encodeURIComponent(q);
    const request: http.HttpRequest = http.createHttp();
    try {
      const header: Record<string, string> = { 'Accept': 'application/json' };
      if (key.length > 0) {
        header['Authorization'] = 'Bearer ' + key;
      }
      const options: http.HttpRequestOptions = {
        method: http.RequestMethod.GET,
        header: header,
        connectTimeout: 8000,
        readTimeout: 12000
      };
      const response: http.HttpResponse = await request.request(url, options);
      if (response.responseCode !== 200) {
        return {
          ok: false, hits: [],
          reason: t("检索端点返回 ") + response.responseCode.toString(),
          endpoint: endpoint
        };
      }
      const raw: string = WebSearchService.rawResponseText(response.result);
      const hits: WebSearchHit[] = WebSearchService.parseHits(raw);
      if (hits.length === 0) {
        return { ok: false, hits: [], reason: t("检索端点未返回可解析的结果"), endpoint: endpoint };
      }
      return { ok: true, hits: hits, reason: t("已联网检索到 ") + hits.length.toString() + t(" 条"), endpoint: endpoint };
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      const msg: string = err.message !== undefined ? err.message : t("未知错误");
      return { ok: false, hits: [], reason: t("检索失败：") + msg, endpoint: endpoint };
    } finally {
      request.destroy();
    }
  }

  // 内置搜索：必应 RSS（无需 Key）。先试国内可直连的 cn.bing.com，失败再试 www.bing.com。
  private static async builtinSearch(q: string, shouldCancel?: () => boolean): Promise<WebSearchOutcome> {
    const urls: string[] = [
      'https://cn.bing.com/search?format=rss&q=' + encodeURIComponent(q),
      'https://www.bing.com/search?format=rss&q=' + encodeURIComponent(q)
    ];
    let lastReason: string = t("内置搜索未返回可解析的结果");
    for (const url of urls) {
      if (shouldCancel !== undefined && shouldCancel()) {
        return { ok: false, hits: [], reason: t('请求已取消'), endpoint: t("内置搜索（必应 RSS）") };
      }
      const request: http.HttpRequest = http.createHttp();
      try {
        const options: http.HttpRequestOptions = {
          method: http.RequestMethod.GET,
          header: {
            'Accept': 'application/rss+xml, application/xml, text/xml, */*',
            'User-Agent': 'Mozilla/5.0 (Linux; HarmonyOS) FlowNote/1.1'
          },
          connectTimeout: 8000,
          readTimeout: 12000
        };
        const response: http.HttpResponse = await request.request(url, options);
        if (response.responseCode === 200) {
          const raw: string = WebSearchService.rawResponseText(response.result);
          const hits: WebSearchHit[] = WebSearchService.parseRss(raw);
          if (hits.length > 0) {
            return {
              ok: true, hits: hits,
              reason: t("内置搜索命中 ") + hits.length.toString() + t(" 条"),
              endpoint: t("内置搜索（必应 RSS）")
            };
          }
          lastReason = t("内置搜索未返回可解析的结果");
        } else {
          lastReason = t("内置搜索返回 ") + response.responseCode.toString();
        }
      } catch (error) {
        const err: BusinessError = error as BusinessError;
        const msg: string = err.message !== undefined ? err.message : t("未知错误");
        lastReason = t("内置搜索失败：") + msg;
      } finally {
        request.destroy();
      }
    }
    return { ok: false, hits: [], reason: lastReason + t("，本次不联网"), endpoint: t("内置搜索（必应 RSS）") };
  }

  private static rawResponseText(result: Object | string | ArrayBuffer | undefined | null): string {
    if (typeof result === 'string') {
      return result;
    }
    if (result === undefined || result === null) {
      return '';
    }
    try {
      const serialized: string | undefined = JSON.stringify(result);
      return serialized !== undefined ? serialized : '';
    } catch (error) {
      return '';
    }
  }

  // 解析必应 RSS：<item><title>..</title><link>..</link><description>..</description></item>
  private static parseRss(raw: string): WebSearchHit[] {
    const hits: WebSearchHit[] = [];
    const itemPattern: RegExp = /<item>([\s\S]*?)<\/item>/g;
    let m: RegExpExecArray | null = itemPattern.exec(raw);
    while (m !== null && hits.length < MAX_HITS) {
      const block: string = m[1];
      const title: string = WebSearchService.stripTag(block, 'title');
      const link: string = WebSearchService.stripTag(block, 'link');
      const desc: string = WebSearchService.stripTag(block, 'description');
      if (title.length > 0 || desc.length > 0) {
        hits.push({ title: title, url: link, snippet: desc });
      }
      m = itemPattern.exec(raw);
    }
    return hits;
  }

  // 取 RSS 标签内容并去掉 CDATA / HTML 标签 / XML 实体
  private static stripTag(block: string, tag: string): string {
    const re: RegExp = new RegExp('<' + tag + '>([\\s\\S]*?)</' + tag + '>');
    const m: RegExpExecArray | null = re.exec(block);
    if (m === null) {
      return '';
    }
    let text: string = m[1];
    text = text.replace(/<!\[CDATA\[([\s\S]*?)\]\]>/g, '$1');
    text = text.replace(/<[^>]+>/g, ' ');
    text = text.replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&quot;/g, '"')
      .replace(/&#39;/g, '\'').replace(/&amp;/g, '&');
    return text.replace(/\s+/g, ' ').trim();
  }

  // 宽松解析：兼容 results/data/items/organic 四种常见返回结构
  private static parseHits(raw: string): WebSearchHit[] {
    let items: RawItem[] = [];
    try {
      const rawPayload: RawPayload | null = JSON.parse(raw) as RawPayload | null;
      if (rawPayload === null || typeof rawPayload !== 'object' || Array.isArray(rawPayload)) {
        return [];
      }
      if (Array.isArray(rawPayload.results)) {
        items = rawPayload.results;
      } else if (Array.isArray(rawPayload.data)) {
        items = rawPayload.data;
      } else if (Array.isArray(rawPayload.items)) {
        items = rawPayload.items;
      } else if (Array.isArray(rawPayload.organic)) {
        items = rawPayload.organic;
      }
    } catch (error) {
      return [];
    }
    const hits: WebSearchHit[] = [];
    for (const rawItem of items) {
      if (hits.length >= MAX_HITS) {
        break;
      }
      if (rawItem === null || rawItem === undefined || typeof rawItem !== 'object') {
        continue;
      }
      const item: RawItem = rawItem;
      const title: string = typeof item.title === 'string' ? item.title
        : (typeof item.name === 'string' ? item.name : '');
      const url: string = typeof item.url === 'string' ? item.url
        : (typeof item.link === 'string' ? item.link : '');
      let snippet: string = typeof item.snippet === 'string' ? item.snippet
        : (typeof item.content === 'string' ? item.content : '');
      if (snippet.length === 0 && typeof item.description === 'string') {
        snippet = item.description;
      }
      if (title.length === 0 && snippet.length === 0) {
        continue;
      }
      hits.push({ title: title, url: url, snippet: snippet });
    }
    return hits;
  }
}
