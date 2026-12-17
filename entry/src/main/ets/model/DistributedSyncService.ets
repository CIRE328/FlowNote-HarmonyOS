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

import { distributedDataObject } from '@kit.ArkData';
import { common, abilityAccessCtrl, Permissions } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';

// 共享数据载体（ArkTS 要求显式类）
class SyncPayload {
  payload: string = '';
}

export class DistributedSyncService {
  private static currentObject: distributedDataObject.DataObject | null = null;

  // 申请分布式数据同步权限
  static async ensurePermission(context: common.UIAbilityContext): Promise<boolean> {
    try {
      const atManager = abilityAccessCtrl.createAtManager();
      const permissions: Array<Permissions> = ['ohos.permission.DISTRIBUTED_DATASYNC'];
      const result = await atManager.requestPermissionsFromUser(context, permissions);
      return result.authResults[0] === 0;
    } catch (error) {
      const e = error as BusinessError;
      console.warn(`[FlowNote] datasync permission failed: ${e.code}`);
      return false;
    }
  }

  // 发布：创建共享对象并返回 sessionId；失败返回空串（调用方降级为本地恢复）
  static async publish(context: common.Context, payload: string): Promise<string> {
    try {
      const src = new SyncPayload();
      const obj = distributedDataObject.create(context, src);
      const sessionId: string = distributedDataObject.genSessionId();
      await obj.setSessionId(sessionId);
      // 加入组网后再写入数据，确保对端能收到
      src.payload = payload;
      DistributedSyncService.currentObject = obj;
      return sessionId;
    } catch (error) {
      const e = error as BusinessError;
      console.warn(`[FlowNote] datasync publish failed: ${e.code}, ${e.message}`);
      return '';
    }
  }

  // 订阅：用 sessionId 加入共享对象，收到远端数据时回调
  static async subscribe(
    context: common.Context,
    sessionId: string,
    onPayload: (payload: string) => void
  ): Promise<boolean> {
    try {
      const src = new SyncPayload();
      const obj = distributedDataObject.create(context, src);
      obj.on('change', (sid: string, fields: Array<string>) => {
        if (src.payload.length > 0) {
          onPayload(src.payload);
        }
      });
      await obj.setSessionId(sessionId);
      return true;
    } catch (error) {
      const e = error as BusinessError;
      console.warn(`[FlowNote] datasync subscribe failed: ${e.code}, ${e.message}`);
      return false;
    }
  }

  // 健康检查：当前是否持有可用的共享对象
  static isActive(): boolean {
    return DistributedSyncService.currentObject !== null;
  }
}
