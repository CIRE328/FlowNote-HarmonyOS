import http from "@ohos:net.http";
import type { BusinessError } from "@ohos:base";
import { StorageService } from "@bundle:com.flownote.learning/entry/ets/model/StorageService";
export interface WebSearchHit {
    title: string;
    url: string;
    snippet: string;
}
export interface WebSearchOutcome {
    ok: boolean;
    hits: WebSearchHit[];
    reason: string; // 未联网 / 失败原因，界面如实展示
    endpoint: string;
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
const KEY_APIKEY: string = 'flownote_search_key';
const MAX_HITS: number = 4;
export class WebSearchService {
    static async endpoint(): Promise<string> {
        return (await StorageService.getString(KEY_ENDPOINT, '')).trim();
    }
    static async apiKey(): Promise<string> {
        return (await StorageService.getString(KEY_APIKEY, '')).trim();
    }
    static async configure(endpoint: string, apiKey: string): Promise<void> {
        await StorageService.putString(KEY_ENDPOINT, endpoint.trim());
        await StorageService.putString(KEY_APIKEY, apiKey.trim());
    }
    static async clear(): Promise<void> {
        await StorageService.putString(KEY_ENDPOINT, '');
        await StorageService.putString(KEY_APIKEY, '');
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
    static async search(query: string): Promise<WebSearchOutcome> {
        const endpoint: string = await WebSearchService.endpoint();
        if (endpoint.length === 0) {
            return { ok: false, hits: [], reason: '未配置检索端点，本次不联网', endpoint: '' };
        }
        const key: string = await WebSearchService.apiKey();
        const q: string = query.trim();
        if (q.length === 0) {
            return { ok: false, hits: [], reason: '检索关键词为空', endpoint: endpoint };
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
                    reason: '检索端点返回 ' + response.responseCode.toString() + '，本次不联网',
                    endpoint: endpoint
                };
            }
            let raw: string = '';
            if (typeof response.result === 'string') {
                raw = response.result;
            }
            else {
                raw = JSON.stringify(response.result);
            }
            const hits: WebSearchHit[] = WebSearchService.parseHits(raw);
            if (hits.length === 0) {
                return { ok: false, hits: [], reason: '检索端点未返回可解析的结果', endpoint: endpoint };
            }
            return { ok: true, hits: hits, reason: '已联网检索到 ' + hits.length.toString() + ' 条', endpoint: endpoint };
        }
        catch (error) {
            const err: BusinessError = error as BusinessError;
            const msg: string = err.message !== undefined ? err.message : '未知错误';
            return { ok: false, hits: [], reason: '检索失败：' + msg, endpoint: endpoint };
        }
        finally {
            request.destroy();
        }
    }
    // 宽松解析：兼容 results/data/items/organic 四种常见返回结构
    private static parseHits(raw: string): WebSearchHit[] {
        let items: RawItem[] = [];
        try {
            const payload: RawPayload = JSON.parse(raw) as RawPayload;
            if (payload.results !== undefined && payload.results !== null) {
                items = payload.results;
            }
            else if (payload.data !== undefined && payload.data !== null) {
                items = payload.data;
            }
            else if (payload.items !== undefined && payload.items !== null) {
                items = payload.items;
            }
            else if (payload.organic !== undefined && payload.organic !== null) {
                items = payload.organic;
            }
        }
        catch (error) {
            return [];
        }
        const hits: WebSearchHit[] = [];
        for (const item of items) {
            if (hits.length >= MAX_HITS) {
                break;
            }
            const title: string = item.title !== undefined ? item.title
                : (item.name !== undefined ? item.name : '');
            const url: string = item.url !== undefined ? item.url
                : (item.link !== undefined ? item.link : '');
            let snippet: string = item.snippet !== undefined ? item.snippet
                : (item.content !== undefined ? item.content : '');
            if (snippet.length === 0 && item.description !== undefined) {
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
