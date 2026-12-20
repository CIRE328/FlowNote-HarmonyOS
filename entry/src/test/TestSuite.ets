// TestSuite.ets
// 应用内可直接运行的测试用例集合（不依赖测试框架，由临时测试入口调用），
// 同时被 entry/src/test/LocalUnit.test.ets 的 hypium 用例复用。
// 所有用例只操作内存夹具与纯函数，不写入用户本地数据，可在真机/模拟器/本地单测中重复运行。

import {
  NoteItem, NoteSource, VerifyState, StudyScene, CardKind, SceneUtil, StudySession, ReviewCard,
  formatElapsedMinutes
} from '../main/ets/model/DataModels';
import { TestData } from './TestData';
import { StorageService } from '../main/ets/model/StorageService';
import {
  RelayService, RelayPackage, RelayLogMode, RelayLogResult
} from '../main/ets/model/RelayService';
import { AIService } from '../main/ets/model/AIService';
import {
  DeviceTypeService, DeviceProfile, DeviceCategory, DeviceOverride
} from '../main/ets/model/DeviceTypeService';
import { LearnerProfileStore, LearnerProfile } from '../main/ets/model/LearnerProfile';
import { SkillExecutor, SkillCall, SkillContext } from '../main/ets/model/EdgeSkill';
import { I18nService, LANG_EN, LANG_ZH, t } from '../main/ets/model/I18nService';
import { PromptBuilder } from '../main/ets/model/PromptBuilder';
import { ProfileEngine } from '../main/ets/model/ProfileEngine';
import { DoubtDiscoveryService } from '../main/ets/model/DoubtDiscoveryService';
import { LLMConfigService } from '../main/ets/model/LLMConfigService';
import { NlpService } from '../main/ets/model/NlpService';
import { DataResetService } from '../main/ets/model/DataResetService';
import { ConfirmedNoteStore } from '../main/ets/model/ConfirmedNoteStore';
import { MaterialStore } from '../main/ets/model/MaterialStore';
import { GoalStore } from '../main/ets/model/GoalStore';
import { ReviewScheduler, ReviewSchedule } from '../main/ets/model/ReviewScheduler';
import { WebSearchService } from '../main/ets/model/WebSearchService';

export interface TestCaseResult {
  name: string;
  passed: boolean;
  message: string;
}

export interface TestRunSummary {
  total: number;
  passed: number;
  failed: number;
  results: TestCaseResult[];
}

interface TestCase {
  name: string;
  run: () => Promise<string>;
}

function joinErrors(errors: string[]): string {
  if (errors.length === 0) {
    return '';
  }
  return errors.join('; ');
}

function findNote(sessions: StudySession[], noteId: string): NoteItem | null {
  for (const s of sessions) {
    for (const n of s.notes) {
      if (n.id === noteId) {
        return n;
      }
    }
  }
  return null;
}

function emptyNumberMap(): Record<string, number> {
  const map: Record<string, number> = {};
  return map;
}

function makePromptProfile(): LearnerProfile {
  const profile: LearnerProfile = {
    generatedAt: 0,
    sessionCount: 1,
    noteCount: 0,
    dimensions: [],
    varkOverride: '',
    feedback: emptyNumberMap(),
    sampleEnough: false,
    summary: 'empty profile',
    confirmedNoteCount: 0,
    materialCount: 0,
    compact: ''
  };
  return profile;
}

// ============ 用例 1：测试数据夹具 ============
async function testFixture(): Promise<string> {
  const errors: string[] = [];
  const sessions: StudySession[] = TestData.createDemoSessions();
  if (sessions.length !== 4) {
    errors.push('会话数应为 4，实际 ' + sessions.length.toString());
  }
  let totalNotes: number = 0;
  let inClass: number = 0;
  let afterClass: number = 0;
  let audio: number = 0;
  let ocr: number = 0;
  let handwriting: number = 0;
  let doubt: number = 0;
  let corrected: number = 0;
  const noteIds: string[] = [];
  for (const s of sessions) {
    totalNotes += s.notes.length;
    if (s.scene === StudyScene.IN_CLASS) {
      inClass += s.notes.length;
    } else if (s.scene === StudyScene.AFTER_CLASS) {
      afterClass += s.notes.length;
    }
    for (const n of s.notes) {
      if (noteIds.indexOf(n.id) >= 0) {
        errors.push('笔记 ID 重复：' + n.id);
      }
      noteIds.push(n.id);
      if (n.source === NoteSource.AUDIO) {
        audio++;
      } else if (n.source === NoteSource.OCR) {
        ocr++;
      } else if (n.source === NoteSource.HANDWRITING) {
        handwriting++;
      }
      if (n.verify === VerifyState.DOUBT) {
        doubt++;
      }
      if (n.verify === VerifyState.CORRECTED) {
        corrected++;
      }
      if (n.tagList().length === 0) {
        errors.push('笔记缺少预置术语标签：' + n.id);
      }
      if (n.confidence < 0 || n.confidence > 1) {
        errors.push('置信度越界：' + n.id);
      }
    }
  }
  if (totalNotes !== 14) {
    errors.push('笔记数应为 14，实际 ' + totalNotes.toString());
  }
  if (inClass !== 8 || afterClass !== 6) {
    errors.push('场景分布应为课堂 8 / 课下 6，实际 ' + inClass.toString() + ' / ' + afterClass.toString());
  }
  if (audio !== 4 || ocr !== 6 || handwriting !== 4) {
    errors.push('来源分布应为 4/6/4，实际 ' + audio.toString() + '/' + ocr.toString() + '/' +
      handwriting.toString());
  }
  if (doubt !== 3) {
    errors.push('待确认（低置信度）应为 3，实际 ' + doubt.toString());
  }
  if (corrected !== 1) {
    errors.push('已修正应为 1，实际 ' + corrected.toString());
  }
  const b4: NoteItem | null = findNote(sessions, 'B4');
  if (b4 === null || !b4.hasHistory() || b4.text.indexOf('O(1)') < 0) {
    errors.push('B4 应保留修正后文本与修正历史');
  }
  const a5: NoteItem | null = findNote(sessions, 'A5');
  if (a5 === null || a5.verify !== VerifyState.UNCHECKED) {
    errors.push('A5 高置信度无歧义笔记不应被误标为待确认');
  }
  return joinErrors(errors);
}

// ============ 用例 2：笔记状态与修正留痕 ============
async function testNoteState(): Promise<string> {
  const errors: string[] = [];
  const low = new NoteItem('n1', '低置信度内容', NoteSource.OCR, '板书', 0, 0.70);
  if (low.verify !== VerifyState.DOUBT) {
    errors.push('置信度 0.70 应自动标为待确认');
  }
  const ok = new NoteItem('n2', '正常置信度内容', NoteSource.OCR, '板书', 0, 0.75);
  if (ok.verify !== VerifyState.UNCHECKED) {
    errors.push('置信度 0.75 应为未核对');
  }
  ok.applyCorrection('修正后的内容');
  if (ok.text !== '修正后的内容' || ok.originalText !== '正常置信度内容') {
    errors.push('applyCorrection 应更新文本并保留原文');
  }
  if (ok.verify !== VerifyState.CORRECTED) {
    errors.push('applyCorrection 后状态应为已修正');
  }
  if (ok.historyLines().length !== 1) {
    errors.push('修正历史应记录 1 行');
  }
  ok.applyCorrection('修正后的内容');
  if (ok.historyLines().length !== 1) {
    errors.push('重复提交相同修正不应追加历史');
  }
  if (SceneUtil.normalize('__bad__') !== StudyScene.IN_CLASS) {
    errors.push('未知场景应归一化为课堂');
  }
  if (SceneUtil.normalize(StudyScene.AFTER_CLASS) !== StudyScene.AFTER_CLASS) {
    errors.push('课下场景归一化错误');
  }
  const tags = new NoteItem('n3', 'x', NoteSource.AUDIO, '录音', 0, 0.9);
  tags.tags = ' ; 二叉树 ;; 遍历 ';
  if (tags.tagList().length !== 2 || tags.tagList()[0] !== '二叉树' || tags.tagList()[1] !== '遍历') {
    errors.push('tagList 应拆分并忽略空白项');
  }
  const session = TestData.createEmptySession();
  if (session.id.length === 0 || session.notes.length !== 0) {
    errors.push('createEmptySession 应生成带 ID 的空会话');
  }
  return joinErrors(errors);
}

// ============ 用例 3：存储序列化往返与脏数据兜底 ============
async function testSerialization(): Promise<string> {
  const errors: string[] = [];
  const original: StudySession[] = TestData.createDemoSessions();
  const a1: NoteItem | null = findNote(original, 'A1');
  if (a1 !== null) {
    a1.mediaUri = 'file://sandbox/a1.jpg';
    a1.doubtAdopted = true;
  }
  const encoded: string = StorageService.encodeSessions(original);
  const decoded: StudySession[] = StorageService.decodeSessions(encoded);
  if (decoded.length !== 4) {
    errors.push('往返解码后会话数不一致：' + decoded.length.toString());
    return joinErrors(errors);
  }
  let decodedNotes: number = 0;
  for (const s of decoded) {
    decodedNotes += s.notes.length;
  }
  if (decodedNotes !== 14) {
    errors.push('往返解码后笔记数应为 14，实际 ' + decodedNotes.toString());
  }
  const dA1: NoteItem | null = findNote(decoded, 'A1');
  if (dA1 === null || dA1.mediaUri !== 'file://sandbox/a1.jpg' || !dA1.doubtAdopted ||
    dA1.tags.indexOf('二叉树') < 0) {
    errors.push('A1 的媒体路径 / 疑点采纳标记 / 术语标签未完整往返');
  }
  const dB4: NoteItem | null = findNote(decoded, 'B4');
  if (dB4 === null || dB4.verify !== VerifyState.CORRECTED || !dB4.hasHistory()) {
    errors.push('B4 的已修正状态与修正历史未完整往返');
  }
  const dB: StudySession | null = decoded.length > 1 ? decoded[1] : null;
  if (dB === null || dB.scene !== StudyScene.AFTER_CLASS) {
    errors.push('会话场景未完整往返');
  }

  // 脏数据兜底：非法条目跳过、字段类型不符回退默认值
  const dirty: string = '[{"id":123},{"id":"ok","title":"标题","scene":"bad",' +
    '"notes":[null,{"id":"n1","text":5,"source":"unknown","confidence":9,"tags":7}]}]';
  const parsed: StudySession[] = StorageService.decodeSessions(dirty);
  if (parsed.length !== 1) {
    errors.push('脏数据应只保留 1 个合法会话，实际 ' + parsed.length.toString());
  } else {
    const s: StudySession = parsed[0];
    if (s.scene !== StudyScene.IN_CLASS) {
      errors.push('非法场景应回退为课堂');
    }
    if (s.notes.length !== 1) {
      errors.push('非法笔记应被跳过，只保留 1 条合法笔记');
    } else {
      const n: NoteItem = s.notes[0];
      if (n.text !== '' || n.tags !== '' || n.verify !== VerifyState.UNCHECKED) {
        errors.push('非法字段应回退默认值');
      }
      if (Math.abs(n.confidence - 0.95) > 0.0001) {
        errors.push('非法置信度应回退为 0.95，实际 ' + n.confidence.toString());
      }
    }
  }
  return joinErrors(errors);
}

// ============ 用例 4：接力校验和与字节数 ============
async function testChecksumAndBytes(): Promise<string> {
  const errors: string[] = [];
  const h1: string = RelayService.checksumOf('abc');
  const h2: string = RelayService.checksumOf('abc');
  const h3: string = RelayService.checksumOf('abd');
  if (h1.length !== 8 || h1 !== h2 || h1 === h3) {
    errors.push('校验和应稳定为 8 位十六进制且对内容敏感');
  }
  if (RelayService.byteSize('abc') !== 3 || RelayService.byteSize('中文') !== 6) {
    errors.push('UTF-8 字节数计算错误：abc=' + RelayService.byteSize('abc').toString() +
      '，中文=' + RelayService.byteSize('中文').toString());
  }
  return joinErrors(errors);
}

// ============ 用例 5：接力包构建、超限裁剪与校验 ============
async function testRelayPackage(): Promise<string> {
  const errors: string[] = [];
  const sessions: StudySession[] = TestData.createDemoSessions();
  const profile = new DeviceProfile();
  profile.rawType = 'phone';
  profile.autoCategory = DeviceCategory.PHONE;
  profile.foldLabel = '不可折叠';

  if (RelayService.suggestTarget(DeviceCategory.PHONE) !== DeviceCategory.TABLET ||
    RelayService.suggestTarget(DeviceCategory.TABLET) !== DeviceCategory.PHONE ||
    RelayService.suggestTarget(DeviceCategory.PC) !== DeviceCategory.PHONE) {
    errors.push('接力目标推荐规则错误');
  }

  // 普通大小：完整打包并可恢复
  const pkg: RelayPackage = RelayService.build(
    sessions, 'test-session-A', profile, DeviceCategory.PHONE, DeviceOverride.AUTO,
    DeviceCategory.TABLET);
  if (pkg.trimmed) {
    errors.push('普通大小会话不应触发超限裁剪');
  }
  if (pkg.sessionId !== 'test-session-A' || pkg.noteCount !== 5 || pkg.fromCategory !== 'phone' ||
    pkg.toCategory !== 'tablet') {
    errors.push('接力包元数据与当前会话不一致');
  }
  if (pkg.checksum.length !== 8 || pkg.byteSize <= 0) {
    errors.push('接力包缺少有效校验和或字节数：checksum=' + pkg.checksum + '，byteSize=' +
      pkg.byteSize.toString());
  }
  const restored: StudySession[] | null = RelayService.restoreSessions(pkg);
  if (restored === null || restored.length !== 1 || restored[0].id !== 'test-session-A') {
    errors.push('完整接力包应恢复当前会话');
  } else if (restored[0].notes.length !== 5) {
    errors.push('恢复会话的笔记数应为 5，实际 ' + restored[0].notes.length.toString());
  }
  const roundTrip: RelayPackage | null = RelayService.fromJson(RelayService.toJson(pkg));
  if (roundTrip === null || roundTrip.sessionId !== pkg.sessionId ||
    roundTrip.checksum !== pkg.checksum) {
    errors.push('接力包 JSON 往返失败');
  }
  // 篡改 sessionsJson 后校验和必须拒绝
  const tampered = new RelayPackage();
  tampered.sessionsJson = pkg.sessionsJson.replace('二叉树', '被篡改');
  tampered.checksum = pkg.checksum;
  if (RelayService.restoreSessions(tampered) !== null) {
    errors.push('被篡改的接力包不应通过完整性校验');
  }
  if (RelayService.fromJson(RelayService.toJson(tampered)) !== null) {
    errors.push('校验和不匹配的接力包 JSON 应被拒绝');
  }

  // 超限：wantParam 剔除完整笔记，本地保存的包仍可恢复
  const big: StudySession[] = [TestData.createOversizedSession()];
  const bigPkg: RelayPackage = RelayService.build(
    big, 'test-session-over', profile, DeviceCategory.PHONE, DeviceOverride.AUTO,
    DeviceCategory.TABLET);
  if (!bigPkg.trimmed) {
    errors.push('超过 100KB 的会话应触发超限裁剪：byteSize=' + bigPkg.byteSize.toString() +
      '，jsonChars=' + RelayService.toJson(bigPkg).length.toString() +
      '，notes=' + bigPkg.noteCount.toString());
  }
  const wantJson: string = RelayService.toWantJson(bigPkg);
  const wantPkg: RelayPackage | null = RelayService.fromJson(wantJson);
  if (wantPkg === null || wantPkg.sessionsJson.length !== 0 || wantPkg.checksum.length !== 0) {
    errors.push('超限 wantParam 应剔除完整笔记与校验和');
  }
  if (wantPkg !== null && RelayService.restoreSessions(wantPkg) !== null) {
    errors.push('超限 wantParam 包不应直接恢复会话（应等待分布式同步）');
  }
  const bigFull: RelayPackage | null = RelayService.fromJson(RelayService.toJson(bigPkg));
  if (bigFull === null) {
    errors.push('完整超限接力包 JSON 应可解析');
  } else {
    const bigRestored: StudySession[] | null = RelayService.restoreSessions(bigFull);
    if (bigRestored === null || bigRestored.length !== 1 || bigRestored[0].notes.length !== 320) {
      errors.push('完整超限接力包仍应能从本地保存数据恢复');
    }
  }
  if (RelayService.fromJson('not-json') !== null || RelayService.fromJson('{}') !== null) {
    errors.push('非法接力包 JSON 应返回 null');
  }
  if (RelayService.decodeSessions('not-json') !== null || RelayService.decodeSessions('') !== null) {
    errors.push('非法 sessionsJson 应返回 null');
  }
  return joinErrors(errors);
}

// ============ 用例 6：接力合并去重与本地修改保护 ============
async function testMergeSessions(): Promise<string> {
  const errors: string[] = [];
  const local = new StudySession('s1', '本地会话', '数据结构', 1000, '平板');
  const localConfirmed = new NoteItem('x', '本地已确认内容', NoteSource.OCR, '板书', 0, 0.9);
  localConfirmed.verify = VerifyState.CONFIRMED;
  local.notes.push(localConfirmed);
  const localOnly = new NoteItem('l1', '本地独有笔记', NoteSource.AUDIO, '录音', 0, 0.9);
  local.notes.push(localOnly);

  const incoming = new StudySession('s1', '远端会话', '数据结构', 1000, '手机');
  incoming.scene = StudyScene.AFTER_CLASS;
  const incomingX = new NoteItem('x', '远端未确认内容', NoteSource.OCR, '板书', 0, 0.9);
  incoming.notes.push(incomingX);
  const incomingY = new NoteItem('y', '远端已确认内容', NoteSource.OCR, '板书', 0, 0.9);
  incomingY.verify = VerifyState.CONFIRMED;
  incoming.notes.push(incomingY);
  const incomingOnly = new StudySession('s2', '远端新会话', '机器学习导论', 2000, '手机');
  incomingOnly.notes.push(new NoteItem('z', '远端独有笔记', NoteSource.OCR, '板书', 0, 0.9));

  const merged: StudySession[] = RelayService.mergeSessions([local], [incoming, incomingOnly], '本机');
  if (merged.length !== 2) {
    errors.push('合并后应保留 2 个会话，实际 ' + merged.length.toString());
    return joinErrors(errors);
  }
  const s1: StudySession = merged[0];
  if (s1.notes.length !== 3) {
    errors.push('同会话合并后应有 3 条笔记，实际 ' + s1.notes.length.toString());
  }
  const mx: NoteItem | null = findNote([s1], 'x');
  if (mx === null || mx.verify !== VerifyState.CONFIRMED || mx.text !== '本地已确认内容') {
    errors.push('本地已确认笔记不应被远端未确认版本覆盖');
  }
  const my: NoteItem | null = findNote([s1], 'y');
  if (my === null || my.verify !== VerifyState.CONFIRMED) {
    errors.push('远端已确认的新笔记应被合入');
  }
  const ml: NoteItem | null = findNote([s1], 'l1');
  if (ml === null) {
    errors.push('本地独有笔记在合并后不应丢失');
  }
  if (merged[1].device !== '本机') {
    errors.push('合并新增会话应标记当前设备');
  }
  return joinErrors(errors);
}

// ============ 用例 7：复习卡 / 错题卡生成 ============
async function testReviewCards(): Promise<string> {
  const errors: string[] = [];
  const sessions: StudySession[] = TestData.createDemoSessions();
  const allNotes: NoteItem[] = [];
  for (const s of sessions) {
    for (const n of s.notes) {
      allNotes.push(n);
    }
  }
  const cards: ReviewCard[] = AIService.generateReviewCards(allNotes);
  // 夹具中仅 3 条 DOUBT + 1 条 CORRECTED 参与出卡，其余 UNCHECKED 不生成卡片
  if (cards.length !== 4) {
    errors.push('夹具应生成 4 张复习/错题卡，实际 ' + cards.length.toString());
  }
  for (const card of cards) {
    if (card.kind !== CardKind.WRONG) {
      errors.push('夹具生成的卡片应为错题卡：' + card.id);
    }
    if (card.question.length === 0 || card.answer.length === 0) {
      errors.push('卡片题目或答案不应为空：' + card.id);
    }
  }
  const confirmed = new NoteItem('c1', '二叉树是指每个节点最多有两个子节点的树结构。',
    NoteSource.OCR, '板书 #1', 0, 0.95);
  confirmed.tags = '二叉树';
  confirmed.verify = VerifyState.CONFIRMED;
  const reviewCards: ReviewCard[] = AIService.generateReviewCards([confirmed]);
  if (reviewCards.length !== 1 || reviewCards[0].kind !== CardKind.REVIEW) {
    errors.push('已确认且高置信度的笔记应生成复习卡');
  } else if (reviewCards[0].question.indexOf('二叉树') < 0) {
    errors.push('复习卡题目应引用笔记术语：' + reviewCards[0].question);
  }
  const multi = new NoteItem('c2', '二叉树包含前序遍历与中序遍历两种常见方式。',
    NoteSource.OCR, '板书 #2', 0, 0.95);
  multi.tags = '二叉树;前序遍历;中序遍历';
  multi.verify = VerifyState.CONFIRMED;
  const multiCards: ReviewCard[] = AIService.generateReviewCards([multi]);
  if (multiCards.length !== 1 || multiCards[0].kind !== CardKind.REVIEW ||
    multiCards[0].question.length === 0) {
    errors.push('多术语笔记应生成非空复习卡');
  }
  return joinErrors(errors);
}

// ============ 用例 8：设备识别与画像权重纯函数 ============
async function testDeviceAndWeights(): Promise<string> {
  const errors: string[] = [];
  if (DeviceTypeService.parseOverride('phone') !== DeviceOverride.PHONE ||
    DeviceTypeService.parseOverride('tablet') !== DeviceOverride.TABLET ||
    DeviceTypeService.parseOverride('pc') !== DeviceOverride.PC ||
    DeviceTypeService.parseOverride('bad') !== DeviceOverride.AUTO ||
    DeviceTypeService.parseOverride('') !== DeviceOverride.AUTO) {
    errors.push('设备覆盖解析结果错误');
  }
  if (DeviceTypeService.parseCategory('tablet') !== DeviceCategory.TABLET ||
    DeviceTypeService.parseCategory('pc') !== DeviceCategory.PC ||
    DeviceTypeService.parseCategory('bad') !== DeviceCategory.PHONE) {
    errors.push('设备类别解析结果错误');
  }
  const profile = new DeviceProfile();
  profile.autoCategory = DeviceCategory.PC;
  if (DeviceTypeService.effectiveCategory(profile, DeviceOverride.AUTO) !== DeviceCategory.PC) {
    errors.push('自动模式应沿用自动识别结果');
  }
  if (DeviceTypeService.effectiveCategory(profile, DeviceOverride.TABLET) !== DeviceCategory.TABLET) {
    errors.push('手动覆盖应优先于自动识别');
  }
  const high: Record<string, number> = {};
  high['vark'] = 20;
  high['course'] = -20;
  if (LearnerProfileStore.weightOf(high, 'vark') !== 2 ||
    LearnerProfileStore.weightOf(high, 'course') !== 0.5) {
    errors.push('画像维度权重应有的下限 0.5 与上限 2');
  }
  const normal: Record<string, number> = {};
  normal['term'] = 3;
  if (Math.abs(LearnerProfileStore.weightOf(normal, 'term') - 1.3) > 0.0001) {
    errors.push('画像维度权重线性映射错误');
  }
  const empty: Record<string, number> = {};
  if (LearnerProfileStore.weightOf(empty, 'weak') !== 1) {
    errors.push('无反馈时维度权重应为 1');
  }
  return joinErrors(errors);
}

// ============ 用例 9：端侧技能参数校验与统计技能 ============
async function testEdgeSkills(): Promise<string> {
  const errors: string[] = [];
  const ctx: SkillContext = { sessions: TestData.createDemoSessions(), activeId: 'test-session-A' };

  const unknown: SkillCall = { id: 'call-1', name: 'not_exists', arguments: '{}' };
  const r1 = await SkillExecutor.execute(unknown, ctx);
  if (r1.ok || r1.content.indexOf('未知技能') < 0) {
    errors.push('未知技能应返回失败并说明原因');
  }

  const noArg: SkillCall = { id: 'call-2', name: 'edge_nlp_terms', arguments: '{}' };
  const r2 = await SkillExecutor.execute(noArg, ctx);
  if (r2.ok || r2.content.indexOf('text') < 0) {
    errors.push('缺少必填参数时应失败并指明参数名');
  }

  const wrongType: SkillCall = { id: 'call-3', name: 'edge_nlp_terms', arguments: '{"text":123}' };
  const r3 = await SkillExecutor.execute(wrongType, ctx);
  if (r3.ok) {
    errors.push('非字符串参数应被拒绝');
  }

  const noUri: SkillCall = { id: 'call-4', name: 'edge_ocr', arguments: '{}' };
  const r4 = await SkillExecutor.execute(noUri, ctx);
  if (r4.ok) {
    errors.push('OCR 缺少 uri 参数应失败');
  }

  const badJson: SkillCall = { id: 'call-5', name: 'edge_ocr', arguments: 'not-json' };
  const r5 = await SkillExecutor.execute(badJson, ctx);
  if (r5.ok) {
    errors.push('参数 JSON 非法时应按缺少参数失败');
  }

  let longText: string = '';
  for (let i = 0; i < 2001; i++) {
    longText += '字';
  }
  const tooLong: SkillCall = { id: 'call-6', name: 'edge_read_aloud', arguments: JSON.stringify({ text: longText }) };
  const r6 = await SkillExecutor.execute(tooLong, ctx);
  if (r6.ok || r6.content.indexOf('2000') < 0) {
    errors.push('朗读文本超过 2000 字应被拒绝');
  }

  const stats: SkillCall = { id: 'call-7', name: 'edge_note_stats', arguments: '{}' };
  const r7 = await SkillExecutor.execute(stats, ctx);
  if (!r7.ok || r7.content.indexOf('【测试数据集】') < 0) {
    errors.push('本机笔记统计应返回当前活动会话信息：' + r7.content);
  }
  const emptyCtx: SkillContext = { sessions: [], activeId: '' };
  const r8 = await SkillExecutor.execute(stats, emptyCtx);
  if (r8.ok) {
    errors.push('无会话时统计技能应失败');
  }
  return joinErrors(errors);
}

// ============ 用例 10：国际化词典完整性与动态键 ============
async function testI18nAndDynamicKeys(): Promise<string> {
  const errors: string[] = [];
  const prevLang: string = AppStorage.get<string>('flownote_lang') ?? LANG_ZH;
  try {
    AppStorage.setOrCreate('flownote_lang', LANG_ZH);
    if (I18nService.hasEnglish('__not_exists__')) {
      errors.push('不存在的键不应命中英文词典');
    }
    if (I18nService.englishKeyCount() < 1000) {
      errors.push('英文词典条目数量异常：' + I18nService.englishKeyCount().toString());
    }
    const badKeys: string[] = I18nService.auditPlaceholders();
    if (badKeys.length > 0) {
      errors.push('占位符不一致的词典键：' + badKeys.slice(0, 5).join(' / '));
    }
    AppStorage.setOrCreate('flownote_lang', LANG_EN);
    if (t('取消') !== 'Cancel') {
      errors.push('英文模式下基础翻译失效');
    }
    if (t('{0}天{1}小时{2}分钟', '2', '3', '4') !== '2 d 3 h 4 min') {
      errors.push('英文模式多占位符翻译错误');
    }
    if (t('请简述：{0} 的含义', 'A$&B').indexOf('A$&B') < 0) {
      errors.push('占位符替换不应解释 $ 特殊序列');
    }
    // 动态键（t(item.mode)/t(item.reason)/设备标签/日志结果/恢复会话标题等）
    const dynamicKeys: string[] = [
      '发起接力', '接收接力', '打包成功', '超限(跨设备同步)', '恢复成功', '等待跨设备同步',
      '仅恢复ID', '已恢复内容', '本机', '正在识别…', '不可折叠', '直板设备',
      '手机', '平板', '电脑', '通过', '失败', '测试入口（临时）', '用户手动移出分类'
    ];
    for (const key of dynamicKeys) {
      if (!I18nService.hasEnglish(key)) {
        errors.push('动态键缺少英文翻译：' + key);
      }
    }
    if (RelayService.logModeLabel(RelayLogMode.SEND) !== t('发起接力') ||
      RelayService.logModeLabel(RelayLogMode.RECEIVE) !== t('接收接力')) {
      errors.push('接力日志模式标签翻译错误');
    }
    if (!RelayService.isReceiveLog(RelayLogMode.RECEIVE) || RelayService.isReceiveLog(RelayLogMode.SEND)) {
      errors.push('接力日志接收模式识别错误');
    }
    if (RelayService.logDeviceLabel('phone') !== t('手机') ||
      RelayService.logDeviceLabel('tablet') !== t('平板')) {
      errors.push('接力日志设备标签翻译错误');
    }
    if (RelayService.logResultLabel(RelayLogResult.TRIMMED) !== t('超限(跨设备同步)') ||
      RelayService.logResultLabel(RelayLogResult.RESTORED) !== t('恢复成功') ||
      RelayService.logResultLabel(RelayLogResult.ID_ONLY) !== t('仅恢复ID')) {
      errors.push('接力日志结果标签翻译错误');
    }
    const defaults = new DeviceProfile();
    if (defaults.foldForm !== t('直板设备') || defaults.reason !== t('正在识别…')) {
      errors.push('DeviceProfile 默认文案未按当前语言初始化');
    }
  } finally {
    AppStorage.setOrCreate('flownote_lang', prevLang);
  }
  return joinErrors(errors);
}

// ============ 用例 11：距创建时长格式化（精确到分钟） ============
async function testElapsedFormat(): Promise<string> {
  const errors: string[] = [];
  const prevLang: string = AppStorage.get<string>('flownote_lang') ?? LANG_ZH;
  try {
    AppStorage.setOrCreate('flownote_lang', LANG_ZH);
    if (formatElapsedMinutes(0) !== '0分钟') {
      errors.push('0 分钟格式错误：' + formatElapsedMinutes(0));
    }
    if (formatElapsedMinutes(-1000) !== '0分钟') {
      errors.push('负时长应归零');
    }
    if (formatElapsedMinutes(59 * 60000 + 59999) !== '59分钟') {
      errors.push('不足 1 小时应按分钟显示：' + formatElapsedMinutes(59 * 60000 + 59999));
    }
    if (formatElapsedMinutes(60 * 60000) !== '1小时0分钟') {
      errors.push('整 1 小时格式错误：' + formatElapsedMinutes(60 * 60000));
    }
    if (formatElapsedMinutes(2 * 3600000 + 3 * 60000) !== '2小时3分钟') {
      errors.push('小时+分钟格式错误');
    }
    if (formatElapsedMinutes(23 * 3600000 + 59 * 60000) !== '23小时59分钟') {
      errors.push('不足 1 天格式错误');
    }
    if (formatElapsedMinutes(24 * 3600000 + 60000) !== '1天0小时1分钟') {
      errors.push('跨天格式错误：' + formatElapsedMinutes(24 * 3600000 + 60000));
    }
    if (formatElapsedMinutes(25 * 3600000 + 3 * 60000) !== '1天1小时3分钟') {
      errors.push('跨天带小时分钟格式错误');
    }
    AppStorage.setOrCreate('flownote_lang', LANG_EN);
    if (formatElapsedMinutes(90 * 60000) !== '1 h 30 min') {
      errors.push('英文小时分钟格式错误：' + formatElapsedMinutes(90 * 60000));
    }
    if (formatElapsedMinutes(24 * 3600000 + 5 * 60000) !== '1 d 0 h 5 min') {
      errors.push('英文跨天格式错误：' + formatElapsedMinutes(24 * 3600000 + 5 * 60000));
    }
    if (formatElapsedMinutes(30 * 60000) !== '30 min') {
      errors.push('英文分钟格式错误：' + formatElapsedMinutes(30 * 60000));
    }
  } finally {
    AppStorage.setOrCreate('flownote_lang', prevLang);
  }
  return joinErrors(errors);
}

// ============ 用例 12：中英文 Prompt 与画像紧凑上下文 ============
async function testEnglishPrompts(): Promise<string> {
  const errors: string[] = [];
  const profile: LearnerProfile = makePromptProfile();
  const prevLang: string = AppStorage.get<string>('flownote_lang') ?? LANG_ZH;
  try {
    AppStorage.setOrCreate('flownote_lang', LANG_EN);
    const planEn = PromptBuilder.plan('How should I study?', profile);
    const planSystemEn: string = planEn.messages[0].content;
    if (planSystemEn.indexOf('Respond in English') < 0 || planSystemEn.indexOf('用中文') >= 0) {
      errors.push('英文模式下规划提示词未切换为英文');
    }
    if (planSystemEn.indexOf('In Class') < 0 || planSystemEn.indexOf('After Class') < 0) {
      errors.push('英文规划提示词缺少课堂内/课下区分');
    }
    const doubtEn = PromptBuilder.doubt('Attention is all you need.', profile);
    if (doubtEn.messages[0].content.indexOf('Strictly output a JSON object') < 0 ||
      doubtEn.messages[1].content.indexOf('NOTE_START') < 0) {
      errors.push('英文模式下疑点提示词未切换为英文');
    }
    const organizeEn = PromptBuilder.organize('id=1 | title: test', '', profile);
    if (organizeEn.messages[0].content.indexOf('in English') < 0 ||
      organizeEn.messages[0].content.indexOf('MATERIAL_START') < 0 ||
      organizeEn.messages[1].content.indexOf('output JSON only') < 0) {
      errors.push('英文模式下资料整理提示词未切换为英文');
    }
    const goalEn = PromptBuilder.goalPlan('Weekly plan', profile);
    if (goalEn.messages[0].content.indexOf('periodic learning goal') < 0 ||
      goalEn.messages[1].content.indexOf('Goal: Weekly plan') < 0) {
      errors.push('英文模式下目标计划提示词未切换为英文');
    }
    const compactEn: string = ProfileEngine.compact(profile);
    if (compactEn.indexOf('[Learner Profile') < 0 || compactEn.indexOf('学习者画像') >= 0) {
      errors.push('英文模式下画像紧凑上下文未切换为英文');
    }

    AppStorage.setOrCreate('flownote_lang', LANG_ZH);
    const planZh = PromptBuilder.plan('我该怎么复习？', profile);
    if (planZh.messages[0].content.indexOf('用中文') < 0) {
      errors.push('中文模式下规划提示词被错误替换');
    }
    const doubtZh = PromptBuilder.doubt('二叉树是指每个节点最多有两个子节点的树结构。', profile);
    if (doubtZh.messages[0].content.indexOf('严格输出 JSON') < 0) {
      errors.push('中文模式下疑点提示词被错误替换');
    }
    const organizeZh = PromptBuilder.organize('id=1 | 标题：测试', '', profile);
    if (organizeZh.messages[0].content.indexOf('分类名用中文') < 0) {
      errors.push('中文模式下资料整理提示词被错误替换');
    }
    const goalZh = PromptBuilder.goalPlan('每周复习', profile);
    if (goalZh.messages[0].content.indexOf('定期学习目标') < 0) {
      errors.push('中文模式下目标计划提示词被错误替换');
    }
    if (ProfileEngine.compact(profile).indexOf('【学习者画像') < 0) {
      errors.push('中文模式下画像紧凑上下文被错误替换');
    }
  } finally {
    AppStorage.setOrCreate('flownote_lang', prevLang);
  }
  return joinErrors(errors);
}

// ============ 用例 13：英文笔记规则（出题 / 疑点 / 分词） ============
async function testEnglishRules(): Promise<string> {
  const errors: string[] = [];
  const prevLang: string = AppStorage.get<string>('flownote_lang') ?? LANG_ZH;
  try {
    AppStorage.setOrCreate('flownote_lang', LANG_EN);
    const defined = new NoteItem('en-1',
      'A binary tree is defined as a tree structure where each node has at most two children.',
      NoteSource.OCR, 'board #1', 0, 0.95);
    defined.tags = 'binary tree';
    defined.verify = VerifyState.CONFIRMED;
    const cards: ReviewCard[] = AIService.generateReviewCards([defined]);
    if (cards.length !== 1 || cards[0].question.toLowerCase().indexOf('binary tree') < 0 ||
      cards[0].question.toLowerCase().indexOf('explain') < 0) {
      errors.push('英文定义句复习卡出题错误：' + (cards.length > 0 ? cards[0].question : '无卡片'));
    }
    const fallbackNote = new NoteItem('en-2',
      'Photosynthesis refers to the process by which plants convert light into chemical energy. It occurs in chloroplasts.',
      NoteSource.AUDIO, 'audio', 0, 0.95);
    fallbackNote.verify = VerifyState.CONFIRMED;
    const fallbackCards: ReviewCard[] = AIService.generateReviewCards([fallbackNote]);
    if (fallbackCards.length !== 1 ||
      fallbackCards[0].question.toLowerCase().indexOf('photosynthesis') < 0 ||
      fallbackCards[0].question.toLowerCase().indexOf('briefly describe') < 0) {
      errors.push('英文无术语复述题错误：' + (fallbackCards.length > 0 ? fallbackCards[0].question : '无卡片'));
    }

    const tokenResult = await NlpService.tokens('The quick brown fox and the lazy dog');
    if (tokenResult.tokens.indexOf('quick') < 0 || tokenResult.tokens.indexOf('fox') < 0 ||
      tokenResult.tokens.indexOf('the') >= 0 || tokenResult.tokens.indexOf('and') >= 0) {
      errors.push('英文停用词过滤异常：' + tokenResult.tokens.join(','));
    }

    const config = LLMConfigService.defaultConfig();
    const enNote = new NoteItem('en-3',
      'Gradient descent is simple, but I think the learning rate might be too large? Not sure.',
      NoteSource.OCR, 'board #2', 0, 0.9);
    const doubt = await DoubtDiscoveryService.discover(enNote, [], config);
    if (!doubt.ok || doubt.items.length === 0) {
      errors.push('英文笔记端侧疑点发现未命中：' + doubt.error);
    } else {
      const reason: string = doubt.items[0].reason;
      if (enNote.text.indexOf(doubt.items[0].quote) < 0) {
        errors.push('英文疑点 quote 不是原文子串');
      }
      if (reason.indexOf('Question word') < 0 && reason.indexOf('Contrast') < 0 &&
        reason.indexOf('Uncertain') < 0) {
        errors.push('英文疑点原因未使用英文规则文案：' + reason);
      }
    }
  } finally {
    AppStorage.setOrCreate('flownote_lang', prevLang);
  }
  return joinErrors(errors);
}

// ============ 用例 14：存储未初始化时的失败如实返回 ============
async function testStorageFailureHonesty(): Promise<string> {
  const errors: string[] = [];
  if (StorageService.encodeSessions([]) !== '[]') {
    errors.push('空会话编码应为 []');
  }
  if (StorageService.decodeSessions('[]').length !== 0 ||
    StorageService.decodeSessions('{}').length !== 0) {
    errors.push('空会话或非数组 JSON 应解码为空数组');
  }
  // 模拟存储不可写：写入失败必须如实返回 false，不能假装成功；
  // 使用 StorageService 的模拟开关，避免在运行中的应用里真实清空数据或删除密钥
  StorageService.setSimulateWriteFailure(true);
  try {
    const putOk: boolean = await StorageService.putStringChecked('__flownote_test_key__', '1');
    if (putOk) {
      errors.push('存储不可写时 putStringChecked 不应返回成功');
    }
    const saveOk: boolean = await StorageService.saveSessionsChecked([]);
    if (saveOk) {
      errors.push('存储不可写时 saveSessionsChecked 不应返回成功');
    }
    // 第 6 项回归：写入失败时 clearLearningData 不应误报成功
    const clearedOk: boolean = await DataResetService.clearLearningData();
    if (clearedOk) {
      errors.push('存储不可写时 clearLearningData 不应返回成功');
    }
    // 第 7 项回归：关键业务写操作在未落盘时必须如实返回 false
    const testNote = new NoteItem('t-fail', '写入失败测试', NoteSource.AUDIO, '录音', 0, 0.9);
    if (await ConfirmedNoteStore.put(testNote, 's', '课程', 'in_class', 0)) {
      errors.push('ConfirmedNoteStore.put 写入失败时不应返回成功');
    }
    if (await ConfirmedNoteStore.remove('t-fail')) {
      errors.push('ConfirmedNoteStore.remove 写入失败时不应返回成功');
    }
    if (await MaterialStore.remove('t-fail') || await MaterialStore.clear() ||
      await MaterialStore.applyCategories([])) {
      errors.push('MaterialStore 写入失败时不应返回成功');
    }
    if (await GoalStore.removeGoal('missing-goal') || await GoalStore.clearPlans()) {
      errors.push('GoalStore 写入失败时不应返回成功');
    }
    const emptySchedules: Record<string, ReviewSchedule> = {};
    if (await ReviewScheduler.saveAll(emptySchedules) || await ReviewScheduler.clear()) {
      errors.push('ReviewScheduler 写入失败时不应返回成功');
    }
    if (await LearnerProfileStore.recordFeedback('vark', true) ||
      await LearnerProfileStore.saveOverrideWithVersion('visual') ||
      await LearnerProfileStore.reset()) {
      errors.push('LearnerProfileStore 写入失败时不应返回成功');
    }
    if (await I18nService.save(LANG_ZH)) {
      errors.push('I18nService.save 写入失败时不应返回成功');
    }
    if (await LLMConfigService.clear() || await WebSearchService.clear()) {
      errors.push('配置清除写入失败时不应返回成功');
    }
    if (await RelayService.savePackage(new RelayPackage())) {
      errors.push('RelayService.savePackage 写入失败时不应返回成功');
    }
  } finally {
    StorageService.setSimulateWriteFailure(false);
  }
  return joinErrors(errors);
}

// ============ 用例 15：复习间隔重复排程纯算法 ============
async function testReviewSchedulerAlgo(): Promise<string> {
  const errors: string[] = [];
  const DAY_MS: number = 24 * 60 * 60 * 1000;
  const HOUR_MS: number = 60 * 60 * 1000;
  const now: number = 1000000;
  const empty: ReviewSchedule = ReviewScheduler.emptySchedule('card-1');
  if (empty.repetitions !== 0 || empty.intervalDays !== 0 || empty.lapses !== 0 ||
    empty.ease !== 2.5 || !ReviewScheduler.isDue(empty.dueAt, now)) {
    errors.push('空排程初始值或到期判断错误');
  }
  if (!ReviewScheduler.isDue(now - 1, now) || ReviewScheduler.isDue(now + 1, now)) {
    errors.push('isDue 边界判断错误');
  }
  const first: ReviewSchedule = ReviewScheduler.grade('card-1', null, 4, now);
  if (first.repetitions !== 1 || first.intervalDays !== 1 ||
    Math.abs(first.ease - 2.6) > 0.0001 || first.dueAt !== now + DAY_MS || first.lapses !== 0) {
    errors.push('首次已掌握排程错误');
  }
  const second: ReviewSchedule = ReviewScheduler.grade('card-1', first, 4, now);
  if (second.repetitions !== 2 || second.intervalDays !== 3 ||
    Math.abs(second.ease - 2.7) > 0.0001 || second.dueAt !== now + 3 * DAY_MS) {
    errors.push('第二次已掌握排程错误');
  }
  const third: ReviewSchedule = ReviewScheduler.grade('card-1', second, 4, now);
  if (third.repetitions !== 3 || third.intervalDays !== 8 ||
    Math.abs(third.ease - 2.8) > 0.0001 || third.dueAt !== now + 8 * DAY_MS) {
    errors.push('第三次已掌握排程错误');
  }
  const lapse: ReviewSchedule = ReviewScheduler.grade('card-1', third, 2, now);
  if (lapse.repetitions !== 0 || lapse.intervalDays !== 0 || lapse.lapses !== 1 ||
    Math.abs(lapse.ease - 2.6) > 0.0001 || lapse.dueAt !== now + HOUR_MS) {
    errors.push('需巩固排程错误');
  }
  const low: ReviewSchedule = ReviewScheduler.emptySchedule('card-2');
  low.ease = 1.4;
  const floored: ReviewSchedule = ReviewScheduler.grade('card-2', low, 2, now);
  if (Math.abs(floored.ease - 1.3) > 0.0001) {
    errors.push('难度因子下限保护错误');
  }
  return joinErrors(errors);
}

function cases(): TestCase[] {
  return [
    { name: '测试数据夹具完整生成', run: testFixture },
    { name: '笔记状态与修正留痕', run: testNoteState },
    { name: '存储序列化往返与脏数据兜底', run: testSerialization },
    { name: '接力校验和与字节数', run: testChecksumAndBytes },
    { name: '接力包构建、超限裁剪与校验', run: testRelayPackage },
    { name: '接力合并去重与本地修改保护', run: testMergeSessions },
    { name: '复习卡与错题卡生成', run: testReviewCards },
    { name: '设备识别与画像权重纯函数', run: testDeviceAndWeights },
    { name: '端侧技能参数校验与统计技能', run: testEdgeSkills },
    { name: '国际化词典完整性与动态键', run: testI18nAndDynamicKeys },
    { name: '距创建时长格式化（精确到分钟）', run: testElapsedFormat },
    { name: '中英文 Prompt 与画像紧凑上下文', run: testEnglishPrompts },
    { name: '英文笔记规则（出题/疑点/分词）', run: testEnglishRules },
    { name: '存储未初始化失败如实返回', run: testStorageFailureHonesty },
    { name: '复习间隔重复排程纯算法', run: testReviewSchedulerAlgo }
  ];
}

export class TestSuite {

  static caseCount(): number {
    return cases().length;
  }

  static caseNames(): string[] {
    const names: string[] = [];
    for (const c of cases()) {
      names.push(c.name);
    }
    return names;
  }

  // 运行单个用例；返回空字符串表示通过，否则为失败原因
  static async runCase(name: string): Promise<string> {
    const list: TestCase[] = cases();
    for (const c of list) {
      if (c.name === name) {
        try {
          return await c.run();
        } catch (error) {
          const err = error as Error;
          return '异常：' + (err !== null && err !== undefined && err.message !== undefined
            ? err.message : String(error));
        }
      }
    }
    return '未找到测试用例：' + name;
  }

  // 按顺序运行全部测试；单个用例异常会被捕获并记为失败，不影响其余用例
  static async runAll(): Promise<TestRunSummary> {
    const list: TestCase[] = cases();
    const results: TestCaseResult[] = [];
    let passed: number = 0;
    for (const c of list) {
      const message: string = await TestSuite.runCase(c.name);
      const ok: boolean = message.length === 0;
      if (ok) {
        passed++;
      }
      results.push({ name: c.name, passed: ok, message: ok ? '通过' : message });
    }
    return {
      total: list.length,
      passed: passed,
      failed: list.length - passed,
      results: results
    };
  }
}
