// ThemeModeService.ets
// 外观模式服务：跟随系统 / 手动浅色 / 手动深色。
// 选择结果持久化到 Preferences，并由 EntryAbility 在启动时重新应用到应用级 colorMode。
// 说明：ApplicationContext.setColorMode 只在当前进程生效，不会跨启动保留，因此必须落盘。

import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { StorageService, KEY_THEME_MODE } from './StorageService';

export class ThemeModeService {
  static readonly SYSTEM: string = 'system';
  static readonly LIGHT: string = 'light';
  static readonly DARK: string = 'dark';

  // 非法值统一回落为跟随系统
  static parse(mode: string): string {
    if (mode === ThemeModeService.LIGHT || mode === ThemeModeService.DARK) {
      return mode;
    }
    return ThemeModeService.SYSTEM;
  }

  static async load(): Promise<string> {
    const saved: string = await StorageService.getString(KEY_THEME_MODE, ThemeModeService.SYSTEM);
    return ThemeModeService.parse(saved);
  }

  static async save(mode: string): Promise<boolean> {
    return await StorageService.putStringChecked(KEY_THEME_MODE, ThemeModeService.parse(mode));
  }

  static colorMode(mode: string): ConfigurationConstant.ColorMode {
    if (mode === ThemeModeService.DARK) {
      return ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    }
    if (mode === ThemeModeService.LIGHT) {
      return ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
    }
    return ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
  }

  static apply(mode: string, context: common.Context): void {
    try {
      context.getApplicationContext().setColorMode(ThemeModeService.colorMode(mode));
    } catch (error) {
      console.error(`[FlowNote] setColorMode failed: ${JSON.stringify(error)}`);
    }
  }
}
