// LLMConfigService.ets
// 云端大模型接入配置：用户自行填写服务商地址、密钥与模型名。
//
// 【定位】本工程以云端 API 大模型为主推理，端侧模型仅作辅助感知（见 EdgeSkillRegistry）。
// 【数据安全】API Key 通过系统 @kit.AssetStoreKit（Asset Store）加密保存，不写入 Preferences。
// 【用户可控】enabled=false 时所有云端调用直接短路，不发起任何网络请求。
//            另提供 6 个功能级开关（features），精细控制各业务入口是否调用云端。

import { StorageService } from './StorageService';
import { SecretStore, SECRET_ALIAS_LLM_KEY, SecretRead } from './SecretStore';

export interface LLMFeatureFlags {
  captureTranslate: boolean;   // 采集后自动翻译
  audioTranscribe: boolean;    // 音频云端转写
  doubtDiscovery: boolean;     // 疑点发现
  materialOrganize: boolean;   // 资料整理与摘要
  goalPlan: boolean;           // 目标与学习计划
  profileQA: boolean;          // 画像问答与技能编排
}

export type LLMFeatureKey =
  'captureTranslate' | 'audioTranscribe' | 'doubtDiscovery' |
  'materialOrganize' | 'goalPlan' | 'profileQA';

export interface LLMConfig {
  enabled: boolean;
  baseUrl: string;
  apiKey: string;
  model: string;
  temperature: number;
  maxTokens: number;
  features: LLMFeatureFlags;
}

// 配置文件中的功能开关（字段缺失时按默认开启处理）
interface RawLLMFeatureFlags {
  captureTranslate?: boolean;
  audioTranscribe?: boolean;
  doubtDiscovery?: boolean;
  materialOrganize?: boolean;
  goalPlan?: boolean;
  profileQA?: boolean;
}

interface RawLLMConfig {
  enabled?: boolean;
  baseUrl?: string;
  model?: string;
  temperature?: number;
  maxTokens?: number;
  features?: RawLLMFeatureFlags;
}

const KEY_LLM_CONFIG: string = 'llm_config_json';

export class LLMConfigService {
  // 配置写入串行队列：避免并发保存交错导致旧密钥/旧配置覆盖新值
  private static writeChain: Promise<void> = Promise.resolve();

  private static enqueue(task: () => Promise<void>): Promise<void> {
    const next: Promise<void> = LLMConfigService.writeChain.then(task, task);
    LLMConfigService.writeChain = next.then(() => {}, () => {});
    return next;
  }

  static defaultFeatures(): LLMFeatureFlags {
    return {
      captureTranslate: true,
      audioTranscribe: true,
      doubtDiscovery: true,
      materialOrganize: true,
      goalPlan: true,
      profileQA: true
    };
  }

  static defaultConfig(): LLMConfig {
    return {
      enabled: false,
      baseUrl: '',
      apiKey: '',
      model: '',
      temperature: 0.3,
      maxTokens: 1024,
      features: LLMConfigService.defaultFeatures()
    };
  }

  static async load(): Promise<LLMConfig> {
    const json: string = await StorageService.getString(KEY_LLM_CONFIG, '');
    const secureKey: string = (await SecretStore.get(SECRET_ALIAS_LLM_KEY)).trim();
    if (json.length === 0) {
      const empty: LLMConfig = LLMConfigService.defaultConfig();
      empty.apiKey = secureKey;
      return empty;
    }
    try {
      const raw: RawLLMConfig = JSON.parse(json) as RawLLMConfig;
      const base: LLMConfig = LLMConfigService.defaultConfig();
      return {
        enabled: raw.enabled === true,
        baseUrl: (raw.baseUrl !== undefined ? raw.baseUrl : base.baseUrl).trim(),
        apiKey: secureKey,
        model: (raw.model !== undefined ? raw.model : base.model).trim(),
        temperature: raw.temperature !== undefined ? raw.temperature : base.temperature,
        maxTokens: raw.maxTokens !== undefined ? raw.maxTokens : base.maxTokens,
        features: LLMConfigService.parseFeatures(raw.features)
      };
    } catch (error) {
      const fallback: LLMConfig = LLMConfigService.defaultConfig();
      fallback.apiKey = secureKey;
      return fallback;
    }
  }

  // 缺省字段一律按开启处理（首次默认全开）
  private static parseFeatures(raw?: RawLLMFeatureFlags): LLMFeatureFlags {
    const base: LLMFeatureFlags = LLMConfigService.defaultFeatures();
    if (raw === undefined || raw === null) {
      return base;
    }
    return {
      captureTranslate: raw.captureTranslate !== false,
      audioTranscribe: raw.audioTranscribe !== false,
      doubtDiscovery: raw.doubtDiscovery !== false,
      materialOrganize: raw.materialOrganize !== false,
      goalPlan: raw.goalPlan !== false,
      profileQA: raw.profileQA !== false
    };
  }

  static save(config: LLMConfig): Promise<boolean> {
    let ok: boolean = false;
    return LLMConfigService.enqueue(async () => {
      ok = await LLMConfigService.doSave(config);
    }).then(() => ok);
  }

  private static async doSave(config: LLMConfig): Promise<boolean> {
    // 先保存密钥，失败则整体不写入，避免出现"配置已保存但密钥丢失"的假成功
    const key: string = config.apiKey.trim();
    const previousKey: SecretRead = await SecretStore.readForRollback(SECRET_ALIAS_LLM_KEY);
    const keyOk: boolean = await SecretStore.put(SECRET_ALIAS_LLM_KEY, key);
    if (!keyOk) {
      return false;
    }
    // 密钥只写入系统安全存储，Preferences 中仅保存非敏感配置
    const safe: LLMConfig = {
      enabled: config.enabled,
      baseUrl: config.baseUrl,
      apiKey: '',
      model: config.model,
      temperature: config.temperature,
      maxTokens: config.maxTokens,
      features: config.features
    };
    const saved: boolean = await StorageService.putStringChecked(KEY_LLM_CONFIG, JSON.stringify(safe));
    if (!saved) {
      // 配置落盘失败时回滚已写入的密钥；旧密钥读取状态未知时不贸然覆盖/删除真实密钥
      if (previousKey.known) {
        await SecretStore.put(SECRET_ALIAS_LLM_KEY, previousKey.value);
      }
      return false;
    }
    return true;
  }

  static async clear(): Promise<boolean> {
    const saved: boolean = await StorageService.putStringChecked(KEY_LLM_CONFIG, '');
    if (!saved) {
      return false;
    }
    await SecretStore.remove(SECRET_ALIAS_LLM_KEY);
    return true;
  }

  // 服务地址必须使用 https:// 协议，避免密钥与内容明文传输
  static isHttpsBaseUrl(baseUrl: string): boolean {
    return baseUrl.trim().toLowerCase().startsWith('https://');
  }

  // 是否具备发起云端调用的最低条件
  static ready(config: LLMConfig): boolean {
    return config.enabled && config.baseUrl.length > 0 &&
      LLMConfigService.isHttpsBaseUrl(config.baseUrl) &&
      config.apiKey.length > 0 && config.model.length > 0;
  }

  // 读取某个功能开关的配置值（缺省视为开启）
  static featureValue(features: LLMFeatureFlags, key: LLMFeatureKey): boolean {
    switch (key) {
      case 'captureTranslate':
        return features.captureTranslate !== false;
      case 'audioTranscribe':
        return features.audioTranscribe !== false;
      case 'doubtDiscovery':
        return features.doubtDiscovery !== false;
      case 'materialOrganize':
        return features.materialOrganize !== false;
      case 'goalPlan':
        return features.goalPlan !== false;
      case 'profileQA':
        return features.profileQA !== false;
      default:
        return false;
    }
  }

  // 是否允许某个功能调用在线大模型：同时校验 ready 与对应子开关
  static isFeatureEnabled(config: LLMConfig, key: LLMFeatureKey): boolean {
    if (!LLMConfigService.ready(config)) {
      return false;
    }
    if (config.features === undefined || config.features === null) {
      return true;
    }
    return LLMConfigService.featureValue(config.features, key);
  }
}
