import { VerifyState, ReviewCard, CardKind, TAG_SEP } from "@bundle:com.flownote.learning/entry/ets/model/DataModels";
import type { NoteItem } from "@bundle:com.flownote.learning/entry/ets/model/DataModels";
import { NlpService } from "@bundle:com.flownote.learning/entry/ets/model/NlpService";
import type { NlpAnalysis } from "@bundle:com.flownote.learning/entry/ets/model/NlpService";
export class AIService {
    // 静默补齐术语标签：只处理还没有标签的笔记，最多 30 条。
    // 现在仅由笔记页在「确认/修正并入库」时调用，不再作为页面级「端侧整理」功能。
    static async enrichTags(notes: NoteItem[]): Promise<number> {
        let filled: number = 0;
        let attempted: number = 0;
        for (const note of notes) {
            if (note.hasTags()) {
                continue;
            }
            if (attempted >= 30) {
                break;
            }
            attempted++;
            const analysis: NlpAnalysis = await NlpService.analyze(note.text);
            if (!analysis.ok) {
                break;
            }
            if (analysis.tags.length > 0) {
                note.tags = analysis.tags.join(TAG_SEP);
                filled++;
            }
        }
        return filled;
    }
    // 生成复习卡 / 错题卡
    // 题目基于端侧 NLP 抽出的真实术语 + 固定句式模板生成；
    // 无标签时退化为「首句复述」，不假装是模型生成。
    static generateReviewCards(notes: NoteItem[]): ReviewCard[] {
        const cards: ReviewCard[] = [];
        for (const note of notes) {
            const verified: boolean = note.verify === VerifyState.CONFIRMED || note.verify === VerifyState.CORRECTED;
            const isDoubt: boolean = note.verify === VerifyState.DOUBT;
            if (!verified && !isDoubt) {
                continue;
            }
            const question: string = AIService.makeQuestion(note);
            const card = new ReviewCard(`card-${note.id}`, question, note.text, note.id, note.sourceRef);
            const isWrong: boolean = isDoubt || note.confidence < 0.75 || note.hasHistory();
            card.kind = isWrong ? CardKind.WRONG : CardKind.REVIEW;
            cards.push(card);
        }
        return cards;
    }
    // 从分词结果的术语里出题；无术语时退回首句复述
    private static makeQuestion(note: NoteItem): string {
        const tags: string[] = note.tagList();
        const terms: string[] = [];
        for (const tag of tags) {
            if (tag.indexOf('·') < 0) {
                terms.push(tag);
            }
        }
        if (terms.length > 0) {
            const term: string = terms[0];
            if (note.text.indexOf('是指') >= 0 || note.text.indexOf('定义') >= 0) {
                return `请解释「${term}」的含义`;
            }
            return `请说明「${term}」在这条笔记中的作用`;
        }
        return AIService.fallbackQuestion(note.text);
    }
    // 规则：取第一句作为考点提问（无术语时的降级方案）
    private static fallbackQuestion(text: string): string {
        let first: string = text;
        const separators: string[] = ['。', '，', '；', ' ', '\n'];
        for (const sep of separators) {
            const pos: number = text.indexOf(sep);
            if (pos > 4) {
                first = text.substring(0, pos);
                break;
            }
        }
        if (first.indexOf('是指') >= 0) {
            return '请简述：' + first.replace('是指', '') + ' 的含义';
        }
        return '请复述并解释：' + first;
    }
}
