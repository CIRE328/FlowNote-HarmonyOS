import { CloudLLMService } from "@bundle:com.flownote.learning/entry/ets/model/CloudLLMService";
import type { LLMMessage, LLMToolCall, LLMResult } from "@bundle:com.flownote.learning/entry/ets/model/CloudLLMService";
import type { LLMConfig } from './LLMConfigService';
import { EdgeSkillRegistry, SkillExecutor } from "@bundle:com.flownote.learning/entry/ets/model/EdgeSkill";
import type { SkillContext, SkillRunResult, SkillCall } from "@bundle:com.flownote.learning/entry/ets/model/EdgeSkill";
const MAX_TOOL_ROUNDS: number = 3;
export class SkillOrchestrator {
    // systemPrompt：业务层（如 PromptBuilder）组织好的系统提示词，可含用户画像
    // userText：用户本轮输入
    // ctx：端侧执行上下文（当前会话数据）
    static async run(systemPrompt: string, userText: string, config: LLMConfig, ctx: SkillContext): Promise<SkillRunResult> {
        if (!config.enabled) {
            return SkillOrchestrator.failed('云端大模型已关闭，可在「大模型」设置中开启', true);
        }
        const tools = EdgeSkillRegistry.tools();
        const messages: LLMMessage[] = [
            { role: 'system', content: systemPrompt + '\n\n' + EdgeSkillRegistry.describe() },
            { role: 'user', content: userText }
        ];
        const calledSkills: string[] = [];
        const skillNotes: string[] = [];
        let degraded: boolean = false;
        for (let round = 0; round <= MAX_TOOL_ROUNDS; round++) {
            const isLast: boolean = round === MAX_TOOL_ROUNDS;
            let result: LLMResult = await CloudLLMService.chat(messages, config, false, isLast ? [] : tools);
            // 服务端不支持 tools：去掉工具声明重试一次（仅在第 0 轮）
            if (!result.ok && result.statusCode === 400 && round === 0) {
                degraded = true;
                result = await CloudLLMService.chat(messages, config, false, []);
            }
            if (!result.ok) {
                return SkillOrchestrator.failed(result.error, degraded);
            }
            // 没有工具调用（或已达轮次上限）→ 本轮文本即最终回答
            if (result.toolCalls.length === 0 || isLast) {
                let answer: string = result.content;
                // 边界保护：模型只返回工具调用、未给出文字总结时，不显示空白回答
                if (answer.length === 0 && calledSkills.length > 0) {
                    answer = '云端在工具调用轮次内未返回文字总结。本次已在设备端执行技能：' +
                        calledSkills.join('、') + '。可关闭「端侧技能辅助」后重试。';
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
                const exec = await SkillExecutor.execute(call, ctx);
                calledSkills.push(call.name);
                skillNotes.push(exec.note);
                const toolMessage: LLMMessage = {
                    role: 'tool',
                    content: exec.content,
                    tool_call_id: call.id,
                    name: call.name
                };
                messages.push(toolMessage);
            }
            // 继续下一轮，让云端基于端侧结果生成回答
        }
        return SkillOrchestrator.failed('工具调用轮次超限，已停止', degraded);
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
