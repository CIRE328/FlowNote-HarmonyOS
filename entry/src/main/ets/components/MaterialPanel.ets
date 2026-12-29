// MaterialPanel.ets
// 需求 2：资料整理界面 —— 上传/录入资料、按画像「整理」按钮、分类结果允许用户修改。
// 需求 6：外文资料的中文摘要与术语对照展示（云端生成，明确标注）。
//
// 【数据诚实】
//   - 联网状态以本机检索结果为准，未检索到结果时如实显示「未联网」（检索端点在「设置 → 在线大模型」下方配置）；
//   - 云端不可用时显示「端侧关键词聚簇/抽取式摘要」，不假装是云端 AI 分类；
//   - 分类结果须用户点「保存到资料库」才生效，模型输出不自动覆盖用户数据。

import { t } from '../model/I18nService';
import { StudySession, StudyScene, SceneUtil } from '../model/DataModels';
import { Theme } from './Theme';
import {
  MaterialItem, MaterialCategory, OrganizeResult, MaterialStore,
  MaterialLang, MaterialOrigin, emptyOrganizeResult
} from '../model/MaterialStore';
import { MaterialOrganizeService } from '../model/MaterialOrganizeService';
import { ProfileSnapshotStore } from '../model/ProfileSnapshotStore';
import { LLMConfigService, LLMConfig } from '../model/LLMConfigService';
import { CloudLLMService } from '../model/CloudLLMService';
import { DeviceService } from '../model/DeviceService';
import { DocumentParseService } from '../model/DocumentParseService';
import { fileIo } from '@kit.CoreFileKit';

import { showToast, hostAbilityContext } from './SafeUi';

const ORGANIZE_CANCEL_KEY: string = 'material_organize';

@Component
export struct MaterialPanel {
  @StorageProp('flownote_lang') language: string = 'zh-CN';
  @StorageLink('flownote_sessions') sessions: StudySession[] = [];
  @StorageLink('flownote_active_id') activeId: string = '';
  // 设置页执行清除后自增，触发资料库与检索配置重新读取
  @StorageLink('flownote_data_rev') @Watch('onDataReset') dataRev: number = 0;
  // 每次切换到资料页时由首页自增，重新读取最新资料
  @StorageLink('flownote_library_enter_rev') @Watch('onLibraryEnter') libraryEnterRev: number = 0;

  @State libItems: MaterialItem[] = [];
  @State libResult: OrganizeResult = emptyOrganizeResult();
  @State libBusy: boolean = false;
  @State libShowAdd: boolean = false;
  @State libTitle: string = '';
  @State libContent: string = '';
  @State libCourse: string = '';
  @State libLang: string = MaterialLang.ZH;
  @State libScene: string = StudyScene.IN_CLASS;
  @State libEditId: string = '';
  @State libEditCategory: string = '';
  @State libImportBusy: boolean = false;
  // 编辑资料面板：修改标题 / 正文 / 课程
  @State showMatEdit: boolean = false;
  @State editMatId: string = '';
  @State editMatTitle: string = '';
  @State editMatContent: string = '';
  @State editMatCourse: string = '';
  // 整理请求序号：仅最新一次发起的结果允许写回界面
  private libRunSeq: number = 0;
  private idSeq: number = 0;
  // 分类卡片稳定 key（与 libResult.categories 对齐），删除空分类后不复用错位
  private categoryKeys: string[] = [];
  private categoryKeySeq: number = 0;
  @State failedImageIds: string[] = [];

  private nextCategoryKey(): string {
    this.categoryKeySeq++;
    return 'cat_' + this.categoryKeySeq.toString();
  }

  private resetCategoryKeys(categories: MaterialCategory[]): void {
    const keys: string[] = [];
    for (let i = 0; i < categories.length; i++) {
      keys.push(this.nextCategoryKey());
    }
    this.categoryKeys = keys;
  }

  private categoryKeyAt(index: number): string {
    if (index < this.categoryKeys.length) {
      return this.categoryKeys[index];
    }
    return 'cat_orphan_' + index.toString();
  }

  private isImageFailed(id: string): boolean {
    return this.failedImageIds.indexOf(id) >= 0;
  }

  private markImageFailed(id: string): void {
    if (this.failedImageIds.indexOf(id) < 0) {
      this.failedImageIds = [...this.failedImageIds, id];
    }
  }

  private nextMaterialId(): string {
    this.idSeq++;
    return 'mat-' + Date.now().toString() + '-' + this.idSeq.toString();
  }

  aboutToAppear(): void {
    this.loadItems();
  }

  // 离开页面（切换 Tab）时中断仍在进行的整理请求
  aboutToDisappear(): void {
    if (this.libBusy) {
      this.libRunSeq++;
      CloudLLMService.cancel(ORGANIZE_CANCEL_KEY);
      this.libBusy = false;
    }
  }

  // 设置页清除数据后，重新读取资料库
  onDataReset(): void {
    this.loadItems();
  }

  // 切换到资料页时重新读取资料库，确保新入库笔记立即可见
  onLibraryEnter(): void {
    this.libEditId = '';
    this.libEditCategory = '';
    this.loadItems();
  }

  private async loadItems(): Promise<void> {
    this.libItems = await MaterialStore.all();
  }

  private currentCourse(): string {
    for (const s of this.sessions) {
      if (s.id === this.activeId) {
        return s.course;
      }
    }
    return this.sessions.length > 0 ? this.sessions[0].course : '';
  }

  @State adding: boolean = false;

  // 新增资料（粘贴文本 / 由采集端侧 OCR 得到的文本）
  private async addItem(): Promise<void> {
    if (this.adding) {
      return;
    }
    if (this.libTitle.trim().length === 0 || this.libContent.trim().length === 0) {
      showToast(this.getUIContext(), { message: t("请填写标题与内容"), duration: 1800 });
      return;
    }
    this.adding = true;
    try {
      const item: MaterialItem = {
        id: this.nextMaterialId(),
        title: this.libTitle.trim(),
        content: this.libContent.trim(),
        course: this.libCourse.trim().length > 0 ? this.libCourse.trim() : this.currentCourse(),
        scene: this.libScene,
        lang: this.libLang,
        origin: MaterialOrigin.PASTE,
        category: '',
        summary: '',
        mediaUri: '',
        createdAt: Date.now()
      };
      const added: boolean = await MaterialStore.add(item);
      if (!added) {
        showToast(this.getUIContext(), { message: t("资料保存失败，请重试"), duration: 1800 });
        return;
      }
      // 需求 1：资料也是画像数据源，刷新本地快照
      await ProfileSnapshotStore.refresh(this.sessions);
      this.libTitle = '';
      this.libContent = '';
      this.libCourse = '';
      this.libShowAdd = false;
      await this.loadItems();
      showToast(this.getUIContext(), { message: t("资料已保存到本机，画像已更新"), duration: 1800 });
    } finally {
      this.adding = false;
    }
  }

  // 从文件导入资料：PDF / Word / PPT 走端侧解析，TXT / MD 直接读取，解析出的文本落入资料库
  private async importFileToLibrary(): Promise<void> {
    if (this.libImportBusy) {
      return;
    }
    const context = hostAbilityContext(this.getUIContext());
    if (context === null) {
      showToast(this.getUIContext(), { message: t("页面上下文不可用，请重试"), duration: 2200 });
      return;
    }
    const picked = await DeviceService.pickDocument(context, [
      'PDF|.pdf', 'Word|.docx', 'PPT|.pptx', t("文本|.txt,.md")
    ]);
    if (!picked.success) {
      showToast(this.getUIContext(), { message: picked.message, duration: 2200 });
      return;
    }
    const suffix: string = DeviceService.fileSuffix(picked.fileName);
    if (suffix !== 'pdf' && suffix !== 'docx' && suffix !== 'pptx' && suffix !== 'txt' && suffix !== 'md') {
      showToast(this.getUIContext(), { message: t("仅支持 PDF / Word / PPT / TXT / MD 文件"), duration: 2200 });
      return;
    }
    this.libImportBusy = true;
    let sandboxPath: string = '';
    try {
      sandboxPath = DeviceService.copyUriToSandbox(context, picked.uri, '.' + suffix);
    } catch (error) {
      this.libImportBusy = false;
      showToast(this.getUIContext(), { message: t("读取文件失败"), duration: 2200 });
      return;
    }
    let text: string = '';
    let kindMsg: string = t("文本导入成功");
    try {
      if (suffix === 'txt' || suffix === 'md') {
        const stat: fileIo.Stat = await fileIo.stat(sandboxPath);
        if (stat.size > 2 * 1024 * 1024) {
          this.libImportBusy = false;
          DeviceService.removeSandboxFile(sandboxPath);
          showToast(this.getUIContext(), { message: t("文本文件超过 2MB，暂不支持导入"), duration: 2400 });
          return;
        }
        text = await fileIo.readText(sandboxPath);
        kindMsg = t("文本导入成功");
      } else {
        const parsed = await DocumentParseService.parse(sandboxPath, suffix);
        if (!parsed.success || parsed.text.trim().length === 0) {
          this.libImportBusy = false;
          DeviceService.removeSandboxFile(sandboxPath);
          if (suffix === 'pdf') {
            this.getUIContext().showAlertDialog({
              title: t("PDF 识别失败"),
              message: parsed.message,
              autoCancel: true,
              alignment: DialogAlignment.Center,
              confirm: {
                value: t("知道了"),
                action: () => {}
              }
            });
          } else {
            showToast(this.getUIContext(), { message: parsed.message, duration: 2600 });
          }
          return;
        }
        text = parsed.text.trim();
        kindMsg = parsed.message;
      }
    } catch (error) {
      this.libImportBusy = false;
      DeviceService.removeSandboxFile(sandboxPath);
      showToast(this.getUIContext(), { message: t("解析文件失败"), duration: 2200 });
      return;
    }
    this.libImportBusy = false;
    // 资料库只保存解析后的文本，导入临时文件用完即删
    DeviceService.removeSandboxFile(sandboxPath);
    if (text.trim().length === 0) {
      showToast(this.getUIContext(), { message: t("未从文件中解析到文字内容"), duration: 2400 });
      return;
    }
    if (text.length > 6000) {
      text = text.substring(0, 6000) + t("\n…（内容过长已截断，完整内容见原始文件）");
    }
    const dot: number = picked.fileName.lastIndexOf('.');
    const title: string = dot > 0 ? picked.fileName.substring(0, dot) : picked.fileName;
    const item: MaterialItem = {
      id: this.nextMaterialId(),
      title: title.length > 0 ? title : t("导入资料"),
      content: text.trim(),
      course: this.libCourse.trim().length > 0 ? this.libCourse.trim() : this.currentCourse(),
      scene: this.libScene,
      lang: this.detectLang(text),
      origin: MaterialOrigin.IMPORT,
      category: '',
      summary: '',
      mediaUri: '',
      createdAt: Date.now()
    };
    const added: boolean = await MaterialStore.add(item);
    if (!added) {
      showToast(this.getUIContext(), { message: t("资料保存失败，请重试"), duration: 2400 });
      return;
    }
    await ProfileSnapshotStore.refresh(this.sessions);
    await this.loadItems();
    this.libCourse = '';
    this.libShowAdd = false;
    showToast(this.getUIContext(), { message: kindMsg + t("，已解析并保存到资料库"), duration: 2400 });
  }

  // 简单语种判定：拉丁字母占比明显高于汉字时视为外文资料
  private detectLang(text: string): string {
    let cjk: number = 0;
    let latin: number = 0;
    const n: number = Math.min(text.length, 600);
    for (let i = 0; i < n; i++) {
      const c: number = text.charCodeAt(i);
      if (c >= 0x4E00 && c <= 0x9FFF) {
        cjk++;
      } else if ((c >= 65 && c <= 90) || (c >= 97 && c <= 122)) {
        latin++;
      }
    }
    if (latin > 20 && cjk < latin * 0.3) {
      return MaterialLang.EN;
    }
    return MaterialLang.ZH;
  }

  // 【需求 2 主按钮】按画像整理；整理中再次点击 = 取消当前请求
  private async organize(): Promise<void> {
    if (this.libBusy) {
      this.cancelOrganize();
      return;
    }
    CloudLLMService.resetCancel(ORGANIZE_CANCEL_KEY);
    const seq: number = this.libRunSeq + 1;
    this.libRunSeq = seq;
    this.libBusy = true;
    showToast(this.getUIContext(), { message: t("正在一键分类资料…"), duration: 1500 });
    try {
      const config: LLMConfig = await LLMConfigService.load();
      if (seq !== this.libRunSeq) {
        return;
      }
      const result: OrganizeResult = await MaterialOrganizeService.organize(
        this.libItems, this.sessions, config, ORGANIZE_CANCEL_KEY
      );
      if (seq !== this.libRunSeq) {
        return;
      }
      this.libResult = result;
      this.resetCategoryKeys(result.categories);
    } catch (error) {
      if (seq !== this.libRunSeq) {
        return;
      }
      const failed: OrganizeResult = emptyOrganizeResult();
      failed.error = t("整理失败，请重试");
      this.libResult = failed;
      this.resetCategoryKeys(failed.categories);
    } finally {
      if (seq === this.libRunSeq) {
        this.libBusy = false;
      }
    }
  }

  // 取消正在进行的整理：销毁底层请求，旧结果不再写回
  private cancelOrganize(): void {
    this.libRunSeq++;
    CloudLLMService.cancel(ORGANIZE_CANCEL_KEY);
    this.libBusy = false;
    showToast(this.getUIContext(), { message: t("已取消分类"), duration: 1500 });
  }

  // 用户修改分类名（需求 2「允许用户修改」）
  private renameCategory(index: number, name: string): void {
    // 输入框展示的是翻译后的默认分类名；改回规范名，避免把英文展示名写进数据
    let canonical: string = name;
    if (name === t('未分类')) {
      canonical = '未分类';
    } else if (name === t('其他资料')) {
      canonical = '其他资料';
    }
    const next: MaterialCategory[] = [];
    for (let i = 0; i < this.libResult.categories.length; i++) {
      const c: MaterialCategory = this.libResult.categories[i];
      if (i === index) {
        next.push({ name: canonical, itemIds: c.itemIds, reason: c.reason });
      } else {
        next.push(c);
      }
    }
    const updated: OrganizeResult = {
      ok: this.libResult.ok,
      categories: next,
      webUsed: this.libResult.webUsed,
      webSources: this.libResult.webSources,
      foreignNotes: this.libResult.foreignNotes,
      summaries: this.libResult.summaries,
      duplicateHints: this.libResult.duplicateHints,
      source: this.libResult.source,
      degraded: this.libResult.degraded,
      citation: this.libResult.citation,
      usedDimensions: this.libResult.usedDimensions,
      error: this.libResult.error
    };
    this.libResult = updated;
  }

  // 分类名展示：默认「未分类」桶在数据中保持中文规范名，仅展示时按当前语言翻译
  private categoryDisplay(name: string): string {
    if (name === '未分类') {
      return t('未分类');
    }
    if (name === '其他资料') {
      return t('其他资料');
    }
    return name;
  }

  // 把某条资料从分类移到「未分类」
  private removeFromCategory(catIndex: number, itemId: string): void {
    const next: MaterialCategory[] = [];
    const nextKeys: string[] = [];
    let rest: string[] = [];
    for (let i = 0; i < this.libResult.categories.length; i++) {
      const c: MaterialCategory = this.libResult.categories[i];
      if (i === catIndex) {
        const ids: string[] = [];
        for (const id of c.itemIds) {
          if (id === itemId) {
            rest.push(id);
          } else {
            ids.push(id);
          }
        }
        if (ids.length > 0) {
          next.push({ name: c.name, itemIds: ids, reason: c.reason });
          nextKeys.push(this.categoryKeyAt(i));
        }
      } else {
        next.push(c);
        nextKeys.push(this.categoryKeyAt(i));
      }
    }
    // 找现有「未分类」桶合并
    let merged: boolean = false;
    for (let i = 0; i < next.length; i++) {
      if (next[i].name === '未分类') {
        const ids: string[] = [];
        for (const id of next[i].itemIds) {
          ids.push(id);
        }
        for (const id of rest) {
          ids.push(id);
        }
        next[i] = { name: '未分类', itemIds: ids, reason: next[i].reason };
        merged = true;
        break;
      }
    }
    if (!merged && rest.length > 0) {
      next.push({ name: '未分类', itemIds: rest, reason: '用户手动移出分类' });
      nextKeys.push(this.nextCategoryKey());
    }
    this.categoryKeys = nextKeys;
    const updated: OrganizeResult = {
      ok: this.libResult.ok,
      categories: next,
      webUsed: this.libResult.webUsed,
      webSources: this.libResult.webSources,
      foreignNotes: this.libResult.foreignNotes,
      summaries: this.libResult.summaries,
      duplicateHints: this.libResult.duplicateHints,
      source: this.libResult.source,
      degraded: this.libResult.degraded,
      citation: this.libResult.citation,
      usedDimensions: this.libResult.usedDimensions,
      error: this.libResult.error
    };
    this.libResult = updated;
  }

  // 保存用户确认后的分类结果到资料库，并刷新画像
  private async applyCategories(): Promise<void> {
    if (this.libResult.categories.length === 0) {
      showToast(this.getUIContext(), { message: t("暂无分类结果"), duration: 1800 });
      return;
    }
    const saved: boolean = await MaterialStore.applyCategories(this.libResult.categories);
    if (!saved) {
      showToast(this.getUIContext(), { message: t("资料保存失败，请重试"), duration: 2000 });
      return;
    }
    await ProfileSnapshotStore.refresh(this.sessions);
    await this.loadItems();
    showToast(this.getUIContext(), { message: t("分类已保存到资料库，画像已更新"), duration: 2000 });
  }

  // 用户直接修改某条资料的分类
  private async saveItemCategory(): Promise<void> {
    let updatedOk: boolean = false;
    for (const m of this.libItems) {
      if (m.id === this.libEditId) {
        const updated: MaterialItem = {
          id: m.id, title: m.title, content: m.content, course: m.course,
          scene: m.scene, lang: m.lang, origin: m.origin,
          category: this.libEditCategory.trim(), summary: m.summary,
          mediaUri: m.mediaUri,
          createdAt: m.createdAt
        };
        updatedOk = await MaterialStore.update(updated);
        break;
      }
    }
    if (!updatedOk) {
      showToast(this.getUIContext(), { message: t("资料保存失败，请重试"), duration: 1800 });
      return;
    }
    this.libEditId = '';
    this.libEditCategory = '';
    await ProfileSnapshotStore.refresh(this.sessions);
    await this.loadItems();
    showToast(this.getUIContext(), { message: t("资料分类已修改"), duration: 1800 });
  }

  // ===== 编辑 / 删除资料 =====
  private openEditMaterial(item: MaterialItem): void {
    this.editMatId = item.id;
    this.editMatTitle = item.title;
    this.editMatContent = item.content;
    this.editMatCourse = item.course;
    this.showMatEdit = true;
  }

  private async saveMaterialEdit(): Promise<void> {
    const title: string = this.editMatTitle.trim();
    const content: string = this.editMatContent.trim();
    if (title.length === 0 || content.length === 0) {
      showToast(this.getUIContext(), { message: t("标题与内容不能为空"), duration: 1800 });
      return;
    }
    let updatedOk: boolean = false;
    for (const m of this.libItems) {
      if (m.id === this.editMatId) {
        const updated: MaterialItem = {
          id: m.id, title: title, content: content, course: this.editMatCourse.trim(),
          scene: m.scene, lang: m.lang, origin: m.origin, category: m.category,
          summary: m.summary, mediaUri: m.mediaUri, createdAt: m.createdAt
        };
        updatedOk = await MaterialStore.update(updated);
        break;
      }
    }
    if (!updatedOk) {
      showToast(this.getUIContext(), { message: t("资料保存失败，请重试"), duration: 1800 });
      return;
    }
    this.showMatEdit = false;
    await ProfileSnapshotStore.refresh(this.sessions);
    await this.loadItems();
    showToast(this.getUIContext(), { message: t("资料已更新"), duration: 1800 });
  }

  private confirmRemoveMaterial(item: MaterialItem): void {
    this.getUIContext().showAlertDialog({
      title: t("删除资料"),
      message: t("将删除资料「") + item.title + t("」，删除后不可恢复。确定删除吗？"),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: t("取消"),
        action: () => {}
      },
      secondaryButton: {
        value: t("删除"),
        fontColor: Theme.DANGER,
        action: () => { this.removeMaterial(item); }
      }
    });
  }

  // 删除的媒体路径是否仍被笔记或其他资料引用（资料镜像与笔记共享图片时不能误删文件）
  private async isMediaReferenced(uri: string): Promise<boolean> {
    for (const s of this.sessions) {
      for (const n of s.notes) {
        if (n.mediaUri === uri) {
          return true;
        }
      }
    }
    const mats: MaterialItem[] = await MaterialStore.all();
    for (const m of mats) {
      if (m.mediaUri === uri) {
        return true;
      }
    }
    return false;
  }

  private async removeMaterial(item: MaterialItem): Promise<void> {
    const removed: boolean = await MaterialStore.remove(item.id);
    if (!removed) {
      showToast(this.getUIContext(), { message: t("资料删除失败，请重试"), duration: 1800 });
      return;
    }
    if (this.libResult.source.length > 0) {
      this.dropIdFromResult(item.id);
    }
    if (item.mediaUri.length > 0) {
      const stillUsed: boolean = await this.isMediaReferenced(item.mediaUri);
      if (!stillUsed) {
        const context = hostAbilityContext(this.getUIContext());
        if (context !== null) {
          DeviceService.removeSandboxMedia(item.mediaUri, context.filesDir);
        } else {
          console.warn('[FlowNote] host context unavailable, skip media cleanup');
        }
      }
    }
    await ProfileSnapshotStore.refresh(this.sessions);
    await this.loadItems();
    showToast(this.getUIContext(), { message: t("资料已删除"), duration: 1800 });
  }

  // 从当前分类结果中剔除已删除资料的 id，并清理摘要/重复/外文提示中的过期引用
  private dropIdFromResult(id: string): void {
    const next: MaterialCategory[] = [];
    const nextKeys: string[] = [];
    for (let i = 0; i < this.libResult.categories.length; i++) {
      const c: MaterialCategory = this.libResult.categories[i];
      const ids: string[] = [];
      for (const itemId of c.itemIds) {
        if (itemId !== id) {
          ids.push(itemId);
        }
      }
      if (ids.length > 0) {
        next.push({ name: c.name, itemIds: ids, reason: c.reason });
        nextKeys.push(this.categoryKeyAt(i));
      }
    }
    this.categoryKeys = nextKeys;
    const stale: string[] = [id];
    for (const m of this.libItems) {
      if (m.id === id) {
        if (m.title.length > 0) {
          stale.push(m.title);
        }
        if (m.content.length > 0) {
          stale.push('"' + m.content.substring(0, 12));
        }
      }
    }
    const cleanLines = (lines: string[]): string[] => {
      const kept: string[] = [];
      for (const line of lines) {
        let hit: boolean = false;
        for (const token of stale) {
          if (token.length > 0 && line.indexOf(token) >= 0) {
            hit = true;
            break;
          }
        }
        if (!hit) {
          kept.push(line);
        }
      }
      return kept;
    };
    const updated: OrganizeResult = {
      ok: this.libResult.ok,
      categories: next,
      webUsed: this.libResult.webUsed,
      webSources: this.libResult.webSources,
      foreignNotes: cleanLines(this.libResult.foreignNotes),
      summaries: cleanLines(this.libResult.summaries),
      duplicateHints: cleanLines(this.libResult.duplicateHints),
      source: this.libResult.source,
      degraded: this.libResult.degraded,
      citation: this.libResult.citation,
      usedDimensions: this.libResult.usedDimensions,
      error: this.libResult.error
    };
    this.libResult = updated;
  }

  private titleOf(id: string): string {
    for (const m of this.libItems) {
      if (m.id === id) {
        return m.title.length > 12 ? m.title.substring(0, 12) + '…' : m.title;
      }
    }
    return id;
  }

  build() {
    Column() {
      // ===== 资料库列表 =====
      Row() {
        Text(t("资料库（") + this.libItems.length.toString() + t(" 份）"))
          .fontSize(Theme.FS_BODY)
          .fontWeight(FontWeight.Medium)
          .fontColor(Theme.TEXT)
          .layoutWeight(1)
        Button(this.libShowAdd ? t("收起") : t("+ 添加资料"))
          .fontSize(Theme.FS_SMALL)
          .fontColor(Theme.PRIMARY)
          .height(32)
          .padding({ left: 12, right: 12 })
          .backgroundColor(Theme.PRIMARY_LIGHT)
          .borderRadius(Theme.RADIUS_MD)
          .onClick(() => { this.libShowAdd = !this.libShowAdd; })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .margin({ bottom: Theme.SP_MD })

      if (this.libShowAdd) {
        Column() {
          TextInput({ placeholder: t("资料标题"), text: this.libTitle })
            .width('100%').height(40).fontSize(Theme.FS_SMALL)
            .backgroundColor(Theme.INPUT_BG).borderRadius(Theme.RADIUS_MD)
            .onChange((v: string) => { this.libTitle = v; })
          TextInput({ placeholder: t("课程（留空则用当前会话课程）"), text: this.libCourse })
            .width('100%').height(40).fontSize(Theme.FS_SMALL)
            .backgroundColor(Theme.INPUT_BG).borderRadius(Theme.RADIUS_MD)
            .margin({ top: 6 })
            .onChange((v: string) => { this.libCourse = v; })
          TextArea({ placeholder: t("粘贴资料正文（纯文本 / 讲义摘录 / 外文段落）"), text: this.libContent })
            .width('100%').height(90).fontSize(Theme.FS_SMALL)
            .backgroundColor(Theme.INPUT_BG).borderRadius(Theme.RADIUS_MD)
            .margin({ top: 6 })
            .onChange((v: string) => { this.libContent = v; })
          Row() {
            this.langChip(t("中文"), MaterialLang.ZH)
            this.langChip(t("外文"), MaterialLang.EN)
            this.langChip(t("其他"), MaterialLang.OTHER)
          }
          .width('100%').margin({ top: 6 })
          Row() {
            this.sceneChip(t("课堂"), StudyScene.IN_CLASS)
            this.sceneChip(t("课下"), StudyScene.AFTER_CLASS)
          }
          .width('100%').margin({ top: 6 })
          Button(this.libImportBusy ? t("正在解析文件…") : t("从文件导入（PDF / Word / PPT / TXT）"))
            .width('100%').height(40).fontSize(Theme.FS_SMALL)
            .backgroundColor(Theme.PRIMARY_LIGHT).fontColor(Theme.PRIMARY)
            .borderRadius(Theme.RADIUS_MD)
            .enabled(!this.libImportBusy)
            .margin({ top: Theme.SP_SM })
            .onClick(() => { this.importFileToLibrary(); })
          Button(t("保存到资料库"))
            .width('100%').height(40).fontSize(Theme.FS_SMALL)
            .fontColor(Theme.ON_PRIMARY)
            .backgroundColor(Theme.PRIMARY)
            .borderRadius(Theme.RADIUS_MD)
            .margin({ top: Theme.SP_SM })
            .onClick(() => { this.addItem(); })
        }
        .width('100%').padding(Theme.SP_LG)
        .backgroundColor(Theme.CARD).borderRadius(Theme.RADIUS_LG)
        .margin({ bottom: Theme.SP_MD })
      }

      if (this.libItems.length === 0) {
        Text(t("资料库为空，添加或导入资料后即可整理"))
          .fontSize(Theme.FS_SMALL).fontColor(Theme.TEXT_HINT)
          .width('100%').textAlign(TextAlign.Center)
          .margin({ top: Theme.SP_LG, bottom: Theme.SP_LG })
      }

      ForEach(this.libItems, (m: MaterialItem) => {
        // 单条资料卡片（key 包含标题/分类/内容，编辑或改分类后即时刷新）
        Column() {
          Row() {
            Text(m.title)
              .fontSize(Theme.FS_SMALL).fontColor(Theme.TEXT)
              .fontWeight(FontWeight.Medium).layoutWeight(1)
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(MaterialLang.label(m.lang))
              .fontSize(Theme.FS_TINY).fontColor(Theme.ACCENT)
              .backgroundColor(Theme.ACCENT_LIGHT)
              .padding({ left: 6, right: 6, top: 2, bottom: 2 }).borderRadius(Theme.RADIUS_SM)
          }
          .width('100%')
          if (m.mediaUri.length > 0 && !this.isImageFailed(m.id)) {
            Image(m.mediaUri)
              .width('100%').height(110)
              .objectFit(ImageFit.Contain)
              .backgroundColor(Theme.BG)
              .borderRadius(Theme.RADIUS_MD)
              .margin({ top: Theme.SP_SM })
              .onError(() => { this.markImageFailed(m.id); })
          } else if (m.mediaUri.length > 0) {
            Text(t("图片文件缺失或已失效，无法预览"))
              .fontSize(Theme.FS_TINY).fontColor(Theme.TEXT_HINT)
              .width('100%').padding(Theme.SP_SM)
              .backgroundColor(Theme.BG).borderRadius(Theme.RADIUS_MD)
              .margin({ top: Theme.SP_SM })
          }
          Row() {
            Text(SceneUtil.label(m.scene) + ' · ' +
              (m.category.length > 0 ? t("分类：") + this.categoryDisplay(m.category) : t("未分类")) +
              ' · ' + MaterialOrigin.label(m.origin))
              .fontSize(Theme.FS_TINY).fontColor(Theme.TEXT_SECONDARY)
              .layoutWeight(1)
          }
          .width('100%').margin({ top: 4 })
          Row() {
            Button(t("改分类"))
              .fontSize(Theme.FS_TINY).fontColor(Theme.PRIMARY)
              .backgroundColor(Theme.PRIMARY_LIGHT)
              .height(28).padding({ left: 10, right: 10 })
              .borderRadius(Theme.RADIUS_SM)
              .onClick(() => { this.libEditId = m.id; this.libEditCategory = m.category; })
            Blank().width(6)
            Button(t("编辑"))
              .fontSize(Theme.FS_TINY).fontColor(Theme.ACCENT)
              .backgroundColor(Theme.ACCENT_LIGHT)
              .height(28).padding({ left: 10, right: 10 })
              .borderRadius(Theme.RADIUS_SM)
              .onClick(() => { this.openEditMaterial(m); })
            Blank().width(6)
            Button(t("删除"))
              .fontSize(Theme.FS_TINY).fontColor(Theme.DANGER)
              .backgroundColor(Theme.DANGER_LIGHT)
              .height(28).padding({ left: 10, right: 10 })
              .borderRadius(Theme.RADIUS_SM)
              .onClick(() => { this.confirmRemoveMaterial(m); })
          }
          .width('100%').margin({ top: 8 })
          if (this.libEditId === m.id) {
            Row() {
              TextInput({ placeholder: t("输入新分类名"), text: this.libEditCategory })
                .layoutWeight(1).height(32).fontSize(Theme.FS_TINY)
                .backgroundColor(Theme.BG).borderRadius(Theme.RADIUS_SM)
                .onChange((v: string) => { this.libEditCategory = v; })
              Button(t("保存"))
                .fontSize(Theme.FS_TINY).height(32)
                .backgroundColor(Theme.PRIMARY)
                .fontColor(Theme.ON_PRIMARY)
                .borderRadius(Theme.RADIUS_SM)
                .margin({ left: 6 })
                .onClick(() => { this.saveItemCategory(); })
            }
            .width('100%').margin({ top: 6 })
          }
        }
        .width('100%').padding(Theme.SP_LG)
        .backgroundColor(Theme.CARD).borderRadius(Theme.RADIUS_LG)
        .margin({ bottom: Theme.SP_MD })
      }, (m: MaterialItem) => m.id + '|' + m.title + '|' + m.content + '|' + m.category + '|' + m.mediaUri)

      // ===== 需求 2 主按钮（整理中再次点击可取消请求） =====
      Button(this.libBusy ? t("取消分类") : t("一键分类资料"))
        .width('100%').height(46).fontSize(Theme.FS_BODY)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.libBusy ? Theme.DANGER : Theme.ON_PRIMARY)
        .backgroundColor(this.libBusy ? Theme.DANGER_LIGHT : Theme.PRIMARY)
        .borderRadius(Theme.RADIUS_MD)
        .enabled(this.libBusy || this.libItems.length > 0)
        .onClick(() => { this.organize(); })
        .margin({ top: Theme.SP_SM, bottom: Theme.SP_MD })

      // ===== 整理结果 =====
      if (this.libResult.source.length > 0) {
        Column() {
          Row() {
            Text(this.libResult.source.length > 0 ? this.libResult.source
              : (this.libResult.degraded ? t("端侧关键词聚簇/抽取式摘要") : t("云端生成 · 按画像整理")))
              .fontSize(Theme.FS_TINY)
              .fontColor(this.libResult.degraded ? Theme.WARNING : Theme.PRIMARY)
              .fontWeight(FontWeight.Bold).layoutWeight(1)
            Text(this.libResult.webUsed ? t("已联网检索") : t("未联网检索"))
              .fontSize(Theme.FS_TINY)
              .fontColor(this.libResult.webUsed ? Theme.SUCCESS : Theme.TEXT_HINT)
          }
          .width('100%')
          Text(this.libResult.citation)
            .fontSize(Theme.FS_TINY).fontColor(Theme.TEXT_SECONDARY)
            .width('100%').margin({ top: 4 })
          if (this.libResult.error.length > 0) {
            Text(this.libResult.error)
              .fontSize(Theme.FS_TINY)
              .fontColor(this.libResult.degraded ? Theme.WARNING : Theme.DANGER)
              .width('100%').margin({ top: 4 })
          }
          if (this.libResult.webSources.length > 0) {
            Text(t("检索：") + this.libResult.webSources.join(' / '))
              .fontSize(Theme.FS_TINY).fontColor(Theme.TEXT_HINT)
              .width('100%').margin({ top: 4 })
          }
        }
        .width('100%').padding(Theme.SP_MD)
        .backgroundColor(this.libResult.degraded ? Theme.WARNING_LIGHT : Theme.PRIMARY_LIGHT)
        .borderRadius(Theme.RADIUS_MD).margin({ bottom: Theme.SP_MD })

        // 分类卡片：名称可改、条目可移出。key 仅用索引保证重命名时不失焦；
        // 内容直接从 this.libResult 读取，确保移出条目等变更后能即时刷新
        ForEach(this.libResult.categories, (c: MaterialCategory, idx: number) => {
          Column() {
            TextInput({ placeholder: t("分类名"), text: this.categoryDisplay(this.libResult.categories[idx].name) })
              .width('100%').height(34).fontSize(Theme.FS_SMALL)
              .backgroundColor(Theme.INPUT_BG).borderRadius(Theme.RADIUS_MD)
              .onChange((v: string) => { this.renameCategory(idx, v); })
            Text(t("依据：") + t(this.libResult.categories[idx].reason))
              .fontSize(Theme.FS_TINY).fontColor(Theme.TEXT_HINT)
              .width('100%').margin({ top: 4 })
            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(this.libResult.categories[idx].itemIds, (id: string) => {
                Row() {
                  Text(this.titleOf(id))
                    .fontSize(Theme.FS_TINY).fontColor(Theme.TEXT)
                  Button('×')
                    .fontSize(Theme.FS_TINY).fontColor(Theme.DANGER)
                    .backgroundColor(Color.Transparent)
                    .height(20).width(20).padding(0)
                    .margin({ left: 2 })
                    .onClick(() => { this.removeFromCategory(idx, id); })
                }
                .padding({ left: 8, right: 4, top: 3, bottom: 3 })
                .backgroundColor(Theme.ACCENT_LIGHT).borderRadius(Theme.RADIUS_SM)
                .margin({ right: 6, bottom: 6 })
              }, (id: string) => id)
            }
            .width('100%').margin({ top: 6 })
          }
          .width('100%').padding(Theme.SP_MD)
          .backgroundColor(Theme.CARD).borderRadius(Theme.RADIUS_LG)
          .border({ width: 1, color: Theme.DIVIDER })
          .margin({ bottom: Theme.SP_SM })
        }, (c: MaterialCategory, idx: number) => this.categoryKeyAt(idx))

        // 长文本端侧抽取式摘要
        if (this.libResult.summaries.length > 0) {
          Column() {
            Text(this.libResult.degraded ? t("长文本摘要 · 端侧抽取式") : t("长文本摘要"))
              .fontSize(Theme.FS_TINY).fontColor(Theme.ACCENT)
              .fontWeight(FontWeight.Bold).width('100%')
            ForEach(this.libResult.summaries, (line: string, index: number) => {
              Text(line)
                .fontSize(Theme.FS_TINY).fontColor(Theme.TEXT_SECONDARY)
                .width('100%').margin({ top: 6 })
            }, (line: string, index: number) => 'summary_' + index.toString())
          }
          .width('100%').padding(Theme.SP_MD)
          .backgroundColor(Theme.ACCENT_LIGHT).borderRadius(Theme.RADIUS_MD)
          .margin({ bottom: Theme.SP_MD })
        }

        // 疑似重复资料提示
        if (this.libResult.duplicateHints.length > 0) {
          Column() {
            Text(t("疑似重复资料"))
              .fontSize(Theme.FS_TINY).fontColor(Theme.WARNING)
              .fontWeight(FontWeight.Bold).width('100%')
            ForEach(this.libResult.duplicateHints, (line: string, index: number) => {
              Text(line)
                .fontSize(Theme.FS_TINY).fontColor(Theme.TEXT_SECONDARY)
                .width('100%').margin({ top: 6 })
            }, (line: string, index: number) => 'duplicate_' + index.toString())
          }
          .width('100%').padding(Theme.SP_MD)
          .backgroundColor(Theme.WARNING_LIGHT).borderRadius(Theme.RADIUS_MD)
          .margin({ bottom: Theme.SP_MD })
        }

        // 需求 6：外文摘要与术语对照
        if (this.libResult.foreignNotes.length > 0) {
          Column() {
            Text(this.libResult.degraded ? t("外文资料提示（端侧未翻译）") : t("外文资料 · 中文摘要与术语对照（云端生成）"))
              .fontSize(Theme.FS_TINY).fontColor(Theme.ACCENT)
              .fontWeight(FontWeight.Bold).width('100%')
            ForEach(this.libResult.foreignNotes, (line: string, index: number) => {
              Text(line)
                .fontSize(Theme.FS_TINY).fontColor(Theme.TEXT_SECONDARY)
                .width('100%').margin({ top: 6 })
            }, (line: string, index: number) => 'foreign_' + index.toString())
          }
          .width('100%').padding(Theme.SP_MD)
          .backgroundColor(Theme.ACCENT_LIGHT).borderRadius(Theme.RADIUS_MD)
          .margin({ bottom: Theme.SP_MD })
        }

        Button(t("保存分类结果"))
          .width('100%').height(42).fontSize(Theme.FS_SMALL)
          .fontWeight(FontWeight.Medium)
          .fontColor(Theme.ON_PRIMARY)
          .backgroundColor(Theme.SUCCESS)
          .borderRadius(Theme.RADIUS_MD)
          .onClick(() => { this.applyCategories(); })
      }
    }
    .opacity(this.language.length >= 0 ? 1 : 1)
    .width('100%')
    .bindSheet($$this.showMatEdit, this.materialEditSheet(), {
      height: SheetSize.LARGE,
      showClose: true,
      dragBar: true,
      preferType: SheetType.BOTTOM,
      backgroundColor: Theme.CARD
    })
  }

  // 编辑资料弹层：修改标题 / 正文 / 课程
  @Builder
  materialEditSheet() {
    Scroll() {
      Column() {
        Text(t("编辑资料"))
          .fontSize(Theme.FS_H2)
          .fontWeight(FontWeight.Bold)
          .fontColor(Theme.TEXT)
          .width('100%')
          .margin({ bottom: Theme.SP_MD })
        Text(t("标题"))
          .fontSize(Theme.FS_TINY)
          .fontColor(Theme.TEXT_HINT)
          .width('100%')
          .margin({ bottom: 4 })
        TextInput({ placeholder: t("资料标题"), text: this.editMatTitle })
          .width('100%').height(40).fontSize(Theme.FS_SMALL)
          .backgroundColor(Theme.INPUT_BG).borderRadius(Theme.RADIUS_MD)
          .onChange((v: string) => { this.editMatTitle = v; })
        Text(t("课程"))
          .fontSize(Theme.FS_TINY)
          .fontColor(Theme.TEXT_HINT)
          .width('100%').margin({ top: Theme.SP_SM, bottom: 4 })
        TextInput({ placeholder: t("课程（可选）"), text: this.editMatCourse })
          .width('100%').height(40).fontSize(Theme.FS_SMALL)
          .backgroundColor(Theme.INPUT_BG).borderRadius(Theme.RADIUS_MD)
          .onChange((v: string) => { this.editMatCourse = v; })
        Text(t("正文"))
          .fontSize(Theme.FS_TINY)
          .fontColor(Theme.TEXT_HINT)
          .width('100%').margin({ top: Theme.SP_SM, bottom: 4 })
        TextArea({ placeholder: t("资料正文"), text: this.editMatContent })
          .width('100%').height(180).fontSize(Theme.FS_SMALL)
          .backgroundColor(Theme.INPUT_BG).borderRadius(Theme.RADIUS_MD)
          .onChange((v: string) => { this.editMatContent = v; })
        Row() {
          Button(t("取消"))
            .layoutWeight(1).height(40).fontSize(Theme.FS_SMALL)
            .fontColor(Theme.TEXT_SECONDARY)
            .backgroundColor(Theme.BG)
            .borderRadius(Theme.RADIUS_MD)
            .onClick(() => { this.showMatEdit = false; })
          Blank().width(10)
          Button(t("保存修改"))
            .layoutWeight(1).height(40).fontSize(Theme.FS_SMALL)
            .fontWeight(FontWeight.Medium)
            .fontColor(Theme.ON_PRIMARY)
            .backgroundColor(Theme.PRIMARY)
            .borderRadius(Theme.RADIUS_MD)
            .onClick(() => { this.saveMaterialEdit(); })
        }
        .width('100%')
        .margin({ top: Theme.SP_MD })
      }
      .width('100%')
      .padding({ left: Theme.SP_LG, right: Theme.SP_LG, top: Theme.SP_MD, bottom: Theme.SP_LG })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  langChip(label: string, value: string) {
    Button(label)
      .fontSize(Theme.FS_TINY)
      .fontColor(this.libLang === value ? Theme.ON_PRIMARY : Theme.TEXT_SECONDARY)
      .backgroundColor(this.libLang === value ? Theme.PRIMARY : Theme.BG)
      .height(30)
      .padding({ left: 12, right: 12 })
      .borderRadius(Theme.RADIUS_SM)
      .margin({ right: 8 })
      .onClick(() => { this.libLang = value; })
  }

  @Builder
  sceneChip(label: string, value: string) {
    Button(label)
      .fontSize(Theme.FS_TINY)
      .fontColor(this.libScene === value ? Theme.ON_PRIMARY : Theme.TEXT_SECONDARY)
      .backgroundColor(this.libScene === value ? Theme.PRIMARY : Theme.BG)
      .height(30)
      .padding({ left: 12, right: 12 })
      .borderRadius(Theme.RADIUS_SM)
      .margin({ right: 8 })
      .onClick(() => { this.libScene = value; })
  }
}
