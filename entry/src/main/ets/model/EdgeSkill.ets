// EdgeSkill.ets
// 端侧能力「技能化」的类型定义与注册表。
//
// 【概念校准 · 重要】
// HarmonyOS 并不存在「给端侧模型挂载 skill」的系统机制。工程上的正确抽象是
// Tool / Skill Registry：把已有的端侧 AI 能力（OCR / ASR / TTS / 分词实体）
// 登记为带名称、描述、参数 schema 的技能，映射为 OpenAI tools 协议；
// 由云端大模型决定是否调用，App 在本地执行，再把结果作为 tool message 回传。
// 即「云端决策 → 端侧执行 → 结果回传」两阶段编排。
//
// 【数据诚实】技能执行结果标注 engine（端侧 Kit 名称），不与云端生成内容混淆。
// 【降级】模型不支持 function calling 时，编排器退回纯文本回答，不假装调用过技能。

import { AICapabilityService, TtsReader } from './AICapabilityService';
import { NlpService, NlpAnalysis } from './NlpService';
import { StudySession, NoteSource, VerifyState } from './DataModels';
import { LLMToolSpec, LLMToolProperty, LLMToolParameters, LLMToolFunction } from './CloudLLMService';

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
  sideEffect?: boolean;   // 有副作用（如设备朗读）的技能，执行前可经调用方校验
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
  degraded: boolean;   // 是否因模型不支持 tools 而降级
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
        sideEffect: true,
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
    } catch (error) {
      args = {};
    }

    // 执行前可控校验：必填参数缺失直接失败，避免无效调用端侧能力
    for (const p of spec.params) {
      if (p.required) {
        const value: string | undefined = args[p.name];
        if (value === undefined || value.trim().length === 0) {
          return SkillExecutor.fail(call, spec, '缺少必填参数：' + p.name);
        }
      }
    }

    if (call.name === 'edge_ocr') {
      return await SkillExecutor.runOcr(call, spec, args, ctx);
    }
    if (call.name === 'edge_nlp_terms') {
      return await SkillExecutor.runNlp(call, spec, args);
    }
    if (call.name === 'edge_read_aloud') {
      return await SkillExecutor.runTts(call, spec, args);
    }
    return SkillExecutor.runNoteStats(call, spec, ctx);
  }

  private static async runOcr(call: SkillCall, spec: EdgeSkillSpec,
                             args: Record<string, string>,
                             ctx: SkillContext): Promise<SkillResult> {
    const uri: string = args['uri'] !== undefined ? args['uri'] : '';
    if (uri.length === 0) {
      return SkillExecutor.fail(call, spec, '缺少 uri 参数');
    }
    // 仅允许识别本机会话笔记中已存在的图片，防止模型诱导读取任意本地文件
    let allowed: boolean = false;
    for (const s of ctx.sessions) {
      for (const n of s.notes) {
        if (n.mediaUri.length > 0 && n.mediaUri === uri) {
          allowed = true;
          break;
        }
      }
      if (allowed) {
        break;
      }
    }
    if (!allowed) {
      return SkillExecutor.fail(call, spec, '仅支持识别本机笔记中已有的图片');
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

  private static async runNlp(call: SkillCall, spec: EdgeSkillSpec,
                             args: Record<string, string>): Promise<SkillResult> {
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

  private static async runTts(call: SkillCall, spec: EdgeSkillSpec,
                             args: Record<string, string>): Promise<SkillResult> {
    const text: string = args['text'] !== undefined ? args['text'] : '';
    if (text.length === 0) {
      return SkillExecutor.fail(call, spec, '缺少 text 参数');
    }
    if (text.length > 2000) {
      return SkillExecutor.fail(call, spec, '朗读文本过长（最多 2000 字）');
    }
    const reader: TtsReader = new TtsReader();
    const ok: boolean = await reader.speakAll(text);
    await reader.shutdown();
    return {
      callId: call.id,
      name: call.name,
      ok: true,
      content: ok ? '已在设备端完成朗读该文本' : '端侧朗读未完成（设备不支持或被打断）',
      note: spec.engine
    };
  }

  private static runNoteStats(call: SkillCall, spec: EdgeSkillSpec,
                              ctx: SkillContext): SkillResult {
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
                          NoteSource.PHOTO, NoteSource.RECORDING, NoteSource.DOCUMENT,
                          NoteSource.MEDIA, NoteSource.TRANSLATION, NoteSource.MANUAL]) {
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
    if (source === NoteSource.DOCUMENT) {
      return '文档解析';
    }
    if (source === NoteSource.MEDIA) {
      return '音视频';
    }
    if (source === NoteSource.TRANSLATION) {
      return '翻译';
    }
    if (source === NoteSource.MANUAL) {
      return '手动存疑';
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
