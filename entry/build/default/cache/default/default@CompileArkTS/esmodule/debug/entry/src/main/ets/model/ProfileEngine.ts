import { NoteSource, StudyScene } from "@bundle:com.flownote.learning/entry/ets/model/DataModels";
import type { StudySession } from "@bundle:com.flownote.learning/entry/ets/model/DataModels";
import { StorageService } from "@bundle:com.flownote.learning/entry/ets/model/StorageService";
import { ConfirmedNoteStore } from "@bundle:com.flownote.learning/entry/ets/model/ConfirmedNoteStore";
import type { ConfirmedRecord } from "@bundle:com.flownote.learning/entry/ets/model/ConfirmedNoteStore";
import { MaterialStore } from "@bundle:com.flownote.learning/entry/ets/model/MaterialStore";
import type { MaterialStats } from "@bundle:com.flownote.learning/entry/ets/model/MaterialStore";
import { ProfileDim, LearnerProfileStore } from "@bundle:com.flownote.learning/entry/ets/model/LearnerProfile";
import type { ProfileSlice, ProfileDimension, LearnerProfile } from "@bundle:com.flownote.learning/entry/ets/model/LearnerProfile";
// 计数中间结构（避免 ArkTS 严格模式下 Record 的动态增删限制）
interface Bucket {
    label: string;
    count: number;
}
const MAX_SLICES: number = 6;
const MIN_SAMPLE: number = 3; // 已确认记录 + 资料 >= 3 才算样本充足
export class ProfileEngine {
    static async build(sessions: StudySession[]): Promise<LearnerProfile> {
        // 需求 5：画像只统计已确认入库的记录，不读取未确认笔记
        const records: ConfirmedRecord[] = await ConfirmedNoteStore.all();
        const feedback: Record<string, number> = await LearnerProfileStore.loadFeedback();
        const override: string = await LearnerProfileStore.loadOverride();
        const materialStats: MaterialStats = await MaterialStore.stats();
        const masteryJson: string = await StorageService.getString('review_mastery', '{}');
        let mastery: Record<string, number> = {};
        try {
            mastery = JSON.parse(masteryJson) as Record<string, number>;
        }
        catch (error) {
            mastery = {};
        }
        const dimensions: ProfileDimension[] = [
            ProfileEngine.buildVark(records, feedback, override),
            ProfileEngine.buildCourse(records, feedback),
            ProfileEngine.buildTerms(records, feedback),
            ProfileEngine.buildWeak(records, feedback),
            ProfileEngine.buildMastery(mastery, feedback),
            ProfileEngine.buildTime(records, feedback),
            ProfileEngine.buildScene(records, materialStats, feedback),
            ProfileEngine.buildMaterial(materialStats, feedback)
        ];
        const sampleCount: number = records.length + materialStats.total;
        const profile: LearnerProfile = {
            generatedAt: Date.now(),
            sessionCount: sessions.length,
            noteCount: records.length,
            dimensions: dimensions,
            varkOverride: override,
            feedback: feedback,
            sampleEnough: sampleCount >= MIN_SAMPLE,
            summary: ProfileEngine.summary(records.length, materialStats, sessions.length, dimensions, override),
            confirmedNoteCount: records.length,
            materialCount: materialStats.total,
            compact: ''
        };
        profile.compact = ProfileEngine.compact(profile);
        return profile;
    }
    // ---------- 维度 1：VARK 学习偏向（推断） ----------
    private static buildVark(records: ConfirmedRecord[], feedback: Record<string, number>, override: string): ProfileDimension {
        const buckets: Bucket[] = [
            { label: '听觉型 A', count: 0 },
            { label: '视觉型 V', count: 0 },
            { label: '读写型 R', count: 0 }
        ];
        for (const r of records) {
            if (r.source === NoteSource.AUDIO || r.source === NoteSource.RECORDING) {
                buckets[0].count++;
            }
            else if (r.source === NoteSource.OCR || r.source === NoteSource.PHOTO) {
                buckets[1].count++;
            }
            else {
                buckets[2].count++;
            }
        }
        if (override.length > 0) {
            for (const b of buckets) {
                if (b.label.indexOf(override) >= 0) {
                    b.count = b.count * 2;
                }
            }
        }
        const slices: ProfileSlice[] = ProfileEngine.toSlices(buckets, records.length);
        const evidence: string = '推断口径：语音/录音记录 → 听觉型 A；板书/拍照记录 → 视觉型 V；' +
            '手写批注 → 读写型 R。仅统计已确认入库的记录，是记录方式的统计推断，' +
            '不代表真实认知偏好，请在画像页「校准偏向」修正。' +
            (override.length > 0 ? '（已应用用户校准：' + override + '）' : '');
        return {
            key: ProfileDim.VARK,
            label: ProfileDim.label(ProfileDim.VARK),
            slices: slices,
            inferred: true,
            evidence: evidence,
            weight: LearnerProfileStore.weightOf(feedback, ProfileDim.VARK)
        };
    }
    // ---------- 维度 2：课程分布 ----------
    private static buildCourse(records: ConfirmedRecord[], feedback: Record<string, number>): ProfileDimension {
        const buckets: Bucket[] = [];
        let total: number = 0;
        for (const r of records) {
            total++;
            const name: string = r.course.length > 0 ? r.course : '未命名课程';
            let hit: Bucket | null = null;
            for (const b of buckets) {
                if (b.label === name) {
                    hit = b;
                    break;
                }
            }
            if (hit === null) {
                buckets.push({ label: name, count: 1 });
            }
            else {
                hit.count++;
            }
        }
        return {
            key: ProfileDim.COURSE,
            label: ProfileDim.label(ProfileDim.COURSE),
            slices: ProfileEngine.toSlices(buckets, total),
            inferred: false,
            evidence: '直接统计已确认入库记录的 course 字段（按条计数）；未填写课程归入「未命名课程」。',
            weight: LearnerProfileStore.weightOf(feedback, ProfileDim.COURSE)
        };
    }
    // ---------- 维度 3：知识点热度 ----------
    private static buildTerms(records: ConfirmedRecord[], feedback: Record<string, number>): ProfileDimension {
        const buckets: Bucket[] = [];
        let total: number = 0;
        for (const r of records) {
            if (r.tags.length === 0) {
                continue;
            }
            for (const tag of r.tags.split(';')) {
                const trimmed: string = tag.trim();
                if (trimmed.length === 0 || trimmed.indexOf('·') >= 0) {
                    continue; // 实体标签形如「地点·教室」，不计入知识点
                }
                total++;
                let hit: Bucket | null = null;
                for (const b of buckets) {
                    if (b.label === trimmed) {
                        hit = b;
                        break;
                    }
                }
                if (hit === null) {
                    buckets.push({ label: trimmed, count: 1 });
                }
                else {
                    hit.count++;
                }
            }
        }
        return {
            key: ProfileDim.TERM,
            label: ProfileDim.label(ProfileDim.TERM),
            slices: ProfileEngine.toSlices(buckets, total),
            inferred: false,
            evidence: '来自端侧 Natural Language Kit 分词产出的术语标签，按已确认记录的出现次数统计；' +
                '最多展示前 ' + MAX_SLICES.toString() + ' 项，其余归「其他」。标签未经语义合并，可能有同义词重复。',
            weight: LearnerProfileStore.weightOf(feedback, ProfileDim.TERM)
        };
    }
    // ---------- 维度 4：薄弱环节 ----------
    private static buildWeak(records: ConfirmedRecord[], feedback: Record<string, number>): ProfileDimension {
        const buckets: Bucket[] = [
            { label: '低置信度', count: 0 },
            { label: '曾被标疑', count: 0 },
            { label: '曾修正', count: 0 },
            { label: '直接确认', count: 0 }
        ];
        for (const r of records) {
            if (r.confidence < 0.75) {
                buckets[0].count++;
            }
            if (r.hadDoubt) {
                buckets[1].count++;
            }
            if (r.corrected) {
                buckets[2].count++;
            }
            if (!r.hadDoubt && !r.corrected) {
                buckets[3].count++;
            }
        }
        return {
            key: ProfileDim.WEAK,
            label: ProfileDim.label(ProfileDim.WEAK),
            slices: ProfileEngine.toSlices(buckets, records.length),
            inferred: false,
            evidence: '按已确认记录的 confidence / 是否曾被 AI 标为疑点 / 是否有修正留痕直接计数；' +
                '一条记录可能同时命中多项，扇区计数之和可能大于记录数，比例按扇区计数总和归一化。' +
                'AI 主动发现的疑点须经用户采纳才会反映到这里。',
            weight: LearnerProfileStore.weightOf(feedback, ProfileDim.WEAK)
        };
    }
    // ---------- 维度 5：掌握度 ----------
    private static buildMastery(mastery: Record<string, number>, feedback: Record<string, number>): ProfileDimension {
        const buckets: Bucket[] = [
            { label: '未掌握 0', count: 0 },
            { label: '需巩固 1', count: 0 },
            { label: '基本掌握 2', count: 0 },
            { label: '已掌握 3', count: 0 }
        ];
        let total: number = 0;
        for (const key of Object.keys(mastery)) {
            const level: number = mastery[key];
            if (level >= 0 && level <= 3) {
                buckets[level].count++;
                total++;
            }
        }
        return {
            key: ProfileDim.MASTERY,
            label: ProfileDim.label(ProfileDim.MASTERY),
            slices: ProfileEngine.toSlices(buckets, total),
            inferred: false,
            evidence: '来自复习页「需巩固 / 已掌握」反馈写入的本机 review_mastery 记录；' +
                '未产生复习反馈的笔记不计入，样本可能偏小。',
            weight: LearnerProfileStore.weightOf(feedback, ProfileDim.MASTERY)
        };
    }
    // ---------- 维度 6：学习时段 ----------
    private static buildTime(records: ConfirmedRecord[], feedback: Record<string, number>): ProfileDimension {
        const buckets: Bucket[] = [
            { label: '早晨 5-8', count: 0 },
            { label: '上午 8-12', count: 0 },
            { label: '下午 12-18', count: 0 },
            { label: '晚上 18-22', count: 0 },
            { label: '深夜 22-5', count: 0 }
        ];
        for (const r of records) {
            const hour: number = new Date(r.createdAt).getHours();
            let idx: number = 4;
            if (hour >= 5 && hour < 8) {
                idx = 0;
            }
            else if (hour >= 8 && hour < 12) {
                idx = 1;
            }
            else if (hour >= 12 && hour < 18) {
                idx = 2;
            }
            else if (hour >= 18 && hour < 22) {
                idx = 3;
            }
            buckets[idx].count++;
        }
        return {
            key: ProfileDim.TIME,
            label: ProfileDim.label(ProfileDim.TIME),
            slices: ProfileEngine.toSlices(buckets, records.length),
            inferred: false,
            evidence: '按已确认记录的实际生成时间的小时段统计；时间为设备本地时间。',
            weight: LearnerProfileStore.weightOf(feedback, ProfileDim.TIME)
        };
    }
    // ---------- 维度 7：课堂 / 课下（需求 4） ----------
    private static buildScene(records: ConfirmedRecord[], mats: MaterialStats, feedback: Record<string, number>): ProfileDimension {
        let inClass: number = mats.inClass;
        let afterClass: number = mats.afterClass;
        for (const r of records) {
            if (r.scene === StudyScene.AFTER_CLASS) {
                afterClass++;
            }
            else {
                inClass++;
            }
        }
        const buckets: Bucket[] = [
            { label: '课堂内', count: inClass },
            { label: '课下', count: afterClass }
        ];
        return {
            key: ProfileDim.SCENE,
            label: ProfileDim.label(ProfileDim.SCENE),
            slices: ProfileEngine.toSlices(buckets, inClass + afterClass),
            inferred: false,
            evidence: '按已确认记录与上传资料标记的场景（课堂 / 课下）直接计数。' +
                '采集页可切换场景，规划生成会据此分别给出课堂内与课下的建议。',
            weight: LearnerProfileStore.weightOf(feedback, ProfileDim.SCENE)
        };
    }
    // ---------- 维度 8：资料偏好（需求 1 / 6） ----------
    private static buildMaterial(mats: MaterialStats, feedback: Record<string, number>): ProfileDimension {
        const buckets: Bucket[] = [
            { label: '中文资料', count: mats.zh },
            { label: '外文资料', count: mats.en },
            { label: '其他语种', count: mats.other }
        ];
        const evidence: string = '按用户上传资料的语言标记直接计数；已整理 ' +
            mats.categorized.toString() + ' / ' + mats.total.toString() + ' 份，' +
            '常见分类：' + (mats.topCategories.length > 0 ? mats.topCategories.join('、') : '暂无') + '。' +
            '外文资料会在整理时由云端生成中文摘要与术语对照（需求 6），此处只统计数量，不推断内容。';
        return {
            key: ProfileDim.MATERIAL,
            label: ProfileDim.label(ProfileDim.MATERIAL),
            slices: ProfileEngine.toSlices(buckets, mats.total),
            inferred: false,
            evidence: evidence,
            weight: LearnerProfileStore.weightOf(feedback, ProfileDim.MATERIAL)
        };
    }
    // 计数 -> 扇区（降序、截断、补「其他」、算比例）
    private static toSlices(buckets: Bucket[], total: number): ProfileSlice[] {
        const sorted: Bucket[] = [];
        for (const b of buckets) {
            if (b.count > 0) {
                sorted.push({ label: b.label, count: b.count });
            }
        }
        sorted.sort((a: Bucket, b: Bucket) => b.count - a.count);
        const kept: Bucket[] = [];
        let rest: number = 0;
        for (let i = 0; i < sorted.length; i++) {
            if (i < MAX_SLICES) {
                kept.push(sorted[i]);
            }
            else {
                rest += sorted[i].count;
            }
        }
        if (rest > 0) {
            kept.push({ label: '其他', count: rest });
        }
        const base: number = total > 0 ? total : 1;
        const slices: ProfileSlice[] = [];
        for (const b of kept) {
            slices.push({ label: b.label, count: b.count, ratio: b.count / base });
        }
        let sum: number = 0;
        for (const s of slices) {
            sum += s.count;
        }
        if (sum > 0 && sum !== total) {
            const normalized: ProfileSlice[] = [];
            for (const s of slices) {
                normalized.push({ label: s.label, count: s.count, ratio: s.count / sum });
            }
            return normalized;
        }
        return slices;
    }
    // 一句话画像摘要（界面展示）
    private static summary(confirmed: number, mats: MaterialStats, sessionCount: number, dims: ProfileDimension[], override: string): string {
        if (confirmed === 0 && mats.total === 0) {
            return '画像为空：请先在笔记页确认记录，或在「资料」页上传学习资料。';
        }
        let vark: string = '样本不足';
        let course: string = '未知课程';
        let scene: string = '未知';
        for (const d of dims) {
            if (d.key === ProfileDim.VARK && d.slices.length > 0) {
                vark = d.slices[0].label;
            }
            if (d.key === ProfileDim.COURSE && d.slices.length > 0) {
                course = d.slices[0].label;
            }
            if (d.key === ProfileDim.SCENE && d.slices.length > 0) {
                scene = d.slices[0].label + ' ' + Math.round(d.slices[0].ratio * 100).toString() + '%';
            }
        }
        const cal: string = override.length > 0 ? '（已校准）' : '（推断值，可校准）';
        return '已确认 ' + confirmed.toString() + ' 条记录、上传 ' + mats.total.toString() +
            ' 份资料（' + sessionCount.toString() + ' 个会话）；主导偏向 ' + vark + cal +
            '；主要课程：' + course + '；主要场景：' + scene + '。';
    }
    // 【需求 1 核心】紧凑上下文：落盘保存，每次调用大模型直接读取。
    // 只保留最关键的推断结论（约 300~500 字），不展开全部扇区、不发送原始笔记，
    // 相比每次重新统计并注入全量画像，显著减少上下文 token 与重复计算。
    static compact(profile: LearnerProfile): string {
        let text: string = '【学习者画像 · 本机快照，端侧统计，非云端生成】\n';
        text = text + '已确认记录 ' + profile.confirmedNoteCount.toString() + ' 条 / 上传资料 ' +
            profile.materialCount.toString() + ' 份；样本充足：' +
            (profile.sampleEnough ? '是' : '否（请保守回答）') + '\n';
        let dominantVark: string = '';
        let dominantCourse: string = '';
        let dominantScene: string = '';
        let topTerms: string = '';
        let topWeak: string = '';
        let topTime: string = '';
        for (const d of profile.dimensions) {
            if (d.slices.length === 0) {
                continue;
            }
            const head: string = d.slices[0].label + ' ' +
                Math.round(d.slices[0].ratio * 100).toString() + '%';
            if (d.key === ProfileDim.VARK) {
                dominantVark = head;
            }
            else if (d.key === ProfileDim.COURSE) {
                dominantCourse = head;
            }
            else if (d.key === ProfileDim.SCENE) {
                dominantScene = head;
            }
            else if (d.key === ProfileDim.TERM) {
                topTerms = d.slices[0].label + '、' + (d.slices.length > 1 ? d.slices[1].label : '');
            }
            else if (d.key === ProfileDim.WEAK) {
                topWeak = head;
            }
            else if (d.key === ProfileDim.TIME) {
                topTime = head;
            }
        }
        if (dominantVark.length > 0) {
            text = text + '学习偏向：' + dominantVark + '【推断值，用户可校准】\n';
        }
        if (dominantCourse.length > 0) {
            text = text + '主要课程：' + dominantCourse + '\n';
        }
        if (dominantScene.length > 0) {
            text = text + '学习场景：' + dominantScene + '（规划须区分课堂内 / 课下）\n';
        }
        if (topTerms.length > 0) {
            text = text + '高频知识点：' + topTerms + '\n';
        }
        if (topWeak.length > 0) {
            text = text + '薄弱环节：' + topWeak + '\n';
        }
        if (topTime.length > 0) {
            text = text + '主要学习时段：' + topTime + '\n';
        }
        if (profile.materialCount > 0) {
            let lang: string = '';
            for (const d of profile.dimensions) {
                if (d.key === ProfileDim.MATERIAL && d.slices.length > 0) {
                    lang = d.slices[0].label + ' ' + Math.round(d.slices[0].ratio * 100).toString() + '%';
                }
            }
            text = text + '资料偏好：' + (lang.length > 0 ? lang : '暂无统计') + '\n';
        }
        if (profile.varkOverride.length > 0) {
            text = text + '用户校准偏向：' + profile.varkOverride + '\n';
        }
        // 硬上限保护
        if (text.length > 700) {
            text = text.substring(0, 700) + '\n（画像已截断）';
        }
        return text;
    }
}
