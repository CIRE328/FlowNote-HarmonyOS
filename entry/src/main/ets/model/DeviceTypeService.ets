// DeviceTypeService.ets
// 设备类型识别服务：自动判断当前设备是「手机」「平板」还是「电脑」，并保留手动覆盖以防误判。
//
// 【核心判定原则 / 为什么这样设计】
// 判定依据是硬件设备类型 deviceInfo.deviceType，而不是屏幕宽度或断点。
//   - deviceType === 'tablet'          -> 平板
//   - deviceType === '2in1' / 'pc'     -> 电脑（鸿蒙电脑；折叠电脑也是 2in1，仍属电脑）
//   - deviceType === 'phone' / 'default' -> 手机（含全部折叠手机形态）
//   - 其它（tv/wearable/car 等）        -> 按手机处理并如实标注
//
// 两个必须避免的误判：
//   1) 折叠手机（大折叠 Mate X、阔折叠 Pura X、三折叠 Mate XT）展开后宽度可达
//      700~1100vp，与平板相当。若按宽度/断点判定会被误判成平板；但它们的
//      deviceType 恒为 'phone'，因此只看 deviceType 就天然算手机。
//   2) 鸿蒙电脑（含折叠电脑 MateBook Fold）的 deviceType 是 '2in1'，屏幕也很大，
//      绝不能因为"不是 tablet"就兜底成手机——2in1 必须单独归为电脑。
// 折叠能力 display.isFoldable() 与折叠状态 getFoldStatus() 只用于「辅助展示」
// （如"折叠电脑""三折展开态"），绝不用于改变设备归类。
//
// 【API 依据】均已对照本机 HarmonyOS API 26 SDK 的 .d.ts 与华为官方文档核实：
//   @kit.BasicServicesKit : deviceInfo.deviceType、deviceInfo.DeviceTypes(API 20+)
//   @kit.ArkUI            : display.isFoldable()、display.getFoldStatus()、
//                          display.on/off('foldStatusChange', Callback<FoldStatus>)、
//                          display.FoldStatus 枚举、display.getDefaultDisplaySync()
//   官方文档             : OH_GetDeviceType 返回值 phone/default/tablet/tv/car/...
//                         阔折叠/阔直板应用开发指南（Pura X 的 FoldStatus）

import { deviceInfo, Callback, BusinessError, SuppressWarnings, SuppressWarningsType } from '@kit.BasicServicesKit';
import { display } from '@kit.ArkUI';
import { t } from './I18nService';

// 应用内部区分三类，便于接力方向判断。
// PC 表示鸿蒙电脑（deviceType 为 2in1，含折叠电脑），不是手机。
export enum DeviceCategory {
  PHONE = 'phone',
  TABLET = 'tablet',
  PC = 'pc'
}

// 手动覆盖：AUTO 表示信任自动识别
export enum DeviceOverride {
  AUTO = 'auto',
  PHONE = 'phone',
  TABLET = 'tablet',
  PC = 'pc'
}

// 一次识别的完整画像（数据诚实：保留原始值与判定依据）
// 用 @Observed class 而非 interface：ArkTS 严格模式下 @State 承载自定义对象更稳妥
@Observed
export class DeviceProfile {
  rawType: string = 'default';              // deviceInfo.deviceType 原始返回值
  autoCategory: DeviceCategory = DeviceCategory.PHONE;
  isFoldable: boolean = false;              // 是否可折叠设备
  foldStatus: number = 0;                   // FoldStatus 数值码
  foldLabel: string = t('不可折叠');
  foldForm: string = t('直板设备');            // 折叠形态描述
  screenWidthPx: number = 0;                // 屏幕宽度(px)，仅作参考，不参与判定
  reason: string = t('正在识别…');             // 判定依据
}

const FOLD_UNKNOWN: number = 0;
const FOLD_EXPANDED: number = 1;
const FOLD_FOLDED: number = 2;
const FOLD_HALF: number = 3;

@SuppressWarnings({ rules: [SuppressWarningsType.SYSCAP] })
export class DeviceTypeService {

  // 自动识别：同步执行，不需要权限、不需要 context
  static detect(): DeviceProfile {
    // 1) 硬件设备类型（唯一主判据）
    let rawType: string = 'default';
    try {
      rawType = deviceInfo.deviceType;
    } catch (err) {
      const e = err as BusinessError;
      console.warn(`[FlowNote] read deviceType failed: ${e.code}`);
      rawType = 'default';
    }
    if (rawType.length === 0) {
      rawType = 'default';
    }

    // 2) 折叠能力 / 折叠状态（辅助信息，不改变归类）
    let isFoldable: boolean = false;
    let foldStatus: number = FOLD_UNKNOWN;
    try {
      isFoldable = display.isFoldable();
      if (isFoldable) {
        // FoldStatus 是数字枚举，可直接赋给 number
        foldStatus = display.getFoldStatus();
      }
    } catch (err) {
      const e = err as BusinessError;
      console.warn(`[FlowNote] read fold info failed: ${e.code}`);
    }

    // 3) 屏幕宽度：仅展示，明确声明不参与判定
    let widthPx: number = 0;
    try {
      const d: display.Display = display.getDefaultDisplaySync();
      widthPx = d.width;
    } catch (err) {
      widthPx = 0;
    }

    // 4) 归类：tablet -> 平板；2in1/pc -> 电脑；phone/default/其它 -> 手机
    const isPcType: boolean = (rawType === '2in1' || rawType === 'pc');
    let autoCategory: DeviceCategory = DeviceCategory.PHONE;
    if (rawType === 'tablet') {
      autoCategory = DeviceCategory.TABLET;
    } else if (isPcType) {
      autoCategory = DeviceCategory.PC;
    } else {
      autoCategory = DeviceCategory.PHONE;
    }

    // 5) 判定依据文案（数据诚实）
    let reason: string = '';
    if (rawType === 'tablet') {
      reason = t('硬件类型 deviceType="{0}"，判定为平板', rawType);
    } else if (isPcType) {
      if (isFoldable) {
        reason = t('硬件类型 deviceType="{0}"（PC/二合一），且检测到可折叠能力；', rawType) +
          t('折叠电脑属于电脑，不按手机处理');
      } else {
        reason = t('硬件类型 deviceType="{0}"（PC/二合一），判定为鸿蒙电脑', rawType);
      }
    } else if (isFoldable) {
      reason = t('硬件类型 deviceType="{0}"（手机），且检测到可折叠能力；', rawType) +
        t('折叠手机（大折叠/阔折叠/三折叠）无论展开与否都属于手机，故按手机处理');
    } else if (rawType === 'phone') {
      reason = t('硬件类型 deviceType="{0}"，判定为手机', rawType);
    } else if (rawType === 'default') {
      reason = t('硬件类型 deviceType="{0}"（未明确），按最常见的手机形态处理', rawType);
    } else {
      reason = t('硬件类型 deviceType="{0}"（非手机/平板/电脑形态），按手机处理并可手动校正', rawType);
    }

    const result = new DeviceProfile();
    result.rawType = rawType;
    result.autoCategory = autoCategory;
    result.isFoldable = isFoldable;
    result.foldStatus = foldStatus;
    result.foldLabel = DeviceTypeService.foldLabel(foldStatus, isFoldable);
    result.foldForm = DeviceTypeService.foldForm(foldStatus, isFoldable, rawType);
    result.screenWidthPx = widthPx;
    result.reason = reason;
    return result;
  }

  // 折叠状态 -> 中文
  static foldLabel(status: number, isFoldable: boolean): string {
    if (!isFoldable || status === FOLD_UNKNOWN) {
      return t('不可折叠');
    }
    if (status === FOLD_EXPANDED) {
      return t('完全展开');
    }
    if (status === FOLD_FOLDED) {
      return t('折叠闭合');
    }
    if (status === FOLD_HALF) {
      return t('半折/悬停');
    }
    // 数值 >= 11 为「双折叠轴」状态，对应三折叠设备（本机 SDK 定义）
    if (status === 11 || status === 21 || status === 23) {
      return t('三折展开态');
    }
    if (status === 12 || status === 13 || status === 22) {
      return t('三折过渡态');
    }
    return t('折叠态({0})', status.toString());
  }

  // 折叠形态推断（辅助描述，不作为归类依据）
  // rawType 用于区分「折叠手机」与「折叠电脑」：两者都可折叠，但归属不同。
  static foldForm(status: number, isFoldable: boolean, rawType: string): string {
    const isPcType: boolean = (rawType === '2in1' || rawType === 'pc');
    if (isPcType) {
      return isFoldable ? t('折叠电脑（鸿蒙电脑）') : t('鸿蒙电脑（2in1）');
    }
    if (!isFoldable) {
      return t('直板设备');
    }
    // 双折叠轴状态码(>=11) => 三折叠手机
    if (status >= 11) {
      return t('三折叠手机（双折叠轴）');
    }
    return t('折叠手机（单折叠轴：大折叠/阔折叠/竖折）');
  }

  // 注册折叠状态变化监听，返回一个「取消监听」函数，页面销毁时直接调用即可。
  // 官方要求：callback 必须用同一个对象注册/注销，避免匿名函数导致内存泄漏；
  // 这里把 callback 闭包在返回的取消函数内，页面无需接触 display / Callback 类型。
  // 不可折叠设备返回 null。
  static registerFoldListener(onChange: (status: number) => void): (() => void) | null {
    try {
      if (!display.isFoldable()) {
        return null;
      }
      const cb: Callback<display.FoldStatus> = (data: display.FoldStatus): void => {
        onChange(data);
      };
      display.on('foldStatusChange', cb);
      const cancel = (): void => {
        try {
          display.off('foldStatusChange', cb);
        } catch (err) {
          const e = err as BusinessError;
          console.warn(`[FlowNote] off fold listener failed: ${e.code}`);
        }
      };
      return cancel;
    } catch (err) {
      const e = err as BusinessError;
      console.warn(`[FlowNote] register fold listener failed: ${e.code}`);
      return null;
    }
  }

  // 手动覆盖：优先级高于自动识别
  static effectiveCategory(profile: DeviceProfile, override: DeviceOverride): DeviceCategory {
    if (override === DeviceOverride.PHONE) {
      return DeviceCategory.PHONE;
    }
    if (override === DeviceOverride.TABLET) {
      return DeviceCategory.TABLET;
    }
    if (override === DeviceOverride.PC) {
      return DeviceCategory.PC;
    }
    return profile.autoCategory;
  }

  static categoryLabel(category: DeviceCategory): string {
    if (category === DeviceCategory.TABLET) {
      return t('平板');
    }
    if (category === DeviceCategory.PC) {
      return t('电脑');
    }
    return t('手机');
  }

  // 设备类型图标（用于界面展示，避免依赖图片资源）
  // 使用 Unicode 几何块字符，HarmonyOS Sans 字体稳定支持
  static categorySymbol(category: DeviceCategory): string {
    if (category === DeviceCategory.TABLET) {
      return '▤';
    }
    if (category === DeviceCategory.PC) {
      return '▣';
    }
    return '▯';
  }

  static overrideLabel(override: DeviceOverride): string {
    if (override === DeviceOverride.PHONE) {
      return t('手动指定：手机');
    }
    if (override === DeviceOverride.TABLET) {
      return t('手动指定：平板');
    }
    if (override === DeviceOverride.PC) {
      return t('手动指定：电脑');
    }
    return t('跟随自动识别');
  }

  // 从字符串安全还原为 DeviceOverride（避免 string as 枚举 的严格模式问题）
  static parseOverride(value: string): DeviceOverride {
    if (value === DeviceOverride.PHONE) {
      return DeviceOverride.PHONE;
    }
    if (value === DeviceOverride.TABLET) {
      return DeviceOverride.TABLET;
    }
    if (value === DeviceOverride.PC) {
      return DeviceOverride.PC;
    }
    return DeviceOverride.AUTO;
  }

  // 从字符串安全还原为 DeviceCategory（接力包里的 fromCategory/toCategory）
  static parseCategory(value: string): DeviceCategory {
    if (value === DeviceCategory.TABLET) {
      return DeviceCategory.TABLET;
    }
    if (value === DeviceCategory.PC) {
      return DeviceCategory.PC;
    }
    return DeviceCategory.PHONE;
  }
}
