import media from "@ohos:multimedia.media";
import fileIo from "@ohos:file.fs";
import type { BusinessError } from "@ohos:base";
export interface MediaMetadataResult {
    success: boolean;
    title: string;
    duration: string; // 已格式化为 mm:ss（若可解析）
    mimeType: string;
    sampleRate: string;
    trackCount: string;
    hasAudio: string;
    hasVideo: string;
    message: string;
}
export class MediaImportService {
    static async extractMetadata(sandboxPath: string): Promise<MediaMetadataResult> {
        let file: fileIo.File | null = null;
        try {
            file = fileIo.openSync(sandboxPath, fileIo.OpenMode.READ_ONLY);
            const stat: fileIo.Stat = fileIo.statSync(file.fd);
            const extractor: media.AVMetadataExtractor = await media.createAVMetadataExtractor();
            try {
                extractor.fdSrc = { fd: file.fd, offset: 0, length: stat.size };
                const meta: media.AVMetadata = await extractor.fetchMetadata();
                return {
                    success: true,
                    title: meta.title !== undefined ? meta.title : '',
                    duration: MediaImportService.formatDuration(meta.duration !== undefined ? meta.duration : ''),
                    mimeType: meta.mimeType !== undefined ? meta.mimeType : '',
                    sampleRate: meta.sampleRate !== undefined ? meta.sampleRate : '',
                    trackCount: meta.trackCount !== undefined ? meta.trackCount : '',
                    hasAudio: meta.hasAudio !== undefined ? meta.hasAudio : '',
                    hasVideo: meta.hasVideo !== undefined ? meta.hasVideo : '',
                    message: '元数据提取成功'
                };
            }
            finally {
                await extractor.release();
            }
        }
        catch (error) {
            const e: BusinessError = error as BusinessError;
            return {
                success: false,
                title: '', duration: '', mimeType: '', sampleRate: '', trackCount: '',
                hasAudio: '', hasVideo: '',
                message: '元数据提取失败：' + e.message
            };
        }
        finally {
            if (file !== null) {
                try {
                    fileIo.closeSync(file);
                }
                catch (e) { /* 忽略 */ }
            }
        }
    }
    // 把元数据拼成一段可读摘要，作为音视频笔记的正文
    static summarize(m: MediaMetadataResult, fileName: string): string {
        const lines: string[] = ['已导入音视频：' + fileName];
        if (m.title.length > 0) {
            lines.push('标题：' + m.title);
        }
        if (m.duration.length > 0) {
            lines.push('时长：' + m.duration);
        }
        if (m.mimeType.length > 0) {
            lines.push('格式：' + m.mimeType);
        }
        if (m.sampleRate.length > 0) {
            lines.push('采样率：' + m.sampleRate + ' Hz');
        }
        if (m.trackCount.length > 0) {
            lines.push('轨道数：' + m.trackCount);
        }
        return lines.join('\n');
    }
    // 时长字符串格式化：AVMetadata.duration 通常是毫秒字符串，转成 mm:ss；无法解析时原样返回
    private static formatDuration(raw: string): string {
        if (raw.length === 0) {
            return '';
        }
        const ms: number = parseInt(raw, 10);
        if (!isNaN(ms) && ms > 0) {
            const totalSec: number = Math.floor(ms / 1000);
            const m: number = Math.floor(totalSec / 60);
            const s: number = totalSec % 60;
            const mm: string = m < 10 ? '0' + m.toString() : m.toString();
            const ss: string = s < 10 ? '0' + s.toString() : s.toString();
            return mm + ':' + ss;
        }
        return raw;
    }
}
