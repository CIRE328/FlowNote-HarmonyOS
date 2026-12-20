// DeviceService.ets
// 真实设备能力服务层：相机拍照、相册选图、麦克风录音。
//
// 【权限策略】遵循最小权限原则（官方推荐）：
//  - 拍照：直接调用 Camera Kit 底层接口（CameraInput/PhotoOutput/PhotoSession），需按需动态申请 ohos.permission.CAMERA；
//  - 选图：使用 PhotoViewPicker 系统选择器，无需申请相册权限；
//  - 录音：必须申请 ohos.permission.MICROPHONE，且在使用时按需动态申请，不在启动时申请。
//
// 【API 依据】HarmonyOS API 26 本机 SDK 确认：
//  - camera.getCameraManager(context) → CameraInput/PhotoOutput/PhotoSession（@kit.CameraKit）
//  - image.createImageReceiver(size, ImageFormat.JPEG, capacity) → surfaceId → photoOutput.capture()
//  - cameraPicker.pick(context, mediaTypes, profile): Promise<PickerResult>（@kit.CameraKit）
//  - media.createAVRecorder(): Promise<AVRecorder>，config.url 为 'fd://' + fd（@kit.MediaLibraryKit）
//  - abilityAccessCtrl.createAtManager().requestPermissionsFromUser(context, ['ohos.permission.MICROPHONE'])

import { t } from './I18nService';
import { camera } from '@kit.CameraKit';
import { image } from '@kit.ImageKit';
import { picker, fileIo } from '@kit.CoreFileKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { media } from '@kit.MediaKit';
import { abilityAccessCtrl, common, Permissions } from '@kit.AbilityKit';
import { display } from '@kit.ArkUI';
import { BusinessError, SuppressWarnings, SuppressWarningsType } from '@kit.BasicServicesKit';

// 采集结果
export interface CaptureResult {
  success: boolean;
  uri: string;        // 图片 URI 或录音文件路径
  mediaType: string;  // 'image' | 'audio'
  message: string;
}

// 文档/音视频选择结果
export interface DocumentPickResult {
  success: boolean;
  uri: string;        // document URI
  fileName: string;   // 文件名（用于识别扩展名）
  message: string;
}

// 相机预览启动结果
export interface CameraPreviewResult {
  success: boolean;
  message: string;
  token?: number;
}

// 进行中的相机预览会话句柄
interface CameraPreviewState {
  cameraInput: camera.CameraInput;
  previewOutput: camera.PreviewOutput;
  photoOutput: camera.PhotoOutput | null;
  receiver: image.ImageReceiver | null;
  session: camera.PhotoSession;
}

export class DeviceService {

  // ===== 带预览的拍照：先起实时预览（XComponent Surface），用户确认后再真正拍照 =====
  private static previewState: CameraPreviewState | null = null;
  // 屏幕旋转/折叠形态变化时同步更新预览旋转角度
  private static displayChangeCallback: Callback<number> | null = null;
  // 预览会话代次：并发启动/关闭时使过期的异步启动流程自行释放并放弃写入
  private static previewGeneration: number = 0;

  private static releasePhoto(photo: camera.Photo): void {
    try {
      const task: Promise<void> = photo.release();
      task.catch(() => {});
    } catch (error) {
      // 忽略释放异常
    }
  }

  // 读取当前屏幕相对设备自然方向的顺时针旋转角度（0/90/180/270）
  private static displayRotationDegree(): number {
    try {
      const d: display.Display = display.getDefaultDisplaySync();
      const index: number = d.rotation;
      if (index < 0 || index > 3) {
        return 0;
      }
      return index * 90;
    } catch (e) {
      return 0;
    }
  }

  // 按当前屏幕方向与相机镜头安装角度设置预览旋转，保证平板/折叠屏展开态预览不歪斜
  private static applyPreviewRotation(previewOutput: camera.PreviewOutput | null): void {
    if (previewOutput === null) {
      return;
    }
    try {
      const displayDegree: number = DeviceService.displayRotationDegree();
      const previewRotation: camera.ImageRotation = previewOutput.getPreviewRotation(displayDegree);
      // 与系统屏幕方向保持一致，不锁定 Surface 方向
      previewOutput.setPreviewRotation(previewRotation, false);
    } catch (error) {
      const err = error as BusinessError;
      console.warn(`[FlowNote] set preview rotation failed: ${err.code} ${err.message}`);
    }
  }

  // 计算拍照旋转角度：系统根据设备重力方向与镜头安装角度给出，兼容平板与折叠屏各形态
  private static photoRotation(photoOutput: camera.PhotoOutput): camera.ImageRotation {
    try {
      return photoOutput.getPhotoRotation();
    } catch (error) {
      const err = error as BusinessError;
      console.warn(`[FlowNote] get photo rotation failed: ${err.code} ${err.message}`);
      return camera.ImageRotation.ROTATION_0;
    }
  }

  // 启动相机实时预览：预览流输出到 XComponent Surface；若相机提供 JPEG 拍照规格则同时挂拍照输出
  static async startCameraPreview(context: common.Context,
                                  surfaceId: string): Promise<CameraPreviewResult> {
    await DeviceService.closeCameraPreview();
    const token: number = ++DeviceService.previewGeneration;
    const granted: boolean = await DeviceService.ensureCameraPermission(context);
    if (DeviceService.previewGeneration !== token) {
      return { success: false, message: t("相机预览已取消") };
    }
    if (!granted) {
      return { success: false, message: t("未获得相机权限") };
    }
    let cameraInput: camera.CameraInput | null = null;
    let previewOutput: camera.PreviewOutput | null = null;
    let photoOutput: camera.PhotoOutput | null = null;
    let session: camera.PhotoSession | null = null;
    try {
      const cameraManager: camera.CameraManager = camera.getCameraManager(context);
      const devices: camera.CameraDevice[] = cameraManager.getSupportedCameras();
      if (devices.length === 0) {
        return { success: false, message: t("未检测到可用相机") };
      }
      const device: camera.CameraDevice = DeviceService.pickCameraDevice(devices);
      const capability: camera.CameraOutputCapability =
        cameraManager.getSupportedOutputCapability(device, camera.SceneMode.NORMAL_PHOTO);
      const previewProfile: camera.Profile | null =
        DeviceService.pickPreviewProfile(capability.previewProfiles);
      if (previewProfile === null) {
        return { success: false, message: t("当前相机不支持预览") };
      }
      const photoProfile: camera.Profile | null =
        DeviceService.pickJpegPhotoProfile(capability.photoProfiles);

      cameraInput = cameraManager.createCameraInput(device);
      await cameraInput.open();
      if (DeviceService.previewGeneration !== token) {
        await cameraInput.close();
        return { success: false, message: t("相机预览已取消") };
      }
      previewOutput = cameraManager.createPreviewOutput(previewProfile, surfaceId);

      if (photoProfile !== null) {
        photoOutput = cameraManager.createPhotoOutput(photoProfile);
      }

      session = cameraManager.createSession<camera.PhotoSession>(camera.SceneMode.NORMAL_PHOTO);
      session.beginConfig();
      session.addInput(cameraInput);
      session.addOutput(previewOutput);
      if (photoOutput !== null) {
        session.addOutput(photoOutput);
      }
      await session.commitConfig();
      if (DeviceService.previewGeneration !== token) {
        await DeviceService.releaseStartResources(session, photoOutput, previewOutput, cameraInput);
        session = null;
        photoOutput = null;
        previewOutput = null;
        cameraInput = null;
        return { success: false, message: t("相机预览已取消") };
      }
      // commitConfig 后、start 前设置预览旋转角度，适配平板与折叠屏展开态
      DeviceService.applyPreviewRotation(previewOutput);
      await session.start();
      if (DeviceService.previewGeneration !== token) {
        await DeviceService.releaseStartResources(session, photoOutput, previewOutput, cameraInput);
        session = null;
        photoOutput = null;
        previewOutput = null;
        cameraInput = null;
        return { success: false, message: t("相机预览已取消") };
      }

      DeviceService.previewState = {
        cameraInput: cameraInput,
        previewOutput: previewOutput,
        photoOutput: photoOutput,
        receiver: null,
        session: session
      };
      // 仅在预览真正启动成功后注册屏幕方向监听，避免启动失败时监听泄漏
      if (DeviceService.displayChangeCallback === null) {
        const cb: Callback<number> = (): void => {
          const state: CameraPreviewState | null = DeviceService.previewState;
          DeviceService.applyPreviewRotation(state !== null ? state.previewOutput : null);
        };
        DeviceService.displayChangeCallback = cb;
        try {
          display.on('change', cb);
        } catch (e) {
          DeviceService.displayChangeCallback = null;
        }
      }
      return { success: true, message: '', token: token };
    } catch (error) {
      const err = error as BusinessError;
      console.error(`[FlowNote] startCameraPreview failed: ${err.code} ${err.message}`);
      // 失败时释放已创建的局部资源
      if (session !== null) {
        try { await session.stop(); } catch (e) { /* 忽略释放异常 */ }
        try { await session.release(); } catch (e) { /* 忽略释放异常 */ }
      }
      if (photoOutput !== null) {
        try { await photoOutput.release(); } catch (e) { /* 忽略释放异常 */ }
      }
      if (previewOutput !== null) {
        try { await previewOutput.release(); } catch (e) { /* 忽略释放异常 */ }
      }
      if (cameraInput !== null) {
        try { await cameraInput.close(); } catch (e) { /* 忽略释放异常 */ }
      }
      return { success: false, message: t("打开相机失败：") + err.message };
    }
  }

  // 用户确认后拍照：真机走标准 JPEG 拍照；虚拟相机无 JPEG 规格时释放预览并降级抓取预览帧
  static async captureCameraPreview(context: common.Context): Promise<CaptureResult> {
    const state: CameraPreviewState | null = DeviceService.previewState;
    if (state === null) {
      return { success: false, uri: '', mediaType: 'image', message: t("相机预览未就绪") };
    }
    if (state.photoOutput !== null) {
      const jpeg: ArrayBuffer | null =
        await DeviceService.waitPhotoJpeg(state.photoOutput);
      if (jpeg === null || jpeg.byteLength === 0) {
        return { success: false, uri: '', mediaType: 'image', message: t("拍照失败：未获取到照片数据") };
      }
      return await DeviceService.writeJpeg(context, jpeg);
    }
    // 虚拟相机：先释放预览会话，再复用无预览的预览帧抓取流程
    await DeviceService.closeCameraPreview();
    return await DeviceService.takePhoto(context);
  }

  // 当前预览会话代次，供调用方在异步操作后仅关闭自己持有的预览会话
  static currentPreviewToken(): number {
    return DeviceService.previewGeneration;
  }

  static async closeCameraPreviewIfToken(token: number): Promise<void> {
    if (DeviceService.previewGeneration !== token) {
      return;
    }
    await DeviceService.closeCameraPreview();
  }

  // 释放启动流程中尚未挂到 previewState 的局部资源
  private static async releaseStartResources(session: camera.PhotoSession | null,
    photoOutput: camera.PhotoOutput | null, previewOutput: camera.PreviewOutput | null,
    cameraInput: camera.CameraInput | null): Promise<void> {
    if (session !== null) {
      try { await session.stop(); } catch (e) { /* 忽略释放异常 */ }
      try { await session.release(); } catch (e) { /* 忽略释放异常 */ }
    }
    if (photoOutput !== null) {
      try { await photoOutput.release(); } catch (e) { /* 忽略释放异常 */ }
    }
    if (previewOutput !== null) {
      try { await previewOutput.release(); } catch (e) { /* 忽略释放异常 */ }
    }
    if (cameraInput !== null) {
      try { await cameraInput.close(); } catch (e) { /* 忽略释放异常 */ }
    }
  }

  // 关闭预览并释放全部相机资源（幂等）
  static async closeCameraPreview(): Promise<void> {
    DeviceService.previewGeneration++;
    const state: CameraPreviewState | null = DeviceService.previewState;
    DeviceService.previewState = null;
    if (DeviceService.displayChangeCallback !== null) {
      try {
        display.off('change', DeviceService.displayChangeCallback);
      } catch (e) { /* 忽略监听解绑异常 */ }
      DeviceService.displayChangeCallback = null;
    }
    if (state === null) {
      return;
    }
    if (state.receiver !== null) {
      try { state.receiver.off('imageArrival'); } catch (e) { /* 忽略释放异常 */ }
    }
    try { await state.session.stop(); } catch (e) { /* 忽略释放异常 */ }
    try { await state.session.release(); } catch (e) { /* 忽略释放异常 */ }
    if (state.photoOutput !== null) {
      try { await state.photoOutput.release(); } catch (e) { /* 忽略释放异常 */ }
    }
    try { await state.previewOutput.release(); } catch (e) { /* 忽略释放异常 */ }
    try { await state.cameraInput.close(); } catch (e) { /* 忽略释放异常 */ }
    if (state.receiver !== null) {
      try { await state.receiver.release(); } catch (e) { /* 忽略释放异常 */ }
    }
  }

  // 把 JPEG 字节写入沙箱文件并返回 uri
  private static async writeJpeg(context: common.Context,
                                 jpeg: ArrayBuffer): Promise<CaptureResult> {
    try {
      const path: string = context.filesDir + '/photo_' + Date.now().toString() + '.jpg';
      const file: fileIo.File = fileIo.openSync(
        path, fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE);
      try {
        fileIo.writeSync(file.fd, jpeg);
      } finally {
        fileIo.closeSync(file);
      }
      return { success: true, uri: 'file://' + path, mediaType: 'image', message: t("拍照成功") };
    } catch (error) {
      const err = error as BusinessError;
      return { success: false, uri: '', mediaType: 'image', message: t("保存照片失败：") + err.message };
    }
  }

  // ------------------------------------------------------------------
  // 能力 1：调用 Camera Kit 底层接口拍照（真机与模拟器虚拟相机均可用）
  // 策略：
  //  - 真机：相机提供 JPEG 拍照规格，走 PhotoOutput + ImageReceiver(JPEG) 标准拍照流程；
  //  - 模拟器虚拟相机：不提供 JPEG 拍照规格，降级为 PreviewOutput + ImageReceiver 抓取预览帧，
  //    再将原始帧转为 JPEG，保证真机与模拟器都能拿到图片。
  // ------------------------------------------------------------------
  static async takePhoto(context: common.Context): Promise<CaptureResult> {
    const granted: boolean = await DeviceService.ensureCameraPermission(context);
    if (!granted) {
      return { success: false, uri: '', mediaType: 'image', message: t("未获得相机权限") };
    }
    let cameraInput: camera.CameraInput | null = null;
    let photoOutput: camera.PhotoOutput | null = null;
    let previewOutput: camera.PreviewOutput | null = null;
    let session: camera.PhotoSession | null = null;
    let receiver: image.ImageReceiver | null = null;
    try {
      const cameraManager: camera.CameraManager = camera.getCameraManager(context);
      const devices: camera.CameraDevice[] = cameraManager.getSupportedCameras();
      if (devices.length === 0) {
        return { success: false, uri: '', mediaType: 'image', message: t("拍照失败：未检测到可用相机") };
      }
      const device: camera.CameraDevice = DeviceService.pickCameraDevice(devices);
      const capability: camera.CameraOutputCapability =
        cameraManager.getSupportedOutputCapability(device, camera.SceneMode.NORMAL_PHOTO);
      const photoProfile: camera.Profile | null =
        DeviceService.pickJpegPhotoProfile(capability.photoProfiles);
      let jpeg: ArrayBuffer | null = null;

      if (photoProfile !== null) {
        // 标准拍照路径（真机）：通过 photoAvailable 回调获取完整画质照片
        cameraInput = cameraManager.createCameraInput(device);
        await cameraInput.open();
        photoOutput = cameraManager.createPhotoOutput(photoProfile);
        session = cameraManager.createSession<camera.PhotoSession>(camera.SceneMode.NORMAL_PHOTO);
        session.beginConfig();
        session.addInput(cameraInput);
        session.addOutput(photoOutput);
        await session.commitConfig();
        await session.start();
        jpeg = await DeviceService.waitPhotoJpeg(photoOutput);
      } else {
        // 降级路径（模拟器虚拟相机）：无 JPEG 拍照规格时，从预览流抓取一帧并转成 JPEG
        const previewProfile: camera.Profile | null =
          DeviceService.pickPreviewProfile(capability.previewProfiles);
        if (previewProfile === null) {
          return { success: false, uri: '', mediaType: 'image', message: t("拍照失败：当前相机不支持拍照") };
        }
        const size: image.Size = { width: previewProfile.size.width, height: previewProfile.size.height };
        receiver = image.createImageReceiver(size, image.ImageFormat.JPEG, 8);
        const surfaceId: string = await receiver.getReceivingSurfaceId();
        cameraInput = cameraManager.createCameraInput(device);
        await cameraInput.open();
        previewOutput = cameraManager.createPreviewOutput(previewProfile, surfaceId);
        session = cameraManager.createSession<camera.PhotoSession>(camera.SceneMode.NORMAL_PHOTO);
        session.beginConfig();
        session.addInput(cameraInput);
        session.addOutput(previewOutput);
        await session.commitConfig();
        // 预览帧为传感器原始方向：按屏幕方向与镜头安装角度求出的预览旋转角度转正
        let rotation: number = device.cameraPosition === camera.CameraPosition.CAMERA_POSITION_BACK
          ? device.cameraOrientation % 360
          : (360 - device.cameraOrientation % 360) % 360;
        try {
          rotation = previewOutput.getPreviewRotation(DeviceService.displayRotationDegree());
        } catch (e) { /* 获取失败时保留按镜头角度估算的旋转 */ }
        await session.start();
        jpeg = await DeviceService.waitPreviewJpeg(receiver, previewProfile, rotation);
      }

      if (jpeg === null || jpeg.byteLength === 0) {
        return { success: false, uri: '', mediaType: 'image', message: t("拍照失败：未获取到照片数据") };
      }
      return await DeviceService.writeJpeg(context, jpeg);
    } catch (error) {
      const err = error as BusinessError;
      console.error(`[FlowNote] takePhoto failed: ${err.code} ${err.message}`);
      return { success: false, uri: '', mediaType: 'image', message: t("拍照失败：") + err.message };
    } finally {
      if (receiver !== null) {
        try { receiver.off('imageArrival'); } catch (e) { /* 忽略释放异常 */ }
      }
      if (session !== null) {
        try { await session.stop(); } catch (e) { /* 忽略释放异常 */ }
        try { await session.release(); } catch (e) { /* 忽略释放异常 */ }
      }
      if (photoOutput !== null) {
        try { await photoOutput.release(); } catch (e) { /* 忽略释放异常 */ }
      }
      if (previewOutput !== null) {
        try { await previewOutput.release(); } catch (e) { /* 忽略释放异常 */ }
      }
      if (cameraInput !== null) {
        try { await cameraInput.close(); } catch (e) { /* 忽略释放异常 */ }
      }
      if (receiver !== null) {
        try { await receiver.release(); } catch (e) { /* 忽略释放异常 */ }
      }
    }
  }

  // 相机权限申请（按需动态申请）
  static async ensureCameraPermission(context: common.Context): Promise<boolean> {
    try {
      const atManager = abilityAccessCtrl.createAtManager();
      const permissions: Array<Permissions> = ['ohos.permission.CAMERA'];
      const result = await atManager.requestPermissionsFromUser(context, permissions);
      return result.authResults.length > 0 && result.authResults[0] === 0;
    } catch (error) {
      const err = error as BusinessError;
      console.error(`[FlowNote] camera permission failed: ${err.code}, ${err.message}`);
      return false;
    }
  }

  // 优先选择后置摄像头，否则回退到第一个可用相机
  private static pickCameraDevice(devices: camera.CameraDevice[]): camera.CameraDevice {
    for (let i = 0; i < devices.length; i++) {
      if (devices[i].cameraPosition === camera.CameraPosition.CAMERA_POSITION_BACK) {
        return devices[i];
      }
    }
    return devices[0];
  }

  // 从拍照规格中挑选 JPEG 配置（优先分辨率最高者）；没有则返回 null
  private static pickJpegPhotoProfile(profiles: camera.Profile[]): camera.Profile | null {
    let best: camera.Profile | null = null;
    for (let i = 0; i < profiles.length; i++) {
      const p: camera.Profile = profiles[i];
      if (p.format !== camera.CameraFormat.CAMERA_FORMAT_JPEG) {
        continue;
      }
      if (best === null ||
        p.size.width * p.size.height > best.size.width * best.size.height) {
        best = p;
      }
    }
    return best;
  }

  // 从预览规格中挑选分辨率最高者
  private static pickPreviewProfile(profiles: camera.Profile[]): camera.Profile | null {
    let best: camera.Profile | null = null;
    for (let i = 0; i < profiles.length; i++) {
      const p: camera.Profile = profiles[i];
      if (best === null ||
        p.size.width * p.size.height > best.size.width * best.size.height) {
        best = p;
      }
    }
    return best;
  }

  // 触发拍照并通过 photoAvailable 回调获取 JPEG 字节（超时返回 null）
  private static waitPhotoJpeg(photoOutput: camera.PhotoOutput): Promise<ArrayBuffer | null> {
    return new Promise<ArrayBuffer | null>((resolve: (value: ArrayBuffer | null) => void) => {
      let settled: boolean = false;
      let timer: number = -1;
      let handler: ((err: BusinessError, photo: camera.Photo) => void) | null = null;
      const detach = (): void => {
        if (handler !== null) {
          try {
            photoOutput.off('photoAvailable', handler);
          } catch (error) {
            // 忽略注销异常
          }
          handler = null;
        }
      };
      const finish = (bytes: ArrayBuffer | null): void => {
        if (settled) {
          return;
        }
        settled = true;
        if (timer >= 0) {
          clearTimeout(timer);
        }
        detach();
        resolve(bytes);
      };
      timer = setTimeout(() => {
        finish(null);
      }, 10000);
      handler = (err: BusinessError, photo: camera.Photo): void => {
        if (err) {
          if (photo !== undefined && photo !== null) {
            DeviceService.releasePhoto(photo);
          }
          finish(null);
          return;
        }
        if (photo === undefined || photo === null) {
          finish(null);
          return;
        }
        photo.main.getComponent(image.ComponentType.JPEG).then(async (component: image.Component) => {
          // 复制一份字节，避免 Image 释放后缓冲区失效
          const bytes: ArrayBuffer = component.byteBuffer.slice(0);
          try { await photo.release(); } catch (e) { /* 忽略释放异常 */ }
          finish(bytes);
        }).catch(async () => {
          try { await photo.release(); } catch (e) { /* 忽略释放异常 */ }
          finish(null);
        });
      };
      photoOutput.on('photoAvailable', handler);
      // 写入当前设备方向对应的拍照旋转角度，避免平板/折叠屏拍到侧向照片
      const rotation: camera.ImageRotation = DeviceService.photoRotation(photoOutput);
      photoOutput.capture({ rotation: rotation }).catch(() => {
        finish(null);
      });
    });
  }

  // 等待预览流送出一帧，并转换为 JPEG 字节（超时返回 null）
  private static waitPreviewJpeg(receiver: image.ImageReceiver,
    previewProfile: camera.Profile, rotation: number): Promise<ArrayBuffer | null> {
    return new Promise<ArrayBuffer | null>((resolve: (value: ArrayBuffer | null) => void) => {
      let settled: boolean = false;
      let timer: number = -1;
      const finish = (bytes: ArrayBuffer | null): void => {
        if (settled) {
          return;
        }
        settled = true;
        if (timer >= 0) {
          clearTimeout(timer);
        }
        resolve(bytes);
      };
      timer = setTimeout(() => {
        finish(null);
      }, 10000);
      receiver.on('imageArrival', () => {
        if (settled) {
          return;
        }
        receiver.readNextImage().then(async (img: image.Image) => {
          try {
            const bytes: ArrayBuffer | null =
              await DeviceService.frameToJpeg(img, previewProfile, rotation);
            finish(bytes);
          } catch (e) {
            const ee = e as BusinessError;
            console.warn(`[FlowNote] preview frame convert failed: ${ee.code} ${ee.message}`);
            finish(null);
          } finally {
            try { await img.release(); } catch (e) { /* 忽略释放异常 */ }
          }
        }).catch(() => {
          finish(null);
        });
      });
    });
  }

  // 将预览帧（RGBA_8888 / NV21 原始数据或直接 JPEG 数据）转为 JPEG 字节
  private static async frameToJpeg(img: image.Image,
    previewProfile: camera.Profile, rotation: number): Promise<ArrayBuffer | null> {
    let pixelMap: image.PixelMap | null = null;
    let packer: image.ImagePacker | null = null;
    try {
      const width: number = previewProfile.size.width;
      const height: number = previewProfile.size.height;
      const bufferData: image.ImageBufferData | null = img.getBufferData();
      if (bufferData === null || bufferData.byteBuffer.byteLength === 0) {
        const component: image.Component = await img.getComponent(image.ComponentType.JPEG);
        return component.byteBuffer.slice(0);
      }

      const isNv21: boolean = previewProfile.format === camera.CameraFormat.CAMERA_FORMAT_YUV_420_SP;
      const srcPixelFormat: image.PixelMapFormat =
        isNv21 ? image.PixelMapFormat.NV21 : image.PixelMapFormat.RGBA_8888;
      const rowBytes: number = isNv21 ? width : width * 4;
      const expected: number = isNv21 ? width * height * 3 / 2 : width * height * 4;
      const rowStride: number = bufferData.rowStride.length > 0 ? bufferData.rowStride[0] : rowBytes;
      const src: Uint8Array = new Uint8Array(bufferData.byteBuffer);
      let raw: ArrayBuffer;
      if (rowStride === rowBytes && src.byteLength >= expected) {
        raw = bufferData.byteBuffer.slice(0, expected);
      } else {
        // 去掉行对齐填充，紧凑排列像素
        const packed: Uint8Array = new Uint8Array(expected);
        const copyBytes: number = Math.min(rowStride, rowBytes);
        for (let y = 0; y < height; y++) {
          const srcOffset: number = y * rowStride;
          if (srcOffset + copyBytes > src.byteLength) {
            break;
          }
          packed.set(src.subarray(srcOffset, srcOffset + copyBytes), y * rowBytes);
        }
        raw = packed.buffer.slice(0, expected);
      }

      const imgSize: image.Size = { width: width, height: height };
      const options: image.InitializationOptions = {
        size: imgSize,
        srcPixelFormat: srcPixelFormat,
        pixelFormat: image.PixelMapFormat.RGBA_8888,
        alphaType: image.AlphaType.OPAQUE,
        editable: false
      };
      pixelMap = await image.createPixelMap(raw, options);
      if (rotation !== 0) {
        await pixelMap.applyRotate(rotation);
      }
      packer = image.createImagePacker();
      const packOption: image.PackingOption = { format: 'image/jpeg', quality: 90 };
      return await packer.packToData(pixelMap, packOption);
    } catch (error) {
      const err = error as BusinessError;
      console.warn(`[FlowNote] frameToJpeg failed: ${err.code} ${err.message}`);
      return null;
    } finally {
      if (packer !== null) {
        try { await packer.release(); } catch (e) { /* 忽略释放异常 */ }
      }
      if (pixelMap !== null) {
        try { await pixelMap.release(); } catch (e) { /* 忽略释放异常 */ }
      }
    }
  }

  // ------------------------------------------------------------------
  // 能力 2：从相册选择图片（无需相册权限，作为拍照的备选）
  // ------------------------------------------------------------------
  static async pickFromGallery(context: common.Context): Promise<CaptureResult> {
    try {
      const photoPicker = new photoAccessHelper.PhotoViewPicker();
      const result = await photoPicker.select();
      if (result.photoUris.length > 0) {
        return { success: true, uri: result.photoUris[0], mediaType: 'image', message: t("选图成功") };
      }
      return { success: false, uri: '', mediaType: 'image', message: t("未选择图片") };
    } catch (error) {
      const err = error as BusinessError;
      return { success: false, uri: '', mediaType: 'image', message: t("选图失败：") + err.message };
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
      return result.authResults.length > 0 && result.authResults[0] === 0;
    } catch (error) {
      const err = error as BusinessError;
      console.error(`[FlowNote] mic permission failed: ${err.code}, ${err.message}`);
      return false;
    }
  }

  // ------------------------------------------------------------------
  // 能力 4：录音到应用沙箱（AVRecorder，输出到 fd://）
  // 返回一个"录音句柄"，调用方持有多久后调用 stopRecording 完成。
  // ------------------------------------------------------------------
  @SuppressWarnings({ rules: [SuppressWarningsType.SYSCAP, SuppressWarningsType.PERMISSION] })
  static async startRecording(context: common.Context): Promise<RecorderHandle | null> {
    const granted = await DeviceService.ensureMicPermission(context);
    if (!granted) {
      return null;
    }
    let file: fileIo.File | null = null;
    let recorder: media.AVRecorder | null = null;
    let filePath: string = '';
    try {
      // 在应用沙箱创建录音文件
      const fileName: string = 'rec_' + Date.now().toString() + '.m4a';
      filePath = context.filesDir + '/' + fileName;
      file = fileIo.openSync(filePath, fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE);

      recorder = await media.createAVRecorder();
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
    } catch (error) {
      const err = error as BusinessError;
      console.error(`[FlowNote] start recording failed: ${err.code}, ${err.message}`);
      // 失败路径必须释放已创建的 recorder、文件句柄并清理残留录音文件
      if (recorder !== null) {
        try {
          await recorder.release();
        } catch (releaseError) {
          // 忽略释放异常
        }
      }
      if (file !== null) {
        try {
          fileIo.closeSync(file);
        } catch (closeError) {
          // 忽略关闭异常
        }
      }
      if (filePath.length > 0) {
        DeviceService.removeSandboxFile(filePath);
      }
      return null;
    }
  }

  // 停止录音并释放资源（异常路径也必须释放 recorder 与文件句柄）
  static async stopRecording(handle: RecorderHandle): Promise<CaptureResult> {
    let stopped: boolean = false;
    let message: string = '';
    try {
      await handle.recorder.stop();
      stopped = true;
    } catch (error) {
      const err = error as BusinessError;
      message = err.message !== undefined ? err.message : t("未知错误");
    }
    try {
      await handle.recorder.release();
    } catch (releaseError) {
      // 释放失败继续关闭文件
    }
    try {
      fileIo.closeSync(handle.file);
    } catch (closeError) {
      // 句柄可能已关闭
    }
    if (!stopped) {
      // 停止失败时清理不完整的录音文件
      DeviceService.removeSandboxFile(handle.filePath);
      return { success: false, uri: '', mediaType: 'audio', message: t("停止录音失败：") + message };
    }
    return {
      success: true,
      uri: handle.filePath,
      mediaType: 'audio',
      message: t("录音已保存")
    };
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
          message: t("选择成功")
        };
      }
      return { success: false, uri: '', fileName: '', message: t("未选择文件") };
    } catch (error) {
      const err = error as BusinessError;
      return { success: false, uri: '', fileName: '', message: t("选择文件失败：") + err.message };
    }
  }

  // 从 document URI 提取文件名（用于识别扩展名）
  static fileNameFromUri(uri: string): string {
    let name: string = uri.substring(uri.lastIndexOf('/') + 1);
    try {
      name = decodeURIComponent(name);
    } catch (e) {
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
    // 只接受「点 + 1~8 位字母数字」的扩展名，防止 URI 中的特殊字符拼出越界路径
    let ext: string = suffix.toLowerCase();
    let validExt: boolean = ext.length >= 2 && ext.length <= 9 && ext.charAt(0) === '.';
    if (validExt) {
      for (let i = 1; i < ext.length; i++) {
        const c: string = ext.charAt(i);
        const isAlnum: boolean = (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9');
        if (!isAlnum) {
          validExt = false;
          break;
        }
      }
    }
    if (!validExt) {
      ext = '.bin';
    }
    const dest: string = context.filesDir + '/import_' + Date.now().toString() + '_' +
      Math.floor(Math.random() * 100000).toString() + ext;
    try {
      const srcFile: fileIo.File = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY);
      try {
        fileIo.copyFileSync(srcFile.fd, dest);
      } finally {
        fileIo.closeSync(srcFile);
      }
      return dest;
    } catch (error) {
      const err = error as Error;
      const be = error as BusinessError;
      console.warn(`[FlowNote] copyUriToSandbox failed: ${be.code} ${be.message}`);
      try { fileIo.unlinkSync(dest); } catch (cleanupError) { /* 忽略清理失败 */ }
      throw err;
    }
  }

  // 删除沙箱内导入的临时文件（解析失败或记录被清理时调用）
  static removeSandboxFile(path: string): void {
    if (path.length === 0) {
      return;
    }
    try {
      fileIo.unlinkSync(path);
    } catch (error) {
      // 文件不存在或已被清理，忽略
    }
  }

  // 删除应用沙箱内的媒体文件：仅当路径确实位于本应用 filesDir 直接子文件时删除
  static removeSandboxMedia(uri: string, filesDir: string): void {
    if (uri.length === 0 || filesDir.length === 0) {
      return;
    }
    let path: string = uri;
    if (path.startsWith('file://')) {
      path = path.substring('file://'.length);
    }
    // 拒绝路径穿越与控制字符：先做词法规范化校验，再确认是 filesDir 的直接子文件
    if (path.indexOf('..') >= 0 || path.indexOf('\\') >= 0 || path.indexOf('\0') >= 0) {
      return;
    }
    let baseDir: string = filesDir;
    while (baseDir.length > 1 && baseDir.endsWith('/')) {
      baseDir = baseDir.substring(0, baseDir.length - 1);
    }
    const prefix: string = baseDir + '/';
    if (!path.startsWith(prefix)) {
      return;
    }
    const relative: string = path.substring(prefix.length);
    // 仅允许 filesDir 下的一级文件名（禁止子目录、空名、当前目录/上级目录）
    if (relative.length === 0 || relative === '.' || relative === '..') {
      return;
    }
    for (let i = 0; i < relative.length; i++) {
      const ch: string = relative.charAt(i);
      if (ch === '/' || ch === '\\') {
        return;
      }
    }
    const targetPath: string = prefix + relative;
    DeviceService.removeSandboxFile(targetPath);
  }

  // 批量清理媒体文件（笔记删除、数据清除时调用）
  static removeSandboxMediaList(uris: string[], filesDir: string): void {
    for (const uri of uris) {
      DeviceService.removeSandboxMedia(uri, filesDir);
    }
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
