import textRecognition from "@hms:ai.ocr.textRecognition";
import speechRecognizer from "@hms:ai.speechRecognizer";
import textToSpeech from "@hms:ai.textToSpeech";
import image from "@ohos:multimedia.image";
import fileIo from "@ohos:file.fs";
import type { BusinessError } from "@ohos:base";
export interface OcrResult {
    success: boolean;
    text: string;
    message: string;
}
export class AICapabilityService {
    private static ocrReady: boolean = false;
    // OCR 服务初始化（幂等）。失败不阻断，recognizeText 内部可能仍可自动初始化。
    private static async ensureOcr(): Promise<void> {
        if (AICapabilityService.ocrReady) {
            return;
        }
        try {
            await textRecognition.init();
            AICapabilityService.ocrReady = true;
        }
        catch (error) {
            const e = error as BusinessError;
            console.warn(`[FlowNote] OCR init failed: ${e.code}`);
        }
    }
    // 直接识别一个 PixelMap 中的文字（供扫描件/图片型 PDF 逐页渲染 OCR 使用）。
    // 注意：不释放传入的 pixelMap，由调用方负责释放。
    static async recognizePixelMap(pixelMap: image.PixelMap): Promise<OcrResult> {
        await AICapabilityService.ensureOcr();
        try {
            const visionInfo: textRecognition.VisionInfo = { pixelMap: pixelMap };
            const config: textRecognition.TextRecognitionConfiguration = {
                isDirectionDetectionSupported: false
            };
            const result: textRecognition.TextRecognitionResult = await textRecognition.recognizeText(visionInfo, config);
            const text: string = result.value !== undefined ? result.value : '';
            return { success: true, text: text, message: '识别成功' };
        }
        catch (error) {
            const e: BusinessError = error as BusinessError;
            return { success: false, text: '', message: '端侧 OCR 不可用：' + e.message };
        }
    }
    // 识别图片（uri 来自底层相机拍照 / PhotoViewPicker）中的文字
    static async recognizeImage(uri: string): Promise<OcrResult> {
        await AICapabilityService.ensureOcr();
        let file: fileIo.File | null = null;
        let source: image.ImageSource | null = null;
        let pixelMap: image.PixelMap | null = null;
        try {
            // 应用沙箱图片以 file:// 形式传入时，打开文件前去掉协议前缀
            const openPath: string = uri.startsWith('file:///data/')
                ? uri.substring('file://'.length) : uri;
            file = fileIo.openSync(openPath, fileIo.OpenMode.READ_ONLY);
            source = image.createImageSource(file.fd);
            pixelMap = await source.createPixelMap();
            const visionInfo: textRecognition.VisionInfo = { pixelMap: pixelMap };
            const config: textRecognition.TextRecognitionConfiguration = {
                isDirectionDetectionSupported: false
            };
            const result: textRecognition.TextRecognitionResult = await textRecognition.recognizeText(visionInfo, config);
            const text: string = result.value !== undefined ? result.value : '';
            return { success: true, text: text, message: '识别成功' };
        }
        catch (error) {
            const e = error as BusinessError;
            return { success: false, text: '', message: '端侧 OCR 不可用：' + e.message };
        }
        finally {
            if (pixelMap !== null) {
                try {
                    await pixelMap.release();
                }
                catch (e) { /* 忽略释放异常 */ }
            }
            if (source !== null) {
                try {
                    await source.release();
                }
                catch (e) { /* 忽略释放异常 */ }
            }
            if (file !== null) {
                try {
                    fileIo.closeSync(file);
                }
                catch (e) { /* 忽略释放异常 */ }
            }
        }
    }
}
// 一次语音识别会话：封装引擎生命周期与实时转写文本
export class SpeechSession {
    private engine: speechRecognizer.SpeechRecognitionEngine | null = null;
    private sessionId: string = '';
    private collected: string = '';
    isActive(): boolean {
        return this.engine !== null;
    }
    // 开始识别。onUpdate 会在每次识别结果更新时回调（含中间结果）
    async start(onUpdate: (text: string) => void): Promise<boolean> {
        try {
            // online: 1 = 离线（端侧）模式，当前仅支持离线
            const engine = await speechRecognizer.createEngine({ language: 'zh-CN', online: 1 });
            this.engine = engine;
            this.sessionId = 'flownote_' + Date.now().toString();
            this.collected = '';
            const listener: speechRecognizer.RecognitionListener = {
                onStart: (sessionId: string, eventMessage: string): void => {
                    // 识别已开始
                },
                onEvent: (sessionId: string, eventCode: number, eventMessage: string): void => {
                    // 事件通知，此处无需处理
                },
                onResult: (sessionId: string, result: speechRecognizer.SpeechRecognitionResult): void => {
                    if (result.isFinal) {
                        this.collected = this.collected + result.result;
                        onUpdate(this.collected);
                    }
                    else {
                        // 中间结果：叠加在已确认文本之后实时展示
                        onUpdate(this.collected + result.result);
                    }
                },
                onComplete: (sessionId: string, eventMessage: string): void => {
                    // 识别自然结束
                },
                onError: (sessionId: string, errorCode: number, errorMessage: string): void => {
                    console.warn(`[FlowNote] ASR error: ${errorCode}, ${errorMessage}`);
                }
            };
            engine.setListener(listener);
            const params: speechRecognizer.StartParams = {
                sessionId: this.sessionId,
                audioInfo: {
                    audioType: 'pcm',
                    sampleRate: 16000,
                    soundChannel: 1,
                    sampleBit: 16
                }
            };
            engine.startListening(params);
            return true;
        }
        catch (error) {
            const e = error as BusinessError;
            console.warn(`[FlowNote] ASR start failed: ${e.code}, ${e.message}`);
            this.engine = null;
            return false;
        }
    }
    // 停止并返回已累积的转写文本
    async stop(): Promise<string> {
        const text: string = this.collected;
        try {
            if (this.engine !== null) {
                this.engine.cancel(this.sessionId);
                this.engine.shutdown();
            }
        }
        catch (error) {
            const e = error as BusinessError;
            console.warn(`[FlowNote] ASR stop failed: ${e.code}`);
        }
        this.engine = null;
        return text;
    }
}
// 文本朗读：把笔记内容读出来（端侧 TTS，离线）
export class TtsReader {
    private engine: textToSpeech.TextToSpeechEngine | null = null;
    private async ensureEngine(): Promise<textToSpeech.TextToSpeechEngine | null> {
        if (this.engine !== null) {
            return this.engine;
        }
        try {
            const engine = await textToSpeech.createEngine({ language: 'zh-CN', person: 0, online: 1 });
            const listener: textToSpeech.SpeakListener = {
                onStart: (requestId: string, response: textToSpeech.StartResponse): void => {
                    // 开始播报
                },
                onComplete: (requestId: string, response: textToSpeech.CompleteResponse): void => {
                    // 播报完成
                },
                onStop: (requestId: string, response: textToSpeech.StopResponse): void => {
                    // 被停止
                },
                onError: (requestId: string, errorCode: number, errorMessage: string): void => {
                    console.warn(`[FlowNote] TTS error: ${errorCode}, ${errorMessage}`);
                }
            };
            engine.setListener(listener);
            this.engine = engine;
            return engine;
        }
        catch (error) {
            const e = error as BusinessError;
            console.warn(`[FlowNote] TTS init failed: ${e.code}, ${e.message}`);
            return null;
        }
    }
    // 朗读一段文本；返回是否成功开始
    async speak(text: string): Promise<boolean> {
        if (text.length === 0) {
            return false;
        }
        const engine = await this.ensureEngine();
        if (engine === null) {
            return false;
        }
        try {
            engine.speak(text, { requestId: 'tts_' + Date.now().toString() });
            return true;
        }
        catch (error) {
            const e = error as BusinessError;
            console.warn(`[FlowNote] TTS speak failed: ${e.code}`);
            return false;
        }
    }
    async shutdown(): Promise<void> {
        if (this.engine !== null) {
            try {
                this.engine.shutdown();
            }
            catch (error) {
                // 忽略释放异常
            }
            this.engine = null;
        }
    }
}
