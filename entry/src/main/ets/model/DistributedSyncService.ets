// DistributedSyncService.ets
// 分布式数据对象同步：把接力包内容发布到跨设备共享对象，供目标设备加入同步。
//
// 【定位】这是"跨设备数据保持一致"的官方推荐方案（分布式数据对象），
// 与"应用接续"（任务迁移）配合：接续负责迁移任务，本服务负责大数据量的实时同步。
//
// 【约束（官方）】
//  - 需要 ohos.permission.DISTRIBUTED_DATASYNC（user_grant，首次使用时申请）；
//  - 需要双端登录同一华为账号、开启 WLAN/蓝牙并完成组网；
//  - 单机无法验证跨设备效果，失败时降级为本地接力包恢复（RelayService 已实现）。
//
// 【生命周期】发布端只保留一个共享对象，重复发布前先释放旧对象；订阅端按 sessionId
// 缓存共享对象与监听句柄，避免被 GC 回收导致同步静默失效，并提供统一的释放方法。

import { distributedDataObject } from '@kit.ArkData';
import { common, abilityAccessCtrl, Permissions } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';

const DATASYNC_PERMISSION: Permissions = 'ohos.permission.DISTRIBUTED_DATASYNC';

// 共享数据载体（ArkTS 要求显式类）
class SyncPayload {
  payload: string = '';
}

// 订阅端句柄：保存共享对象、监听函数与全部回调引用，便于正确注销并支持多订阅方
class SubscriberEntry {
  object: distributedDataObject.DataObject;
  listener: (sessionId: string, fields: Array<string>) => void;
  callbacks: Array<(payload: string) => void>;

  constructor(obj: distributedDataObject.DataObject,
    listener: (sessionId: string, fields: Array<string>) => void,
    callbacks: Array<(payload: string) => void>) {
    this.object = obj;
    this.listener = listener;
    this.callbacks = callbacks;
  }
}

// 同一 sessionId 的并发订阅请求：共享在途任务，同时累积全部订阅方回调，避免静默丢弃
class PendingSubscribe {
  task: Promise<boolean>;
  callbacks: Array<(payload: string) => void>;

  constructor(task: Promise<boolean>, callbacks: Array<(payload: string) => void>) {
    this.task = task;
    this.callbacks = callbacks;
  }
}

export class DistributedSyncService {
  private static currentObject: distributedDataObject.DataObject | null = null;
  private static currentSessionId: string = '';
  private static subscribers: Map<string, SubscriberEntry> = new Map();
  // 同一 sessionId 的并发订阅请求复用同一个在途任务，并累积全部回调
  private static pendingSubscribes: Map<string, PendingSubscribe> = new Map();

  // 同步检查是否已获得分布式数据同步权限（不弹窗）
  static hasPermission(context: common.Context): boolean {
    try {
      const atManager = abilityAccessCtrl.createAtManager();
      const status = atManager.checkAccessTokenSync(
        context.applicationInfo.accessTokenId, DATASYNC_PERMISSION);
      return status === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED;
    } catch (error) {
      return false;
    }
  }

  // 申请分布式数据同步权限（已授权时直接返回 true，不再弹窗）
  static async ensurePermission(context: common.UIAbilityContext): Promise<boolean> {
    if (DistributedSyncService.hasPermission(context)) {
      return true;
    }
    try {
      const atManager = abilityAccessCtrl.createAtManager();
      const permissions: Array<Permissions> = [DATASYNC_PERMISSION];
      const result = await atManager.requestPermissionsFromUser(context, permissions);
      return result.authResults.length > 0 && result.authResults[0] === 0;
    } catch (error) {
      const e = error as BusinessError;
      console.warn(`[FlowNote] datasync permission failed: ${e.code}`);
      return false;
    }
  }

  // 释放发布端共享对象（重复发布前调用，避免旧对象残留占用同步资源）
  static releasePublisher(): void {
    const oldObject: distributedDataObject.DataObject | null = DistributedSyncService.currentObject;
    DistributedSyncService.currentObject = null;
    DistributedSyncService.currentSessionId = '';
    if (oldObject !== null) {
      // 退出分布式会话并释放共享对象（空 sessionId 表示离开组网）
      try {
        oldObject.setSessionId('').catch((err: BusinessError) => {
          console.warn(`[FlowNote] datasync exit publish session failed: ${err.code}, ${err.message}`);
        });
      } catch (error) {
        const e = error as BusinessError;
        console.warn(`[FlowNote] datasync exit publish session exception: ${e.code}`);
      }
    }
  }

  // 发布（异步等待组网就绪）：创建共享对象并返回 sessionId；失败返回空串（调用方降级为本地恢复）
  static async publish(context: common.Context, payload: string): Promise<string> {
    DistributedSyncService.releasePublisher();
    try {
      const src = new SyncPayload();
      src.payload = payload;
      const obj = distributedDataObject.create(context, src);
      const sessionId: string = distributedDataObject.genSessionId();
      await obj.setSessionId(sessionId);
      DistributedSyncService.currentObject = obj;
      DistributedSyncService.currentSessionId = sessionId;
      return sessionId;
    } catch (error) {
      const e = error as BusinessError;
      console.warn(`[FlowNote] datasync publish failed: ${e.code}, ${e.message}`);
      return '';
    }
  }

  // 同步版发布（供 onContinue 同步回调使用）：未授权或异常时返回空串。
  // 共享对象与数据已就绪，setSessionId 的异步结果由回调内部处理。
  static publishSync(context: common.Context, payload: string): string {
    if (payload.length === 0 || !DistributedSyncService.hasPermission(context)) {
      return '';
    }
    DistributedSyncService.releasePublisher();
    try {
      const src = new SyncPayload();
      src.payload = payload;
      const obj = distributedDataObject.create(context, src);
      const sessionId: string = distributedDataObject.genSessionId();
      DistributedSyncService.currentObject = obj;
      DistributedSyncService.currentSessionId = sessionId;
      obj.setSessionId(sessionId).catch((err: BusinessError) => {
        console.warn(`[FlowNote] datasync publishSync join failed: ${err.code}, ${err.message}`);
        if (DistributedSyncService.currentObject === obj) {
          DistributedSyncService.releasePublisher();
        }
      });
      return sessionId;
    } catch (error) {
      const e = error as BusinessError;
      console.warn(`[FlowNote] datasync publishSync failed: ${e.code}, ${e.message}`);
      DistributedSyncService.releasePublisher();
      return '';
    }
  }

  // 订阅：用 sessionId 加入共享对象，收到远端数据时回调。
  // 内部先确认/申请权限；句柄缓存到 subscribers，避免共享对象被 GC 回收。
  static async subscribe(
    context: common.UIAbilityContext,
    sessionId: string,
    onPayload: (payload: string) => void
  ): Promise<boolean> {
    if (sessionId.length === 0) {
      return false;
    }
    const existing: SubscriberEntry | undefined = DistributedSyncService.subscribers.get(sessionId);
    if (existing !== undefined) {
      existing.callbacks.push(onPayload);
      return true;
    }
    const pending: PendingSubscribe | undefined = DistributedSyncService.pendingSubscribes.get(sessionId);
    if (pending !== undefined) {
      pending.callbacks.push(onPayload);
      return await pending.task;
    }
    const callbacks: Array<(payload: string) => void> = [onPayload];
    const task: Promise<boolean> = DistributedSyncService.doSubscribe(context, sessionId, callbacks);
    const pendingEntry: PendingSubscribe = new PendingSubscribe(task, callbacks);
    DistributedSyncService.pendingSubscribes.set(sessionId, pendingEntry);
    try {
      return await task;
    } finally {
      if (DistributedSyncService.pendingSubscribes.get(sessionId) === pendingEntry) {
        DistributedSyncService.pendingSubscribes.delete(sessionId);
      }
    }
  }

  private static async doSubscribe(
    context: common.UIAbilityContext,
    sessionId: string,
    callbacks: Array<(payload: string) => void>
  ): Promise<boolean> {
    const granted: boolean = await DistributedSyncService.ensurePermission(context);
    if (!granted) {
      return false;
    }
    // 同一 sessionId 重复订阅时先释放旧句柄
    DistributedSyncService.unsubscribe(sessionId);
    let obj: distributedDataObject.DataObject | null = null;
    let listener: ((sessionId: string, fields: Array<string>) => void) | null = null;
    try {
      const src = new SyncPayload();
      obj = distributedDataObject.create(context, src);
      const boundObj: distributedDataObject.DataObject = obj;
      listener = (sid: string, fields: Array<string>): void => {
        // 远端同步结果写入 DataObject，需从共享对象读取最新字段，本地 src 不会自动更新
        let payload: string = '';
        try {
          const remoteValue: Object | undefined = boundObj['payload'];
          if (typeof remoteValue === 'string') {
            payload = remoteValue;
          }
        } catch (error) {
          payload = '';
        }
        if (payload.length === 0) {
          payload = src.payload;
        }
        if (payload.length > 0) {
          for (const callback of callbacks) {
            callback(payload);
          }
        }
      };
      // 先注册监听再加入会话，避免加入期间已同步过来的数据被漏掉
      obj.on('change', listener);
      await obj.setSessionId(sessionId);
      DistributedSyncService.subscribers.set(sessionId,
        new SubscriberEntry(obj, listener, callbacks));
      // 主动读取一次当前值，补齐注册监听前已到达或加入后立即同步的初始数据
      listener(sessionId, ['payload']);
      return true;
    } catch (error) {
      const e = error as BusinessError;
      console.warn(`[FlowNote] datasync subscribe failed: ${e.code}, ${e.message}`);
      // 失败回滚：注销可能已注册的监听并退出会话
      if (obj !== null) {
        if (listener !== null) {
          try {
            obj.off('change', listener);
          } catch (offError) {
            // 忽略注销异常
          }
        }
        try {
          obj.setSessionId('').catch((exitErr: BusinessError) => {
            console.warn(`[FlowNote] datasync exit failed session failed: ${exitErr.code}`);
          });
        } catch (exitError) {
          // 忽略退出异常
        }
      }
      return false;
    }
  }

  // 注销指定 sessionId 的订阅
  static unsubscribe(sessionId: string): void {
    const entry = DistributedSyncService.subscribers.get(sessionId);
    if (entry === undefined) {
      return;
    }
    try {
      entry.object.off('change', entry.listener);
    } catch (error) {
      const e = error as BusinessError;
      console.warn(`[FlowNote] datasync off change failed: ${e.code}`);
    }
    try {
      entry.object.setSessionId('').catch((err: BusinessError) => {
        console.warn(`[FlowNote] datasync exit subscribe session failed: ${err.code}`);
      });
    } catch (error) {
      // 忽略退出异常
    }
    DistributedSyncService.subscribers.delete(sessionId);
  }

  // 清除数据 / 退出时释放全部发布与订阅句柄
  static resetAll(): void {
    DistributedSyncService.releasePublisher();
    const keys: string[] = [];
    DistributedSyncService.subscribers.forEach((entry: SubscriberEntry, key: string) => {
      keys.push(key);
    });
    for (const key of keys) {
      DistributedSyncService.unsubscribe(key);
    }
  }

  // 健康检查：当前是否持有可用的共享对象
  static isActive(): boolean {
    return DistributedSyncService.currentObject !== null || DistributedSyncService.subscribers.size > 0;
  }
}
