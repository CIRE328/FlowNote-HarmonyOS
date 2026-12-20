// SecretStore.ets
// 敏感凭据（API Key 等）安全存储：使用系统 @kit.AssetStoreKit（Asset Store）加密保存，
// 不再以明文写入 Preferences。
//  - 每条凭据以 alias 区分，仅在设备首次解锁后可读（DEVICE_FIRST_UNLOCKED）；
//  - 读取失败/不存在时返回空串，不抛异常；
//  - 写操作串行化；更新优先使用 asset.update，避免「删除旧值后写入失败」导致凭据丢失。

import { asset } from '@kit.AssetStoreKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { util } from '@kit.ArkTS';

// 业务凭据别名统一在此定义，避免各模块重复硬编码
export const SECRET_ALIAS_LLM_KEY: string = 'flownote_llm_api_key';
export const SECRET_ALIAS_SEARCH_KEY: string = 'flownote_search_api_key';

export interface SecretRead {
  known: boolean;   // 是否确定旧值状态（false 表示读取失败，不能贸然删除）
  value: string;
}

export class SecretStore {
  // 写操作串行队列，避免并发 put/remove 交错导致凭据错乱
  private static writeChain: Promise<void> = Promise.resolve();

  private static enqueue(task: () => Promise<void>): Promise<void> {
    const next: Promise<void> = SecretStore.writeChain.then(task, task);
    SecretStore.writeChain = next.then(() => {}, () => {});
    return next;
  }

  private static encode(text: string): Uint8Array {
    const encoder: util.TextEncoder = new util.TextEncoder();
    return encoder.encodeInto(text);
  }

  private static decode(bytes: Uint8Array): string {
    const decoder: util.TextDecoder = util.TextDecoder.create('utf-8');
    return decoder.decodeToString(bytes);
  }

  private static aliasAttr(alias: string): asset.AssetMap {
    const attr: asset.AssetMap = new Map();
    attr.set(asset.Tag.ALIAS, SecretStore.encode(alias));
    return attr;
  }

  private static secretAttr(alias: string, secret: string): asset.AssetMap {
    const attr: asset.AssetMap = SecretStore.aliasAttr(alias);
    attr.set(asset.Tag.SECRET, SecretStore.encode(secret));
    attr.set(asset.Tag.ACCESSIBILITY, asset.Accessibility.DEVICE_FIRST_UNLOCKED);
    return attr;
  }

  private static secretUpdateAttr(secret: string): asset.AssetMap {
    const attr: asset.AssetMap = new Map();
    attr.set(asset.Tag.SECRET, SecretStore.encode(secret));
    attr.set(asset.Tag.ACCESSIBILITY, asset.Accessibility.DEVICE_FIRST_UNLOCKED);
    return attr;
  }

  // 读取旧值并区分「确实不存在」与「读取失败」，供更新失败时决定能否安全回滚
  private static async readForUpdate(alias: string): Promise<SecretRead> {
    try {
      const query: asset.AssetMap = SecretStore.aliasAttr(alias);
      query.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ALL);
      const results: Array<asset.AssetMap> = await asset.query(query);
      if (results === undefined || results === null || results.length === 0) {
        return { known: true, value: '' };
      }
      const value: asset.Value | undefined = results[0].get(asset.Tag.SECRET);
      if (value === undefined || !(value instanceof Uint8Array)) {
        return { known: true, value: '' };
      }
      return { known: true, value: SecretStore.decode(value) };
    } catch (error) {
      const err = error as BusinessError;
      if (err.code === asset.ErrorCode.NOT_FOUND) {
        return { known: true, value: '' };
      }
      console.error(`[FlowNote] SecretStore readForUpdate failed: ${err.code} ${err.message}`);
      return { known: false, value: '' };
    }
  }

  // 回滚用：返回旧值状态，区分「确实不存在」与「读取失败」，避免读取异常时误删真实密钥
  static async readForRollback(alias: string): Promise<SecretRead> {
    return await SecretStore.readForUpdate(alias);
  }

  private static async doRemove(alias: string): Promise<boolean> {
    try {
      await asset.remove(SecretStore.aliasAttr(alias));
      return true;
    } catch (error) {
      const err = error as BusinessError;
      if (err.code === asset.ErrorCode.NOT_FOUND) {
        return true;
      }
      console.error(`[FlowNote] SecretStore.remove failed: ${err.code} ${err.message}`);
      return false;
    }
  }

  private static async doPut(alias: string, secret: string): Promise<boolean> {
    if (secret.length === 0) {
      return await SecretStore.doRemove(alias);
    }
    try {
      await asset.add(SecretStore.secretAttr(alias, secret));
      return true;
    } catch (firstError) {
      const err = firstError as BusinessError;
      if (err.code !== asset.ErrorCode.DUPLICATED) {
        console.error(`[FlowNote] SecretStore.put failed: ${err.code} ${err.message}`);
        return false;
      }
      // 已存在同名凭据：优先原地更新，保持原子性
      try {
        await asset.update(SecretStore.aliasAttr(alias), SecretStore.secretUpdateAttr(secret));
        return true;
      } catch (updateError) {
        const ue = updateError as BusinessError;
        console.warn(`[FlowNote] SecretStore.update failed, fallback to replace: ${ue.code}`);
      }
      // 兼容不支持原地更新的旧版本：先确认旧值可读（读取失败时不删除），再删除并写入
      const existing: SecretRead = await SecretStore.readForUpdate(alias);
      if (!existing.known) {
        console.error('[FlowNote] SecretStore.put aborted: cannot read existing secret');
        return false;
      }
      const removedOk: boolean = await SecretStore.doRemove(alias);
      if (!removedOk) {
        console.error('[FlowNote] SecretStore.put aborted: remove existing secret failed');
        return false;
      }
      try {
        await asset.add(SecretStore.secretAttr(alias, secret));
        return true;
      } catch (error) {
        const e = error as BusinessError;
        console.error(`[FlowNote] SecretStore.put failed: ${e.code} ${e.message}`);
        if (existing.value.length > 0) {
          try {
            await asset.add(SecretStore.secretAttr(alias, existing.value));
          } catch (restoreError) {
            console.error('[FlowNote] SecretStore.put restore previous secret failed');
          }
        }
        return false;
      }
    }
  }

  // 保存（覆盖）一条凭据；secret 为空时视为删除
  // 写操作串行化；替换失败时尽量恢复旧值，避免密钥被静默清空
  static put(alias: string, secret: string): Promise<boolean> {
    let ok: boolean = false;
    return SecretStore.enqueue(async () => {
      ok = await SecretStore.doPut(alias, secret);
    }).then(() => ok);
  }

  // 读取一条凭据；不存在或读取失败返回空串
  static async get(alias: string): Promise<string> {
    try {
      const query: asset.AssetMap = SecretStore.aliasAttr(alias);
      query.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ALL);
      const results: Array<asset.AssetMap> = await asset.query(query);
      if (results === undefined || results === null || results.length === 0) {
        return '';
      }
      const value: asset.Value | undefined = results[0].get(asset.Tag.SECRET);
      if (value === undefined || !(value instanceof Uint8Array)) {
        return '';
      }
      return SecretStore.decode(value);
    } catch (error) {
      const err = error as BusinessError;
      // NOT_FOUND 属于正常情况，不打印错误
      if (err.code !== asset.ErrorCode.NOT_FOUND) {
        console.error(`[FlowNote] SecretStore.get failed: ${err.code} ${err.message}`);
      }
      return '';
    }
  }

  // 删除一条凭据（不存在时静默成功）
  static remove(alias: string): Promise<void> {
    return SecretStore.enqueue(async () => {
      await SecretStore.doRemove(alias);
    });
  }
}
