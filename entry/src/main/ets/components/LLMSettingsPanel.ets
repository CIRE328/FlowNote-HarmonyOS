// LLMSettingsPanel.ets
// 「大模型」设置面板：用户自行接入云端 API 服务商。
//
// 【数据安全】密钥通过系统安全存储（Asset Store）加密保存在本机，不落明文。
// 【用户可控】开关关闭后 CloudLLMService 会短路所有请求；提供「清除配置」。
//            折叠分组「详细功能设置」可精细控制 6 个功能是否调用在线大模型。

import { t } from '../model/I18nService';
import { LLMConfig, LLMConfigService, LLMFeatureFlags, LLMFeatureKey } from '../model/LLMConfigService';
import { CloudLLMService } from '../model/CloudLLMService';
import { WebSearchService } from '../model/WebSearchService';
import { Theme } from './Theme';
import { showToast } from './SafeUi';


interface FeatureItem {
  key: LLMFeatureKey;
  title: string;
  desc: string;
}

const FEATURE_ITEMS: FeatureItem[] = [
  {
    key: 'captureTranslate',
    title: "采集后自动翻译",
    desc: "关闭后不再自动生成译文笔记（无本地翻译替代）"
  },
  {
    key: 'audioTranscribe',
    title: "音频云端转写",
    desc: "关闭后仅使用端侧离线转写（仅中文、单段 ≤56s）"
  },
  {
    key: 'doubtDiscovery',
    title: "疑点发现",
    desc: "关闭后改用端侧规则与学习统计（无深层语义追问）"
  },
  {
    key: 'materialOrganize',
    title: "资料整理与摘要",
    desc: "关闭后改用端侧关键词聚簇与抽取式摘要（无外文摘要）"
  },
  {
    key: 'goalPlan',
    title: "目标与学习计划",
    desc: "关闭后改用本地排期算法（按时长、复习与画像分配）"
  },
  {
    key: 'profileQA',
    title: "画像问答与技能编排",
    desc: "关闭后无法发起自由问答与端云工具调用"
  }
];

@Component
export struct LLMSettingsPanel {
  @StorageProp('flownote_lang') language: string = 'zh-CN';
  @State llmEnabled: boolean = false;
  @State baseUrl: string = '';
  @State apiKey: string = '';
  @State model: string = '';
  @State testing: boolean = false;
  @State resultText: string = '';
  @State resultOk: boolean = false;
  @State detailOpen: boolean = false;
  @State features: LLMFeatureFlags = LLMConfigService.defaultFeatures();
  @State searchEndpoint: string = '';
  @State searchKey: string = '';
  @State searchTesting: boolean = false;
  @State searchResultText: string = '';
  @State searchResultOk: boolean = false;
  // 设置页清除全部信息后自增：重新加载配置，避免面板残留旧值并在后续操作时写回
  @StorageLink('flownote_data_rev') @Watch('onDataReset') dataRev: number = 0;

  // 首次加载任务：自动保存必须等它完成，避免用空字段覆盖已保存配置/删除密钥
  private loadTask: Promise<void> = Promise.resolve();
  // 用户在加载完成前已切换过总开关/子功能：加载结果不得覆盖用户刚做的选择
  private userChangedToggles: boolean = false;
  // 加载序号与已编辑字段：避免过期加载结果覆盖用户输入
  private loadSeq: number = 0;
  private dirtyFields: string[] = [];

  private markDirty(field: string): void {
    if (this.dirtyFields.indexOf(field) < 0) {
      this.dirtyFields.push(field);
    }
  }

  private isDirty(field: string): boolean {
    return this.dirtyFields.indexOf(field) >= 0;
  }

  aboutToAppear(): void {
    // ArkUI 生命周期签名保持 void，异步读取拆到独立方法（与 ReviewPage 一致）
    this.loadTask = this.loadConfig();
  }

  private onDataReset(): void {
    // 数据已被清空：丢弃旧状态并重新读取（此时应为空配置）
    this.userChangedToggles = false;
    this.dirtyFields = [];
    this.resultText = '';
    this.resultOk = false;
    this.searchResultText = '';
    this.searchResultOk = false;
    this.testing = false;
    this.searchTesting = false;
    this.loadTask = this.loadConfig();
  }

  private async loadConfig(): Promise<void> {
    const seq: number = ++this.loadSeq;
    const config: LLMConfig = await LLMConfigService.load();
    if (seq !== this.loadSeq) {
      return;
    }
    const endpoint: string = await WebSearchService.endpoint();
    if (seq !== this.loadSeq) {
      return;
    }
    const searchKey: string = await WebSearchService.apiKey();
    if (seq !== this.loadSeq) {
      return;
    }
    if (!this.isDirty('baseUrl')) {
      this.baseUrl = config.baseUrl;
    }
    if (!this.isDirty('apiKey')) {
      this.apiKey = config.apiKey;
    }
    if (!this.isDirty('model')) {
      this.model = config.model;
    }
    if (!this.isDirty('searchEndpoint')) {
      this.searchEndpoint = endpoint;
    }
    if (!this.isDirty('searchKey')) {
      this.searchKey = searchKey;
    }
    if (!this.userChangedToggles) {
      this.llmEnabled = config.enabled;
      this.features = config.features;
    }
  }

  private async saveSearchConfig(): Promise<void> {
    const ep: string = this.searchEndpoint.trim();
    if (ep.length > 0 && !WebSearchService.isHttpsEndpoint(ep)) {
      this.searchResultOk = false;
      this.searchResultText = t("为了你的数据安全请配置服务地址为以https://开头");
      await this.showHttpsDialog();
      return;
    }
    const ok: boolean = await WebSearchService.configure(ep, this.searchKey);
    if (!ok) {
      this.searchResultOk = false;
      this.searchResultText = t("检索配置保存失败，请重试");
      showToast(this.getUIContext(), { message: t("检索配置保存失败，请重试"), duration: 1800 });
      return;
    }
    this.searchEndpoint = ep;
    this.searchKey = this.searchKey.trim();
    showToast(this.getUIContext(), { message: t("检索端点已保存"), duration: 1800 });
  }

  private confirmClearSearchConfig(): void {
    this.getUIContext().showAlertDialog({
      title: t("清除检索配置"),
      message: t("清除后自定义检索端点与密钥将被移除，内置必应搜索仍可使用，确定清除吗？"),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: t("取消"),
        action: () => {}
      },
      secondaryButton: {
        value: t("清除"),
        fontColor: Theme.DANGER,
        action: () => { this.doClearSearchConfig(); }
      }
    });
  }

  private async doClearSearchConfig(): Promise<void> {
    try {
      const cleared: boolean = await WebSearchService.clear();
      if (!cleared) {
        showToast(this.getUIContext(), { message: t("清除检索配置失败，请重试"), duration: 1800 });
        return;
      }
      this.searchEndpoint = '';
      this.searchKey = '';
      this.searchResultOk = false;
      this.searchResultText = t("已清除检索端点配置");
      showToast(this.getUIContext(), { message: t("已清除检索端点配置"), duration: 1600 });
    } catch (error) {
      showToast(this.getUIContext(), { message: t("清除检索配置失败，请重试"), duration: 1800 });
    }
  }

  private async testSearchConnection(): Promise<void> {
    if (this.searchTesting) {
      return;
    }
    const ep: string = this.searchEndpoint.trim();
    if (ep.length > 0 && !WebSearchService.isHttpsEndpoint(ep)) {
      this.searchResultOk = false;
      this.searchResultText = t("为了你的数据安全请配置服务地址为以https://开头");
      await this.showHttpsDialog();
      return;
    }
    this.searchTesting = true;
    this.searchResultText = t("正在连接…");
    try {
      const result = await WebSearchService.testConnection(ep, this.searchKey);
      this.searchResultOk = result.ok;
      this.searchResultText = result.message;
    } catch (error) {
      this.searchResultOk = false;
      this.searchResultText = t("连接测试失败，请重试");
    } finally {
      this.searchTesting = false;
    }
  }

  private current(): LLMConfig {
    const base: LLMConfig = LLMConfigService.defaultConfig();
    return {
      enabled: this.llmEnabled,
      baseUrl: this.baseUrl.trim(),
      apiKey: this.apiKey.trim(),
      model: this.model.trim(),
      temperature: base.temperature,
      maxTokens: base.maxTokens,
      features: this.features
    };
  }

  private async showHttpsDialog(): Promise<void> {
    try {
      await this.getUIContext().getPromptAction().showDialog({
        title: t("服务地址协议不安全"),
        message: t("为了你的数据安全请配置服务地址为以https://开头"),
        buttons: [{ text: t("我知道了"), color: Theme.PRIMARY }]
      });
    } catch (error) {
      // 用户关闭弹窗
    }
  }

  private async saveConfig(): Promise<void> {
    const url: string = this.baseUrl.trim();
    if (url.length > 0 && !LLMConfigService.isHttpsBaseUrl(url)) {
      this.resultOk = false;
      this.resultText = t("为了你的数据安全请配置服务地址为以https://开头");
      await this.showHttpsDialog();
      return;
    }
    const saved: boolean = await LLMConfigService.save(this.current());
    if (!saved) {
      this.resultOk = false;
      this.resultText = t("密钥保存失败，请重试");
      showToast(this.getUIContext(), { message: t("密钥保存失败，请重试"), duration: 1800 });
      return;
    }
    showToast(this.getUIContext(), { message: t("配置已保存到本机"), duration: 1600 });
  }

  private async autoSave(): Promise<boolean> {
    // 先等待初始配置加载完成，确保 baseUrl/apiKey/model 不是初始空值
    await this.loadTask;
    const url: string = this.baseUrl.trim();
    if (url.length > 0 && !LLMConfigService.isHttpsBaseUrl(url)) {
      showToast(this.getUIContext(), {
        message: t("为了你的数据安全请配置服务地址为以https://开头"),
        duration: 2000
      });
      return false;
    }
    const saved: boolean = await LLMConfigService.save(this.current());
    if (!saved) {
      showToast(this.getUIContext(), { message: t("设置保存失败，请重试"), duration: 1800 });
      return false;
    }
    return true;
  }

  private enabledFeatureCount(): number {
    let count: number = 0;
    const features: LLMFeatureFlags = this.features;
    for (const item of FEATURE_ITEMS) {
      if (LLMConfigService.featureValue(features, item.key)) {
        count++;
      }
    }
    return count;
  }

  private setFeature(key: LLMFeatureKey, value: boolean): void {
    const next: LLMFeatureFlags = {
      captureTranslate: this.features.captureTranslate,
      audioTranscribe: this.features.audioTranscribe,
      doubtDiscovery: this.features.doubtDiscovery,
      materialOrganize: this.features.materialOrganize,
      goalPlan: this.features.goalPlan,
      profileQA: this.features.profileQA
    };
    switch (key) {
      case 'captureTranslate':
        next.captureTranslate = value;
        break;
      case 'audioTranscribe':
        next.audioTranscribe = value;
        break;
      case 'doubtDiscovery':
        next.doubtDiscovery = value;
        break;
      case 'materialOrganize':
        next.materialOrganize = value;
        break;
      case 'goalPlan':
        next.goalPlan = value;
        break;
      case 'profileQA':
        next.profileQA = value;
        break;
      default:
        return;
    }
    this.features = next;
    this.userChangedToggles = true;
    this.autoSave();
  }

  private async restoreAllFeatures(): Promise<void> {
    this.features = LLMConfigService.defaultFeatures();
    this.userChangedToggles = true;
    const saved: boolean = await this.autoSave();
    if (saved) {
      showToast(this.getUIContext(), { message: t("已恢复全部功能为开启"), duration: 1600 });
    }
  }

  private async testConnection(): Promise<void> {
    if (this.testing) {
      return;
    }
    const config: LLMConfig = this.current();
    if (config.baseUrl.length > 0 && !LLMConfigService.isHttpsBaseUrl(config.baseUrl)) {
      this.resultOk = false;
      this.resultText = t("为了你的数据安全请配置服务地址为以https://开头");
      await this.showHttpsDialog();
      return;
    }
    if (!LLMConfigService.ready(config)) {
      this.resultOk = false;
      this.resultText = t("请先开启，并填写服务地址、API Key 与模型名");
      return;
    }
    this.testing = true;
    this.resultText = t("正在连接…");
    try {
      // 「测试连接」只校验总配置，不受任何子功能开关影响
      const result = await CloudLLMService.testConnection(config);
      this.resultOk = result.ok;
      if (result.ok) {
        this.resultText = t("连接成功（") + result.latencyMs.toString() + ' ms）：' +
          result.content.substring(0, 40);
        // 测试成功后保存当前最新输入，避免覆盖测试期间用户刚修改的配置
        await LLMConfigService.save(this.current());
      } else {
        this.resultOk = false;
        this.resultText = t("连接失败：") + result.error;
      }
    } catch (error) {
      this.resultOk = false;
      this.resultText = t("连接测试失败，请重试");
    } finally {
      this.testing = false;
    }
  }

  private confirmClearConfig(): void {
    this.getUIContext().showAlertDialog({
      title: t("清除 API 配置"),
      message: t("将清除本机保存的服务地址、API Key、模型名与功能开关设置，确定清除吗？"),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: t("取消"),
        action: () => {}
      },
      secondaryButton: {
        value: t("清除"),
        fontColor: Theme.DANGER,
        action: () => { this.doClearConfig(); }
      }
    });
  }

  private async doClearConfig(): Promise<void> {
    try {
      const cleared: boolean = await LLMConfigService.clear();
      if (!cleared) {
        showToast(this.getUIContext(), { message: t("清除配置失败，请重试"), duration: 1800 });
        return;
      }
      const base: LLMConfig = LLMConfigService.defaultConfig();
      this.llmEnabled = false;
      this.baseUrl = base.baseUrl;
      this.apiKey = '';
      this.model = base.model;
      this.features = base.features;
      this.userChangedToggles = false;
      this.resultOk = false;
      this.resultText = t("已清除本机 API 配置");
      showToast(this.getUIContext(), { message: t("已清除 API 配置"), duration: 1600 });
    } catch (error) {
      showToast(this.getUIContext(), { message: t("清除配置失败，请重试"), duration: 1800 });
    }
  }

  @Builder
  mainView() {
    Column() {
        Text(t("在线大模型"))
          .fontSize(Theme.FS_H2)
          .fontWeight(FontWeight.Bold)
          .fontColor(Theme.TEXT)
          .width('100%')
          .margin({ bottom: Theme.SP_SM })

        Text(t("本应用以云端 API 大模型为主推理，端侧模型仅负责识图、语音等辅助感知。请自行填入服务商提供的密钥。"))
          .fontSize(Theme.FS_SMALL)
          .fontColor(Theme.TEXT_SECONDARY)
          .width('100%')
          .margin({ bottom: Theme.SP_MD })

        Row() {
          Column() {
            Text(t("启用云端大模型"))
              .fontSize(Theme.FS_BODY)
              .fontColor(Theme.TEXT)
            Text(t("关闭后不会发出任何云端请求"))
              .fontSize(Theme.FS_TINY)
              .fontColor(Theme.TEXT_HINT)
              .margin({ top: 2 })
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
          Toggle({ type: ToggleType.Switch, isOn: this.llmEnabled })
            .onChange((isOn: boolean) => {
              this.llmEnabled = isOn;
              this.userChangedToggles = true;
              // 与子功能开关保持一致：切换后立即持久化，避免离开面板后状态丢失
              this.autoSave();
            })
        }
        .width('100%')
        .margin({ bottom: Theme.SP_MD })

        // 可折叠分组：详细功能设置（默认折叠，样式与「功能说明」一致）
        Column() {
          Row() {
            Column() {
              Text(t("详细功能设置"))
                .fontSize(Theme.FS_BODY)
                .fontWeight(FontWeight.Medium)
                .fontColor(Theme.TEXT)
              Text(t("精细控制 6 个调用在线大模型的功能"))
                .fontSize(Theme.FS_TINY)
                .fontColor(Theme.TEXT_HINT)
                .margin({ top: 2 })
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
            Text(this.llmEnabled
              ? t("已开启 ") + this.enabledFeatureCount().toString() + t("/6 项")
              : t("总开关未开启"))
              .fontSize(Theme.FS_SMALL)
              .fontColor(this.llmEnabled ? Theme.PRIMARY : Theme.TEXT_HINT)
              .margin({ right: Theme.SP_SM })
            SymbolGlyph($r('sys.symbol.chevron_right'))
              .fontSize(16)
              .fontColor([Theme.TEXT_HINT])
              .rotate({ angle: this.detailOpen ? 90 : 0 })
              .animation({ duration: 240, curve: Curve.EaseInOut })
          }
          .width('100%')
          .height(56)
          .padding({ left: Theme.SP_LG, right: Theme.SP_LG })
          .alignItems(VerticalAlign.Center)
          .onClick(() => { this.detailOpen = !this.detailOpen; })

          if (this.detailOpen) {
            Column() {
              Divider()
                .strokeWidth(0.5)
                .color(Theme.DIVIDER)
                .margin({ left: Theme.SP_LG })

              Text(t("按需关闭个别云端能力；关闭后对应功能会自动改用端侧能力，或跳过云端请求并提示。"))
                .fontSize(Theme.FS_SMALL)
                .fontColor(Theme.TEXT_SECONDARY)
                .width('100%')
                .padding({ left: Theme.SP_LG, right: Theme.SP_LG, top: Theme.SP_MD, bottom: Theme.SP_MD })

              if (!this.llmEnabled) {
                Row() {
                  SymbolGlyph($r('sys.symbol.exclamationmark_triangle'))
                    .fontSize(14)
                    .fontColor([Theme.WARNING])
                  Text(t("总开关未开启"))
                    .fontSize(Theme.FS_SMALL)
                    .fontColor(Theme.WARNING)
                    .margin({ left: 6 })
                }
                .width('100%')
                .alignItems(VerticalAlign.Center)
                .padding(Theme.SP_MD)
                .backgroundColor(Theme.WARNING_LIGHT)
                .borderRadius(Theme.RADIUS_MD)
              }

              Row() {
                Blank()
                Button(t("恢复全开"))
                  .height(32)
                  .fontSize(Theme.FS_SMALL)
                  .backgroundColor(Theme.PRIMARY_LIGHT)
                  .fontColor(Theme.PRIMARY)
                  .borderRadius(Theme.RADIUS_MD)
                  .enabled(this.llmEnabled)
                  .onClick(() => { this.restoreAllFeatures(); })
              }
              .width('100%')
              .padding({ top: Theme.SP_MD, bottom: Theme.SP_MD })

              ForEach(FEATURE_ITEMS, (item: FeatureItem, index: number) => {
                Column() {
                  Row() {
                    Text(t(item.title))
                      .fontSize(Theme.FS_BODY)
                      .fontColor(this.llmEnabled ? Theme.TEXT : Theme.TEXT_HINT)
                    Blank()
                    Toggle({ type: ToggleType.Switch,
                      isOn: LLMConfigService.featureValue(this.features, item.key) })
                      .enabled(this.llmEnabled)
                      .onChange((isOn: boolean) => {
                        if (isOn !== LLMConfigService.featureValue(this.features, item.key)) {
                          this.setFeature(item.key, isOn);
                        }
                      })
                  }
                  .width('100%')
                  .alignItems(VerticalAlign.Center)
                  Text(t(item.desc))
                    .fontSize(Theme.FS_TINY)
                    .fontColor(Theme.TEXT_HINT)
                    .width('100%')
                    .margin({ top: 4 })
                }
                .width('100%')
                .padding({ left: Theme.SP_LG, right: Theme.SP_LG, top: Theme.SP_MD, bottom: Theme.SP_MD })

                if (index < FEATURE_ITEMS.length - 1) {
                  Divider()
                    .strokeWidth(0.5)
                    .color(Theme.DIVIDER)
                    .margin({ left: Theme.SP_LG })
                }
              }, (item: FeatureItem) => item.key)

              Text(t("子开关变更后自动保存到本机；「测试连接」不受子开关影响。"))
                .fontSize(Theme.FS_TINY)
                .fontColor(Theme.TEXT_HINT)
                .width('100%')
                .padding({ left: Theme.SP_LG, right: Theme.SP_LG, top: Theme.SP_MD, bottom: Theme.SP_LG })
            }
            .width('100%')
            .transition(TransitionEffect.OPACITY.animation({ duration: 200, curve: Curve.EaseOut }))
          }
        }
        .width('100%')
        .backgroundColor(Theme.CARD)
        .borderRadius(Theme.RADIUS_LG)
        .clip(true)
        .margin({ bottom: Theme.SP_LG })

        Column() {
          Text(t("服务地址 Base URL"))
            .fontSize(Theme.FS_SMALL)
            .fontColor(Theme.TEXT_SECONDARY)
            .width('100%')
            .margin({ bottom: 4 })
          TextInput({ placeholder: t("请输入服务地址"), text: this.baseUrl })
            .width('100%')
            .height(40)
            .fontSize(Theme.FS_BODY)
            .backgroundColor(Theme.INPUT_BG)
            .borderRadius(Theme.RADIUS_MD)
            .onChange((value: string) => { this.baseUrl = value; this.markDirty('baseUrl'); })
          // 示例固定显示（输入后也不消失），框内占位文字由系统在输入时自动隐藏
          Text(t("示例：https://api.deepseek.com"))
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
          TextInput({ placeholder: t("请输入API Key"), text: this.apiKey })
            .width('100%')
            .height(40)
            .fontSize(Theme.FS_BODY)
            .backgroundColor(Theme.INPUT_BG)
            .borderRadius(Theme.RADIUS_MD)
            .type(InputType.Password)
            .onChange((value: string) => { this.apiKey = value; this.markDirty('apiKey'); })
          // 示例固定显示（输入后也不消失），框内占位文字由系统在输入时自动隐藏
          Text(t("示例：sk-..."))
            .fontSize(Theme.FS_TINY)
            .fontColor(Theme.TEXT_HINT)
            .width('100%')
            .margin({ top: 4 })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .margin({ bottom: Theme.SP_MD })

        Column() {
          Text(t("模型名"))
            .fontSize(Theme.FS_SMALL)
            .fontColor(Theme.TEXT_SECONDARY)
            .width('100%')
            .margin({ bottom: 4 })
          TextInput({ placeholder: t("请输入模型名"), text: this.model })
            .width('100%')
            .height(40)
            .fontSize(Theme.FS_BODY)
            .backgroundColor(Theme.INPUT_BG)
            .borderRadius(Theme.RADIUS_MD)
            .onChange((value: string) => { this.model = value; this.markDirty('model'); })
          // 示例固定显示（输入后也不消失），框内占位文字由系统在输入时自动隐藏
          Text(t("示例：deepseek-flash"))
            .fontSize(Theme.FS_TINY)
            .fontColor(Theme.TEXT_HINT)
            .width('100%')
            .margin({ top: 4 })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .margin({ bottom: Theme.SP_SM })

        Text(t("兼容 OpenAI /chat/completions 协议的服务商均可接入；地址可填到 /v1 或完整接口路径。"))
          .fontSize(Theme.FS_TINY)
          .fontColor(Theme.TEXT_HINT)
          .width('100%')
          .margin({ bottom: Theme.SP_SM })

        Text(t("密钥通过系统安全存储加密保存在本机，可随时清除。"))
          .fontSize(Theme.FS_TINY)
          .fontColor(Theme.WARNING)
          .width('100%')
          .margin({ bottom: Theme.SP_LG })

        Row() {
          Button(t("保存配置"))
            .layoutWeight(1)
            .height(38)
            .fontSize(Theme.FS_SMALL)
            .backgroundColor(Theme.PRIMARY)
            .fontColor(Theme.ON_PRIMARY)
            .borderRadius(Theme.RADIUS_MD)
            .onClick(() => { this.saveConfig(); })
          Blank().width(8)
          Button(this.testing ? t("连接中…") : t("测试连接"))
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

        Button(t("清除 API 配置"))
          .width('100%')
          .height(38)
          .fontSize(Theme.FS_SMALL)
          .backgroundColor(Theme.DANGER_LIGHT)
          .fontColor(Theme.DANGER)
          .borderRadius(Theme.RADIUS_MD)
          .onClick(() => { this.confirmClearConfig(); })
          .margin({ top: Theme.SP_LG })

        Divider().color(Theme.DIVIDER).margin({ top: Theme.SP_LG, bottom: Theme.SP_LG })

        Text(t("联网检索"))
          .fontSize(Theme.FS_H2)
          .fontWeight(FontWeight.Bold)
          .fontColor(Theme.TEXT)
          .width('100%')
          .margin({ bottom: Theme.SP_SM })

        Text(t("默认使用内置必应搜索；若配置了自定义端点则优先使用，自定义端点不可用时如实提示失败，不自动回退内置必应。"))
          .fontSize(Theme.FS_TINY)
          .fontColor(Theme.TEXT_SECONDARY)
          .width('100%')
          .margin({ bottom: Theme.SP_MD })

        Column() {
          Text(t("自定义端点（可选）"))
            .fontSize(Theme.FS_SMALL)
            .fontColor(Theme.TEXT_SECONDARY)
            .width('100%')
            .margin({ bottom: 4 })
          TextInput({ placeholder: t("请输入检索端点"), text: this.searchEndpoint })
            .width('100%')
            .height(40)
            .fontSize(Theme.FS_BODY)
            .backgroundColor(Theme.INPUT_BG)
            .borderRadius(Theme.RADIUS_MD)
            .onChange((value: string) => { this.searchEndpoint = value; this.markDirty('searchEndpoint'); })
          // 示例固定显示（输入后也不消失），框内占位文字由系统在输入时自动隐藏
          Text(t("示例：https://your-search-endpoint/search"))
            .fontSize(Theme.FS_TINY)
            .fontColor(Theme.TEXT_HINT)
            .width('100%')
            .margin({ top: 4 })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .margin({ bottom: Theme.SP_MD })

        Column() {
          Text(t("API Key（可选）"))
            .fontSize(Theme.FS_SMALL)
            .fontColor(Theme.TEXT_SECONDARY)
            .width('100%')
            .margin({ bottom: 4 })
          TextInput({ placeholder: t("请输入API Key"), text: this.searchKey })
            .width('100%')
            .height(40)
            .fontSize(Theme.FS_BODY)
            .backgroundColor(Theme.INPUT_BG)
            .borderRadius(Theme.RADIUS_MD)
            .type(InputType.Password)
            .onChange((value: string) => { this.searchKey = value; this.markDirty('searchKey'); })
          // 示例固定显示（输入后也不消失），框内占位文字由系统在输入时自动隐藏
          Text(t("示例：Bearer Key"))
            .fontSize(Theme.FS_TINY)
            .fontColor(Theme.TEXT_HINT)
            .width('100%')
            .margin({ top: 4 })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .margin({ bottom: Theme.SP_SM })

        Text(t("密钥通过系统安全存储加密保存在本机，可随时清除。"))
          .fontSize(Theme.FS_TINY)
          .fontColor(Theme.WARNING)
          .width('100%')
          .margin({ bottom: Theme.SP_LG })

        Row() {
          Button(t("保存检索配置"))
            .layoutWeight(1)
            .height(38)
            .fontSize(Theme.FS_SMALL)
            .backgroundColor(Theme.PRIMARY)
            .fontColor(Theme.ON_PRIMARY)
            .borderRadius(Theme.RADIUS_MD)
            .onClick(() => { this.saveSearchConfig(); })
          Blank().width(8)
          Button(this.searchTesting ? t("连接中…") : t("测试连接"))
            .layoutWeight(1)
            .height(38)
            .fontSize(Theme.FS_SMALL)
            .backgroundColor(Theme.PRIMARY_LIGHT)
            .fontColor(Theme.PRIMARY)
            .borderRadius(Theme.RADIUS_MD)
            .enabled(!this.searchTesting)
            .onClick(() => { this.testSearchConnection(); })
        }
        .width('100%')

        if (this.searchResultText.length > 0) {
          Text(this.searchResultText)
            .fontSize(Theme.FS_SMALL)
            .fontColor(this.searchResultOk ? Theme.SUCCESS : Theme.DANGER)
            .width('100%')
            .margin({ top: Theme.SP_MD })
        }

        Button(t("清除检索配置"))
          .width('100%')
          .height(38)
          .fontSize(Theme.FS_SMALL)
          .backgroundColor(Theme.DANGER_LIGHT)
          .fontColor(Theme.DANGER)
          .borderRadius(Theme.RADIUS_MD)
          .onClick(() => { this.confirmClearSearchConfig(); })
          .margin({ top: Theme.SP_LG })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  build() {
    Column() {
      this.mainView()
    }
    .opacity(this.language.length >= 0 ? 1 : 1)
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }
}
