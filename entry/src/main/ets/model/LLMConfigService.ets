// LLMConfigService.ets
// 云端大模型接入配置：用户自行填写服务商地址、密钥与模型名。
//
// 【定位】本工程以云端 API 大模型为主推理，端侧模型仅作辅助感知（见 EdgeSkillRegistry）。
// 【数据诚实】密钥目前仅保存在本机 Preferences，未加密；界面已明确提示，
//            后续步骤可升级为 @kit.AssetStoreKit 加密存储或改为服务端代理。
// 【用户可控】enabled=false 时所有云端调用直接短路，不发起任何网络请求。

import { StorageService } from './StorageService';

export interface LLMConfig {
  enabled: boolean;
  baseUrl: string;
  apiKey: string;
  model: string;
  temperature: number;
  maxTokens: number;
}

const KEY_LLM_CONFIG: string = 'llm_config_json';

export class LLMConfigService {

  static defaultConfig(): LLMConfig {
    return {
      enabled: false,
      baseUrl: 'https://api.deepseek.com/v1',
      apiKey: '',
      model: 'deepseek-chat',
      temperature: 0.3,
      maxTokens: 1024
    };
  }

  static async load(): Promise<LLMConfig> {
    const json: string = await StorageService.getString(KEY_LLM_CONFIG, '');
    if (json.length === 0) {
      return LLMConfigService.defaultConfig();
    }
    try {
      const raw: LLMConfig = JSON.parse(json) as LLMConfig;
      const base: LLMConfig = LLMConfigService.defaultConfig();
      return {
        enabled: raw.enabled === true,
        baseUrl: (raw.baseUrl !== undefined ? raw.baseUrl : base.baseUrl).trim(),
        apiKey: raw.apiKey !== undefined ? raw.apiKey : '',
        model: (raw.model !== undefined ? raw.model : base.model).trim(),
        temperature: raw.temperature !== undefined ? raw.temperature : base.temperature,
        maxTokens: raw.maxTokens !== undefined ? raw.maxTokens : base.maxTokens
      };
    } catch (error) {
      return LLMConfigService.defaultConfig();
    }
  }

  static async save(config: LLMConfig): Promise<void> {
    await StorageService.putString(KEY_LLM_CONFIG, JSON.stringify(config));
  }

  static async clear(): Promise<void> {
    await StorageService.putString(KEY_LLM_CONFIG, '');
  }

  // 是否具备发起云端调用的最低条件
  static ready(config: LLMConfig): boolean {
    return config.enabled && config.baseUrl.length > 0 &&
      config.apiKey.length > 0 && config.model.length > 0;
  }
}
