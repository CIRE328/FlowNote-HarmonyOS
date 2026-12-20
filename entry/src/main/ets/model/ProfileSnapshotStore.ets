// ProfileSnapshotStore.ets
// 「用户画像本地快照」：需求 1 的核心。
//
// 【职责】把端侧统计出的画像持久化到本机，并在每次调用大模型时读取，减少上下文开销：
//   1) 画像只统计已确认记录与上传资料，且带 compact 紧凑文本（约 300~500 字）；
//   2) 快照落盘，附带「版本签名」= 确认库版本 + 资料库版本 + 校准版本；
//   3) 每次云端调用先用 load() 读本地快照；只有签名变化（有新确认/新资料/新反馈）
//      才重算并落盘。这样既避免重复统计，也保证「确认 → 画像更新 → 更准的疑点/规划」闭环。
// 【数据诚实】快照明确标注生成时间与数据来源；云端只接收 compact 文本，不接收原始笔记。
// 【用户可控】可强制刷新、可清除快照；清除后下次调用自动重建。

import { StudySession } from './DataModels';
import { currentLanguage } from './I18nService';
import { StorageService } from './StorageService';
import { LearnerProfile } from './LearnerProfile';
import { LearnerProfileStore } from './LearnerProfile';
import { ConfirmedNoteStore } from './ConfirmedNoteStore';
import { MaterialStore } from './MaterialStore';
import { ProfileEngine } from './ProfileEngine';
const KEY_SNAPSHOT: string = 'flownote_profile_snapshot_json';
const KEY_SIGNATURE: string = 'flownote_profile_signature';

export interface SnapshotInfo {
  exists: boolean;
  generatedAt: number;
  signature: string;
  compactLength: number;
}

export class ProfileSnapshotStore {

  // 轻量哈希，避免把完整 review_mastery JSON 直接拼进签名导致超出 Preferences 单值大小限制
  private static hashText(text: string): string {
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

  // 当前数据版本签名：任一来源变化都会让快照失效
  static async currentSignature(): Promise<string> {
    const c: number = await ConfirmedNoteStore.version();
    const m: number = await MaterialStore.version();
    const k: number = await LearnerProfileStore.calVersion();
    const r: string = await StorageService.getString('review_mastery', '');
    // 界面语言变化会改变画像标签与 compact 文本，纳入签名避免返回旧语言快照
    const langMarker: string = currentLanguage();
    // 掌握度没有独立版本号：用哈希+长度纳入签名，避免值变化漏检且控制签名长度
    return c.toString() + '-' + m.toString() + '-' + k.toString() + '-' +
      ProfileSnapshotStore.hashText(r) + '-' + r.length.toString() + '-' + langMarker;
  }

  // 读取本地快照（不重算）；不存在返回 null
  static async load(): Promise<LearnerProfile | null> {
    const json: string = await StorageService.getString(KEY_SNAPSHOT, '');
    if (json.length === 0) {
      return null;
    }
    try {
      const parsed: LearnerProfile | null = JSON.parse(json) as LearnerProfile | null;
      if (parsed === null || typeof parsed !== 'object' || Array.isArray(parsed)) {
        return null;
      }
      return parsed;
    } catch (error) {
      return null;
    }
  }

  // 每次云端调用统一入口：签名一致直接读本地快照，否则重算并落盘
  static async resolve(sessions: StudySession[]): Promise<LearnerProfile> {
    const signature: string = await ProfileSnapshotStore.currentSignature();
    const saved: string = await StorageService.getString(KEY_SIGNATURE, '');
    const snapshot: LearnerProfile | null = await ProfileSnapshotStore.load();
    if (snapshot !== null && saved === signature) {
      return snapshot;    // 命中本地画像，无需重算、无需重新注入全量数据
    }
    return await ProfileSnapshotStore.refresh(sessions);
  }

  // 强制重算并落盘（用户点「刷新画像」或数据变化后调用）
  static async refresh(sessions: StudySession[]): Promise<LearnerProfile> {
    // 记录构建前的签名；若构建期间数据又变化，则不写入当前签名，让下次读取时重新计算
    const before: string = await ProfileSnapshotStore.currentSignature();
    const profile: LearnerProfile = await ProfileEngine.build(sessions);
    const snapshotOk: boolean =
      await StorageService.putStringChecked(KEY_SNAPSHOT, JSON.stringify(profile));
    if (!snapshotOk) {
      console.warn('[FlowNote] profile snapshot save failed');
    }
    const after: string = await ProfileSnapshotStore.currentSignature();
    const signatureOk: boolean = await StorageService.putStringChecked(KEY_SIGNATURE,
      before === after ? after : '');
    if (!signatureOk) {
      console.warn('[FlowNote] profile signature save failed');
    }
    return profile;
  }

  static async info(): Promise<SnapshotInfo> {
    const snapshot: LearnerProfile | null = await ProfileSnapshotStore.load();
    const signature: string = await StorageService.getString(KEY_SIGNATURE, '');
    if (snapshot === null) {
      return { exists: false, generatedAt: 0, signature: signature, compactLength: 0 };
    }
    return {
      exists: true,
      generatedAt: snapshot.generatedAt,
      signature: signature,
      compactLength: snapshot.compact.length
    };
  }

  static async clear(): Promise<boolean> {
    const snapshotOk: boolean = await StorageService.putStringChecked(KEY_SNAPSHOT, '');
    const signatureOk: boolean = await StorageService.putStringChecked(KEY_SIGNATURE, '');
    return snapshotOk && signatureOk;
  }
}
