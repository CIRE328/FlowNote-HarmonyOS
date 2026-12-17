// DataModels.ets
// 数据模型层：所有字段都带默认值，符合 ArkTS 严格类型要求。
// 设计要点（对应赛题通用要求）：
//  - 每条笔记保留 source/sourceRef -> 数据可溯源
//  - confidence 置信度 -> 推断有依据、可解释
//  - verify 校验状态 -> 可检查、可修正
export enum NoteSource {
    AUDIO = "audio",
    OCR = "ocr",
    HANDWRITING = "handwriting",
    PHOTO = "photo",
    RECORDING = "recording",
    DOCUMENT = "document",
    MEDIA = "media",
    TRANSLATION = "translation" // 云端大模型翻译
}
// 素材类型：用于区分笔记是否附带真实媒体文件
export enum MediaType {
    NONE = "none",
    IMAGE = "image",
    AUDIO = "audio",
    VIDEO = "video",
    DOCUMENT = "document"
}
export enum VerifyState {
    UNCHECKED = "unchecked",
    CONFIRMED = "confirmed",
    CORRECTED = "corrected",
    DOUBT = "doubt"
}
// 复习卡类型：复习卡 / 错题卡
export enum CardKind {
    REVIEW = "review",
    WRONG = "wrong"
}
// 学习场景：区分课堂内与课下（赛题「让课堂内外的学习更有效」）
// 以会话为单位标记，笔记继承其所属会话的场景。
export enum StudyScene {
    IN_CLASS = "in_class",
    AFTER_CLASS = "after_class"
}
export class SceneUtil {
    static label(scene: string): string {
        return scene === StudyScene.AFTER_CLASS ? '课下' : '课堂';
    }
    static all(): string[] {
        return [StudyScene.IN_CLASS, StudyScene.AFTER_CLASS];
    }
    // 兼容旧数据：未知值一律按「课堂」处理
    static normalize(raw: string): string {
        return raw === StudyScene.AFTER_CLASS ? StudyScene.AFTER_CLASS : StudyScene.IN_CLASS;
    }
}
// 术语标签在字符串里的分隔符（便于 Preferences 序列化）
export const TAG_SEP: string = ';';
@Observed
export class NoteItem {
    id: string = '';
    text: string = '';
    originalText: string = '';
    source: NoteSource = NoteSource.AUDIO;
    sourceRef: string = '';
    timestamp: number = 0; // 相对课堂开始的时间（毫秒），多模态对齐的时间轴基准
    confidence: number = 1; // 0~1，AI 对识别结果的置信度
    verify: VerifyState = VerifyState.UNCHECKED;
    mediaUri: string = ''; // 真实素材路径（拍照返回 URI / 录音沙箱路径）
    mediaType: MediaType = MediaType.NONE;
    editHistory: string = ''; // 修正留痕：每次修正一行
    tags: string = ''; // 端侧 NLP 抽出的术语/实体标签，以 TAG_SEP 分隔
    constructor(id: string, text: string, source: NoteSource, sourceRef: string, timestamp: number, confidence: number) {
        this.id = id;
        this.text = text;
        this.originalText = text;
        this.source = source;
        this.sourceRef = sourceRef;
        this.timestamp = timestamp;
        this.confidence = confidence;
        this.verify = confidence < 0.75 ? VerifyState.DOUBT : VerifyState.UNCHECKED;
    }
    sourceLabel(): string {
        if (this.source === NoteSource.AUDIO) {
            return '语音转写';
        }
        if (this.source === NoteSource.OCR) {
            return '板书识别';
        }
        if (this.source === NoteSource.PHOTO) {
            return '现场拍照';
        }
        if (this.source === NoteSource.RECORDING) {
            return '现场录音';
        }
        if (this.source === NoteSource.DOCUMENT) {
            return '文档解析';
        }
        if (this.source === NoteSource.MEDIA) {
            return '音视频';
        }
        if (this.source === NoteSource.TRANSLATION) {
            return '翻译';
        }
        return '手写笔记';
    }
    hasMedia(): boolean {
        return this.mediaUri.length > 0;
    }
    verifyLabel(): string {
        if (this.verify === VerifyState.CONFIRMED) {
            return '已核对';
        }
        if (this.verify === VerifyState.CORRECTED) {
            return '已修正';
        }
        if (this.verify === VerifyState.DOUBT) {
            return '待确认';
        }
        return '未核对';
    }
    confidencePercent(): number {
        return Math.round(this.confidence * 100);
    }
    // 相对会话开始的时间码，用于时间轴展示
    timeText(): string {
        return formatTime(this.timestamp);
    }
    // 是否被修正过
    hasHistory(): boolean {
        return this.editHistory.length > 0;
    }
    // 修正历史的行数组
    historyLines(): string[] {
        if (this.editHistory.length === 0) {
            return [];
        }
        return this.editHistory.split('\n');
    }
    // 术语/实体标签数组（端侧 NLP 产出）
    tagList(): string[] {
        if (this.tags.length === 0) {
            return [];
        }
        const result: string[] = [];
        for (const item of this.tags.split(TAG_SEP)) {
            const trimmed: string = item.trim();
            if (trimmed.length > 0) {
                result.push(trimmed);
            }
        }
        return result;
    }
    hasTags(): boolean {
        return this.tags.length > 0;
    }
    // 修正内容并留痕（记录原文 → 新文 + 时间）
    applyCorrection(newText: string): void {
        const trimmed: string = newText.trim();
        if (trimmed.length === 0 || trimmed === this.text) {
            return;
        }
        if (this.originalText.length === 0) {
            this.originalText = this.text;
        }
        const line: string = '「' + this.text + '」→「' + trimmed + '」 ' + formatClock();
        this.editHistory = this.editHistory.length > 0
            ? this.editHistory + '\n' + line : line;
        this.text = trimmed;
        this.verify = VerifyState.CORRECTED;
    }
}
@Observed
export class StudySession {
    id: string = '';
    title: string = '';
    course: string = '';
    createdAt: number = 0;
    device: string = '手机';
    scene: string = StudyScene.IN_CLASS; // 课堂 / 课下，默认课堂
    notes: NoteItem[] = [];
    constructor(id: string, title: string, course: string, createdAt: number, device: string) {
        this.id = id;
        this.title = title;
        this.course = course;
        this.createdAt = createdAt;
        this.device = device;
    }
    sceneLabel(): string {
        return SceneUtil.label(this.scene);
    }
    noteCount(): number {
        return this.notes.length;
    }
    doubtCount(): number {
        let count = 0;
        for (const note of this.notes) {
            if (note.verify === VerifyState.DOUBT || note.verify === VerifyState.UNCHECKED) {
                count++;
            }
        }
        return count;
    }
}
@Observed
export class ReviewCard {
    id: string = '';
    question: string = '';
    answer: string = '';
    sourceNoteId: string = '';
    sourceRef: string = '';
    mastery: number = 0; // 0/1/2/3：未掌握 -> 已掌握
    reviewCount: number = 0;
    kind: CardKind = CardKind.REVIEW; // 复习卡 / 错题卡
    constructor(id: string, question: string, answer: string, sourceNoteId: string, sourceRef: string) {
        this.id = id;
        this.question = question;
        this.answer = answer;
        this.sourceNoteId = sourceNoteId;
        this.sourceRef = sourceRef;
        this.mastery = 0;
        this.reviewCount = 0;
    }
    masteryLabel(): string {
        if (this.mastery >= 3) {
            return '已掌握';
        }
        if (this.mastery === 2) {
            return '基本掌握';
        }
        if (this.mastery === 1) {
            return '需巩固';
        }
        return '未复习';
    }
}
// 时间格式化：把毫秒转成 mm:ss，用于时间轴与来源标注
export function formatTime(ms: number): string {
    const totalSeconds: number = Math.floor(ms / 1000);
    const minutes: number = Math.floor(totalSeconds / 60);
    const seconds: number = totalSeconds % 60;
    const mm: string = minutes < 10 ? '0' + minutes.toString() : minutes.toString();
    const ss: string = seconds < 10 ? '0' + seconds.toString() : seconds.toString();
    return mm + ':' + ss;
}
// 当前时刻 HH:mm:ss，用于修正留痕
export function formatClock(): string {
    const d = new Date();
    const pad = (n: number): string => (n < 10 ? '0' + n.toString() : n.toString());
    return pad(d.getHours()) + ':' + pad(d.getMinutes()) + ':' + pad(d.getSeconds());
}
