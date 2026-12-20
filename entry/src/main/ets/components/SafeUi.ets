// SafeUi.ets
// UI 提示/弹窗安全封装：系统提示接口在参数异常或内部错误时可能抛出异常，
// 统一在封装内捕获并记录日志，避免业务页面因未捕获异常中断。

import { promptAction, UIContext } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';

// 安全获取宿主 UIAbilityContext：getHostContext 在未挂载或系统异常时可能返回 undefined 或抛异常
export function hostAbilityContext(uiContext: UIContext): common.UIAbilityContext | null {
  try {
    const context = uiContext.getHostContext();
    if (context === undefined || context === null) {
      return null;
    }
    return context as common.UIAbilityContext;
  } catch (error) {
    console.warn('[FlowNote] getHostContext failed');
    return null;
  }
}

// 安全展示 Toast：失败时仅记录日志，不向调用方抛出异常
export function showToast(uiContext: UIContext, options: promptAction.ShowToastOptions): void {
  try {
    uiContext.getPromptAction().showToast(options);
  } catch (error) {
    const err = error as Error;
    console.warn(`[FlowNote] showToast failed: ${err !== null && err !== undefined ? err.message : ''}`);
  }
}
