import pdfService from "@hms:officeservice.pdfservice";
import zlib from "@ohos:zlib";
import type { BusinessError } from "@ohos:base";
import fileIo from "@ohos:file.fs";
export interface DocumentParseResult {
    success: boolean;
    text: string;
    kind: string; // 'pdf' | 'docx' | 'pptx'
    message: string;
}
export class DocumentParseService {
    // 根据扩展名分发
    static async parse(sandboxPath: string, suffix: string): Promise<DocumentParseResult> {
        if (suffix === 'pdf') {
            return DocumentParseService.parsePdf(sandboxPath);
        }
        if (suffix === 'docx') {
            return await DocumentParseService.parseOoxml(sandboxPath, 'word/document.xml', 'w:t', 'docx');
        }
        if (suffix === 'pptx') {
            return await DocumentParseService.parsePptxSlides(sandboxPath);
        }
        return { success: false, text: '', kind: suffix, message: '暂不支持的文档格式：' + suffix };
    }
    // ---- PDF：系统 PDFService 逐页提取文本 ----
    private static parsePdf(path: string): DocumentParseResult {
        const doc: pdfService.PdfDocument = new pdfService.PdfDocument();
        try {
            const result: pdfService.ParseResult = doc.loadDocument(path);
            if (result !== pdfService.ParseResult.PARSE_SUCCESS) {
                return {
                    success: false, text: '', kind: 'pdf',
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
            return { success: true, text: text.trim(), kind: 'pdf', message: 'PDF 解析成功（' + count.toString() + ' 页）' };
        }
        catch (error) {
            const e: BusinessError = error as BusinessError;
            return { success: false, text: '', kind: 'pdf', message: 'PDF 解析异常：' + e.message };
        }
        finally {
            try {
                doc.releaseDocument();
            }
            catch (e) { /* 释放失败忽略 */ }
        }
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
                return { success: false, text: '', kind: kind, message: '未解析到正文文字（可能为纯图片/扫描件）' };
            }
            return { success: true, text: text, kind: kind, message: kind + ' 解析成功' };
        }
        catch (error) {
            const e: BusinessError = error as BusinessError;
            DocumentParseService.cleanup(extractDir);
            return { success: false, text: '', kind: kind, message: kind + ' 解析异常：' + e.message };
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
                return { success: false, text: '', kind: 'pptx', message: '未解析到正文文字（可能为纯图片幻灯片）' };
            }
            return { success: true, text: text, kind: 'pptx', message: 'PPT 解析成功（' + found.toString() + ' 页）' };
        }
        catch (error) {
            const e: BusinessError = error as BusinessError;
            DocumentParseService.cleanup(extractDir);
            return { success: false, text: '', kind: 'pptx', message: 'PPT 解析异常：' + e.message };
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
