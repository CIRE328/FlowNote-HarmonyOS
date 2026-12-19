if (!("finalizeConstruction" in ViewPU.prototype)) {
    Reflect.set(ViewPU.prototype, "finalizeConstruction", () => { });
}
interface LLMSettingsPanel_Params {
    llmEnabled?: boolean;
    baseUrl?: string;
    apiKey?: string;
    model?: string;
    testing?: boolean;
    resultText?: string;
    resultOk?: boolean;
}
import { LLMConfigService } from "@bundle:com.flownote.learning/entry/ets/model/LLMConfigService";
import type { LLMConfig } from "@bundle:com.flownote.learning/entry/ets/model/LLMConfigService";
import { CloudLLMService } from "@bundle:com.flownote.learning/entry/ets/model/CloudLLMService";
import { Theme } from "@bundle:com.flownote.learning/entry/ets/components/Theme";
import promptAction from "@ohos:promptAction";
export class LLMSettingsPanel extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.__llmEnabled = new ObservedPropertySimplePU(false, this, "llmEnabled");
        this.__baseUrl = new ObservedPropertySimplePU('', this, "baseUrl");
        this.__apiKey = new ObservedPropertySimplePU('', this, "apiKey");
        this.__model = new ObservedPropertySimplePU('', this, "model");
        this.__testing = new ObservedPropertySimplePU(false, this, "testing");
        this.__resultText = new ObservedPropertySimplePU('', this, "resultText");
        this.__resultOk = new ObservedPropertySimplePU(false, this, "resultOk");
        this.setInitiallyProvidedValue(params);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: LLMSettingsPanel_Params) {
        if (params.llmEnabled !== undefined) {
            this.llmEnabled = params.llmEnabled;
        }
        if (params.baseUrl !== undefined) {
            this.baseUrl = params.baseUrl;
        }
        if (params.apiKey !== undefined) {
            this.apiKey = params.apiKey;
        }
        if (params.model !== undefined) {
            this.model = params.model;
        }
        if (params.testing !== undefined) {
            this.testing = params.testing;
        }
        if (params.resultText !== undefined) {
            this.resultText = params.resultText;
        }
        if (params.resultOk !== undefined) {
            this.resultOk = params.resultOk;
        }
    }
    updateStateVars(params: LLMSettingsPanel_Params) {
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
        this.__llmEnabled.purgeDependencyOnElmtId(rmElmtId);
        this.__baseUrl.purgeDependencyOnElmtId(rmElmtId);
        this.__apiKey.purgeDependencyOnElmtId(rmElmtId);
        this.__model.purgeDependencyOnElmtId(rmElmtId);
        this.__testing.purgeDependencyOnElmtId(rmElmtId);
        this.__resultText.purgeDependencyOnElmtId(rmElmtId);
        this.__resultOk.purgeDependencyOnElmtId(rmElmtId);
    }
    aboutToBeDeleted() {
        this.__llmEnabled.aboutToBeDeleted();
        this.__baseUrl.aboutToBeDeleted();
        this.__apiKey.aboutToBeDeleted();
        this.__model.aboutToBeDeleted();
        this.__testing.aboutToBeDeleted();
        this.__resultText.aboutToBeDeleted();
        this.__resultOk.aboutToBeDeleted();
        SubscriberManager.Get().delete(this.id__());
        this.aboutToBeDeletedInternal();
    }
    private __llmEnabled: ObservedPropertySimplePU<boolean>;
    get llmEnabled() {
        return this.__llmEnabled.get();
    }
    set llmEnabled(newValue: boolean) {
        this.__llmEnabled.set(newValue);
    }
    private __baseUrl: ObservedPropertySimplePU<string>;
    get baseUrl() {
        return this.__baseUrl.get();
    }
    set baseUrl(newValue: string) {
        this.__baseUrl.set(newValue);
    }
    private __apiKey: ObservedPropertySimplePU<string>;
    get apiKey() {
        return this.__apiKey.get();
    }
    set apiKey(newValue: string) {
        this.__apiKey.set(newValue);
    }
    private __model: ObservedPropertySimplePU<string>;
    get model() {
        return this.__model.get();
    }
    set model(newValue: string) {
        this.__model.set(newValue);
    }
    private __testing: ObservedPropertySimplePU<boolean>;
    get testing() {
        return this.__testing.get();
    }
    set testing(newValue: boolean) {
        this.__testing.set(newValue);
    }
    private __resultText: ObservedPropertySimplePU<string>;
    get resultText() {
        return this.__resultText.get();
    }
    set resultText(newValue: string) {
        this.__resultText.set(newValue);
    }
    private __resultOk: ObservedPropertySimplePU<boolean>;
    get resultOk() {
        return this.__resultOk.get();
    }
    set resultOk(newValue: boolean) {
        this.__resultOk.set(newValue);
    }
    aboutToAppear(): void {
        // ArkUI 生命周期签名保持 void，异步读取拆到独立方法（与 ReviewPage 一致）
        this.loadConfig();
    }
    private async loadConfig(): Promise<void> {
        const config: LLMConfig = await LLMConfigService.load();
        this.llmEnabled = config.enabled;
        this.baseUrl = config.baseUrl;
        this.apiKey = config.apiKey;
        this.model = config.model;
    }
    private current(): LLMConfig {
        const base: LLMConfig = LLMConfigService.defaultConfig();
        return {
            enabled: this.llmEnabled,
            baseUrl: this.baseUrl.trim(),
            apiKey: this.apiKey.trim(),
            model: this.model.trim(),
            temperature: base.temperature,
            maxTokens: base.maxTokens
        };
    }
    private async saveConfig(): Promise<void> {
        await LLMConfigService.save(this.current());
        promptAction.showToast({ message: '配置已保存到本机', duration: 1600 });
    }
    private async testConnection(): Promise<void> {
        const config: LLMConfig = this.current();
        if (!LLMConfigService.ready(config)) {
            this.resultOk = false;
            this.resultText = '请先开启，并填写服务地址、API Key 与模型名';
            return;
        }
        this.testing = true;
        this.resultText = '正在连接…';
        const result = await CloudLLMService.testConnection(config);
        this.testing = false;
        this.resultOk = result.ok;
        if (result.ok) {
            this.resultText = '连接成功（' + result.latencyMs.toString() + ' ms）：' +
                result.content.substring(0, 40);
            await LLMConfigService.save(config);
        }
        else {
            this.resultText = '连接失败：' + result.error;
        }
    }
    private async clearConfig(): Promise<void> {
        await LLMConfigService.clear();
        const base: LLMConfig = LLMConfigService.defaultConfig();
        this.llmEnabled = false;
        this.baseUrl = base.baseUrl;
        this.apiKey = '';
        this.model = base.model;
        this.resultOk = false;
        this.resultText = '已清除本机 API 配置';
        promptAction.showToast({ message: '已清除 API 配置', duration: 1600 });
    }
    initialRender() {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.width('100%');
            Column.alignItems(HorizontalAlign.Start);
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('在线大模型');
            Text.fontSize(Theme.FS_H2);
            Text.fontWeight(FontWeight.Bold);
            Text.fontColor(Theme.TEXT);
            Text.width('100%');
            Text.margin({ bottom: Theme.SP_SM });
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('本应用以云端 API 大模型为主推理，端侧模型仅负责识图、语音等辅助感知。请自行填入服务商提供的密钥。');
            Text.fontSize(Theme.FS_SMALL);
            Text.fontColor(Theme.TEXT_SECONDARY);
            Text.width('100%');
            Text.margin({ bottom: Theme.SP_MD });
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width('100%');
            Row.margin({ bottom: Theme.SP_LG });
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.alignItems(HorizontalAlign.Start);
            Column.layoutWeight(1);
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('启用云端大模型');
            Text.fontSize(Theme.FS_BODY);
            Text.fontColor(Theme.TEXT);
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('关闭后不会发出任何云端请求');
            Text.fontSize(Theme.FS_TINY);
            Text.fontColor(Theme.TEXT_HINT);
            Text.margin({ top: 2 });
        }, Text);
        Text.pop();
        Column.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Toggle.create({ type: ToggleType.Switch, isOn: this.llmEnabled });
            Toggle.onChange((isOn: boolean) => { this.llmEnabled = isOn; });
        }, Toggle);
        Toggle.pop();
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.width('100%');
            Column.alignItems(HorizontalAlign.Start);
            Column.margin({ bottom: Theme.SP_MD });
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('服务地址 Base URL');
            Text.fontSize(Theme.FS_SMALL);
            Text.fontColor(Theme.TEXT_SECONDARY);
            Text.width('100%');
            Text.margin({ bottom: 4 });
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            TextInput.create({ placeholder: '请输入服务地址', text: this.baseUrl });
            TextInput.width('100%');
            TextInput.height(40);
            TextInput.fontSize(Theme.FS_BODY);
            TextInput.backgroundColor(Theme.CARD);
            TextInput.borderRadius(8);
            TextInput.onChange((value: string) => { this.baseUrl = value; });
        }, TextInput);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 示例固定显示（输入后也不消失），框内占位文字由系统在输入时自动隐藏
            Text.create('示例：https://api.deepseek.com/v1');
            // 示例固定显示（输入后也不消失），框内占位文字由系统在输入时自动隐藏
            Text.fontSize(Theme.FS_TINY);
            // 示例固定显示（输入后也不消失），框内占位文字由系统在输入时自动隐藏
            Text.fontColor(Theme.TEXT_HINT);
            // 示例固定显示（输入后也不消失），框内占位文字由系统在输入时自动隐藏
            Text.width('100%');
            // 示例固定显示（输入后也不消失），框内占位文字由系统在输入时自动隐藏
            Text.margin({ top: 4 });
        }, Text);
        // 示例固定显示（输入后也不消失），框内占位文字由系统在输入时自动隐藏
        Text.pop();
        Column.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.width('100%');
            Column.alignItems(HorizontalAlign.Start);
            Column.margin({ bottom: Theme.SP_MD });
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('API Key');
            Text.fontSize(Theme.FS_SMALL);
            Text.fontColor(Theme.TEXT_SECONDARY);
            Text.width('100%');
            Text.margin({ bottom: 4 });
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            TextInput.create({ placeholder: '请输入API Key', text: this.apiKey });
            TextInput.width('100%');
            TextInput.height(40);
            TextInput.fontSize(Theme.FS_BODY);
            TextInput.backgroundColor(Theme.CARD);
            TextInput.borderRadius(8);
            TextInput.type(InputType.Password);
            TextInput.onChange((value: string) => { this.apiKey = value; });
        }, TextInput);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 示例固定显示（输入后也不消失），框内占位文字由系统在输入时自动隐藏
            Text.create('示例：sk-...');
            // 示例固定显示（输入后也不消失），框内占位文字由系统在输入时自动隐藏
            Text.fontSize(Theme.FS_TINY);
            // 示例固定显示（输入后也不消失），框内占位文字由系统在输入时自动隐藏
            Text.fontColor(Theme.TEXT_HINT);
            // 示例固定显示（输入后也不消失），框内占位文字由系统在输入时自动隐藏
            Text.width('100%');
            // 示例固定显示（输入后也不消失），框内占位文字由系统在输入时自动隐藏
            Text.margin({ top: 4 });
        }, Text);
        // 示例固定显示（输入后也不消失），框内占位文字由系统在输入时自动隐藏
        Text.pop();
        Column.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.width('100%');
            Column.alignItems(HorizontalAlign.Start);
            Column.margin({ bottom: Theme.SP_SM });
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('模型名');
            Text.fontSize(Theme.FS_SMALL);
            Text.fontColor(Theme.TEXT_SECONDARY);
            Text.width('100%');
            Text.margin({ bottom: 4 });
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            TextInput.create({ placeholder: '请输入模型名', text: this.model });
            TextInput.width('100%');
            TextInput.height(40);
            TextInput.fontSize(Theme.FS_BODY);
            TextInput.backgroundColor(Theme.CARD);
            TextInput.borderRadius(8);
            TextInput.onChange((value: string) => { this.model = value; });
        }, TextInput);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 示例固定显示（输入后也不消失），框内占位文字由系统在输入时自动隐藏
            Text.create('示例：deepseek-flash');
            // 示例固定显示（输入后也不消失），框内占位文字由系统在输入时自动隐藏
            Text.fontSize(Theme.FS_TINY);
            // 示例固定显示（输入后也不消失），框内占位文字由系统在输入时自动隐藏
            Text.fontColor(Theme.TEXT_HINT);
            // 示例固定显示（输入后也不消失），框内占位文字由系统在输入时自动隐藏
            Text.width('100%');
            // 示例固定显示（输入后也不消失），框内占位文字由系统在输入时自动隐藏
            Text.margin({ top: 4 });
        }, Text);
        // 示例固定显示（输入后也不消失），框内占位文字由系统在输入时自动隐藏
        Text.pop();
        Column.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('兼容 OpenAI /chat/completions 协议的服务商均可接入；地址可填到 /v1 或完整接口路径。');
            Text.fontSize(Theme.FS_TINY);
            Text.fontColor(Theme.TEXT_HINT);
            Text.width('100%');
            Text.margin({ bottom: Theme.SP_SM });
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('密钥仅保存在本机、未加密；请勿在公共设备填写，可随时清除。');
            Text.fontSize(Theme.FS_TINY);
            Text.fontColor(Theme.WARNING);
            Text.width('100%');
            Text.margin({ bottom: Theme.SP_LG });
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width('100%');
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Button.createWithLabel('保存配置');
            Button.layoutWeight(1);
            Button.height(38);
            Button.fontSize(Theme.FS_SMALL);
            Button.backgroundColor(Theme.PRIMARY);
            Button.fontColor(Color.White);
            Button.onClick(() => { this.saveConfig(); });
        }, Button);
        Button.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Blank.create();
            Blank.width(8);
        }, Blank);
        Blank.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Button.createWithLabel(this.testing ? '连接中…' : '测试连接');
            Button.layoutWeight(1);
            Button.height(38);
            Button.fontSize(Theme.FS_SMALL);
            Button.backgroundColor(Theme.PRIMARY_LIGHT);
            Button.fontColor(Theme.PRIMARY);
            Button.enabled(!this.testing);
            Button.onClick(() => { this.testConnection(); });
        }, Button);
        Button.pop();
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.resultText.length > 0) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create(this.resultText);
                        Text.fontSize(Theme.FS_SMALL);
                        Text.fontColor(this.resultOk ? Theme.SUCCESS : Theme.DANGER);
                        Text.width('100%');
                        Text.margin({ top: Theme.SP_MD });
                    }, Text);
                    Text.pop();
                });
            }
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                });
            }
        }, If);
        If.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Button.createWithLabel('清除 API 配置');
            Button.width('100%');
            Button.height(38);
            Button.fontSize(Theme.FS_SMALL);
            Button.backgroundColor(Theme.CARD);
            Button.fontColor(Theme.DANGER);
            Button.border({ width: 1, color: Theme.DANGER });
            Button.onClick(() => { this.clearConfig(); });
            Button.margin({ top: Theme.SP_LG });
        }, Button);
        Button.pop();
        Column.pop();
    }
    rerender() {
        this.updateDirtyElements();
    }
    public __resetStateVarsOnReuse__Internal(params: Object): void {
    }
}
