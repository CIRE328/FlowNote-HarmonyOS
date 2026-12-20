// AIService.ets
// 整理与出题服务层（1.3.0 精简版）。
//
// 【需求 5】界面级「端侧整理」按钮与「核对提示」面板已移除：
//   - 术语标签不再由一键整理产生，而是在用户「确认/修正并入库」时静默补齐，
//     服务于画像的知识点维度，界面不再声称存在「端侧整理」功能；
//   - 「核对提示」是规则文案，已一并删除，避免文档与实现不符。
// 【真实能力边界 · 必须如实标注】
//   (1) 端侧模型参与 · 真 NLP：通过 NlpService 调用华为 Natural Language Kit
//       做中文分词与实体抽取，产出术语标签。这是模型推理，不是规则。
//   (2) 规则代码 · 无模型：复习卡分类、固定句式出题。这些是确定性判断，
//       没有任何模型参与，界面与文档均按此表述。
//   本文件不调用任何云端大模型；云端能力由 CloudLLMService 独立接入。

import { NoteItem, VerifyState, ReviewCard, CardKind, TAG_SEP } from './DataModels';
import { NlpService, NlpAnalysis } from './NlpService';
import { t } from './I18nService';

export class AIService {

  // 静默补齐术语标签：只处理还没有标签的笔记，最多 30 条。
  // 现在仅由笔记页在「确认/修正并入库」时调用，不再作为页面级「端侧整理」功能。
  static async enrichTags(notes: NoteItem[], referenceTimestamp?: number): Promise<number> {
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
      const analysis: NlpAnalysis = await NlpService.analyze(note.text, referenceTimestamp);
      if (!analysis.ok) {
        // 仅在端侧 NLP 永久不可用时才中止后续笔记；
        // 文本过短或单次调用失败只跳过本条，不阻断其余笔记
        if (!NlpService.isAvailable()) {
          break;
        }
        continue;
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
      const verified: boolean =
        note.verify === VerifyState.CONFIRMED || note.verify === VerifyState.CORRECTED;
      const isDoubt: boolean = note.verify === VerifyState.DOUBT;
      if (!verified && !isDoubt) {
        continue;
      }
      const question: string = AIService.makeQuestion(note);
      const card = new ReviewCard(
        `card-${note.id}`,
        question,
        note.text,
        note.id,
        note.sourceRef
      );
      const isWrong: boolean = isDoubt || note.confidence < 0.75 || note.hasHistory();
      card.kind = isWrong ? CardKind.WRONG : CardKind.REVIEW;
      cards.push(card);
    }
    return cards;
  }

  // 从分词结果的术语里出题：单术语释义 / 多术语挖空或对比 / 无术语首句复述
  private static makeQuestion(note: NoteItem): string {
    const tags: string[] = note.tagList();
    const terms: string[] = [];
    for (const tag of tags) {
      if (tag.indexOf('·') < 0 && terms.indexOf(tag) < 0 && terms.length < 3) {
        terms.push(tag);
      }
    }
    if (terms.length >= 2) {
      const cloze: string = AIService.makeCloze(note.text, terms);
      if (cloze.length > 0) {
        return cloze;
      }
      return t('请对比「{0}」与「{1}」的含义、作用与联系。', terms[0], terms[1]);
    }
    if (terms.length === 1) {
      const term: string = terms[0];
      if (AIService.isDefinitionSentence(note.text)) {
        return t('请解释「{0}」的含义', term);
      }
      return t('请说明「{0}」在这条笔记中的作用', term);
    }
    return AIService.fallbackQuestion(note.text);
  }

  // 中英文「定义/释义」句式判断（用于区分「解释含义」与「说明作用」）
  private static isDefinitionSentence(text: string): boolean {
    const lower: string = text.toLowerCase();
    return text.indexOf('是指') >= 0 || text.indexOf('定义') >= 0 ||
      lower.indexOf('refers to') >= 0 || lower.indexOf('is defined as') >= 0 ||
      lower.indexOf('defined as') >= 0 || lower.indexOf(' means ') >= 0 ||
      lower.indexOf('definition') >= 0;
  }

  // 去掉定义句式标记词，得到待简述的术语短语
  private static stripDefinitionMarker(text: string): string {
    let out: string = text.replace('是指', '');
    const lower: string = out.toLowerCase();
    const markers: string[] = [' refers to', ' is defined as', ' defined as', ' means'];
    for (const marker of markers) {
      const pos: number = lower.indexOf(marker);
      if (pos >= 0) {
        const end: number = pos + marker.length;
        out = out.substring(0, pos) + out.substring(end);
        break;
      }
    }
    return out.trim();
  }

  // 多术语挖空：将原文中前两个术语替换为「____」；无法替换两个或文本过长时返回空串（走对比提问）
  private static makeCloze(text: string, terms: string[]): string {
    const ordered: string[] = [];
    for (const t of terms) {
      ordered.push(t);
    }
    ordered.sort((a: string, b: string) => b.length - a.length);
    let blanked: string = text;
    let replaced: number = 0;
    for (const term of ordered) {
      const pos: number = blanked.indexOf(term);
      if (pos >= 0) {
        blanked = blanked.substring(0, pos) + '「____」' + blanked.substring(pos + term.length);
        replaced++;
        if (replaced >= 2) {
          break;
        }
      }
    }
    if (replaced < 2) {
      return '';
    }
    if (blanked.length > 120) {
      blanked = blanked.substring(0, 120) + '…';
    }
    return t('请补全下列笔记中的空缺术语：') + blanked;
  }

  // 规则：取第一句作为考点提问（无术语时的降级方案；中英文句式均支持）
  private static fallbackQuestion(text: string): string {
    let first: string = text;
    const separators: string[] = ['。', '，', '；', '.', ',', ';', ' ', '\n'];
    for (const sep of separators) {
      const pos: number = text.indexOf(sep);
      if (pos > 4) {
        first = text.substring(0, pos);
        break;
      }
    }
    if (AIService.isDefinitionSentence(first)) {
      return t('请简述：{0} 的含义', AIService.stripDefinitionMarker(first));
    }
    return t('请复述并解释：') + first;
  }
}
