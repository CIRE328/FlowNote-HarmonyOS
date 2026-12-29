// CloudLLMService.ets
// 云端大模型网关：OpenAI 兼容 /chat/completions 协议。
//
// 【职责边界】只负责「把消息发给云端、把文本/工具调用取回来」。
//   画像解读、疑点推理、Skill 编排等业务逻辑由上层服务组织 Prompt，本文件不参与。
// 【数据诚实】所有云端输出由调用方在界面上标注「云端生成」，本服务不宣称端侧推理。
// 【降级】未开启 / 未配置 / 网络失败 / 服务端不支持 tools 时返回 ok=false 与可读错误，
//         不抛异常、不填充假数据；编排器负责去掉 tools 重试。
// 【资源】每次请求独立 createHttp，finally 中 destroy，避免泄漏。

import { http } from '@kit.NetworkKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { fileIo } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { LLMConfig, LLMConfigService } from './LLMConfigService';
import { t } from './I18nService';

// ===== OpenAI tools 协议类型（ArkTS 严格模式：全部显式类型）=====
export interface LLMToolProperty {
  type: string;
  description: string;
}

export interface LLMToolParameters {
  type: string;
  properties: Record<string, LLMToolProperty>;
  required: string[];
}

export interface LLMToolFunction {
  name: string;
  description: string;
  parameters: LLMToolParameters;
}

export interface LLMToolSpec {
  type: string;
  function: LLMToolFunction;
}

export interface LLMToolCallFunction {
  name: string;
  arguments: string;
}

export interface LLMToolCall {
  id: string;
  type: string;
  function: LLMToolCallFunction;
}

export interface LLMMessage {
  role: string;      // system / user / assistant / tool
  content: string;
  tool_call_id?: string;
  name?: string;
  tool_calls?: LLMToolCall[];
}

export interface LLMResult {
  ok: boolean;
  content: string;
  toolCalls: LLMToolCall[];
  error: string;
  statusCode: number;
  latencyMs: number;
  cancelled?: boolean;
}

interface ResponseMessage {
  role?: string;
  content?: string;
  tool_calls?: LLMToolCall[];
}

interface ResponseChoice {
  message?: ResponseMessage;
}

interface ResponseError {
  message?: string;
  code?: string;
}

interface ChatResponseBody {
  choices?: ResponseChoice[];
  error?: ResponseError;
}

interface AudioTranscriptionBody {
  text?: string;
  error?: ResponseError;
}

// 音频/视频内容转写的「能力探测」结果
export interface AudioCapability {
  status: string;   // 'supported' | 'unsupported' | 'auth_error' | 'unknown' | 'unconfigured'
  detail: string;
  statusCode: number;
}

interface ChatRequest {
  model: string;
  messages: LLMMessage[];
  temperature: number;
  max_tokens: number;
  stream: boolean;
  response_format?: Record<string, string>;
  tools?: LLMToolSpec[];
}

// 进行中的可取消请求句柄
interface ActiveRequest {
  request?: http.HttpRequest;
  cancelled: boolean;
}

export class CloudLLMService {

  // 【安全】服务地址必须以 https:// 开头，拒绝 http:// 或无协议地址
  private static httpsRequiredMsg(): string {
    return t("为了你的数据安全请配置服务地址为以https://开头");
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

  private static sanitizeHeaderValue(value: string): string {
    return value.replace(/[\r\n"]/g, '_');
  }

  private static isHttpsBaseUrl(baseUrl: string): boolean {
    return LLMConfigService.isHttpsBaseUrl(baseUrl);
  }

  // ===== 请求取消 =====
  // 同一 cancelKey 可能对应多个并发请求（如探测与正式请求），用数组保存全部句柄
  private static activeRequests: Map<string, ActiveRequest[]> = new Map();
  private static cancelledKeys: Set<string> = new Set();
  // 取消标记的插入顺序，超过上限时淘汰最旧标记，避免长期运行后无限增长
  private static cancelOrder: string[] = [];
  private static readonly MAX_CANCELLED_KEYS: number = 128;

  private static registerRequest(key: string, entry: ActiveRequest): void {
    if (key.length === 0) {
      return;
    }
    const list: ActiveRequest[] | undefined = CloudLLMService.activeRequests.get(key);
    if (list === undefined) {
      CloudLLMService.activeRequests.set(key, [entry]);
    } else {
      list.push(entry);
    }
  }

  private static unregisterRequest(key: string, entry: ActiveRequest): void {
    if (key.length === 0) {
      return;
    }
    const list: ActiveRequest[] | undefined = CloudLLMService.activeRequests.get(key);
    if (list === undefined) {
      return;
    }
    const idx: number = list.indexOf(entry);
    if (idx >= 0) {
      list.splice(idx, 1);
    }
    if (list.length === 0) {
      CloudLLMService.activeRequests.delete(key);
    }
  }

  private static failCancelled(started: number): LLMResult {
    const result: LLMResult = CloudLLMService.fail(t('请求已取消'), 0, started);
    result.cancelled = true;
    return result;
  }

  // 主动取消某个进行中的请求：销毁底层 HttpRequest，chat 立即返回「请求已取消」且不再重试
  static cancel(key: string): void {
    if (key.length === 0) {
      return;
    }
    if (!CloudLLMService.cancelledKeys.has(key)) {
      CloudLLMService.cancelledKeys.add(key);
      CloudLLMService.cancelOrder.push(key);
      // 控制取消标记集合大小：只淘汰已无活跃请求的最旧 key，活跃 key 保留在队列中等待后续淘汰
      while (CloudLLMService.cancelOrder.length > CloudLLMService.MAX_CANCELLED_KEYS) {
        let evictIndex: number = -1;
        for (let i = 0; i < CloudLLMService.cancelOrder.length; i++) {
          const candidate: string = CloudLLMService.cancelOrder[i];
          const activeList: ActiveRequest[] | undefined = CloudLLMService.activeRequests.get(candidate);
          if (activeList === undefined || activeList.length === 0) {
            evictIndex = i;
            break;
          }
        }
        if (evictIndex < 0) {
          break;
        }
        const evicted: string = CloudLLMService.cancelOrder[evictIndex];
        CloudLLMService.cancelOrder.splice(evictIndex, 1);
        CloudLLMService.cancelledKeys.delete(evicted);
      }
    }
    const list: ActiveRequest[] | undefined = CloudLLMService.activeRequests.get(key);
    if (list !== undefined) {
      for (const entry of list) {
        entry.cancelled = true;
        if (entry.request !== undefined) {
          try {
            entry.request.destroy();
          } catch (error) {
            // 销毁失败不影响取消状态
          }
        }
      }
    }
  }

  // 某个 key 是否已标记取消（用于检索等非 chat 阶段的前置判断）
  static isCancelled(key: string): boolean {
    return key.length > 0 && CloudLLMService.cancelledKeys.has(key);
  }

  // 新一轮发起前清除旧的取消标记
  static resetCancel(key: string): void {
    if (key.length > 0) {
      CloudLLMService.cancelledKeys.delete(key);
      const idx: number = CloudLLMService.cancelOrder.indexOf(key);
      if (idx >= 0) {
        CloudLLMService.cancelOrder.splice(idx, 1);
      }
    }
  }

  // 兼容三种填写方式：完整接口路径、以 /v1 结尾、仅域名
  private static buildEndpoint(baseUrl: string): string {
    let url: string = baseUrl.trim();
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    if (url.endsWith('/chat/completions')) {
      return url;
    }
    if (url.endsWith('/v1')) {
      return url + '/chat/completions';
    }
    return url + '/v1/chat/completions';
  }

  // 兼容三种填写方式，拼出音频转写接口 /audio/transcriptions
  private static buildAudioEndpoint(baseUrl: string): string {
    let url: string = baseUrl.trim();
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    if (url.endsWith('/chat/completions')) {
      return url.substring(0, url.length - '/chat/completions'.length) + '/audio/transcriptions';
    }
    if (url.endsWith('/v1')) {
      return url + '/audio/transcriptions';
    }
    return url + '/v1/audio/transcriptions';
  }

  // 瞬时故障最多重试 1 次；退避 800ms
  private static readonly MAX_ATTEMPTS: number = 2;
  private static readonly RETRY_DELAY_MS: number = 800;

  private static isTransientStatus(code: number): boolean {
    return code === 429 || code === 502 || code === 503;
  }

  private static isTimeoutError(err: BusinessError): boolean {
    const code: number = err.code;
    if (code === 6 || code === 7 || code === 28) {
      return true;
    }
    const msg: string = err.message !== undefined ? err.message.toLowerCase() : '';
    return msg.indexOf('timeout') >= 0 || msg.indexOf('timed out') >= 0;
  }

  private static sleep(ms: number): Promise<void> {
    return new Promise<void>((resolve: () => void) => {
      setTimeout(() => { resolve(); }, ms);
    });
  }

  // 重试耗尽后给用户清晰的限流/服务器繁忙提示
  private static transientFinalMessage(code: number, isTimeout: boolean): string {
    if (isTimeout) {
      return t('请求超时（服务器繁忙），已自动重试 1 次仍失败，请稍后再试');
    }
    if (code === 429) {
      return t('服务限流（429 请求过于频繁），已自动重试 1 次仍失败，请稍后再试');
    }
    return t("服务器繁忙（") + code.toString() + t("），已自动重试 1 次仍失败，请稍后再试");
  }

  // 主调用。
  // jsonMode=true 时请求 JSON 结构化输出（疑难点建议）；tools 非空时声明可调用的端侧技能。
  // 保持向后兼容：既有 chat(messages, config) / chat(messages, config, true) 调用不受影响。
  // 【重试】只读推理（翻译/整理/问答/目标/疑点等）遇到 429 / 502 / 503 或瞬时超时，
  //         自动短退避重试 1 次；仍失败则保持调用方降级，并返回清晰的限流/服务器繁忙提示。
  // 【取消】传入 cancelKey 后可通过 CloudLLMService.cancel(key) 立即销毁底层请求并结束。
  static async chat(messages: LLMMessage[], config: LLMConfig,
                    jsonMode: boolean = false,
                    tools: LLMToolSpec[] = [],
                    cancelKey: string = ''): Promise<LLMResult> {
    const started: number = Date.now();
    if (!config.enabled) {
      return CloudLLMService.fail(t('云端大模型已关闭，可在「大模型」设置中开启'), 0, started);
    }
    if (!CloudLLMService.isHttpsBaseUrl(config.baseUrl)) {
      return CloudLLMService.fail(CloudLLMService.httpsRequiredMsg(), 0, started);
    }
    if (!LLMConfigService.ready(config)) {
      return CloudLLMService.fail(t('配置不完整：请填写服务地址、API Key 与模型名'), 0, started);
    }

    const endpoint: string = CloudLLMService.buildEndpoint(config.baseUrl);
    const body: ChatRequest = {
      model: config.model,
      messages: messages,
      temperature: config.temperature,
      max_tokens: config.maxTokens,
      stream: false
    };
    if (jsonMode) {
      const format: Record<string, string> = { 'type': 'json_object' };
      body.response_format = format;
    }
    if (tools.length > 0) {
      body.tools = tools;
    }

    const entry: ActiveRequest = { request: undefined, cancelled: false };
    CloudLLMService.registerRequest(cancelKey, entry);

    let last: LLMResult = CloudLLMService.fail(t("请求未执行"), 0, started);
    try {
      for (let attempt = 0; attempt < CloudLLMService.MAX_ATTEMPTS; attempt++) {
        if (entry.cancelled || CloudLLMService.isCancelled(cancelKey)) {
          return CloudLLMService.failCancelled(started);
        }
        const isLast: boolean = attempt === CloudLLMService.MAX_ATTEMPTS - 1;
        const request: http.HttpRequest = http.createHttp();
        entry.request = request;
        let retryable: boolean = false;
        try {
          const options: http.HttpRequestOptions = {
            method: http.RequestMethod.POST,
            header: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer ' + config.apiKey
            },
            extraData: JSON.stringify(body),
            connectTimeout: 15000,
            readTimeout: 60000
          };
          const response: http.HttpResponse = await request.request(endpoint, options);
          if (entry.cancelled) {
            return CloudLLMService.failCancelled(started);
          }
          const code: number = response.responseCode;

          const raw: string = CloudLLMService.rawResponseText(response.result);

          if (code !== 200) {
            if (CloudLLMService.isTransientStatus(code)) {
              retryable = true;
              last = CloudLLMService.fail(
                isLast ? CloudLLMService.transientFinalMessage(code, false)
                  : CloudLLMService.explainHttp(code, raw),
                code, started);
            } else {
              return CloudLLMService.fail(CloudLLMService.explainHttp(code, raw), code, started);
            }
          } else {
            let parsed: ChatResponseBody;
            try {
              parsed = JSON.parse(raw) as ChatResponseBody;
            } catch (parseError) {
              return CloudLLMService.fail(t('服务端返回内容格式异常（非合法 JSON）'), code, started);
            }
            if (parsed === null || typeof parsed !== 'object' || Array.isArray(parsed)) {
              return CloudLLMService.fail(t('服务端返回内容格式异常（非合法 JSON）'), code, started);
            }
            if (parsed.error !== undefined && parsed.error !== null) {
              const message: string = parsed.error.message !== undefined
                ? parsed.error.message : t("服务端返回错误");
              return CloudLLMService.fail(message, code, started);
            }
            const rawChoices: Object | null | undefined = parsed.choices as Object | null | undefined;
            if (!Array.isArray(rawChoices)) {
              return CloudLLMService.fail(t('服务端未返回内容'), code, started);
            }
            const choices: ResponseChoice[] = rawChoices as ResponseChoice[];
            if (choices.length === 0) {
              return CloudLLMService.fail(t('服务端未返回内容'), code, started);
            }

            const choice: ResponseChoice | null = choices[0];
            if (choice === null || choice === undefined || typeof choice !== 'object') {
              return CloudLLMService.fail(t('服务端未返回内容'), code, started);
            }
            const message: ResponseMessage | undefined = choice.message;
            // 部分 OpenAI 兼容接口在返回 tool_calls 时 content 为 null，用 typeof 判字符串避免 null.length 异常
            const content: string = (message !== undefined && message !== null &&
              typeof message.content === 'string')
              ? message.content : '';
            const rawToolCalls: Object | null | undefined = (message !== undefined && message !== null)
              ? message.tool_calls as Object | null | undefined : undefined;
            const toolCalls: LLMToolCall[] = Array.isArray(rawToolCalls)
              ? rawToolCalls as LLMToolCall[] : [];
            // 内容为空但返回了工具调用，属于合法响应，不算失败
            if (content.length === 0 && toolCalls.length === 0) {
              return CloudLLMService.fail(t('返回内容为空'), code, started);
            }

            return {
              ok: true,
              content: content,
              toolCalls: toolCalls,
              error: '',
              statusCode: code,
              latencyMs: Date.now() - started
            };
          }
        } catch (error) {
          if (entry.cancelled || CloudLLMService.isCancelled(cancelKey)) {
            return CloudLLMService.failCancelled(started);
          }
          const err: BusinessError = error as BusinessError;
          if (CloudLLMService.isTimeoutError(err)) {
            retryable = true;
            last = CloudLLMService.fail(
              isLast ? CloudLLMService.transientFinalMessage(0, true)
                : CloudLLMService.explainException(err),
              0, started);
          } else {
            return CloudLLMService.fail(CloudLLMService.explainException(err), 0, started);
          }
        } finally {
          try {
            request.destroy();
          } catch (error) {
            // 销毁失败忽略
          }
          entry.request = undefined;
        }
        if (entry.cancelled || CloudLLMService.isCancelled(cancelKey)) {
          return CloudLLMService.failCancelled(started);
        }
        if (!retryable || isLast) {
          return last;
        }
        await CloudLLMService.sleep(CloudLLMService.RETRY_DELAY_MS);
        if (entry.cancelled || CloudLLMService.isCancelled(cancelKey)) {
          return CloudLLMService.failCancelled(started);
        }
      }
      return last;
    } finally {
      CloudLLMService.unregisterRequest(cancelKey, entry);
    }
  }

  // 连通性自检：用一条极短消息验证地址、密钥与模型名是否可用
  static async testConnection(config: LLMConfig): Promise<LLMResult> {
    const probe: LLMMessage[] = [
      { role: 'system', content: '你是连通性测试助手，只回复 OK 两个字符。' },
      { role: 'user', content: '请回复 OK' }
    ];
    return await CloudLLMService.chat(probe, config);
  }

  // 翻译：走 /chat/completions，只要求输出译文本身。
  // 界面须标注「云端生成」，且译文作为待核对笔记（非直接入库）。
  static async translate(text: string, targetLang: string, config: LLMConfig,
                         cancelKey: string = ''): Promise<LLMResult> {
    const messages: LLMMessage[] = [
      { role: 'system', content: '你是翻译助手，只输出译文本身，不要加解释、注释、原文或引号。' },
      { role: 'user', content: '请把下面这段内容翻译成' + targetLang + '：\n\n' + text }
    ];
    return await CloudLLMService.chat(messages, config, false, [], cancelKey);
  }

  // 音频转写：OpenAI 兼容 /audio/transcriptions（multipart/form-data）。
  // 数据诚实：多数国产服务商（如 DeepSeek）不提供该接口，失败会如实返回错误，不填充假结果。
  static async transcribeAudio(filePath: string, config: LLMConfig,
                               cancelKey: string = ''): Promise<LLMResult> {
    const started: number = Date.now();
    if (!config.enabled) {
      return CloudLLMService.fail(t('云端大模型已关闭，可在「大模型」设置中开启'), 0, started);
    }
    if (!CloudLLMService.isHttpsBaseUrl(config.baseUrl)) {
      return CloudLLMService.fail(CloudLLMService.httpsRequiredMsg(), 0, started);
    }
    if (!LLMConfigService.ready(config)) {
      return CloudLLMService.fail(t('配置不完整：请填写服务地址、API Key 与模型名'), 0, started);
    }
    if (cancelKey.length > 0 && CloudLLMService.isCancelled(cancelKey)) {
      return CloudLLMService.failCancelled(started);
    }
    const boundary: string = '----FlowNoteAudio' + Date.now().toString();
    let body: Uint8Array;
    try {
      const file: fileIo.File = await fileIo.open(filePath, fileIo.OpenMode.READ_ONLY);
      try {
        const stat: fileIo.Stat = await fileIo.stat(file.fd);
        if (stat.size <= 0) {
          return CloudLLMService.fail(t('音频文件为空，无法转写'), 0, started);
        }
        if (stat.size > 25 * 1024 * 1024) {
          return CloudLLMService.fail(t('音频文件超过 25MB，暂不支持转写'), 0, started);
        }
        const buf: ArrayBuffer = new ArrayBuffer(stat.size);
        const bytesRead: number = await fileIo.read(file.fd, buf);
        if (bytesRead <= 0) {
          return CloudLLMService.fail(t('读取音频文件失败：') + t('文件为空或读取失败'), 0, started);
        }
        const fileBytes: Uint8Array = new Uint8Array(buf, 0, Math.min(bytesRead, stat.size));
        const fileName: string = CloudLLMService.sanitizeHeaderValue(
          filePath.substring(filePath.lastIndexOf('/') + 1));
        const enc: util.TextEncoder = new util.TextEncoder();
        const head: string = '--' + boundary + '\r\n' +
          'Content-Disposition: form-data; name="file"; filename="' + fileName + '"\r\n' +
          'Content-Type: application/octet-stream\r\n\r\n';
        const mid: string = '\r\n--' + boundary + '\r\n' +
          'Content-Disposition: form-data; name="model"\r\n\r\n' +
          CloudLLMService.sanitizeHeaderValue(config.model);
        const tail: string = '\r\n--' + boundary + '--\r\n';
        const headBytes: Uint8Array = enc.encodeInto(head);
        const midBytes: Uint8Array = enc.encodeInto(mid);
        const tailBytes: Uint8Array = enc.encodeInto(tail);
        const total: number = headBytes.length + fileBytes.length + midBytes.length + tailBytes.length;
        body = new Uint8Array(total);
        body.set(headBytes, 0);
        body.set(fileBytes, headBytes.length);
        body.set(midBytes, headBytes.length + fileBytes.length);
        body.set(tailBytes, headBytes.length + fileBytes.length + midBytes.length);
      } finally {
        await fileIo.close(file);
      }
    } catch (error) {
      const e: BusinessError = error as BusinessError;
      return CloudLLMService.fail(t("读取音频文件失败：") + e.message, 0, started);
    }

    // 文件读取成功后再登记请求，避免早期 return 造成 activeRequests 泄漏
    const entry: ActiveRequest = { request: undefined, cancelled: false };
    CloudLLMService.registerRequest(cancelKey, entry);
    const endpoint: string = CloudLLMService.buildAudioEndpoint(config.baseUrl);
    const request: http.HttpRequest = http.createHttp();
    entry.request = request;
    try {
      if (entry.cancelled || CloudLLMService.isCancelled(cancelKey)) {
        return CloudLLMService.failCancelled(started);
      }
      const options: http.HttpRequestOptions = {
        method: http.RequestMethod.POST,
        header: {
          'Content-Type': 'multipart/form-data; boundary=' + boundary,
          'Authorization': 'Bearer ' + config.apiKey
        },
        extraData: body.buffer,
        connectTimeout: 15000,
        readTimeout: 120000
      };
      const response: http.HttpResponse = await request.request(endpoint, options);
      if (entry.cancelled || CloudLLMService.isCancelled(cancelKey)) {
        return CloudLLMService.failCancelled(started);
      }
      const code: number = response.responseCode;
      const raw: string = CloudLLMService.rawResponseText(response.result);
      if (code !== 200) {
        return CloudLLMService.fail(CloudLLMService.explainHttp(code, raw), code, started);
      }
      let parsed: AudioTranscriptionBody;
      try {
        parsed = JSON.parse(raw) as AudioTranscriptionBody;
      } catch (parseError) {
        return CloudLLMService.fail(t('服务端返回内容格式异常（非合法 JSON）'), code, started);
      }
      if (parsed === null || typeof parsed !== 'object' || Array.isArray(parsed)) {
        return CloudLLMService.fail(t('服务端返回内容格式异常（非合法 JSON）'), code, started);
      }
      const text: string = parsed.text !== undefined && parsed.text !== null ? parsed.text : '';
      if (text.trim().length === 0) {
        return CloudLLMService.fail(t('服务端未返回转写文本（可能该服务商不支持音频转写接口）'), code, started);
      }
      return {
        ok: true,
        content: text,
        toolCalls: [],
        error: '',
        statusCode: code,
        latencyMs: Date.now() - started
      };
    } catch (error) {
      if (entry.cancelled || CloudLLMService.isCancelled(cancelKey)) {
        return CloudLLMService.failCancelled(started);
      }
      const err: BusinessError = error as BusinessError;
      return CloudLLMService.fail(CloudLLMService.explainException(err), 0, started);
    } finally {
      try {
        request.destroy();
      } catch (destroyError) {
        // 销毁失败忽略
      }
      entry.request = undefined;
      CloudLLMService.unregisterRequest(cancelKey, entry);
    }
  }

  // ===== 音视频转写能力探测 =====
  // 运行期缓存：按「服务地址 + 模型 + Key 摘要」记录探测结果，配置变更后 key 变化自然失效
  private static audioCapCache: Map<string, AudioCapability> = new Map();

  private static hashKey(key: string): string {
    let hash: number = 5381;
    for (let i = 0; i < key.length; i++) {
      hash = ((hash * 33) ^ key.charCodeAt(i)) >>> 0;
    }
    return hash.toString(16);
  }

  private static audioCapKey(config: LLMConfig): string {
    return config.baseUrl + '|' + config.model + '|' + CloudLLMService.hashKey(config.apiKey);
  }

  // 探测所接大模型服务是否提供 /audio/transcriptions 接口。
  // 做法：发送一个「不带文件」的最小 multipart 请求，按 HTTP 语义区分：
  //  - 200 / 400 / 415 / 422：路由存在（只是缺少文件被拒）→ 支持；
  //  - 404 / 405 / 501：路由不存在 → 不支持；
  //  - 401 / 403：鉴权失败，单独返回；
  //  - 其他状态或网络异常 → unknown，由调用方按真实请求结果再判定。
  static async probeAudioSupport(config: LLMConfig, cancelKey: string = ''): Promise<AudioCapability> {
    if (!config.enabled) {
      return { status: 'unconfigured', detail: t('云端大模型已关闭，无法转写内容'), statusCode: 0 };
    }
    if (!CloudLLMService.isHttpsBaseUrl(config.baseUrl)) {
      return { status: 'unconfigured', detail: CloudLLMService.httpsRequiredMsg(), statusCode: 0 };
    }
    if (!LLMConfigService.ready(config)) {
      return { status: 'unconfigured', detail: t("云端配置不完整，无法转写内容"), statusCode: 0 };
    }
    const key: string = CloudLLMService.audioCapKey(config);
    const cached: AudioCapability | undefined = CloudLLMService.audioCapCache.get(key);
    if (cached !== undefined) {
      return cached;
    }
    const boundary: string = '----FlowNoteProbe' + Date.now().toString();
    const enc: util.TextEncoder = new util.TextEncoder();
    const bodyText: string = '--' + boundary + '\r\n' +
      'Content-Disposition: form-data; name="model"\r\n\r\n' +
      CloudLLMService.sanitizeHeaderValue(config.model) + '\r\n' +
      '--' + boundary + '--\r\n';
    const body: Uint8Array = enc.encodeInto(bodyText);
    const endpoint: string = CloudLLMService.buildAudioEndpoint(config.baseUrl);
    const request: http.HttpRequest = http.createHttp();
    const entry: ActiveRequest = { request: request, cancelled: false };
    CloudLLMService.registerRequest(cancelKey, entry);
    let cap: AudioCapability = { status: 'unknown', detail: t("无法判断服务是否支持转写"), statusCode: 0 };
    try {
      if (entry.cancelled || CloudLLMService.isCancelled(cancelKey)) {
        return { status: 'unknown', detail: t("能力探测已取消"), statusCode: 0 };
      }
      const options: http.HttpRequestOptions = {
        method: http.RequestMethod.POST,
        header: {
          'Content-Type': 'multipart/form-data; boundary=' + boundary,
          'Authorization': 'Bearer ' + config.apiKey
        },
        extraData: body.buffer,
        connectTimeout: 8000,
        readTimeout: 15000
      };
      const response: http.HttpResponse = await request.request(endpoint, options);
      if (entry.cancelled || CloudLLMService.isCancelled(cancelKey)) {
        return { status: 'unknown', detail: t("能力探测已取消"), statusCode: 0 };
      }
      const code: number = response.responseCode;
      if (code === 200 || code === 400 || code === 415 || code === 422) {
        cap = { status: 'supported', detail: t("服务提供音频转写接口"), statusCode: code };
      } else if (code === 404 || code === 405 || code === 501) {
        cap = { status: 'unsupported', detail: t("服务未提供音频转写接口（") + code.toString() + '）', statusCode: code };
      } else if (code === 401 || code === 403) {
        cap = { status: 'auth_error', detail: t("API Key 无效或权限不足（") + code.toString() + '）', statusCode: code };
      } else {
        cap = { status: 'unknown', detail: t("能力探测返回 ") + code.toString(), statusCode: code };
      }
    } catch (error) {
      if (entry.cancelled || CloudLLMService.isCancelled(cancelKey)) {
        return { status: 'unknown', detail: t("能力探测已取消"), statusCode: 0 };
      }
      const e: BusinessError = error as BusinessError;
      const msg: string = e.message !== undefined ? e.message : t("未知错误");
      cap = { status: 'unknown', detail: t("能力探测网络异常：") + msg, statusCode: 0 };
    } finally {
      try {
        request.destroy();
      } catch (destroyError) {
        // 销毁失败忽略
      }
      entry.request = undefined;
      CloudLLMService.unregisterRequest(cancelKey, entry);
    }
    if (cap.status === 'supported' || cap.status === 'unsupported' || cap.status === 'auth_error') {
      CloudLLMService.audioCapCache.set(key, cap);
    }
    return cap;
  }

  // 真实请求返回「接口不存在」类状态码后，把该配置记为不支持，界面据此暂时关闭入口
  static markAudioUnsupported(config: LLMConfig, detail: string = t("当前接入的大模型不支持音频转写接口")): void {
    CloudLLMService.audioCapCache.set(CloudLLMService.audioCapKey(config),
      { status: 'unsupported', detail: detail, statusCode: 404 });
  }

  private static fail(message: string, code: number, started: number): LLMResult {
    return {
      ok: false,
      content: '',
      toolCalls: [],
      error: message,
      statusCode: code,
      latencyMs: Date.now() - started
    };
  }

  private static explainHttp(code: number, raw: string): string {
    if (code === 401 || code === 403) {
      return t("API Key 无效或权限不足（") + code.toString() + '）';
    }
    if (code === 404) {
      return t("接口地址不正确，请检查服务地址（404）");
    }
    if (code === 400) {
      // 不预判原因，保留服务端原始报错，便于编排器区分「不支持 tools」与参数/上下文错误
      const detail: string = raw.length > 0 ? raw.substring(0, 200) : t("服务端未返回详细原因");
      return t("请求被拒绝（400）：") + detail;
    }
    if (code === 429) {
      return t("服务器限流/繁忙（429），请稍后重试");
    }
    if (code === 502 || code === 503) {
      return t("服务器繁忙（") + code.toString() + t("），请稍后重试");
    }
    if (code >= 500) {
      return t("服务商暂时不可用（") + code.toString() + '）';
    }
    return t("请求失败（") + code.toString() + '）：' + raw.substring(0, 120);
  }

  private static explainException(err: BusinessError): string {
    const code: number = err.code;
    if (code === 6 || code === 7 || code === 28) {
      return t("网络不可用或请求超时，请检查网络与服务地址");
    }
    const message: string = err.message !== undefined ? err.message : t("未知错误");
    return t("网络请求异常：") + message;
  }
}
