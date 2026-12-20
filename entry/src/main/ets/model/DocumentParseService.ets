// DocumentParseService.ets
// 端侧文档解析：PDF / DOCX / PPTX 提取纯文本（不做排版还原）。
//
// 【能力来源（均已对照本机 HarmonyOS API 26 SDK 核实）】
//  - PDF：@kit.PDFKit 的 pdfService.PdfDocument.loadDocument() + PdfPage.getTextContent()（API 23+），
//         系统端侧提取，数据不出设备。
//  - 扫描件/图片型 PDF：文字层为空时，用 PdfPage.getPagePixelMap() 逐页渲染为 PixelMap，
//         再交给 Core Vision Kit 端侧 OCR 识别；仍识别不出则返回失败，由界面弹窗提示。
//  - DOCX/PPTX：二者本质是 zip 容器内的 OOXML。用 @ohos.zlib.decompressFile 解压到应用沙箱，
//         再以正则抽取 <w:t>（Word 正文）与 <a:t>（PPT 文本框）文本节点。
// 【数据诚实】PDF 中图片、水印里的文字官方不支持提取（返回空串）；Word/PPT 只取文本节点，
//         不含公式、图片、批注。这里属于「端侧规则解析 + 端侧 OCR」，不是云端 AI 生成。

import { t } from './I18nService';
import { pdfService } from '@kit.PDFKit';
import { image } from '@kit.ImageKit';
import { zlib, BusinessError, SuppressWarnings, SuppressWarningsType } from '@kit.BasicServicesKit';
import { fileIo } from '@kit.CoreFileKit';
import { AICapabilityService, OcrResult } from './AICapabilityService';

export interface DocumentParseResult {
  success: boolean;
  text: string;
  kind: string;   // 'pdf' | 'docx' | 'pptx'
  message: string;
  ocrUsed: boolean;   // 是否由扫描件 OCR 兜底识别得到
}

const MAX_OCR_PAGES: number = 12;
// 文字层提取页数上限：超长 PDF 只处理前若干页，避免一次性读完造成卡顿与内存压力
const MAX_TEXT_PAGES: number = 300;
// 单个 OOXML 文本节点文件读取上限（20MB）
const MAX_XML_BYTES: number = 20 * 1024 * 1024;

interface SlideFile {
  name: string;
  num: number;
}

@SuppressWarnings({ rules: [SuppressWarningsType.SYSCAP] })
export class DocumentParseService {
  private static extractSeq: number = 0;

  // 每次解压使用独立目录，避免并发解析同一文件时互相覆盖/清理
  private static extractDirFor(path: string): string {
    DocumentParseService.extractSeq++;
    return path + '_x_' + Date.now().toString() + '_' +
      DocumentParseService.extractSeq.toString();
  }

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
    return { success: false, text: '', kind: suffix, message: t("暂不支持的文档格式：") + suffix, ocrUsed: false };
  }

  // ---- PDF：系统 PDFService 逐页提取文本；无文字层时自动转 OCR ----
  private static async parsePdf(path: string): Promise<DocumentParseResult> {
    const doc: pdfService.PdfDocument = new pdfService.PdfDocument();
    try {
      const result: pdfService.ParseResult = doc.loadDocument(path);
      if (result !== pdfService.ParseResult.PARSE_SUCCESS) {
        return {
          success: false, text: '', kind: 'pdf', ocrUsed: false,
          message: t("PDF 解析失败（") + DocumentParseService.pdfError(result) + '）'
        };
      }
      const count: number = doc.getPageCount();
      const textPageCount: number = Math.min(count, MAX_TEXT_PAGES);
      let text: string = '';
      let failedPages: number = 0;
      for (let i = 0; i < textPageCount; i++) {
        let page: pdfService.PdfPage | null = null;
        try {
          page = doc.getPage(i);
          const pageText: Object | null | undefined =
            page.getTextContent() as Object | null | undefined;
          if (typeof pageText === 'string') {
            text += pageText;
          }
          text += '\n';
        } catch (pageError) {
          // 单页提取异常只跳过该页，不丢弃整份文档已提取的文本
          failedPages++;
        } finally {
          if (page !== null) {
            try { page.release(); } catch (e) { /* 释放失败忽略 */ }
          }
        }
      }
      if (text.trim().length > 0) {
        let body: string = text.trim();
        if (count > textPageCount) {
          body += t("\n…（共 ") + count.toString() + t(" 页，仅解析前 ") + textPageCount.toString() + t(" 页）");
        }
        let message: string = t("PDF 解析成功（") + textPageCount.toString() + t(" 页");
        if (count > textPageCount) {
          message += t("，共 ") + count.toString() + t(" 页仅解析前 ") + textPageCount.toString() + t(" 页");
        }
        if (failedPages > 0) {
          message += '，' + failedPages.toString() + t(" 页提取失败已跳过");
        }
        message += '）';
        return {
          success: true, text: body, kind: 'pdf', ocrUsed: false,
          message: message
        };
      }
      // 文字层为空：判定为扫描件/图片型 PDF，逐页渲染后走端侧 OCR
      return await DocumentParseService.ocrPdfPages(doc, count);
    } catch (error) {
      const e: BusinessError = error as BusinessError;
      return { success: false, text: '', kind: 'pdf', message: t("PDF 解析异常：") + e.message, ocrUsed: false };
    } finally {
      try { doc.releaseDocument(); } catch (e) { /* 释放失败忽略 */ }
    }
  }

  // 扫描件/图片型 PDF：逐页渲染为 PixelMap 后调用端侧 OCR
  private static async ocrPdfPages(doc: pdfService.PdfDocument,
                                   pageCount: number): Promise<DocumentParseResult> {
    const limit: number = Math.min(pageCount, MAX_OCR_PAGES);
    let ocrText: string = '';
    let okPages: number = 0;
    let failedPages: number = 0;
    let ocrUnavailable: boolean = false;
    for (let i = 0; i < limit; i++) {
      let page: pdfService.PdfPage | null = null;
      let pm: image.PixelMap | null = null;
      try {
        page = doc.getPage(i);
        pm = page.getPagePixelMap();
        const recognized: OcrResult = await AICapabilityService.recognizePixelMap(pm);
        if (!recognized.success) {
          // 区分「OCR 引擎不可用」与「单页识别失败」：仅前者提前结束，后者继续处理剩余页
          failedPages++;
          if (!AICapabilityService.isOcrAvailable()) {
            ocrUnavailable = true;
            break;
          }
        } else if (recognized.text.trim().length > 0) {
          // 成功识别的页即使为空也算正常处理，避免被当作能力失败
          okPages++;
          ocrText += recognized.text.trim() + '\n';
        } else {
          okPages++;
        }
      } catch (error) {
        // 单页渲染/识别异常：记录后继续其他页
        failedPages++;
        const e: BusinessError = error as BusinessError;
        console.warn('[FlowNote] pdf ocr page ' + i.toString() + ' failed: ' + e.message);
      } finally {
        if (pm !== null) {
          try { await pm.release(); } catch (e) { /* 忽略 */ }
        }
        if (page !== null) {
          try { page.release(); } catch (e) { /* 忽略 */ }
        }
      }
    }
    if (ocrText.trim().length > 0) {
      let body: string = ocrText.trim();
      let msg: string = t("PDF 无文字层，已自动 OCR 识别（") + okPages.toString() + t(" 页") +
        (failedPages > 0 ? t("，") + failedPages.toString() + t(" 页失败已跳过") : '') +
        (pageCount > limit ? t("，仅前 ") + limit.toString() + t(" 页") : '') + '）';
      if (pageCount > limit) {
        body += t("\n…（共 ") + pageCount.toString() + t(" 页，仅识别前 ") + limit.toString() + t(" 页）");
      }
      return { success: true, text: body, kind: 'pdf', message: msg, ocrUsed: true };
    }
    const failMsg: string = ocrUnavailable
      ? t("该 PDF 为扫描件/图片型，当前设备端侧 OCR 不可用，未能识别出文字")
      : t("该 PDF 为扫描件/图片型，端侧 OCR 未识别出文字（可能页面模糊或无文字）");
    return { success: false, text: '', kind: 'pdf', message: failMsg, ocrUsed: true };
  }

  private static pdfError(result: pdfService.ParseResult): string {
    if (result === pdfService.ParseResult.PARSE_ERROR_PASSWORD) {
      return t("密码错误");
    }
    if (result === pdfService.ParseResult.PARSE_ERROR_FORMAT) {
      return t("格式错误");
    }
    if (result === pdfService.ParseResult.PARSE_ERROR_FILE) {
      return t("文件读取失败");
    }
    return t("错误码 ") + result.toString();
  }

  // ---- DOCX：解压 zip 容器，抽取 word/document.xml 的 <w:t> 文本 ----
  private static async parseOoxml(path: string, entry: string, tag: string, kind: string): Promise<DocumentParseResult> {
    const extractDir: string = DocumentParseService.extractDirFor(path);
    try {
      await zlib.decompressFile(path, extractDir);
      const xml: string | null = DocumentParseService.readXmlText(extractDir + '/' + entry);
      if (xml === null) {
        DocumentParseService.cleanup(extractDir);
        return { success: false, text: '', kind: kind, message: t("文档正文过大，暂不支持解析"), ocrUsed: false };
      }
      // 按段落拆分后分别抽取文本并换行拼接，保留段落边界，避免正文粘连
      const text: string = DocumentParseService.extractParagraphs(xml, 'w:p', tag);
      DocumentParseService.cleanup(extractDir);
      if (text.trim().length === 0) {
        return { success: false, text: '', kind: kind, message: t("未解析到正文文字（可能为纯图片/扫描件）"), ocrUsed: false };
      }
      return { success: true, text: text, kind: kind, message: kind + t(" 解析成功"), ocrUsed: false };
    } catch (error) {
      const e: BusinessError = error as BusinessError;
      DocumentParseService.cleanup(extractDir);
      return { success: false, text: '', kind: kind, message: kind + t(" 解析异常：") + e.message, ocrUsed: false };
    }
  }

  // ---- PPTX：解压 zip 容器，抽取 ppt/slides/slide*.xml 的 <a:t> 文本 ----
  private static async parsePptxSlides(path: string): Promise<DocumentParseResult> {
    const extractDir: string = DocumentParseService.extractDirFor(path);
    try {
      await zlib.decompressFile(path, extractDir);
      const slidesDir: string = extractDir + '/ppt/slides';
      const files: string[] = fileIo.listFileSync(slidesDir);
      // listFileSync 返回顺序不保证按页码自然序（slide10 会排在 slide2 前），需按数字后缀排序
      const slides: SlideFile[] = [];
      for (const name of files) {
        if (name.startsWith('slide') && name.endsWith('.xml')) {
          const num: number = Number.parseInt(name.substring('slide'.length, name.length - '.xml'.length), 10);
          if (!Number.isNaN(num)) {
            slides.push({ name: name, num: num });
          }
        }
      }
      slides.sort((a: SlideFile, b: SlideFile) => a.num - b.num);
      let text: string = '';
      let found: number = 0;
      for (const slide of slides) {
        const xml: string | null = DocumentParseService.readXmlText(slidesDir + '/' + slide.name);
        if (xml === null) {
          continue;
        }
        // 按段落拆分，保留每页文本的段落换行
        text += DocumentParseService.extractParagraphs(xml, 'a:p', 'a:t');
        text += '\n';
        found++;
      }
      DocumentParseService.cleanup(extractDir);
      if (text.trim().length === 0) {
        return { success: false, text: '', kind: 'pptx', message: t("未解析到正文文字（可能为纯图片幻灯片）"), ocrUsed: false };
      }
      return { success: true, text: text, kind: 'pptx', message: t("PPT 解析成功（") + found.toString() + t(" 页）"), ocrUsed: false };
    } catch (error) {
      const e: BusinessError = error as BusinessError;
      DocumentParseService.cleanup(extractDir);
      return { success: false, text: '', kind: 'pptx', message: t("PPT 解析异常：") + e.message, ocrUsed: false };
    }
  }

  // 读取解压出的 XML 文本；超过大小上限返回 null，避免一次性读入超大文件
  private static readXmlText(path: string): string | null {
    try {
      const stat: fileIo.Stat = fileIo.statSync(path);
      if (stat.size > MAX_XML_BYTES) {
        return null;
      }
      return fileIo.readTextSync(path);
    } catch (error) {
      return null;
    }
  }

  // 按段落标签拆分 XML，分别抽取文本节点后用换行拼接，保留段落结构
  private static extractParagraphs(xml: string, paragraphTag: string, textTag: string): string {
    const segments: string[] = xml.split('</' + paragraphTag + '>');
    const lines: string[] = [];
    for (const segment of segments) {
      const line: string = DocumentParseService.extractTags(segment, textTag).trim();
      if (line.length > 0) {
        lines.push(line);
      }
    }
    return lines.join('\n');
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
    // 解码 OOXML 中常见的 XML 实体
    return text.replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&quot;/g, '"')
      .replace(/&apos;/g, '\'').replace(/&amp;/g, '&');
  }

  // 递归删除解压目录（解压出的临时文件用完即清）
  private static cleanup(dir: string): void {
    try {
      DocumentParseService.rmdirRecursive(dir);
    } catch (e) {
      // 清理失败不影响主流程
    }
  }

  private static rmdirRecursive(dir: string): void {
    let entries: string[] = [];
    try {
      entries = fileIo.listFileSync(dir);
    } catch (error) {
      const err = error as BusinessError;
      console.warn(`[FlowNote] rmdirRecursive list failed: ${err.code} ${err.message}`);
      return;
    }
    for (const name of entries) {
      const p: string = dir + '/' + name;
      try {
        const stat: fileIo.Stat = fileIo.statSync(p);
        if (stat.isDirectory()) {
          DocumentParseService.rmdirRecursive(p);
        } else {
          fileIo.unlinkSync(p);
        }
      } catch (error) {
        const err = error as BusinessError;
        console.warn(`[FlowNote] rmdirRecursive remove failed: ${err.code} ${err.message}`);
      }
    }
    try {
      fileIo.rmdirSync(dir);
    } catch (error) {
      const err = error as BusinessError;
      console.warn(`[FlowNote] rmdirRecursive dir failed: ${err.code} ${err.message}`);
    }
  }
}
