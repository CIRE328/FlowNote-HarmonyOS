// SkillOrchestrator.ets
// 两阶段编排：云端大模型决策调用哪些端侧技能 → App 本地执行 → 结果作为 tool message 回传 → 云端生成最终回答。
//
// 【为什么不把 OCR 结果直接发云端】
//   图片、原始录音等素材不出设备；只有端侧模型的输出文本（或统计结果）进入对话。
//   这既保护隐私，也让「AI 贡献清晰」：界面可逐条列出本次调用了哪些端侧技能。
//
// 【降级】
//   - 服务端不支持 tools（HTTP 400）→ 去掉 tools 重试一次，标记 degraded=true；
//   - 云端关闭 / 网络失败 → 返回 ok=false 与可读错误，不生成任何假内容；
//   - 模型不返回 tool_calls → 直接使用首轮文本，技能列表为空。
// 【轮次上限】最多 3 轮工具调用，避免模型反复调用造成成本与延迟失控。

import { CloudLLMService, LLMMessage, LLMToolCall, LLMResult } from './CloudLLMService';
import { LLMConfig, LLMConfigService } from './LLMConfigService';
import { EdgeSkillRegistry, SkillExecutor, SkillContext, SkillRunResult, SkillCall } from './EdgeSkill';
import { t } from './I18nService';

const MAX_TOOL_ROUNDS: number = 3;
// 仅当 400 报错与 tool/function 能力不支持相关时才自动降级重试
const TOOL_UNSUPPORTED_HINTS: string[] = [
  'tool', 'function', 'function_call', 'tool_choice', 'tool_calls', '工具', '函数'
];

export interface SkillRunOptions {
  onProgress?: (stage: string) => void;
  // 有副作用技能执行前的可控校验：返回 false 时跳过执行并如实回传；支持异步确认对话框
  confirmSideEffect?: (skillName: string, title: string) => boolean | Promise<boolean>;
  // 取消键：传入后可通过 CloudLLMService.cancel(key) 立即中断本轮编排
  cancelKey?: string;
}

export class SkillOrchestrator {

  // 判断 400 错误是否与 tools/function 不支持相关
  static isToolUnsupportedError(error: string): boolean {
    const lower: string = error.toLowerCase();
    for (const hint of TOOL_UNSUPPORTED_HINTS) {
      if (lower.indexOf(hint) >= 0) {
        return true;
      }
    }
    return false;
  }

  // systemPrompt：业务层（如 PromptBuilder）组织好的系统提示词，可含用户画像
  // userText：用户本轮输入
  // ctx：端侧执行上下文（当前会话数据）
  // options：可选阶段进度回调与副作用技能执行前校验
  static async run(systemPrompt: string, userText: string, config: LLMConfig,
                   ctx: SkillContext, options?: SkillRunOptions): Promise<SkillRunResult> {
    if (!config.enabled) {
      return SkillOrchestrator.failed(t('云端大模型已关闭，可在「大模型」设置中开启'), true);
    }
    if (!LLMConfigService.isFeatureEnabled(config, 'profileQA')) {
      const reason: string = !LLMConfigService.ready(config)
        ? t('云端配置不完整，请在「大模型」设置中补全')
        : t('画像问答与技能编排已在「详细功能设置」中关闭');
      return SkillOrchestrator.failed(reason, true);
    }

    const progress = (stage: string): void => {
      if (options !== undefined && options.onProgress !== undefined) {
        options.onProgress(stage);
      }
    };

    const tools = EdgeSkillRegistry.tools();
    // 正常传入 tools 参数时不再重复拼接技能清单（tools schema 已包含描述），节省 Token
    let systemWithSkills: boolean = false;
    const messages: LLMMessage[] = [
      { role: 'system', content: systemPrompt },
      { role: 'user', content: userText }
    ];
    const withSkills = (): void => {
      if (!systemWithSkills) {
        messages[0] = { role: 'system', content: systemPrompt + '\n\n' + EdgeSkillRegistry.describe() };
        systemWithSkills = true;
      }
    };
    const calledSkills: string[] = [];
    const skillNotes: string[] = [];
    let degraded: boolean = false;

    const cancelKey: string = (options !== undefined && options.cancelKey !== undefined)
      ? options.cancelKey : '';
    for (let round = 0; round <= MAX_TOOL_ROUNDS; round++) {
      if (cancelKey.length > 0 && CloudLLMService.isCancelled(cancelKey)) {
        return SkillOrchestrator.failed(t('请求已取消'), degraded);
      }
      const isLast: boolean = round === MAX_TOOL_ROUNDS;
      if (isLast) {
        // 最后一轮不再传 tools，保留技能清单供模型理解已执行技能
        withSkills();
      }
      progress(t('正在请求云端决策（第 {0} 轮）…', (round + 1).toString()));
      let result: LLMResult = await CloudLLMService.chat(
        messages, config, false, isLast ? [] : tools, cancelKey
      );

      // 服务端不支持 tools：仅在 400 且报错与 tool/function 相关时去掉工具声明重试一次
      if (!result.ok && result.statusCode === 400 && round === 0 &&
        SkillOrchestrator.isToolUnsupportedError(result.error)) {
        degraded = true;
        withSkills();
        progress(t('模型不支持工具调用，正在降级为纯文本回答…'));
        result = await CloudLLMService.chat(messages, config, false, [], cancelKey);
      }
      if (!result.ok) {
        return SkillOrchestrator.failed(result.error, degraded);
      }

      // 没有工具调用（或已达轮次上限）→ 本轮文本即最终回答
      if (result.toolCalls.length === 0 || isLast) {
        let answer: string = result.content;
        // 边界保护：模型只返回工具调用、未给出文字总结时，不显示空白回答
        if (answer.length === 0 && calledSkills.length > 0) {
          answer = t('云端在工具调用轮次内未返回文字总结。本次已在设备端执行技能：{0}。可关闭「端侧技能辅助」后重试。',
            calledSkills.join(t('、')));
        }
        return {
          ok: true,
          answer: answer,
          calledSkills: calledSkills,
          skillNotes: skillNotes,
          degraded: degraded,
          error: ''
        };
      }

      // 把 assistant 的 tool_calls 声明追加进消息（OpenAI 协议要求）
      const assistant: LLMMessage = {
        role: 'assistant',
        content: result.content,
        tool_calls: result.toolCalls
      };
      messages.push(assistant);

      // 逐个在端侧执行，并把结果作为 tool message 回传
      for (const toolCall of result.toolCalls) {
        const call: SkillCall = SkillOrchestrator.toCall(toolCall);
        const spec = EdgeSkillRegistry.find(call.name);
        const title: string = spec !== null ? spec.title : call.name;
        // 有副作用的技能（如设备朗读）必须经调用方确认；未提供确认回调时默认拒绝
        if (spec !== null && spec.sideEffect === true) {
          let allowed: boolean = false;
          if (options !== undefined && options.confirmSideEffect !== undefined) {
            allowed = await options.confirmSideEffect(call.name, title);
          }
          if (!allowed) {
            skillNotes.push(t('用户未允许执行「{0}」', title));
            const denied: LLMMessage = {
              role: 'tool',
              content: t('用户已拒绝或未确认执行该有副作用的端侧技能：{0}，请勿假设已执行。', call.name),
              tool_call_id: call.id,
              name: call.name
            };
            messages.push(denied);
            continue;
          }
        }
        progress(t('正在调用{0}…', title));
        let execContent: string = '';
        let execNote: string = '';
        try {
          const exec = await SkillExecutor.execute(call, ctx);
          execContent = exec.content;
          execNote = exec.note;
        } catch (error) {
          // 单个技能异常不应中断整轮编排，按失败结果回传并继续执行其余技能
          execContent = t('端侧技能执行异常：{0}', call.name);
          execNote = t('执行异常');
          console.warn('[FlowNote] skill execute failed: ' + call.name);
        }
        calledSkills.push(call.name);
        skillNotes.push(execNote);
        const toolMessage: LLMMessage = {
          role: 'tool',
          content: execContent,
          tool_call_id: call.id,
          name: call.name
        };
        messages.push(toolMessage);
      }
      // 继续下一轮，让云端基于端侧结果生成回答
    }

    return SkillOrchestrator.failed(t('工具调用轮次超限，已停止'), degraded);
  }

  private static toCall(toolCall: LLMToolCall): SkillCall {
    const name: string = toolCall.function !== undefined
      ? toolCall.function.name : '';
    const args: string = toolCall.function !== undefined
      ? toolCall.function.arguments : '{}';
    return {
      id: toolCall.id !== undefined ? toolCall.id : '',
      name: name,
      arguments: args.length > 0 ? args : '{}'
    };
  }

  private static failed(error: string, degraded: boolean): SkillRunResult {
    return {
      ok: false,
      answer: '',
      calledSkills: [],
      skillNotes: [],
      degraded: degraded,
      error: error
    };
  }
}
