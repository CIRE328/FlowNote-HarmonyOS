import { VerifyState } from "@bundle:com.flownote.learning/entry/ets/model/DataModels";
import type { StudySession, NoteItem } from "@bundle:com.flownote.learning/entry/ets/model/DataModels";
import { CloudLLMService } from "@bundle:com.flownote.learning/entry/ets/model/CloudLLMService";
import type { LLMResult } from "@bundle:com.flownote.learning/entry/ets/model/CloudLLMService";
import { LLMConfigService } from "@bundle:com.flownote.learning/entry/ets/model/LLMConfigService";
import type { LLMConfig } from "@bundle:com.flownote.learning/entry/ets/model/LLMConfigService";
import { ProfileDim, LearnerProfileStore } from "@bundle:com.flownote.learning/entry/ets/model/LearnerProfile";
import type { LearnerProfile } from "@bundle:com.flownote.learning/entry/ets/model/LearnerProfile";
import { ProfileSnapshotStore } from "@bundle:com.flownote.learning/entry/ets/model/ProfileSnapshotStore";
import { PromptBuilder } from "@bundle:com.flownote.learning/entry/ets/model/PromptBuilder";
import type { PromptBundle } from "@bundle:com.flownote.learning/entry/ets/model/PromptBuilder";
// 单条疑点建议
export interface DoubtItem {
    id: string;
    noteId: string;
    quote: string;
    reason: string;
    dimension: string;
    suggestion: string;
    accepted: boolean; // 用户是否已处理（采纳或忽略）
    adopted: boolean; // 是否采纳
}
export interface DoubtResult {
    ok: boolean;
    items: DoubtItem[];
    source: string; // '云端生成' / '端侧规则（降级）'
    citation: string;
    usedDimensions: string[];
    degraded: boolean;
    error: string;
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
const UNCERTAIN_WORDS: string[] = ['好像', '大概', '可能', '似乎', '不确定', '??', '？', '约', '或许'];
export class DoubtDiscoveryService {
    // 对指定笔记做疑点发现
    static async discover(note: NoteItem, sessions: StudySession[], config: LLMConfig): Promise<DoubtResult> {
        // 需求 1：读取本地画像快照（命中则不重算），画像作用于疑点推测
        const profile: LearnerProfile = await ProfileSnapshotStore.resolve(sessions);
        const bundle: PromptBundle = PromptBuilder.doubt(note.text, profile);
        const canCloud: boolean = config.enabled && LLMConfigService.ready(config);
        if (!canCloud) {
            const reason: string = !config.enabled ? '云端大模型已关闭' : '云端配置不完整';
            return DoubtDiscoveryService.localFallback(note, profile, bundle, reason);
        }
        const result: LLMResult = await CloudLLMService.chat(bundle.messages, config, true);
        if (!result.ok) {
            return DoubtDiscoveryService.localFallback(note, profile, bundle, result.error);
        }
        const items: DoubtItem[] = DoubtDiscoveryService.parse(result.content, note);
        return {
            ok: true,
            items: items,
            source: '云端生成',
            citation: bundle.citation,
            usedDimensions: bundle.usedDimensions,
            degraded: false,
            error: items.length === 0 ? '模型未发现可定位到原文的疑点' : ''
        };
    }
    // 解析 + 原文定位校验
    static parse(raw: string, note: NoteItem): DoubtItem[] {
        const cleaned: string = DoubtDiscoveryService.cleanJson(raw);
        let payload: RawDoubtPayload;
        try {
            payload = JSON.parse(cleaned) as RawDoubtPayload;
        }
        catch (error) {
            return [];
        }
        if (payload.items === undefined || payload.items === null) {
            return [];
        }
        const result: DoubtItem[] = [];
        let index: number = 0;
        for (const rawItem of payload.items) {
            if (result.length >= 3) {
                break;
            }
            const quote: string = rawItem.quote !== undefined ? rawItem.quote.trim() : '';
            const reason: string = rawItem.reason !== undefined ? rawItem.reason.trim() : '';
            const suggestion: string = rawItem.suggestion !== undefined ? rawItem.suggestion.trim() : '';
            // 硬校验：quote 必须是笔记原文连续子串，且长度 >= 2
            if (quote.length < 2 || note.text.indexOf(quote) < 0) {
                continue;
            }
            if (reason.length === 0) {
                continue;
            }
            let dim: string = rawItem.dimension !== undefined ? rawItem.dimension.trim() : '';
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
                suggestion: suggestion.length > 0 ? suggestion : '回到来源位置核对，或请老师同学确认。',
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
    // 端侧规则降级：只用确定性关键词与既有字段，标注为规则生成
    private static localFallback(note: NoteItem, profile: LearnerProfile, bundle: PromptBundle, reason: string): DoubtResult {
        const items: DoubtItem[] = [];
        let index: number = 0;
        // 1) 不确定表述：命中则把包含它的短句作为 quote
        for (const word of UNCERTAIN_WORDS) {
            const pos: number = note.text.indexOf(word);
            if (pos >= 0) {
                const from: number = Math.max(0, pos - 8);
                const to: number = Math.min(note.text.length, pos + word.length + 8);
                const quote: string = note.text.substring(from, to);
                index++;
                items.push({
                    id: 'local-' + index.toString(),
                    noteId: note.id,
                    quote: quote,
                    reason: '原文含不确定表述「' + word + '」，端侧规则据此标记；' +
                        (profile.sampleEnough ? '结合画像「薄弱环节」维度，这类表述通常需要复核。'
                            : '当前画像样本不足，仅按规则标记。'),
                    dimension: ProfileDim.WEAK,
                    suggestion: '结合教材或回放录音确认该处表述是否准确。',
                    accepted: false,
                    adopted: false
                });
                break;
            }
        }
        // 2) 低置信度识别结果
        if (note.confidence < 0.75 && items.length < 3) {
            const quote: string = note.text.length > 24 ? note.text.substring(0, 24) : note.text;
            if (quote.length >= 2) {
                index++;
                items.push({
                    id: 'local-' + index.toString(),
                    noteId: note.id,
                    quote: quote,
                    reason: '该条识别置信度 ' + note.confidencePercent().toString() +
                        '%，低于 75%，端侧规则建议核对。',
                    dimension: ProfileDim.WEAK,
                    suggestion: '查看原始板书/录音，确认转写是否有误。',
                    accepted: false,
                    adopted: false
                });
            }
        }
        // 3) 术语标签：提示逐一确认（仅当已有标签且还有余量）
        const tags: string[] = note.tagList();
        if (tags.length > 0 && items.length < 3) {
            const term: string = tags[0];
            const quote: string = note.text.indexOf(term) >= 0
                ? term : (note.text.length > 16 ? note.text.substring(0, 16) : note.text);
            if (quote.length >= 2) {
                index++;
                items.push({
                    id: 'local-' + index.toString(),
                    noteId: note.id,
                    quote: quote,
                    reason: '端侧分词抽出的术语「' + term + '」建议确认是否听准、写对。',
                    dimension: ProfileDim.TERM,
                    suggestion: '核对术语写法，必要时在笔记页修正并留痕。',
                    accepted: false,
                    adopted: false
                });
            }
        }
        return {
            ok: true,
            items: items,
            source: '端侧规则（降级）',
            citation: bundle.citation,
            usedDimensions: bundle.usedDimensions,
            degraded: true,
            error: '云端未参与：' + reason + '。以下为端侧规则标记，非 AI 语义推断。'
        };
    }
    // 用户确认：采纳 -> 把对应笔记标记为「待确认」，复习页据此生成错题卡
    // 同时把反馈回流到画像维度权重
    static async apply(item: DoubtItem, adopt: boolean, sessions: StudySession[]): Promise<boolean> {
        await LearnerProfileStore.recordFeedback(item.dimension, adopt);
        if (!adopt) {
            return true;
        }
        for (const session of sessions) {
            for (const note of session.notes) {
                if (note.id === item.noteId) {
                    note.verify = VerifyState.DOUBT;
                    const line: string = '【AI 疑点 · 用户采纳】"' + item.quote + '" → ' + item.reason;
                    note.editHistory = note.editHistory.length > 0
                        ? note.editHistory + '\n' + line : line;
                    return true;
                }
            }
        }
        return false;
    }
}
