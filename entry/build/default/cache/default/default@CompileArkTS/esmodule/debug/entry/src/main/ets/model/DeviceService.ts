import cameraPicker from "@ohos:multimedia.cameraPicker";
import camera from "@ohos:multimedia.camera";
import picker from "@ohos:file.picker";
import fileIo from "@ohos:file.fs";
import media from "@ohos:multimedia.media";
import abilityAccessCtrl from "@ohos:abilityAccessCtrl";
import type common from "@ohos:app.ability.common";
import type { Permissions } from "@ohos:abilityAccessCtrl";
import type { BusinessError } from "@ohos:base";
// 采集结果
export interface CaptureResult {
    success: boolean;
    uri: string; // 图片 URI 或录音文件路径
    mediaType: string; // 'image' | 'audio'
    message: string;
}
// 文档/音视频选择结果
export interface DocumentPickResult {
    success: boolean;
    uri: string; // document URI
    fileName: string; // 文件名（用于识别扩展名）
    message: string;
}
export class DeviceService {
    // ------------------------------------------------------------------
    // 能力 1：拉起系统相机拍照（无需相机权限）
    // ------------------------------------------------------------------
    static async takePhoto(context: common.Context): Promise<CaptureResult> {
        try {
            const profile: cameraPicker.PickerProfile = {
                cameraPosition: camera.CameraPosition.CAMERA_POSITION_BACK
            };
            const result: cameraPicker.PickerResult = await cameraPicker.pick(context, [cameraPicker.PickerMediaType.PHOTO], profile);
            if (result.resultCode === 0 && result.resultUri.length > 0) {
                return { success: true, uri: result.resultUri, mediaType: 'image', message: '拍照成功' };
            }
            return { success: false, uri: '', mediaType: 'image', message: '已取消拍照或拍照失败' };
        }
        catch (error) {
            const err = error as BusinessError;
            return { success: false, uri: '', mediaType: 'image', message: '拍照失败：' + err.message };
        }
    }
    // ------------------------------------------------------------------
    // 能力 2：从相册选择图片（无需相册权限，作为拍照的备选）
    // ------------------------------------------------------------------
    static async pickFromGallery(context: common.Context): Promise<CaptureResult> {
        try {
            const photoPicker = new picker.PhotoViewPicker();
            const result = await photoPicker.select();
            if (result.photoUris.length > 0) {
                return { success: true, uri: result.photoUris[0], mediaType: 'image', message: '选图成功' };
            }
            return { success: false, uri: '', mediaType: 'image', message: '未选择图片' };
        }
        catch (error) {
            const err = error as BusinessError;
            return { success: false, uri: '', mediaType: 'image', message: '选图失败：' + err.message };
        }
    }
    // ------------------------------------------------------------------
    // 能力 3：麦克风权限申请（按需动态申请）
    // ------------------------------------------------------------------
    static async ensureMicPermission(context: common.Context): Promise<boolean> {
        try {
            const atManager = abilityAccessCtrl.createAtManager();
            const permissions: Array<Permissions> = ['ohos.permission.MICROPHONE'];
            const result = await atManager.requestPermissionsFromUser(context, permissions);
            return result.authResults[0] === 0;
        }
        catch (error) {
            const err = error as BusinessError;
            console.error(`[FlowNote] mic permission failed: ${err.code}, ${err.message}`);
            return false;
        }
    }
    // ------------------------------------------------------------------
    // 能力 4：录音到应用沙箱（AVRecorder，输出到 fd://）
    // 返回一个"录音句柄"，调用方持有多久后调用 stopRecording 完成。
    // ------------------------------------------------------------------
    static async startRecording(context: common.Context): Promise<RecorderHandle | null> {
        const granted = await DeviceService.ensureMicPermission(context);
        if (!granted) {
            return null;
        }
        try {
            // 在应用沙箱创建录音文件
            const fileName: string = 'rec_' + Date.now().toString() + '.m4a';
            const filePath: string = context.filesDir + '/' + fileName;
            const file: fileIo.File = fileIo.openSync(filePath, fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE);
            const recorder: media.AVRecorder = await media.createAVRecorder();
            const config: media.AVRecorderConfig = {
                audioSourceType: media.AudioSourceType.AUDIO_SOURCE_TYPE_MIC,
                url: 'fd://' + file.fd,
                profile: {
                    audioCodec: media.CodecMimeType.AUDIO_AAC,
                    audioBitrate: 96000,
                    audioChannels: 1,
                    audioSampleRate: 44100,
                    fileFormat: media.ContainerFormatType.CFT_MPEG_4A
                }
            };
            await recorder.prepare(config);
            await recorder.start();
            return new RecorderHandle(recorder, file, filePath);
        }
        catch (error) {
            const err = error as BusinessError;
            console.error(`[FlowNote] start recording failed: ${err.code}, ${err.message}`);
            return null;
        }
    }
    // 停止录音并释放资源
    static async stopRecording(handle: RecorderHandle): Promise<CaptureResult> {
        try {
            await handle.recorder.stop();
            await handle.recorder.release();
            fileIo.closeSync(handle.file);
            return {
                success: true,
                uri: handle.filePath,
                mediaType: 'audio',
                message: '录音已保存'
            };
        }
        catch (error) {
            const err = error as BusinessError;
            return { success: false, uri: '', mediaType: 'audio', message: '停止录音失败：' + err.message };
        }
    }
    // ------------------------------------------------------------------
    // 能力 5：选择文档 / 音视频文件（DocumentViewPicker，无需权限）
    // ------------------------------------------------------------------
    static async pickDocument(context: common.Context, suffixFilters: string[]): Promise<DocumentPickResult> {
        try {
            const docPicker = new picker.DocumentViewPicker(context);
            const option: picker.DocumentSelectOptions = {
                maxSelectNumber: 1,
                fileSuffixFilters: suffixFilters
            };
            const uris: string[] = await docPicker.select(option);
            if (uris.length > 0) {
                return {
                    success: true,
                    uri: uris[0],
                    fileName: DeviceService.fileNameFromUri(uris[0]),
                    message: '选择成功'
                };
            }
            return { success: false, uri: '', fileName: '', message: '未选择文件' };
        }
        catch (error) {
            const err = error as BusinessError;
            return { success: false, uri: '', fileName: '', message: '选择文件失败：' + err.message };
        }
    }
    // 从 document URI 提取文件名（用于识别扩展名）
    static fileNameFromUri(uri: string): string {
        let name: string = uri.substring(uri.lastIndexOf('/') + 1);
        try {
            name = decodeURIComponent(name);
        }
        catch (e) {
            // 解码失败就用原始片段
        }
        return name;
    }
    // 取文件扩展名（小写、不含点）
    static fileSuffix(fileName: string): string {
        const dot: number = fileName.lastIndexOf('.');
        if (dot < 0 || dot === fileName.length - 1) {
            return '';
        }
        return fileName.substring(dot + 1).toLowerCase();
    }
    // 把 document URI 拷贝到应用沙箱，返回沙箱路径。
    // PDFKit 的 loadDocument 与 zlib 解压都要求「应用沙箱路径」，document URI 不能直接用。
    static copyUriToSandbox(context: common.Context, uri: string, suffix: string): string {
        const dest: string = context.filesDir + '/import_' + Date.now().toString() + suffix;
        const srcFile: fileIo.File = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY);
        try {
            fileIo.copyFileSync(srcFile.fd, dest);
        }
        finally {
            fileIo.closeSync(srcFile);
        }
        return dest;
    }
}
// 录音句柄：封装 AVRecorder、文件与路径，供开始/停止配对使用
export class RecorderHandle {
    recorder: media.AVRecorder;
    file: fileIo.File;
    filePath: string;
    constructor(recorder: media.AVRecorder, file: fileIo.File, filePath: string) {
        this.recorder = recorder;
        this.file = file;
        this.filePath = filePath;
    }
}
