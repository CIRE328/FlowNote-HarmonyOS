import pdfService from "@hms:officeservice.pdfservice";
import type image from "@ohos:multimedia.image";
import zlib from "@ohos:zlib";
import type { BusinessError } from "@ohos:base";
import fileIo from "@ohos:file.fs";
import { AICapabilityService } from "@bundle:com.flownote.learning/entry/ets/model/AICapabilityService";
import type { OcrResult } from "@bundle:com.flownote.learning/entry/ets/model/AICapabilityService";
export interface DocumentParseResult {
    success: boolean;
    text: string;
    kind: string; // 'pdf' | 'docx' | 'pptx'
    message: string;
    ocrUsed: boolean; // 是否由扫描件 OCR 兜底识别得到
}
const MAX_OCR_PAGES: number = 12;
export class DocumentParseService {
    // 根据扩展名分发
    static async parse(sandboxPath: string, suffix: string): Promise<DocumentParseResult> {
        if (suffix === 'pdf') {
            return await DocumentParseService.parsePdf(sandboxPath);
        }
        if (suffix === 'docx') {
            return await DocumentParseService.parseOoxml(sandboxPath, 'word/document.xml', 'w:t', 'docx');
        }
        if (suffix === 'pptx') {
            return await DocumentParseService.parsePptxSlides(sandboxPath);
        }
        return { success: false, text: '', kind: suffix, message: '暂不支持的文档格式：' + suffix, ocrUsed: false };
    }
    // ---- PDF：系统 PDFService 逐页提取文本；无文字层时自动转 OCR ----
    private static async parsePdf(path: string): Promise<DocumentParseResult> {
        const doc: pdfService.PdfDocument = new pdfService.PdfDocument();
        try {
            const result: pdfService.ParseResult = doc.loadDocument(path);
            if (result !== pdfService.ParseResult.PARSE_SUCCESS) {
                return {
                    success: false, text: '', kind: 'pdf', ocrUsed: false,
                    message: 'PDF 解析失败（' + DocumentParseService.pdfError(result) + '）'
                };
            }
            const count: number = doc.getPageCount();
            let text: string = '';
            for (let i = 0; i < count; i++) {
                const page: pdfService.PdfPage = doc.getPage(i);
                text += page.getTextContent();
                text += '\n';
                page.release();
            }
            if (text.trim().length > 0) {
                return {
                    success: true, text: text.trim(), kind: 'pdf', ocrUsed: false,
                    message: 'PDF 解析成功（' + count.toString() + ' 页）'
                };
            }
            // 文字层为空：判定为扫描件/图片型 PDF，逐页渲染后走端侧 OCR
            return await DocumentParseService.ocrPdfPages(doc, count);
        }
        catch (error) {
            const e: BusinessError = error as BusinessError;
            return { success: false, text: '', kind: 'pdf', message: 'PDF 解析异常：' + e.message, ocrUsed: false };
        }
        finally {
            try {
                doc.releaseDocument();
            }
            catch (e) { /* 释放失败忽略 */ }
        }
    }
    // 扫描件/图片型 PDF：逐页渲染为 PixelMap 后调用端侧 OCR
    private static async ocrPdfPages(doc: pdfService.PdfDocument, pageCount: number): Promise<DocumentParseResult> {
        const limit: number = Math.min(pageCount, MAX_OCR_PAGES);
        let ocrText: string = '';
        let okPages: number = 0;
        let ocrUnavailable: boolean = false;
        for (let i = 0; i < limit; i++) {
            let page: pdfService.PdfPage | null = null;
            let pm: image.PixelMap | null = null;
            try {
                page = doc.getPage(i);
                pm = page.getPagePixelMap();
                const recognized: OcrResult = await AICapabilityService.recognizePixelMap(pm);
                if (!recognized.success) {
                    ocrUnavailable = true;
                }
                else if (recognized.text.trim().length > 0) {
                    ocrText += recognized.text.trim() + '\n';
                    okPages++;
                }
            }
            catch (error) {
                // 单页渲染/识别异常：记录后继续其他页
                const e: BusinessError = error as BusinessError;
                console.warn('[FlowNote] pdf ocr page ' + i.toString() + ' failed: ' + e.message);
            }
            finally {
                if (pm !== null) {
                    try {
                        await pm.release();
                    }
                    catch (e) { /* 忽略 */ }
                }
                if (page !== null) {
                    try {
                        page.release();
                    }
                    catch (e) { /* 忽略 */ }
                }
            }
            if (ocrUnavailable && okPages === 0) {
                // 首个可渲染页面就提示 OCR 不可用，通常为设备不支持端侧 OCR，直接结束
                break;
            }
        }
        if (ocrText.trim().length > 0) {
            let body: string = ocrText.trim();
            const msg: string = 'PDF 无文字层，已自动 OCR 识别（' + okPages.toString() + ' 页' +
                (pageCount > limit ? '，仅前 ' + limit.toString() + ' 页' : '') + '）';
            if (pageCount > limit) {
                body += '\n…（共 ' + pageCount.toString() + ' 页，仅识别前 ' + limit.toString() + ' 页）';
            }
            return { success: true, text: body, kind: 'pdf', message: msg, ocrUsed: true };
        }
        const failMsg: string = ocrUnavailable
            ? '该 PDF 为扫描件/图片型，当前设备端侧 OCR 不可用，未能识别出文字'
            : '该 PDF 为扫描件/图片型，端侧 OCR 未识别出文字（可能页面模糊或无文字）';
        return { success: false, text: '', kind: 'pdf', message: failMsg, ocrUsed: true };
    }
    private static pdfError(result: pdfService.ParseResult): string {
        if (result === pdfService.ParseResult.PARSE_ERROR_PASSWORD) {
            return '密码错误';
        }
        if (result === pdfService.ParseResult.PARSE_ERROR_FORMAT) {
            return '格式错误';
        }
        if (result === pdfService.ParseResult.PARSE_ERROR_FILE) {
            return '文件读取失败';
        }
        return '错误码 ' + result.toString();
    }
    // ---- DOCX：解压 zip 容器，抽取 word/document.xml 的 <w:t> 文本 ----
    private static async parseOoxml(path: string, entry: string, tag: string, kind: string): Promise<DocumentParseResult> {
        const extractDir: string = path + '_x';
        try {
            await zlib.decompressFile(path, extractDir);
            const xml: string = fileIo.readTextSync(extractDir + '/' + entry);
            const text: string = DocumentParseService.extractTags(xml, tag);
            DocumentParseService.cleanup(extractDir);
            if (text.trim().length === 0) {
                return { success: false, text: '', kind: kind, message: '未解析到正文文字（可能为纯图片/扫描件）', ocrUsed: false };
            }
            return { success: true, text: text, kind: kind, message: kind + ' 解析成功', ocrUsed: false };
        }
        catch (error) {
            const e: BusinessError = error as BusinessError;
            DocumentParseService.cleanup(extractDir);
            return { success: false, text: '', kind: kind, message: kind + ' 解析异常：' + e.message, ocrUsed: false };
        }
    }
    // ---- PPTX：解压 zip 容器，抽取 ppt/slides/slide*.xml 的 <a:t> 文本 ----
    private static async parsePptxSlides(path: string): Promise<DocumentParseResult> {
        const extractDir: string = path + '_x';
        try {
            await zlib.decompressFile(path, extractDir);
            const slidesDir: string = extractDir + '/ppt/slides';
            const files: string[] = fileIo.listFileSync(slidesDir);
            let text: string = '';
            let found: number = 0;
            for (const name of files) {
                if (name.startsWith('slide') && name.endsWith('.xml')) {
                    const xml: string = fileIo.readTextSync(slidesDir + '/' + name);
                    text += DocumentParseService.extractTags(xml, 'a:t');
                    text += '\n';
                    found++;
                }
            }
            DocumentParseService.cleanup(extractDir);
            if (text.trim().length === 0) {
                return { success: false, text: '', kind: 'pptx', message: '未解析到正文文字（可能为纯图片幻灯片）', ocrUsed: false };
            }
            return { success: true, text: text, kind: 'pptx', message: 'PPT 解析成功（' + found.toString() + ' 页）', ocrUsed: false };
        }
        catch (error) {
            const e: BusinessError = error as BusinessError;
            DocumentParseService.cleanup(extractDir);
            return { success: false, text: '', kind: 'pptx', message: 'PPT 解析异常：' + e.message, ocrUsed: false };
        }
    }
    // 正则抽取 <tag ...>内容</tag> 的文本内容
    private static extractTags(xml: string, tag: string): string {
        const pattern: RegExp = new RegExp('<' + tag + '[^>]*>([^<]*)</' + tag + '>', 'g');
        let text: string = '';
        let m: RegExpExecArray | null = pattern.exec(xml);
        while (m !== null) {
            text += m[1];
            m = pattern.exec(xml);
        }
        return text;
    }
    // 递归删除解压目录（解压出的临时文件用完即清）
    private static cleanup(dir: string): void {
        try {
            DocumentParseService.rmdirRecursive(dir);
        }
        catch (e) {
            // 清理失败不影响主流程
        }
    }
    private static rmdirRecursive(dir: string): void {
        const entries: string[] = fileIo.listFileSync(dir);
        for (const name of entries) {
            const p: string = dir + '/' + name;
            const stat: fileIo.Stat = fileIo.statSync(p);
            if (stat.isDirectory()) {
                DocumentParseService.rmdirRecursive(p);
            }
            else {
                fileIo.unlinkSync(p);
            }
        }
        fileIo.rmdirSync(dir);
    }
}
