import http from "@ohos:net.http";
import type { BusinessError } from "@ohos:base";
import fileIo from "@ohos:file.fs";
import util from "@ohos:util";
import { LLMConfigService } from "@bundle:com.flownote.learning/entry/ets/model/LLMConfigService";
import type { LLMConfig } from "@bundle:com.flownote.learning/entry/ets/model/LLMConfigService";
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
    role: string; // system / user / assistant / tool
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
interface ChatRequest {
    model: string;
    messages: LLMMessage[];
    temperature: number;
    max_tokens: number;
    stream: boolean;
    response_format?: Record<string, string>;
    tools?: LLMToolSpec[];
}
export class CloudLLMService {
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
    // 主调用。
    // jsonMode=true 时请求 JSON 结构化输出（疑难点建议）；tools 非空时声明可调用的端侧技能。
    // 保持向后兼容：既有 chat(messages, config) / chat(messages, config, true) 调用不受影响。
    static async chat(messages: LLMMessage[], config: LLMConfig, jsonMode: boolean = false, tools: LLMToolSpec[] = []): Promise<LLMResult> {
        const started: number = Date.now();
        if (!config.enabled) {
            return CloudLLMService.fail('云端大模型已关闭，可在「大模型」设置中开启', 0, started);
        }
        if (!LLMConfigService.ready(config)) {
            return CloudLLMService.fail('配置不完整：请填写服务地址、API Key 与模型名', 0, started);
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
        const request: http.HttpRequest = http.createHttp();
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
            const code: number = response.responseCode;
            let raw: string = '';
            if (typeof response.result === 'string') {
                raw = response.result;
            }
            else {
                raw = JSON.stringify(response.result);
            }
            if (code !== 200) {
                return CloudLLMService.fail(CloudLLMService.explainHttp(code, raw), code, started);
            }
            const parsed: ChatResponseBody = JSON.parse(raw) as ChatResponseBody;
            if (parsed.error !== undefined && parsed.error !== null) {
                const message: string = parsed.error.message !== undefined
                    ? parsed.error.message : '服务端返回错误';
                return CloudLLMService.fail(message, code, started);
            }
            if (parsed.choices === undefined || parsed.choices.length === 0) {
                return CloudLLMService.fail('服务端未返回内容', code, started);
            }
            const choice: ResponseChoice = parsed.choices[0];
            const message: ResponseMessage | undefined = choice.message;
            const content: string = (message !== undefined && message.content !== undefined)
                ? message.content : '';
            const toolCalls: LLMToolCall[] = (message !== undefined && message.tool_calls !== undefined)
                ? message.tool_calls : [];
            // 内容为空但返回了工具调用，属于合法响应，不算失败
            if (content.length === 0 && toolCalls.length === 0) {
                return CloudLLMService.fail('返回内容为空', code, started);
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
        catch (error) {
            const err: BusinessError = error as BusinessError;
            return CloudLLMService.fail(CloudLLMService.explainException(err), 0, started);
        }
        finally {
            request.destroy();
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
    static async translate(text: string, targetLang: string, config: LLMConfig): Promise<LLMResult> {
        const messages: LLMMessage[] = [
            { role: 'system', content: '你是翻译助手，只输出译文本身，不要加解释、注释、原文或引号。' },
            { role: 'user', content: '请把下面这段内容翻译成' + targetLang + '：\n\n' + text }
        ];
        return await CloudLLMService.chat(messages, config);
    }
    // 音频转写：OpenAI 兼容 /audio/transcriptions（multipart/form-data）。
    // 数据诚实：多数国产服务商（如 DeepSeek）不提供该接口，失败会如实返回错误，不填充假结果。
    static async transcribeAudio(filePath: string, config: LLMConfig): Promise<LLMResult> {
        const started: number = Date.now();
        if (!config.enabled) {
            return CloudLLMService.fail('云端大模型已关闭，可在「大模型」设置中开启', 0, started);
        }
        if (!LLMConfigService.ready(config)) {
            return CloudLLMService.fail('配置不完整：请填写服务地址、API Key 与模型名', 0, started);
        }
        const boundary: string = '----FlowNoteAudio' + Date.now().toString();
        let body: Uint8Array;
        try {
            const file: fileIo.File = fileIo.openSync(filePath, fileIo.OpenMode.READ_ONLY);
            try {
                const stat: fileIo.Stat = fileIo.statSync(file.fd);
                if (stat.size > 25 * 1024 * 1024) {
                    return CloudLLMService.fail('音频文件超过 25MB，暂不支持转写', 0, started);
                }
                const buf: ArrayBuffer = new ArrayBuffer(stat.size);
                fileIo.readSync(file.fd, buf);
                const fileBytes: Uint8Array = new Uint8Array(buf);
                const fileName: string = filePath.substring(filePath.lastIndexOf('/') + 1);
                const enc: util.TextEncoder = new util.TextEncoder();
                const head: string = '--' + boundary + '\r\n' +
                    'Content-Disposition: form-data; name="file"; filename="' + fileName + '"\r\n' +
                    'Content-Type: application/octet-stream\r\n\r\n';
                const mid: string = '\r\n--' + boundary + '\r\n' +
                    'Content-Disposition: form-data; name="model"\r\n\r\n' + config.model;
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
            }
            finally {
                fileIo.closeSync(file);
            }
        }
        catch (error) {
            const e: BusinessError = error as BusinessError;
            return CloudLLMService.fail('读取音频文件失败：' + e.message, 0, started);
        }
        const endpoint: string = CloudLLMService.buildAudioEndpoint(config.baseUrl);
        const request: http.HttpRequest = http.createHttp();
        try {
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
            const code: number = response.responseCode;
            let raw: string = '';
            if (typeof response.result === 'string') {
                raw = response.result;
            }
            else {
                raw = JSON.stringify(response.result);
            }
            if (code !== 200) {
                return CloudLLMService.fail(CloudLLMService.explainHttp(code, raw), code, started);
            }
            const parsed: AudioTranscriptionBody = JSON.parse(raw) as AudioTranscriptionBody;
            const text: string = parsed.text !== undefined ? parsed.text : '';
            if (text.trim().length === 0) {
                return CloudLLMService.fail('服务端未返回转写文本（可能该服务商不支持音频转写接口）', code, started);
            }
            return {
                ok: true,
                content: text,
                toolCalls: [],
                error: '',
                statusCode: code,
                latencyMs: Date.now() - started
            };
        }
        catch (error) {
            const err: BusinessError = error as BusinessError;
            return CloudLLMService.fail(CloudLLMService.explainException(err), 0, started);
        }
        finally {
            request.destroy();
        }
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
            return 'API Key 无效或权限不足（' + code.toString() + '）';
        }
        if (code === 404) {
            return '接口地址不正确，请检查服务地址（404）';
        }
        if (code === 400) {
            return '请求被拒绝（400）：可能是模型不支持 tools 或 response_format，' +
                '编排器会自动降级重试。' + raw.substring(0, 80);
        }
        if (code === 429) {
            return '调用频率或额度超限（429）';
        }
        if (code >= 500) {
            return '服务商暂时不可用（' + code.toString() + '）';
        }
        return '请求失败（' + code.toString() + '）：' + raw.substring(0, 120);
    }
    private static explainException(err: BusinessError): string {
        const code: number = err.code;
        if (code === 6 || code === 7 || code === 28) {
            return '网络不可用或请求超时，请检查网络与服务地址';
        }
        const message: string = err.message !== undefined ? err.message : '未知错误';
        return '网络请求异常：' + message;
    }
}
