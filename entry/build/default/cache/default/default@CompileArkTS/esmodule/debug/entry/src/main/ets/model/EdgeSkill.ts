import { AICapabilityService, TtsReader } from "@bundle:com.flownote.learning/entry/ets/model/AICapabilityService";
import { NlpService } from "@bundle:com.flownote.learning/entry/ets/model/NlpService";
import type { NlpAnalysis } from "@bundle:com.flownote.learning/entry/ets/model/NlpService";
import { NoteSource, VerifyState } from "@bundle:com.flownote.learning/entry/ets/model/DataModels";
import type { StudySession } from "@bundle:com.flownote.learning/entry/ets/model/DataModels";
import type { LLMToolSpec, LLMToolProperty, LLMToolParameters, LLMToolFunction } from './CloudLLMService';
// 单个参数描述
export interface SkillParamSpec {
    name: string;
    type: string;
    description: string;
    required: boolean;
}
// 技能描述（供界面列出、供云端模型阅读）
export interface EdgeSkillSpec {
    name: string;
    title: string;
    description: string;
    engine: string;
    params: SkillParamSpec[];
}
// 云端模型返回的一次工具调用
export interface SkillCall {
    id: string;
    name: string;
    arguments: string;
}
// 本地执行结果
export interface SkillResult {
    callId: string;
    name: string;
    ok: boolean;
    content: string;
    note: string;
}
// 执行上下文：当前会话数据（只读，端侧统计类技能需要）
export interface SkillContext {
    sessions: StudySession[];
    activeId: string;
}
// 编排结果
export interface SkillRunResult {
    ok: boolean;
    answer: string;
    calledSkills: string[];
    skillNotes: string[];
    degraded: boolean; // 是否因模型不支持 tools 而降级
    error: string;
}
export class EdgeSkillRegistry {
    // 已登记的端侧技能。全部复用工程既有实现，不引入新模型。
    static specs(): EdgeSkillSpec[] {
        return [
            {
                name: 'edge_ocr',
                title: '端侧文字识别（OCR）',
                description: '识别设备本地图片中的文字（板书、讲义、试卷照片）。参数 uri 为图片本地 URI。识别在设备端离线完成，图片不上传云端。',
                engine: 'Core Vision Kit · textRecognition（端侧离线）',
                params: [
                    { name: 'uri', type: 'string', description: '待识别图片的本地 URI，例如 file://...', required: true }
                ]
            },
            {
                name: 'edge_nlp_terms',
                title: '端侧分词与实体抽取',
                description: '对一段中文文本做端侧分词与实体抽取，返回术语、实体标签、词数。用于提取笔记知识点与关键词。',
                engine: 'Natural Language Kit · textProcessing（端侧离线）',
                params: [
                    { name: 'text', type: 'string', description: '待分析的中文文本', required: true }
                ]
            },
            {
                name: 'edge_read_aloud',
                title: '端侧语音朗读（TTS）',
                description: '把一段文本用设备端语音引擎朗读出来，适合听觉型学习者。返回是否成功，不产生文本。',
                engine: 'Core Speech Kit · textToSpeech（端侧离线）',
                params: [
                    { name: 'text', type: 'string', description: '要朗读的文本', required: true }
                ]
            },
            {
                name: 'edge_note_stats',
                title: '本机笔记统计',
                description: '统计本机当前学习会话的笔记数、来源分布、待确认条数、术语频次。纯端侧数值统计，不含任何语义生成，用于了解用户已有记录。',
                engine: '本机规则统计（无模型）',
                params: []
            }
        ];
    }
    // 转成 OpenAI tools schema
    static tools(): LLMToolSpec[] {
        const result: LLMToolSpec[] = [];
        for (const spec of EdgeSkillRegistry.specs()) {
            const properties: Record<string, LLMToolProperty> = {};
            const required: string[] = [];
            for (const p of spec.params) {
                const prop: LLMToolProperty = { type: p.type, description: p.description };
                properties[p.name] = prop;
                if (p.required) {
                    required.push(p.name);
                }
            }
            const parameters: LLMToolParameters = {
                type: 'object',
                properties: properties,
                required: required
            };
            const fn: LLMToolFunction = {
                name: spec.name,
                description: spec.description + '【端侧执行 · ' + spec.engine + '】',
                parameters: parameters
            };
            result.push({ type: 'function', function: fn });
        }
        return result;
    }
    // 给系统提示词用的技能清单（不依赖工具调用能力也能读懂）
    static describe(): string {
        let text: string = '以下是可由你决定调用的端侧技能（实际推理在用户设备本地执行，不上传原始素材）：\n';
        for (const spec of EdgeSkillRegistry.specs()) {
            text = text + '- ' + spec.name + '：' + spec.description + '\n';
        }
        text = text + '若当前模型不支持工具调用，请直接基于对话内容回答，不要虚构技能执行结果。';
        return text;
    }
    static find(name: string): EdgeSkillSpec | null {
        for (const spec of EdgeSkillRegistry.specs()) {
            if (spec.name === name) {
                return spec;
            }
        }
        return null;
    }
}
// 技能执行器：把云端的调用请求映射到本地既有服务
export class SkillExecutor {
    static async execute(call: SkillCall, ctx: SkillContext): Promise<SkillResult> {
        const spec: EdgeSkillSpec | null = EdgeSkillRegistry.find(call.name);
        if (spec === null) {
            return {
                callId: call.id,
                name: call.name,
                ok: false,
                content: '未知技能：' + call.name,
                note: '未执行'
            };
        }
        let args: Record<string, string> = {};
        try {
            const parsed: Record<string, string> = JSON.parse(call.arguments) as Record<string, string>;
            args = parsed;
        }
        catch (error) {
            args = {};
        }
        if (call.name === 'edge_ocr') {
            return await SkillExecutor.runOcr(call, spec, args);
        }
        if (call.name === 'edge_nlp_terms') {
            return await SkillExecutor.runNlp(call, spec, args);
        }
        if (call.name === 'edge_read_aloud') {
            return await SkillExecutor.runTts(call, spec, args);
        }
        return SkillExecutor.runNoteStats(call, spec, ctx);
    }
    private static async runOcr(call: SkillCall, spec: EdgeSkillSpec, args: Record<string, string>): Promise<SkillResult> {
        const uri: string = args['uri'] !== undefined ? args['uri'] : '';
        if (uri.length === 0) {
            return SkillExecutor.fail(call, spec, '缺少 uri 参数');
        }
        const result = await AICapabilityService.recognizeImage(uri);
        if (!result.success) {
            return SkillExecutor.fail(call, spec, result.message);
        }
        return {
            callId: call.id,
            name: call.name,
            ok: true,
            content: result.text.length > 0 ? result.text : '（图片中未识别到文字）',
            note: spec.engine
        };
    }
    private static async runNlp(call: SkillCall, spec: EdgeSkillSpec, args: Record<string, string>): Promise<SkillResult> {
        const text: string = args['text'] !== undefined ? args['text'] : '';
        if (text.length === 0) {
            return SkillExecutor.fail(call, spec, '缺少 text 参数');
        }
        const analysis: NlpAnalysis = await NlpService.analyze(text);
        if (!analysis.ok) {
            return SkillExecutor.fail(call, spec, analysis.reason);
        }
        const content: string = '端侧分词 ' + analysis.wordCount.toString() + ' 词；' +
            '术语：' + analysis.terms.join('、') + '；' +
            '实体标签：' + analysis.tags.join('、') + '；' +
            '说明：' + analysis.reason;
        return {
            callId: call.id,
            name: call.name,
            ok: true,
            content: content,
            note: spec.engine
        };
    }
    private static async runTts(call: SkillCall, spec: EdgeSkillSpec, args: Record<string, string>): Promise<SkillResult> {
        const text: string = args['text'] !== undefined ? args['text'] : '';
        if (text.length === 0) {
            return SkillExecutor.fail(call, spec, '缺少 text 参数');
        }
        const reader: TtsReader = new TtsReader();
        const ok: boolean = await reader.speak(text);
        await reader.shutdown();
        return {
            callId: call.id,
            name: call.name,
            ok: true,
            content: ok ? '已在设备端开始朗读该文本' : '当前设备不支持端侧朗读',
            note: spec.engine
        };
    }
    private static runNoteStats(call: SkillCall, spec: EdgeSkillSpec, ctx: SkillContext): SkillResult {
        let session: StudySession | null = null;
        for (const s of ctx.sessions) {
            if (s.id === ctx.activeId) {
                session = s;
                break;
            }
        }
        if (session === null && ctx.sessions.length > 0) {
            session = ctx.sessions[0];
        }
        if (session === null) {
            return SkillExecutor.fail(call, spec, '本机暂无学习会话');
        }
        const counts: Record<string, number> = {};
        let doubt: number = 0;
        let tags: number = 0;
        for (const note of session.notes) {
            const key: string = note.sourceLabel();
            counts[key] = (counts[key] !== undefined ? counts[key] : 0) + 1;
            if (note.verify === VerifyState.DOUBT || note.verify === VerifyState.UNCHECKED) {
                doubt++;
            }
            tags += note.tagList().length;
        }
        const parts: string[] = [];
        for (const source of [NoteSource.AUDIO, NoteSource.OCR, NoteSource.HANDWRITING,
            NoteSource.PHOTO, NoteSource.RECORDING]) {
            const label: string = SkillExecutor.sourceLabel(source);
            if (counts[label] !== undefined) {
                parts.push(label + ' ' + counts[label].toString() + ' 条');
            }
        }
        const content: string = '会话「' + session.title + '」（课程：' + session.course + '）：' +
            session.notes.length.toString() + ' 条笔记；来源分布 ' +
            (parts.length > 0 ? parts.join('、') : '无') + '；待确认/未核对 ' +
            doubt.toString() + ' 条；术语标签 ' + tags.toString() + ' 个。';
        return {
            callId: call.id,
            name: call.name,
            ok: true,
            content: content,
            note: spec.engine
        };
    }
    private static sourceLabel(source: NoteSource): string {
        if (source === NoteSource.AUDIO) {
            return '语音转写';
        }
        if (source === NoteSource.OCR) {
            return '板书识别';
        }
        if (source === NoteSource.PHOTO) {
            return '现场拍照';
        }
        if (source === NoteSource.RECORDING) {
            return '现场录音';
        }
        return '手写笔记';
    }
    private static fail(call: SkillCall, spec: EdgeSkillSpec, reason: string): SkillResult {
        return {
            callId: call.id,
            name: call.name,
            ok: false,
            content: reason,
            note: spec.engine + ' · 执行失败'
        };
    }
}
