import type { LLMMessage } from './CloudLLMService';
import { ProfileDim } from "@bundle:com.flownote.learning/entry/ets/model/LearnerProfile";
import type { LearnerProfile, ProfileDimension } from "@bundle:com.flownote.learning/entry/ets/model/LearnerProfile";
export interface PromptBundle {
    messages: LLMMessage[];
    usedDimensions: string[];
    citation: string;
}
const BASE_SYSTEM: string = '你是「接力式 AI 学习流」的学习规划助手。用户画像由设备端统计生成并保存在用户本机，' +
    '不是你的推断，也不是端侧模型生成的文本。你只可依据给定画像作答，' +
    '不得编造画像中不存在的课程、分数、偏好或学习记录。\n' +
    '回答要求：\n' +
    '1. 用中文，分条给出可执行的建议，控制在 450 字以内；\n' +
    '2. 每条建议说明依据了哪个画像维度（例如「依据：薄弱环节」）；\n' +
    '3. 涉及学习安排时，必须明确区分「课堂内」与「课下」两类场景分别给建议；\n' +
    '4. 若画像样本不足或某维度为空，明确说明不确定，不要给出强断言；\n' +
    '5. 你运行在云端，回答会被界面标注为「云端生成」；不要声称是端侧推理。';
export class PromptBuilder {
    // 按问题关键词挑选要注入的维度：这就是界面上「引用了哪些画像维度」的依据
    static pickDimensions(question: string, profile: LearnerProfile): string[] {
        const q: string = question;
        const picked: string[] = [];
        if (q.indexOf('时段') >= 0 || q.indexOf('时间') >= 0 || q.indexOf('什么时') >= 0 ||
            q.indexOf('安排') >= 0 || q.indexOf('作息') >= 0) {
            picked.push(ProfileDim.TIME);
        }
        if (q.indexOf('薄弱') >= 0 || q.indexOf('难点') >= 0 || q.indexOf('不会') >= 0 ||
            q.indexOf('错题') >= 0 || q.indexOf('补') >= 0) {
            picked.push(ProfileDim.WEAK);
            picked.push(ProfileDim.MASTERY);
        }
        if (q.indexOf('知识点') >= 0 || q.indexOf('术语') >= 0 || q.indexOf('重点') >= 0 ||
            q.indexOf('复习什么') >= 0 || q.indexOf('课程') >= 0) {
            picked.push(ProfileDim.TERM);
            picked.push(ProfileDim.COURSE);
        }
        if (q.indexOf('偏向') >= 0 || q.indexOf('适合') >= 0 || q.indexOf('怎么学') >= 0 ||
            q.indexOf('方式') >= 0 || q.indexOf('视觉') >= 0 || q.indexOf('听觉') >= 0) {
            picked.push(ProfileDim.VARK);
        }
        if (q.indexOf('课堂') >= 0 || q.indexOf('课下') >= 0 || q.indexOf('课后') >= 0 ||
            q.indexOf('预习') >= 0 || q.indexOf('校内') >= 0) {
            picked.push(ProfileDim.SCENE);
        }
        if (q.indexOf('资料') >= 0 || q.indexOf('论文') >= 0 || q.indexOf('外文') >= 0 ||
            q.indexOf('阅读') >= 0 || q.indexOf('教材') >= 0) {
            picked.push(ProfileDim.MATERIAL);
        }
        // 默认：全部维度（保证「深刻理解用户学习偏向」始终有画像上下文）
        if (picked.length === 0) {
            return ProfileDim.all();
        }
        if (picked.indexOf(ProfileDim.VARK) < 0) {
            picked.push(ProfileDim.VARK);
        }
        if (picked.indexOf(ProfileDim.SCENE) < 0) {
            picked.push(ProfileDim.SCENE);
        }
        return picked;
    }
    // 全量明细序列化（保留给需要展示完整切片口径的场景，主链路不再使用）
    static serialize(profile: LearnerProfile, dims: string[]): string {
        let text: string = '【学习者画像 · 端侧统计，非云端生成】\n';
        text = text + '样本：' + profile.noteCount.toString() + ' 条已确认记录 / ' +
            profile.materialCount.toString() + ' 份资料；样本充足：' +
            (profile.sampleEnough ? '是' : '否（请保守回答）') + '\n';
        text = text + '摘要：' + profile.summary + '\n';
        for (const key of dims) {
            const dim: ProfileDimension | null = PromptBuilder.findDim(profile, key);
            if (dim === null) {
                continue;
            }
            text = text + '\n- ' + dim.label +
                (dim.inferred ? '【推断值，可校准】' : '【直接统计】') +
                '（权重 ' + dim.weight.toFixed(1) + '）：';
            if (dim.slices.length === 0) {
                text = text + '暂无数据';
                continue;
            }
            const parts: string[] = [];
            for (const s of dim.slices) {
                parts.push(s.label + ' ' + Math.round(s.ratio * 100).toString() + '%（' +
                    s.count.toString() + '）');
            }
            text = text + parts.join('、');
        }
        if (text.length > 1900) {
            text = text.substring(0, 1900) + '\n（画像已截断以控制长度）';
        }
        return text;
    }
    private static findDim(profile: LearnerProfile, key: string): ProfileDimension | null {
        for (const d of profile.dimensions) {
            if (d.key === key) {
                return d;
            }
        }
        return null;
    }
    static citation(dims: string[]): string {
        const labels: string[] = [];
        for (const key of dims) {
            labels.push(ProfileDim.label(key));
        }
        return '本次引用画像维度：' + (labels.length > 0 ? labels.join('、') : '无');
    }
    // 【需求 1】紧凑上下文：直接用落盘快照里的 compact，而不是每次展开全量明细。
    // 仅在当前问题命中少量维度时，追加这些维度的明细，兼顾精度与 token 开销。
    private static compactContext(profile: LearnerProfile, dims: string[]): string {
        let text: string = profile.compact.length > 0
            ? profile.compact : PromptBuilder.serialize(profile, ProfileDim.all());
        if (dims.length > 0 && dims.length < ProfileDim.all().length) {
            const labels: string[] = [];
            for (const key of dims) {
                labels.push(ProfileDim.label(key));
            }
            text = text + '\n本次问题重点参考：' + labels.join('、') +
                '。若需要这些维度的具体占比，可按画像中对应条目引用，不得自行编造数值。';
        }
        return text;
    }
    // 完整的规划问答系统提示词：约束 + 紧凑画像。
    // 直接问答与 SkillOrchestrator 两阶段编排共用同一份，避免两条路径行为不一致。
    static planSystem(profile: LearnerProfile, dims: string[]): string {
        return BASE_SYSTEM + '\n\n' + PromptBuilder.compactContext(profile, dims);
    }
    // 学习规划问答（供画像页问答区使用）
    static plan(question: string, profile: LearnerProfile): PromptBundle {
        const dims: string[] = PromptBuilder.pickDimensions(question, profile);
        const system: string = PromptBuilder.planSystem(profile, dims);
        const messages: LLMMessage[] = [
            { role: 'system', content: system },
            { role: 'user', content: question }
        ];
        return { messages: messages, usedDimensions: dims, citation: PromptBuilder.citation(dims) };
    }
    // 疑难点主动发现：结构化 JSON 输出
    // 约束 quote 必须是笔记原文连续子串，防止模型凭空生成
    static doubt(noteText: string, profile: LearnerProfile): PromptBundle {
        const dims: string[] = [ProfileDim.VARK, ProfileDim.WEAK, ProfileDim.TERM,
            ProfileDim.COURSE, ProfileDim.SCENE, ProfileDim.MATERIAL];
        const system: string = '你是学习疑点发现助手。给定一条用户新上传的笔记与他的学习者画像，' +
            '指出这条笔记中「结合该用户画像，最可能成为疑难点/易错点」的位置。\n' +
            '严格输出 JSON 对象，不要 Markdown、不要解释文字，格式：\n' +
            '{"items":[{"quote":"原文片段","reason":"为什么对该用户可能是疑点",' +
            '"dimension":"引用的画像维度键","suggestion":"建议如何核实"}]}\n' +
            '硬性约束：\n' +
            '1. quote 必须是所给笔记原文中的连续子串，逐字出现，禁止改写、概括或编造；\n' +
            '2. 最多 3 条；若没有足够依据，返回 {"items":[]}；\n' +
            '3. dimension 只能是 vark/course/term/weak/mastery/time/scene/material 之一；\n' +
            '4. reason 必须说明用了画像里的哪一项证据，不得虚构用户数据；\n' +
            '5. 不得输出原文之外的新知识点当作已学内容。\n\n' +
            PromptBuilder.compactContext(profile, dims);
        const messages: LLMMessage[] = [
            { role: 'system', content: system },
            { role: 'user', content: '笔记原文：\n' + noteText }
        ];
        return { messages: messages, usedDimensions: dims, citation: PromptBuilder.citation(dims) };
    }
    // 【需求 2】资料整理：按用户画像偏好把资料分门别类（结构化 JSON）
    // 只发送资料「标题 + 短摘录 + 语言标记」，不发送全文；分类结果允许用户修改。
    static organize(materialsText: string, webContext: string, profile: LearnerProfile): PromptBundle {
        const dims: string[] = [ProfileDim.VARK, ProfileDim.COURSE, ProfileDim.TERM,
            ProfileDim.SCENE, ProfileDim.MATERIAL];
        let webPart: string = '本次未联网检索（未配置检索端点或检索失败），只能依据下列资料与画像整理。\n';
        if (webContext.length > 0) {
            webPart = '以下是本机检索到的公开资料摘录，可作为补充依据；引用时须标明来源标题，' +
                '不得把检索结果当作用户自己的学习记录：\n' + webContext + '\n';
        }
        const system: string = '你是学习资料整理助手。请依据用户画像，把给定资料按「符合该用户学习偏好的主题」分门别类。\n' +
            '严格输出 JSON 对象，不要 Markdown、不要解释文字，格式：\n' +
            '{"categories":[{"name":"分类名","itemIds":["资料id"],"reason":"为何这样分（须引用画像维度）"}],' +
            '"foreign":[{"itemId":"资料id","zhSummary":"中文摘要","terms":[{"en":"外文术语","zh":"中文释义"}]}],' +
            '"webUsed":false,"sources":[]}\n' +
            '硬性约束：\n' +
            '1. categories 最多 6 个；itemIds 中的 id 必须来自给定资料清单，禁止编造 id；\n' +
            '2. 每份资料只能归入 1 个分类；未归类的会被界面自动放入「未分类」；\n' +
            '3. reason 必须说明参考了哪个画像维度，不得虚构用户数据；\n' +
            '4. 仅对标记为「外文」的资料生成 foreign 条目（中文摘要 + 关键术语对照），最多 3 条术语；\n' +
            '5. webUsed 只在确实使用了上方检索资料时置 true，sources 填来源标题；否则保持 false，禁止编造来源；\n' +
            '6. 分类名用中文，简洁（不超过 10 字）；不得输出资料清单之外的新资料。\n\n' +
            webPart + '\n' + PromptBuilder.compactContext(profile, dims) +
            '\n\n资料清单：\n' + materialsText;
        const messages: LLMMessage[] = [
            { role: 'system', content: system },
            { role: 'user', content: '请按上述要求整理这些资料，只输出 JSON。' }
        ];
        return { messages: messages, usedDimensions: dims, citation: PromptBuilder.citation(dims) };
    }
    // 【需求 3】定期目标 → 个性化学习计划
    // 【需求 4】必须把计划拆成「课堂内」与「课下」两段，对应用户的场景分布。
    static goalPlan(goalText: string, profile: LearnerProfile): PromptBundle {
        const dims: string[] = PromptBuilder.pickDimensions(goalText, profile);
        const system: string = BASE_SYSTEM + '\n\n' +
            '现在请为用户的「定期学习目标」生成一份可执行的周期计划，硬性要求：\n' +
            '1. 必须分成【课堂内】与【课下】两个小节，每节至少 2 条具体行动；\n' +
            '2. 结合画像中的学习偏向、主要课程、薄弱环节、学习时段与场景分布来安排；\n' +
            '3. 按目标周期给出时间分配（如每周几次、每次多少分钟），不要超出用户设定的时长；\n' +
            '4. 每条行动标注依据的画像维度；总长度控制在 500 字以内；\n' +
            '5. 不编造用户没有的课程、成绩或已完成进度。' +
            '\n\n' + PromptBuilder.compactContext(profile, dims);
        const messages: LLMMessage[] = [
            { role: 'system', content: system },
            { role: 'user', content: '目标：' + goalText }
        ];
        return { messages: messages, usedDimensions: dims, citation: PromptBuilder.citation(dims) };
    }
}
