import formBindingData from "@ohos:app.form.formBindingData";
import FormExtensionAbility from "@ohos:app.form.FormExtensionAbility";
import formInfo from "@ohos:app.form.formInfo";
import formProvider from "@ohos:app.form.formProvider";
import type Want from "@ohos:app.ability.Want";
import preferences from "@ohos:data.preferences";
import type { BusinessError } from "@ohos:base";
const STORE_NAME: string = 'flownote_store';
const KEY_PENDING: string = 'widget_pending_count';
// 卡片数据契约（ArkTS 要求对象字面量对应显式声明的接口）
interface ReviewFormData {
    reviewCount: string;
}
export default class EntryFormAbility extends FormExtensionAbility {
    onAddForm(want: Want): formBindingData.FormBindingData {
        // 先返回默认数据，保证卡片立即显示
        const defaultData: ReviewFormData = { reviewCount: '0' };
        // 异步读取真实待复习数并刷新
        this.refreshCount(want);
        return formBindingData.createFormBindingData(defaultData);
    }
    // 读取 Preferences 中的待复习数，刷新卡片
    private async refreshCount(want: Want): Promise<void> {
        try {
            const formId: string = want.parameters?.[formInfo.FormParam.IDENTITY_KEY] as string;
            if (formId === undefined || formId.length === 0) {
                return;
            }
            const count: number = await this.readPending();
            const data: ReviewFormData = { reviewCount: count.toString() };
            await formProvider.updateForm(formId, formBindingData.createFormBindingData(data));
        }
        catch (error) {
            const e = error as BusinessError;
            console.warn(`[FlowNote] form refresh failed: ${e.code}, ${e.message}`);
        }
    }
    // 从 Preferences 读取待复习数量（主应用写入字符串）
    private async readPending(): Promise<number> {
        try {
            const store = await preferences.getPreferences(this.context, STORE_NAME);
            const raw: string = await store.get(KEY_PENDING, '0') as string;
            const value: number = Number.parseInt(raw, 10);
            return Number.isNaN(value) ? 0 : value;
        }
        catch (error) {
            return 0;
        }
    }
    onUpdateForm(formId: string): void {
        // 定时刷新时重新读取待复习数
        this.updateById(formId);
    }
    private async updateById(formId: string): Promise<void> {
        try {
            const count: number = await this.readPending();
            const data: ReviewFormData = { reviewCount: count.toString() };
            await formProvider.updateForm(formId, formBindingData.createFormBindingData(data));
        }
        catch (error) {
            // 忽略刷新失败
        }
    }
    onFormEvent(formId: string, message: string): void {
        // 卡片内交互事件（本卡片使用 FormLink 跳转，无需处理）
    }
    onRemoveForm(formId: string): void {
        // 卡片被移除，无需额外清理
    }
    onAcquireFormState(want: Want): formInfo.FormState {
        return formInfo.FormState.READY;
    }
}
