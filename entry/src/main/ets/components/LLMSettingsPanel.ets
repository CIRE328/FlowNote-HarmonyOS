// LLMSettingsPanel.ets
// 「大模型」设置面板：用户自行接入云端 API 服务商。
//
// 【数据诚实】密钥仅保存在本机且未加密，面板内明确提示风险。
// 【用户可控】开关关闭后 CloudLLMService 会短路所有请求；提供「清除配置」。

import { LLMConfig, LLMConfigService } from '../model/LLMConfigService';
import { CloudLLMService } from '../model/CloudLLMService';
import { Theme } from './Theme';
import { promptAction } from '@kit.ArkUI';

@Component
export struct LLMSettingsPanel {
  @State llmEnabled: boolean = false;
  @State baseUrl: string = '';
  @State apiKey: string = '';
  @State model: string = '';
  @State testing: boolean = false;
  @State resultText: string = '';
  @State resultOk: boolean = false;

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
    } else {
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

  build() {
    Column() {
        Text('在线大模型')
          .fontSize(Theme.FS_H2)
          .fontWeight(FontWeight.Bold)
          .fontColor(Theme.TEXT)
          .width('100%')
          .margin({ bottom: Theme.SP_SM })

        Text('本应用以云端 API 大模型为主推理，端侧模型仅负责识图、语音等辅助感知。请自行填入服务商提供的密钥。')
          .fontSize(Theme.FS_SMALL)
          .fontColor(Theme.TEXT_SECONDARY)
          .width('100%')
          .margin({ bottom: Theme.SP_MD })

        Row() {
          Column() {
            Text('启用云端大模型')
              .fontSize(Theme.FS_BODY)
              .fontColor(Theme.TEXT)
            Text('关闭后不会发出任何云端请求')
              .fontSize(Theme.FS_TINY)
              .fontColor(Theme.TEXT_HINT)
              .margin({ top: 2 })
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
          Toggle({ type: ToggleType.Switch, isOn: this.llmEnabled })
            .onChange((isOn: boolean) => { this.llmEnabled = isOn; })
        }
        .width('100%')
        .margin({ bottom: Theme.SP_LG })

        Column() {
          Text('服务地址 Base URL')
            .fontSize(Theme.FS_SMALL)
            .fontColor(Theme.TEXT_SECONDARY)
            .width('100%')
            .margin({ bottom: 4 })
          TextInput({ placeholder: '请输入服务地址', text: this.baseUrl })
            .width('100%')
            .height(40)
            .fontSize(Theme.FS_BODY)
            .backgroundColor(Theme.INPUT_BG)
            .borderRadius(Theme.RADIUS_MD)
            .onChange((value: string) => { this.baseUrl = value; })
          // 示例固定显示（输入后也不消失），框内占位文字由系统在输入时自动隐藏
          Text('示例：https://api.deepseek.com/v1')
            .fontSize(Theme.FS_TINY)
            .fontColor(Theme.TEXT_HINT)
            .width('100%')
            .margin({ top: 4 })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .margin({ bottom: Theme.SP_MD })

        Column() {
          Text('API Key')
            .fontSize(Theme.FS_SMALL)
            .fontColor(Theme.TEXT_SECONDARY)
            .width('100%')
            .margin({ bottom: 4 })
          TextInput({ placeholder: '请输入API Key', text: this.apiKey })
            .width('100%')
            .height(40)
            .fontSize(Theme.FS_BODY)
            .backgroundColor(Theme.INPUT_BG)
            .borderRadius(Theme.RADIUS_MD)
            .type(InputType.Password)
            .onChange((value: string) => { this.apiKey = value; })
          // 示例固定显示（输入后也不消失），框内占位文字由系统在输入时自动隐藏
          Text('示例：sk-...')
            .fontSize(Theme.FS_TINY)
            .fontColor(Theme.TEXT_HINT)
            .width('100%')
            .margin({ top: 4 })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .margin({ bottom: Theme.SP_MD })

        Column() {
          Text('模型名')
            .fontSize(Theme.FS_SMALL)
            .fontColor(Theme.TEXT_SECONDARY)
            .width('100%')
            .margin({ bottom: 4 })
          TextInput({ placeholder: '请输入模型名', text: this.model })
            .width('100%')
            .height(40)
            .fontSize(Theme.FS_BODY)
            .backgroundColor(Theme.INPUT_BG)
            .borderRadius(Theme.RADIUS_MD)
            .onChange((value: string) => { this.model = value; })
          // 示例固定显示（输入后也不消失），框内占位文字由系统在输入时自动隐藏
          Text('示例：deepseek-flash')
            .fontSize(Theme.FS_TINY)
            .fontColor(Theme.TEXT_HINT)
            .width('100%')
            .margin({ top: 4 })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .margin({ bottom: Theme.SP_SM })

        Text('兼容 OpenAI /chat/completions 协议的服务商均可接入；地址可填到 /v1 或完整接口路径。')
          .fontSize(Theme.FS_TINY)
          .fontColor(Theme.TEXT_HINT)
          .width('100%')
          .margin({ bottom: Theme.SP_SM })

        Text('密钥仅保存在本机、未加密；请勿在公共设备填写，可随时清除。')
          .fontSize(Theme.FS_TINY)
          .fontColor(Theme.WARNING)
          .width('100%')
          .margin({ bottom: Theme.SP_LG })

        Row() {
          Button('保存配置')
            .layoutWeight(1)
            .height(38)
            .fontSize(Theme.FS_SMALL)
            .backgroundColor(Theme.PRIMARY)
            .fontColor(Theme.ON_PRIMARY)
            .borderRadius(Theme.RADIUS_MD)
            .onClick(() => { this.saveConfig(); })
          Blank().width(8)
          Button(this.testing ? '连接中…' : '测试连接')
            .layoutWeight(1)
            .height(38)
            .fontSize(Theme.FS_SMALL)
            .backgroundColor(Theme.PRIMARY_LIGHT)
            .fontColor(Theme.PRIMARY)
            .borderRadius(Theme.RADIUS_MD)
            .enabled(!this.testing)
            .onClick(() => { this.testConnection(); })
        }
        .width('100%')

        if (this.resultText.length > 0) {
          Text(this.resultText)
            .fontSize(Theme.FS_SMALL)
            .fontColor(this.resultOk ? Theme.SUCCESS : Theme.DANGER)
            .width('100%')
            .margin({ top: Theme.SP_MD })
        }

        Button('清除 API 配置')
          .width('100%')
          .height(38)
          .fontSize(Theme.FS_SMALL)
          .backgroundColor(Theme.DANGER_LIGHT)
          .fontColor(Theme.DANGER)
          .borderRadius(Theme.RADIUS_MD)
          .onClick(() => { this.clearConfig(); })
          .margin({ top: Theme.SP_LG })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }
}
