// AppState.ets
// 全局状态键定义。使用 AppStorage 在页面间共享会话数据；
// 应用接续（跨端迁移）时，通过 Want 传递 relayPackage，
// 目标设备据此恢复同一学习任务，实现"跨设备不中断"。
//
// 注意：@StorageLink/@StorageProp 装饰器中的键必须使用字符串字面量，
//       因此页面里直接写字面量；本类常量供 EntryAbility 等非装饰器代码使用。
export class AppStateKeys {
    static readonly SESSIONS: string = 'flownote_sessions';
    static readonly ACTIVE_ID: string = 'flownote_active_id';
    static readonly TAB: string = 'flownote_tab';
    static readonly CONTINUE_DEVICE: string = 'flownote_continue_device';
    // 设备识别与接力
    static readonly DEVICE_CATEGORY: string = 'flownote_device_category'; // 生效分类 phone/tablet
    static readonly DEVICE_OVERRIDE: string = 'flownote_device_override'; // auto/phone/tablet
    static readonly DEVICE_RAW_TYPE: string = 'flownote_device_raw_type'; // deviceInfo.deviceType 原值
    static readonly DEVICE_FOLD_LABEL: string = 'flownote_device_fold_label';
    static readonly RELAY_STATUS: string = 'flownote_relay_status';
}
