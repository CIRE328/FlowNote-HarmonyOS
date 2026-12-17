import type { StudySession } from './DataModels';
import { MaterialLang, emptyOrganizeResult } from "@bundle:com.flownote.learning/entry/ets/model/MaterialStore";
import type { MaterialItem, OrganizeResult } from "@bundle:com.flownote.learning/entry/ets/model/MaterialStore";
import { CloudLLMService } from "@bundle:com.flownote.learning/entry/ets/model/CloudLLMService";
import type { LLMResult } from "@bundle:com.flownote.learning/entry/ets/model/CloudLLMService";
import { LLMConfigService } from "@bundle:com.flownote.learning/entry/ets/model/LLMConfigService";
import type { LLMConfig } from "@bundle:com.flownote.learning/entry/ets/model/LLMConfigService";
import { ProfileSnapshotStore } from "@bundle:com.flownote.learning/entry/ets/model/ProfileSnapshotStore";
import { ProfileDim } from "@bundle:com.flownote.learning/entry/ets/model/LearnerProfile";
import type { LearnerProfile } from "@bundle:com.flownote.learning/entry/ets/model/LearnerProfile";
import { PromptBuilder } from "@bundle:com.flownote.learning/entry/ets/model/PromptBuilder";
import type { PromptBundle } from "@bundle:com.flownote.learning/entry/ets/model/PromptBuilder";
import { WebSearchService } from "@bundle:com.flownote.learning/entry/ets/model/WebSearchService";
import type { WebSearchOutcome } from "@bundle:com.flownote.learning/entry/ets/model/WebSearchService";
// 云端返回结构（字段可能缺失，逐项校验）
interface RawCategory {
    name?: string;
    itemIds?: string[];
    reason?: string;
}
interface RawForeignTerm {
    en?: string;
    zh?: string;
}
interface RawForeign {
    itemId?: string;
    zhSummary?: string;
    terms?: RawForeignTerm[];
}
interface RawOrganizePayload {
    categories?: RawCategory[];
    foreign?: RawForeign[];
    webUsed?: boolean;
    sources?: string[];
}
export class MaterialOrganizeService {
    static async organize(materials: MaterialItem[], sessions: StudySession[], config: LLMConfig): Promise<OrganizeResult> {
        const empty: OrganizeResult = emptyOrganizeResult();
        if (materials.length === 0) {
            empty.error = '资料库为空，请先添加资料';
            return empty;
        }
        // 需求 1：每次调用都读取本地画像快照（命中则无需重算，减少上下文开销）
        const profile: LearnerProfile = await ProfileSnapshotStore.resolve(sessions);
        const dims: string[] = [ProfileDim.VARK, ProfileDim.COURSE, ProfileDim.TERM,
            ProfileDim.SCENE, ProfileDim.MATERIAL];
        const citation: string = PromptBuilder.citation(dims);
        // 只发送标题 + 短摘录 + 语言标记，不发送资料全文
        const materialsText: string = MaterialOrganizeService.describeMaterials(materials);
        // 需求 2：可选联网检索。关键词由用户资料标题组成，不上传笔记全文
        const query: string = MaterialOrganizeService.buildQuery(materials, profile);
        const search: WebSearchOutcome = await WebSearchService.search(query);
        const webContext: string = WebSearchService.toContext(search);
        const canCloud: boolean = config.enabled && LLMConfigService.ready(config);
        if (!canCloud) {
            return MaterialOrganizeService.localFallback(materials, profile, citation, dims, config.enabled ? '云端配置不完整' : '云端大模型已关闭', search.reason);
        }
        const bundle: PromptBundle = PromptBuilder.organize(materialsText, webContext, profile);
        const result: LLMResult = await CloudLLMService.chat(bundle.messages, config, true);
        if (!result.ok) {
            return MaterialOrganizeService.localFallback(materials, profile, citation, dims, result.error, search.reason);
        }
        const parsed: OrganizeResult = MaterialOrganizeService.parse(result.content, materials, citation, bundle.usedDimensions);
        // 联网状态以「本机是否真的检索到结果」为准，不采信模型自报，杜绝假联网
        parsed.webUsed = search.ok && search.hits.length > 0;
        parsed.webSources = [];
        if (parsed.webUsed) {
            for (const hit of search.hits) {
                parsed.webSources.push(hit.title.length > 0 ? hit.title : hit.url);
            }
            parsed.webSources.push('检索说明：' + search.reason);
        }
        else {
            parsed.webSources.push(search.reason);
        }
        return parsed;
    }
    // 资料清单描述（限制长度，防止 token 失控）
    private static describeMaterials(materials: MaterialItem[]): string {
        let text: string = '';
        let i: number = 0;
        for (const m of materials) {
            i++;
            if (i > 20) {
                text = text + '…（其余资料已省略以控制长度）\n';
                break;
            }
            const excerpt: string = m.content.length > 80
                ? m.content.substring(0, 80) : m.content;
            const lang: string = MaterialLang.label(m.lang);
            text = text + '- id=' + m.id + ' | 标题：' + m.title +
                ' | 课程：' + (m.course.length > 0 ? m.course : '未填') +
                ' | 场景：' + (m.scene === 'after_class' ? '课下' : '课堂') +
                ' | 语言：' + lang +
                ' | 摘录：' + excerpt + '\n';
        }
        return text;
    }
    private static buildQuery(materials: MaterialItem[], profile: LearnerProfile): string {
        const parts: string[] = [];
        for (const m of materials) {
            if (parts.length >= 4) {
                break;
            }
            if (m.title.length > 0) {
                parts.push(m.title);
            }
        }
        for (const d of profile.dimensions) {
            if (d.key === ProfileDim.COURSE && d.slices.length > 0) {
                parts.push(d.slices[0].label);
                break;
            }
        }
        return parts.join(' ');
    }
    // 解析 + 严格校验：id 必须存在、每份资料只归一类、未归类进「未分类」
    static parse(raw: string, materials: MaterialItem[], citation: string, dims: string[]): OrganizeResult {
        const result: OrganizeResult = emptyOrganizeResult();
        result.ok = true;
        result.source = '云端生成';
        result.citation = citation;
        result.usedDimensions = dims;
        const cleaned: string = MaterialOrganizeService.cleanJson(raw);
        let payload: RawOrganizePayload;
        try {
            payload = JSON.parse(cleaned) as RawOrganizePayload;
        }
        catch (error) {
            result.error = '模型返回不是合法 JSON，请重试或改用端侧规则分类';
            return MaterialOrganizeService.fillUncategorized(result, materials);
        }
        const knownIds: string[] = [];
        for (const m of materials) {
            knownIds.push(m.id);
        }
        const used: string[] = [];
        if (payload.categories !== undefined && payload.categories !== null) {
            let count: number = 0;
            for (const c of payload.categories) {
                if (count >= 6) {
                    break;
                }
                const name: string = c.name !== undefined ? c.name.trim() : '';
                if (name.length === 0) {
                    continue;
                }
                const ids: string[] = [];
                if (c.itemIds !== undefined && c.itemIds !== null) {
                    for (const id of c.itemIds) {
                        // 只接受真实存在的 id，且不允许重复归类
                        if (knownIds.indexOf(id) >= 0 && used.indexOf(id) < 0 && ids.indexOf(id) < 0) {
                            ids.push(id);
                            used.push(id);
                        }
                    }
                }
                if (ids.length === 0) {
                    continue; // 空分类不展示
                }
                const reason: string = c.reason !== undefined ? c.reason.trim() : '';
                result.categories.push({
                    name: name.length > 10 ? name.substring(0, 10) : name,
                    itemIds: ids,
                    reason: reason.length > 0 ? reason : '云端按画像偏好归类'
                });
                count++;
            }
        }
        // 需求 6：外文资料的中文摘要与术语对照，只接受真实 id
        if (payload.foreign !== undefined && payload.foreign !== null) {
            for (const f of payload.foreign) {
                if (result.foreignNotes.length >= 6) {
                    break;
                }
                const id: string = f.itemId !== undefined ? f.itemId : '';
                if (knownIds.indexOf(id) < 0) {
                    continue;
                }
                const zh: string = f.zhSummary !== undefined ? f.zhSummary.trim() : '';
                if (zh.length === 0) {
                    continue;
                }
                let line: string = '【外文资料摘要 · 云端生成】' + id + '：' +
                    (zh.length > 160 ? zh.substring(0, 160) : zh);
                if (f.terms !== undefined && f.terms !== null) {
                    const pairs: string[] = [];
                    let t: number = 0;
                    for (const term of f.terms) {
                        if (t >= 3) {
                            break;
                        }
                        const en: string = term.en !== undefined ? term.en.trim() : '';
                        const cn: string = term.zh !== undefined ? term.zh.trim() : '';
                        if (en.length > 0 && cn.length > 0) {
                            pairs.push(en + ' → ' + cn);
                            t++;
                        }
                    }
                    if (pairs.length > 0) {
                        line = line + '\n术语对照：' + pairs.join('；');
                    }
                }
                result.foreignNotes.push(line);
            }
        }
        // 未归类的资料统一进「未分类」，保证每份资料都有归属、结果可核验
        return MaterialOrganizeService.fillUncategorized(result, materials);
    }
    private static fillUncategorized(result: OrganizeResult, materials: MaterialItem[]): OrganizeResult {
        const used: string[] = [];
        for (const c of result.categories) {
            for (const id of c.itemIds) {
                used.push(id);
            }
        }
        const rest: string[] = [];
        for (const m of materials) {
            if (used.indexOf(m.id) < 0) {
                rest.push(m.id);
            }
        }
        if (rest.length > 0) {
            result.categories.push({
                name: '未分类',
                itemIds: rest,
                reason: '模型未归类或返回了无效 id，由本机兜底归入「未分类」'
            });
        }
        return result;
    }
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
        const start: number = text.indexOf('{');
        const end: number = text.lastIndexOf('}');
        if (start >= 0 && end > start) {
            return text.substring(start, end + 1);
        }
        return text.trim();
    }
    // 端侧规则降级：按课程 → 语言 → 场景确定性分类，如实标注非 AI 生成
    private static localFallback(materials: MaterialItem[], profile: LearnerProfile, citation: string, dims: string[], reason: string, webReason: string): OrganizeResult {
        const result: OrganizeResult = emptyOrganizeResult();
        result.ok = true;
        result.source = '端侧规则（降级）';
        result.degraded = true;
        result.citation = citation;
        result.usedDimensions = dims;
        result.webUsed = false;
        result.webSources.push(webReason);
        result.error = '云端未参与：' + reason + '。以下为按课程/语言/场景的规则分类，非 AI 语义归纳。';
        const courses: string[] = [];
        for (const m of materials) {
            const c: string = m.course.trim().length > 0 ? m.course.trim() : '未命名课程';
            if (courses.indexOf(c) < 0) {
                courses.push(c);
            }
        }
        for (const c of courses) {
            const ids: string[] = [];
            for (const m of materials) {
                const mc: string = m.course.trim().length > 0 ? m.course.trim() : '未命名课程';
                if (mc === c) {
                    ids.push(m.id);
                }
            }
            if (ids.length > 0) {
                result.categories.push({ name: c, itemIds: ids, reason: '按资料 course 字段直接归类（端侧规则）' });
            }
        }
        // 外文资料单独提示，但不生成摘要（无模型参与，不假称翻译）
        const foreignIds: string[] = [];
        for (const m of materials) {
            if (m.lang === MaterialLang.EN || m.lang === MaterialLang.OTHER) {
                foreignIds.push(m.id);
            }
        }
        if (foreignIds.length > 0) {
            result.foreignNotes.push('检测到 ' + foreignIds.length.toString() +
                ' 份外文资料（id：' + foreignIds.join('、') +
                '）。端侧不具备翻译能力，未生成中文摘要；开启云端后可得到中文摘要与术语对照。');
        }
        return result;
    }
}
