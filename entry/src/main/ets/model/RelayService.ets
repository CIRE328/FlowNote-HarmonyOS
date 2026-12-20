// RelayService.ets
// 接力包服务：把「一次学习任务（笔记页面当前所选会话）」的状态打包、持久化、
// 校验大小与完整性、反序列化恢复、合并本机数据、记录日志。
//
// 【为什么这样设计】
// 真实的应用接续由系统触发（Dock 栏/超级终端），应用侧只负责「源端保存数据 /
// 目标端恢复数据」。本服务把这两件事抽成与触发方式无关的能力：
//   - 源端 onContinue()  把接力包 JSON 写入 wantParam['relayPackage']
//   - 目标端 onCreate/onNewWant() 从 want.parameters 取出，交给 restoreSessions()
//   - 应用内「发起接力 / 本机接收接力」也调用同一套 build/restore，
//     因此在单台设备/模拟器上就能完整验证闭环，接真机时无需改动页面代码。
//
// 【官方约束（已核实）】
//   onContinue 中通过 wantParam 传输的数据需 < 100KB；超过应使用分布式数据对象。
//   本服务保留完整 sessionsJson 供本地接收与分布式同步使用，toWantJson() 在超限时
//   剔除 sessionsJson，只让 wantParam 携带索引信息，绝不让超限数据静默失败。
//
// 【数据诚实的边界】
//   笔记里的 mediaUri（拍照/录音）是源设备沙箱路径，跨设备后不可直接访问。
//   接力包保留路径与类型作为「来源标注」，但明确标注媒体文件本体不随包迁移。

import { t } from './I18nService';
import { StudySession, NoteItem, VerifyState, SceneUtil } from './DataModels';
import { StorageService, KEY_RELAY_PACKAGE, KEY_RELAY_LOG } from './StorageService';
import { DeviceTypeService, DeviceProfile, DeviceCategory, DeviceOverride } from './DeviceTypeService';

export const RELAY_LIMIT_BYTES: number = 100 * 1024; // 官方 100KB 限制
export const RELAY_PACKAGE_VERSION: number = 1;
// 接力包有效期：超过后 loadPackage 视为过期，避免应用重启后误应用陈旧数据
export const RELAY_PACKAGE_MAX_AGE_MS: number = 7 * 24 * 3600 * 1000;
// sessionsJson 字符数保护上限，避免异常/恶意数据撑爆内存
const RELAY_MAX_JSON_CHARS: number = 2 * 1024 * 1024;
// 100KB 判定预留的元数据/说明文字余量，确保最终写入 wantParam 的 JSON 不越界
const RELAY_WANT_MARGIN: number = 512;

// 接力包：一次任务迁移的完整快照
export class RelayPackage {
  version: number = RELAY_PACKAGE_VERSION;
  packageId: string = '';
  createdAt: number = 0;
  sessionId: string = '';
  sessionTitle: string = '';
  course: string = '';
  noteCount: number = 0;
  doubtCount: number = 0;
  fromCategory: string = DeviceCategory.PHONE;
  fromRawType: string = '';
  fromFoldable: boolean = false;
  fromFoldLabel: string = '';
  fromOverride: string = DeviceOverride.AUTO;
  toCategory: string = DeviceCategory.TABLET;
  sessionsJson: string = '';   // 完整会话（含全部笔记与校验状态）；超限时仅 wantParam 中剔除
  byteSize: number = 0;        // sessionsJson 的 UTF-8 字节数
  trimmed: boolean = false;    // 是否因超 100KB 需要走分布式数据对象同步
  scrollOffset: number = 0;    // 源端笔记页的阅读位置，用于同类设备恢复视口
  distributedSessionId: string = '';  // 分布式数据对象会话 ID（双设备实时同步用）
  checksum: string = '';       // sessionsJson 的完整性校验和（FNV-1a 32 位）
  note: string = '';           // 处理说明
}

// 接力日志条目
@Observed
export class RelayLogItem {
  time: string = '';
  from: string = '';
  to: string = '';
  mode: string = '';           // 系统接续 / 应用内接力 / 本机接收
  noteCount: number = 0;
  byteSize: number = 0;
  result: string = '';
}

export class RelayLogMode {
  static readonly SEND: string = 'send';
  static readonly RECEIVE: string = 'receive';
}

export class RelayLogResult {
  static readonly PACKED: string = 'packed';
  static readonly TRIMMED: string = 'trimmed';
  static readonly RESTORED: string = 'restored';
  static readonly WAITING_SYNC: string = 'waiting_sync';
  static readonly ID_ONLY: string = 'id_only';
}

export class RelayService {

  // 接力日志写入队列：串行化「读-改-写」，避免并发 appendLog 相互覆盖
  private static logChain: Promise<void> = Promise.resolve();

  // 日志字段展示翻译（存储统一使用语言无关代码）
  static logModeLabel(mode: string): string {
    if (mode === RelayLogMode.RECEIVE) {
      return t('接收接力');
    }
    if (mode === RelayLogMode.SEND) {
      return t('发起接力');
    }
    return '';
  }

  static isReceiveLog(mode: string): boolean {
    return mode === RelayLogMode.RECEIVE;
  }

  static logDeviceLabel(code: string): string {
    if (code === DeviceCategory.PHONE || code === DeviceCategory.TABLET || code === DeviceCategory.PC) {
      return DeviceTypeService.categoryLabel(DeviceTypeService.parseCategory(code));
    }
    return '';
  }

  static logResultLabel(result: string): string {
    if (result === RelayLogResult.PACKED) {
      return t('打包成功');
    }
    if (result === RelayLogResult.TRIMMED) {
      return t('超限(跨设备同步)');
    }
    if (result === RelayLogResult.RESTORED) {
      return t('恢复成功');
    }
    if (result === RelayLogResult.WAITING_SYNC) {
      return t('等待跨设备同步');
    }
    if (result === RelayLogResult.ID_ONLY) {
      return t('仅恢复ID');
    }
    return '';
  }

  // 精确计算 UTF-8 字节数（纯算法实现，不依赖运行时 TextEncoder 实现差异）
  static byteSize(text: string): number {
    let bytes: number = 0;
    for (let i = 0; i < text.length; i++) {
      const code: number = text.charCodeAt(i);
      if (code < 0x80) {
        bytes += 1;
      } else if (code < 0x800) {
        bytes += 2;
      } else if (code >= 0xD800 && code <= 0xDBFF) {
        const next: number = i + 1 < text.length ? text.charCodeAt(i + 1) : 0;
        if (next >= 0xDC00 && next <= 0xDFFF) {
          bytes += 4;
          i++;
        } else {
          bytes += 3;
        }
      } else {
        bytes += 3;
      }
    }
    return bytes;
  }

  // 完整性校验和：FNV-1a 32 位（十六进制 8 位），用于发现损坏/被篡改的 sessionsJson
  static checksumOf(text: string): string {
    let hash: number = 0x811c9dc5;
    for (let i = 0; i < text.length; i++) {
      hash = hash ^ text.charCodeAt(i);
      hash = Math.imul(hash, 0x01000193) >>> 0;
    }
    let hex: string = (hash >>> 0).toString(16);
    while (hex.length < 8) {
      hex = '0' + hex;
    }
    return hex;
  }

  // 依据当前设备自动推荐接力目标：
  //   手机 -> 平板（大屏整理笔记）
  //   平板 -> 手机（碎片时间回顾）
  //   电脑 -> 手机（离开桌面后继续在手机采集/回顾）
  static suggestTarget(from: DeviceCategory): DeviceCategory {
    if (from === DeviceCategory.PHONE) {
      return DeviceCategory.TABLET;
    }
    if (from === DeviceCategory.TABLET) {
      return DeviceCategory.PHONE;
    }
    return DeviceCategory.PHONE;
  }

  // 构建接力包：只打包笔记页面当前所选的会话，与界面说明保持一致
  static build(
    sessions: StudySession[],
    activeId: string,
    profile: DeviceProfile,
    effectiveFrom: DeviceCategory,
    override: DeviceOverride,
    target: DeviceCategory
  ): RelayPackage {
    const pkg = new RelayPackage();
    pkg.version = RELAY_PACKAGE_VERSION;
    pkg.packageId = 'relay_' + Date.now().toString();
    pkg.createdAt = Date.now();
    pkg.fromCategory = effectiveFrom;
    pkg.fromRawType = profile.rawType;
    pkg.fromFoldable = profile.isFoldable;
    pkg.fromFoldLabel = profile.foldLabel;
    pkg.fromOverride = override;
    pkg.toCategory = target;

    // 记录源端笔记页的阅读位置（由 NotesPage 滚动时写入 AppStorage）
    const offset = AppStorage.get<number>('flownote_notes_offset');
    pkg.scrollOffset = offset !== undefined && offset > 0 ? offset : 0;

    const session = RelayService.findSession(sessions, activeId);
    const packList: StudySession[] = [];
    if (session !== null) {
      pkg.sessionId = session.id;
      pkg.sessionTitle = session.title;
      pkg.course = session.course;
      pkg.noteCount = session.noteCount();
      pkg.doubtCount = session.doubtCount();
      packList.push(session);
    }

    const fullJson: string = packList.length > 0 ? StorageService.encodeSessions(packList) : '[]';
    pkg.sessionsJson = fullJson;
    pkg.checksum = RelayService.checksumOf(fullJson);
    pkg.byteSize = RelayService.byteSize(fullJson);

    // 用最终 wantParam JSON 的 UTF-8 字节数做 100KB 判定（含元数据与校验和，并预留说明文字余量）
    const wantBytes: number = RelayService.byteSize(RelayService.toJson(pkg));
    if (wantBytes + RELAY_WANT_MARGIN > RELAY_LIMIT_BYTES) {
      // 超 100KB：系统接续的 wantParam 剔除完整笔记，完整数据改由分布式数据对象同步；
      // 本地保存的接力包仍保留完整 sessionsJson，本机接收不受影响
      pkg.trimmed = true;
      pkg.note = t("笔记数据 ") + pkg.byteSize.toString() + t(" 字节，超过 100KB 限制：") +
        t("系统接续仅传递会话索引，完整内容需通过分布式数据对象同步（双设备组网并授权）。") +
        t("媒体素材仅保留来源路径，文件本体不随包迁移。");
    } else {
      pkg.trimmed = false;
      pkg.note = t("完整笔记已打包（") + pkg.byteSize.toString() + t(" 字节，未超过 100KB 限制）。") +
        t("媒体素材仅保留来源路径，文件本体不随包迁移。");
    }
    return pkg;
  }

  static toJson(pkg: RelayPackage): string {
    return JSON.stringify(pkg);
  }

  // 生成用于 wantParam 的 JSON：超限时剔除 sessionsJson，确保整体 < 100KB
  static toWantJson(pkg: RelayPackage): string {
    if (!pkg.trimmed) {
      return RelayService.toJson(pkg);
    }
    const copy = new RelayPackage();
    copy.version = pkg.version;
    copy.packageId = pkg.packageId;
    copy.createdAt = pkg.createdAt;
    copy.sessionId = pkg.sessionId;
    copy.sessionTitle = pkg.sessionTitle;
    copy.course = pkg.course;
    copy.noteCount = pkg.noteCount;
    copy.doubtCount = pkg.doubtCount;
    copy.fromCategory = pkg.fromCategory;
    copy.fromRawType = pkg.fromRawType;
    copy.fromFoldable = pkg.fromFoldable;
    copy.fromFoldLabel = pkg.fromFoldLabel;
    copy.fromOverride = pkg.fromOverride;
    copy.toCategory = pkg.toCategory;
    copy.sessionsJson = '';
    copy.byteSize = pkg.byteSize;
    copy.trimmed = pkg.trimmed;
    copy.scrollOffset = pkg.scrollOffset;
    copy.distributedSessionId = pkg.distributedSessionId;
    copy.checksum = '';
    copy.note = pkg.note;
    return RelayService.toJson(copy);
  }

  private static isCategory(value: string): boolean {
    return value === DeviceCategory.PHONE || value === DeviceCategory.TABLET || value === DeviceCategory.PC;
  }

  private static isOverride(value: string): boolean {
    return value === DeviceOverride.AUTO || value === DeviceOverride.PHONE ||
      value === DeviceOverride.TABLET || value === DeviceOverride.PC;
  }

  static fromJson(json: string): RelayPackage | null {
    if (json.length === 0 || json.length > RELAY_MAX_JSON_CHARS * 2) {
      return null;
    }
    try {
      const raw = JSON.parse(json) as RelayPackage;
      if (raw === null || typeof raw !== 'object') {
        return null;
      }
      // 字段完整性校验：任意必需字段缺失或类型不符都拒绝，避免损坏数据进入恢复流程
      if (raw.version !== RELAY_PACKAGE_VERSION) {
        return null;
      }
      if (typeof raw.packageId !== 'string' || typeof raw.sessionId !== 'string' ||
        typeof raw.sessionTitle !== 'string' || typeof raw.course !== 'string' ||
        typeof raw.fromCategory !== 'string' || typeof raw.toCategory !== 'string' ||
        typeof raw.fromRawType !== 'string' || typeof raw.fromFoldLabel !== 'string' ||
        typeof raw.fromOverride !== 'string' || typeof raw.sessionsJson !== 'string' ||
        typeof raw.checksum !== 'string' || typeof raw.note !== 'string' ||
        typeof raw.distributedSessionId !== 'string') {
        return null;
      }
      if (typeof raw.createdAt !== 'number' || typeof raw.noteCount !== 'number' ||
        typeof raw.doubtCount !== 'number' || typeof raw.byteSize !== 'number' ||
        typeof raw.scrollOffset !== 'number' ||
        typeof raw.trimmed !== 'boolean' || typeof raw.fromFoldable !== 'boolean') {
        return null;
      }
      if (!isFinite(raw.createdAt) || !isFinite(raw.noteCount) || !isFinite(raw.doubtCount) ||
        !isFinite(raw.byteSize) || !isFinite(raw.scrollOffset)) {
        return null;
      }
      if (raw.createdAt < 0 || raw.noteCount < 0 || raw.doubtCount < 0 ||
        raw.byteSize < 0 || raw.scrollOffset < 0) {
        return null;
      }
      if (!RelayService.isCategory(raw.fromCategory) || !RelayService.isCategory(raw.toCategory) ||
        !RelayService.isOverride(raw.fromOverride)) {
        return null;
      }
      if (raw.sessionsJson.length > RELAY_MAX_JSON_CHARS) {
        return null;
      }
      // 携带完整数据时必须通过校验和验证（超限的 wantParam 包 sessionsJson 为空，跳过）
      if (raw.sessionsJson.length > 0) {
        if (raw.checksum.length === 0 || raw.checksum !== RelayService.checksumOf(raw.sessionsJson)) {
          return null;
        }
      }
      // 重建为真实实例（ArkTS 严格模式：避免直接把 JSON 普通对象当作 class 用）
      const pkg = new RelayPackage();
      pkg.version = raw.version;
      pkg.packageId = raw.packageId;
      pkg.createdAt = raw.createdAt;
      pkg.sessionId = raw.sessionId;
      pkg.sessionTitle = raw.sessionTitle;
      pkg.course = raw.course;
      pkg.noteCount = raw.noteCount;
      pkg.doubtCount = raw.doubtCount;
      pkg.fromCategory = raw.fromCategory;
      pkg.fromRawType = raw.fromRawType;
      pkg.fromFoldable = raw.fromFoldable;
      pkg.fromFoldLabel = raw.fromFoldLabel;
      pkg.fromOverride = raw.fromOverride;
      pkg.toCategory = raw.toCategory;
      pkg.sessionsJson = raw.sessionsJson;
      pkg.byteSize = raw.byteSize;
      pkg.trimmed = raw.trimmed;
      pkg.scrollOffset = raw.scrollOffset;
      pkg.distributedSessionId = raw.distributedSessionId;
      pkg.checksum = raw.checksum;
      pkg.note = raw.note;
      return pkg;
    } catch (err) {
      return null;
    }
  }

  // 源端：持久化接力包（保留完整 sessionsJson，供本机接收 / 断点恢复 / 分布式同步取用）
  static async savePackage(pkg: RelayPackage): Promise<boolean> {
    return await StorageService.putStringChecked(KEY_RELAY_PACKAGE, RelayService.toJson(pkg));
  }

  // 读取接力包；不存在、格式不合法或已过期（超过 7 天）均返回 null
  static async loadPackage(): Promise<RelayPackage | null> {
    const json = await StorageService.getString(KEY_RELAY_PACKAGE, '');
    const pkg = RelayService.fromJson(json);
    if (pkg === null) {
      return null;
    }
    if (pkg.createdAt > 0 && Date.now() - pkg.createdAt > RELAY_PACKAGE_MAX_AGE_MS) {
      return null;
    }
    return pkg;
  }

  // 安全解码 sessionsJson；格式错误或内容异常时返回 null
  static decodeSessions(json: string): StudySession[] | null {
    if (json.length === 0 || json.length > RELAY_MAX_JSON_CHARS) {
      return null;
    }
    try {
      const list: StudySession[] = StorageService.decodeSessions(json);
      if (!Array.isArray(list)) {
        return null;
      }
      return list;
    } catch (err) {
      return null;
    }
  }

  // 目标端：从接力包恢复会话数据。
  // 返回 null 表示包内没有完整数据（超限 wantParam 包，需等待分布式同步）。
  static restoreSessions(pkg: RelayPackage): StudySession[] | null {
    if (pkg.sessionsJson.length === 0) {
      return null;
    }
    if (pkg.checksum.length === 0 || pkg.checksum !== RelayService.checksumOf(pkg.sessionsJson)) {
      return null;
    }
    return RelayService.decodeSessions(pkg.sessionsJson);
  }

  static hasSession(sessions: StudySession[], sessionId: string): boolean {
    if (sessionId.length === 0) {
      return false;
    }
    for (const s of sessions) {
      if (s.id === sessionId) {
        return true;
      }
    }
    return false;
  }

  // 合并恢复数据：按会话/笔记 ID 去重，保留目标端本地已有会话与本地独有的笔记，避免覆盖丢失
  static mergeSessions(local: StudySession[], incoming: StudySession[], deviceLabel: string): StudySession[] {
    const result: StudySession[] = [];
    for (const s of local) {
      result.push(s);
    }
    for (const inc of incoming) {
      if (inc.id.length === 0) {
        continue;
      }
      let targetIndex: number = -1;
      for (let i = 0; i < result.length; i++) {
        if (result[i].id === inc.id) {
          targetIndex = i;
          break;
        }
      }
      if (targetIndex < 0) {
        inc.device = deviceLabel;
        result.push(inc);
      } else {
        result[targetIndex] = RelayService.mergeSession(result[targetIndex], inc, deviceLabel);
      }
    }
    return result;
  }

  private static mergeSession(local: StudySession, incoming: StudySession, deviceLabel: string): StudySession {
    const merged = new StudySession(
      local.id,
      incoming.title.length > 0 ? incoming.title : local.title,
      incoming.course.length > 0 ? incoming.course : local.course,
      local.createdAt > 0 ? local.createdAt : incoming.createdAt,
      deviceLabel
    );
    // 兼容旧数据/外部包中 scene 缺失的情况，统一归一化后再比较
    const incomingScene: string = typeof incoming.scene === 'string' ? incoming.scene : '';
    merged.scene = incomingScene.length > 0 ? SceneUtil.normalize(incomingScene) : local.scene;
    const incomingIds: string[] = [];
    for (const note of incoming.notes) {
      incomingIds.push(note.id);
      let localNote: NoteItem | null = null;
      for (const localCandidate of local.notes) {
        if (localCandidate.id === note.id) {
          localNote = localCandidate;
          break;
        }
      }
      merged.notes.push(RelayService.mergeNote(localNote, note));
    }
    for (const note of local.notes) {
      if (incomingIds.indexOf(note.id) < 0) {
        merged.notes.push(note);
      }
    }
    return merged;
  }

  // 同 ID 笔记合并：优先保留已被用户核对/修正过的一侧，避免目标端本地修正被旧包覆盖
  private static mergeNote(local: NoteItem | null, incoming: NoteItem): NoteItem {
    if (local === null) {
      return incoming;
    }
    const localProtected: boolean = local.verify === VerifyState.CONFIRMED ||
      local.verify === VerifyState.CORRECTED || local.verify === VerifyState.DOUBT ||
      local.hasHistory();
    const incomingProtected: boolean = incoming.verify === VerifyState.CONFIRMED ||
      incoming.verify === VerifyState.CORRECTED || incoming.verify === VerifyState.DOUBT ||
      incoming.hasHistory();
    if (localProtected && !incomingProtected) {
      return local;
    }
    if (localProtected && incomingProtected) {
      // 双方都有用户操作时，保留修正记录更完整的一侧
      return incoming.editHistory.length >= local.editHistory.length ? incoming : local;
    }
    return incoming;
  }

  private static findSession(sessions: StudySession[], activeId: string): StudySession | null {
    for (const s of sessions) {
      if (s.id === activeId) {
        return s;
      }
    }
    return sessions.length > 0 ? sessions[0] : null;
  }

  // ===== 接力日志 =====
  static formatTime(ts: number): string {
    const d = new Date(ts);
    const pad = (n: number): string => (n < 10 ? '0' + n.toString() : n.toString());
    return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())} ` +
      `${pad(d.getHours())}:${pad(d.getMinutes())}:${pad(d.getSeconds())}`;
  }

  // 把 JSON 里的普通对象重建为 RelayLogItem 实例（ArkTS 严格模式下更稳妥）
  private static toLogItems(json: string): RelayLogItem[] {
    const rawList: (RelayLogItem | null)[] = JSON.parse(json) as (RelayLogItem | null)[];
    const result: RelayLogItem[] = [];
    if (!Array.isArray(rawList)) {
      return result;
    }
    for (const raw of rawList) {
      if (raw === null || raw === undefined || typeof raw !== 'object') {
        continue;
      }
      const item = new RelayLogItem();
      item.time = typeof raw.time === 'string' ? raw.time : '';
      item.from = typeof raw.from === 'string' ? raw.from : '';
      item.to = typeof raw.to === 'string' ? raw.to : '';
      item.mode = typeof raw.mode === 'string' ? raw.mode : '';
      item.noteCount = typeof raw.noteCount === 'number' ? raw.noteCount : 0;
      item.byteSize = typeof raw.byteSize === 'number' ? raw.byteSize : 0;
      item.result = typeof raw.result === 'string' ? raw.result : '';
      result.push(item);
    }
    return result;
  }

  // 串行写入，避免快速连续发起/接收时并发读改写互相覆盖
  static appendLog(item: RelayLogItem): Promise<void> {
    RelayService.logChain = RelayService.logChain.then(() => RelayService.writeLog(item));
    return RelayService.logChain;
  }

  private static async writeLog(item: RelayLogItem): Promise<void> {
    try {
      const json = await StorageService.getString(KEY_RELAY_LOG, '[]');
      let logs: RelayLogItem[] = [];
      try {
        logs = RelayService.toLogItems(json);
      } catch (err) {
        logs = [];
      }
      logs.unshift(item);
      if (logs.length > 20) {
        logs = logs.slice(0, 20);
      }
      const saved: boolean = await StorageService.putStringChecked(KEY_RELAY_LOG, JSON.stringify(logs));
      if (!saved) {
        console.warn('[FlowNote] relay log write failed');
      }
    } catch (err) {
      console.warn('[FlowNote] relay log write failed');
    }
  }

  static async loadLogs(): Promise<RelayLogItem[]> {
    const json = await StorageService.getString(KEY_RELAY_LOG, '[]');
    try {
      return RelayService.toLogItems(json);
    } catch (err) {
      return [];
    }
  }
}
