// MaterialPanel.ets
// 需求 2：资料整理界面 —— 上传/录入资料、按画像「整理」按钮、分类结果允许用户修改。
// 需求 6：外文资料的中文摘要与术语对照展示（云端生成，明确标注）。
//
// 【数据诚实】
//   - 联网状态以本机检索结果为准，未配置端点如实显示「未联网」；
//   - 云端不可用时显示「端侧规则（降级）」，不假装是 AI 分类；
//   - 分类结果须用户点「保存到资料库」才生效，模型输出不自动覆盖用户数据。

import { StudySession, StudyScene, SceneUtil } from '../model/DataModels';
import { Theme } from './Theme';
import { SectionTitle } from './CommonComponents';
import {
  MaterialItem, MaterialCategory, OrganizeResult, MaterialStore,
  MaterialLang, MaterialOrigin, emptyOrganizeResult
} from '../model/MaterialStore';
import { MaterialOrganizeService } from '../model/MaterialOrganizeService';
import { ProfileSnapshotStore } from '../model/ProfileSnapshotStore';
import { LLMConfigService, LLMConfig } from '../model/LLMConfigService';
import { WebSearchService } from '../model/WebSearchService';
import { promptAction } from '@kit.ArkUI';

@Component
export struct MaterialPanel {
  @StorageLink('flownote_sessions') sessions: StudySession[] = [];
  @StorageLink('flownote_active_id') activeId: string = '';
  // 设置页执行清除后自增，触发资料库与检索配置重新读取
  @StorageLink('flownote_data_rev') @Watch('onDataReset') dataRev: number = 0;

  @State libItems: MaterialItem[] = [];
  @State libResult: OrganizeResult = emptyOrganizeResult();
  @State libBusy: boolean = false;
  @State libShowAdd: boolean = false;
  @State libShowSearch: boolean = false;
  @State libTitle: string = '';
  @State libContent: string = '';
  @State libCourse: string = '';
  @State libLang: string = MaterialLang.ZH;
  @State libScene: string = StudyScene.IN_CLASS;
  @State libEditId: string = '';
  @State libEditCategory: string = '';
  @State libEndpoint: string = '';
  @State libSearchKey: string = '';

  aboutToAppear(): void {
    this.loadItems();
    this.loadSearchConfig();
  }

  // 设置页清除数据后，重新读取资料库与检索配置
  onDataReset(): void {
    this.loadItems();
    this.loadSearchConfig();
  }

  private async loadItems(): Promise<void> {
    this.libItems = await MaterialStore.all();
  }

  private async loadSearchConfig(): Promise<void> {
    this.libEndpoint = await WebSearchService.endpoint();
    this.libSearchKey = await WebSearchService.apiKey();
  }

  private currentCourse(): string {
    for (const s of this.sessions) {
      if (s.id === this.activeId) {
        return s.course;
      }
    }
    return this.sessions.length > 0 ? this.sessions[0].course : '';
  }

  // 新增资料（粘贴文本 / 由采集端侧 OCR 得到的文本）
  private async addItem(): Promise<void> {
    if (this.libTitle.trim().length === 0 || this.libContent.trim().length === 0) {
      promptAction.showToast({ message: '请填写标题与内容', duration: 1800 });
      return;
    }
    const item: MaterialItem = {
      id: 'mat-' + Date.now().toString(),
      title: this.libTitle.trim(),
      content: this.libContent.trim(),
      course: this.libCourse.trim().length > 0 ? this.libCourse.trim() : this.currentCourse(),
      scene: this.libScene,
      lang: this.libLang,
      origin: MaterialOrigin.PASTE,
      category: '',
      summary: '',
      createdAt: Date.now()
    };
    await MaterialStore.add(item);
    // 需求 1：资料也是画像数据源，刷新本地快照
    await ProfileSnapshotStore.refresh(this.sessions);
    this.libTitle = '';
    this.libContent = '';
    this.libCourse = '';
    this.libShowAdd = false;
    await this.loadItems();
    promptAction.showToast({ message: '资料已保存到本机，画像已更新', duration: 1800 });
  }

  private async removeItem(id: string): Promise<void> {
    await MaterialStore.remove(id);
    await ProfileSnapshotStore.refresh(this.sessions);
    await this.loadItems();
  }

  // 【需求 2 主按钮】按画像整理
  private async organize(): Promise<void> {
    if (this.libBusy) {
      return;
    }
    this.libBusy = true;
    promptAction.showToast({ message: '正在结合画像整理资料…', duration: 1500 });
    try {
      const config: LLMConfig = await LLMConfigService.load();
      const result: OrganizeResult = await MaterialOrganizeService.organize(
        this.libItems, this.sessions, config
      );
      this.libResult = result;
    } catch (error) {
      const failed: OrganizeResult = emptyOrganizeResult();
      failed.error = '整理失败，请重试';
      this.libResult = failed;
    } finally {
      this.libBusy = false;
    }
  }

  // 用户修改分类名（需求 2「允许用户修改」）
  private renameCategory(index: number, name: string): void {
    const next: MaterialCategory[] = [];
    for (let i = 0; i < this.libResult.categories.length; i++) {
      const c: MaterialCategory = this.libResult.categories[i];
      if (i === index) {
        next.push({ name: name, itemIds: c.itemIds, reason: c.reason });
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
      source: this.libResult.source,
      degraded: this.libResult.degraded,
      citation: this.libResult.citation,
      usedDimensions: this.libResult.usedDimensions,
      error: this.libResult.error
    };
    this.libResult = updated;
  }

  // 把某条资料从分类移到「未分类」
  private removeFromCategory(catIndex: number, itemId: string): void {
    const next: MaterialCategory[] = [];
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
        }
      } else {
        next.push(c);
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
    }
    const updated: OrganizeResult = {
      ok: this.libResult.ok,
      categories: next,
      webUsed: this.libResult.webUsed,
      webSources: this.libResult.webSources,
      foreignNotes: this.libResult.foreignNotes,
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
      promptAction.showToast({ message: '暂无分类结果', duration: 1800 });
      return;
    }
    await MaterialStore.applyCategories(this.libResult.categories);
    await ProfileSnapshotStore.refresh(this.sessions);
    await this.loadItems();
    promptAction.showToast({ message: '分类已保存到资料库，画像已更新', duration: 2000 });
  }

  // 用户直接修改某条资料的分类（需求 2「允许用户修改」）
  private async saveItemCategory(): Promise<void> {
    for (const m of this.libItems) {
      if (m.id === this.libEditId) {
        const updated: MaterialItem = {
          id: m.id, title: m.title, content: m.content, course: m.course,
          scene: m.scene, lang: m.lang, origin: m.origin,
          category: this.libEditCategory.trim(), summary: m.summary,
          createdAt: m.createdAt
        };
        await MaterialStore.update(updated);
        break;
      }
    }
    this.libEditId = '';
    this.libEditCategory = '';
    await ProfileSnapshotStore.refresh(this.sessions);
    await this.loadItems();
    promptAction.showToast({ message: '资料分类已修改', duration: 1800 });
  }

  private async saveSearchConfig(): Promise<void> {
    await WebSearchService.configure(this.libEndpoint, this.libSearchKey);
    this.libShowSearch = false;
    promptAction.showToast({ message: '检索端点已保存', duration: 1800 });
  }

  private async clearSearchConfig(): Promise<void> {
    await WebSearchService.clear();
    this.libEndpoint = '';
    this.libSearchKey = '';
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
      SectionTitle({
        title: '资料整理',
        subtitle: '按用户画像分门别类 · 分类可修改 · 外文资料生成中文摘要'
      })

      // ===== 资料库列表 =====
      Row() {
        Text('资料库（' + this.libItems.length.toString() + ' 份）')
          .fontSize(Theme.FS_BODY)
          .fontWeight(FontWeight.Medium)
          .fontColor(Theme.TEXT)
          .layoutWeight(1)
        Text('+ 添加资料')
          .fontSize(Theme.FS_SMALL)
          .fontColor(Theme.PRIMARY)
          .onClick(() => { this.libShowAdd = !this.libShowAdd; })
      }
      .width('100%')
      .margin({ bottom: Theme.SP_SM })

      if (this.libShowAdd) {
        Column() {
          TextInput({ placeholder: '资料标题', text: this.libTitle })
            .width('100%').height(40).fontSize(Theme.FS_SMALL)
            .backgroundColor(Theme.BG).borderRadius(8)
            .onChange((v: string) => { this.libTitle = v; })
          TextInput({ placeholder: '课程（留空则用当前会话课程）', text: this.libCourse })
            .width('100%').height(40).fontSize(Theme.FS_SMALL)
            .backgroundColor(Theme.BG).borderRadius(8)
            .margin({ top: 6 })
            .onChange((v: string) => { this.libCourse = v; })
          TextArea({ placeholder: '粘贴资料正文（纯文本 / 讲义摘录 / 外文段落）', text: this.libContent })
            .width('100%').height(90).fontSize(Theme.FS_SMALL)
            .backgroundColor(Theme.BG).borderRadius(8)
            .margin({ top: 6 })
            .onChange((v: string) => { this.libContent = v; })
          Row() {
            this.langChip('中文', MaterialLang.ZH)
            this.langChip('外文', MaterialLang.EN)
            this.langChip('其他', MaterialLang.OTHER)
          }
          .width('100%').margin({ top: 6 })
          Row() {
            this.sceneChip('课堂', StudyScene.IN_CLASS)
            this.sceneChip('课下', StudyScene.AFTER_CLASS)
          }
          .width('100%').margin({ top: 6 })
          Text('说明：本版本接收纯文本（粘贴 / 端侧 OCR、ASR 文本）。ArkTS 端暂不解析 PDF、DOCX、视频与音频文件。')
            .fontSize(Theme.FS_TINY).fontColor(Theme.TEXT_HINT).width('100%')
            .margin({ top: 6 })
          Button('保存到资料库')
            .width('100%').height(38).fontSize(Theme.FS_SMALL)
            .backgroundColor(Theme.PRIMARY)
            .margin({ top: Theme.SP_SM })
            .onClick(() => { this.addItem(); })
        }
        .width('100%').padding(Theme.SP_MD)
        .backgroundColor(Theme.CARD).borderRadius(10)
        .border({ width: 1, color: Theme.DIVIDER })
        .margin({ bottom: Theme.SP_MD })
      }

      if (this.libItems.length === 0) {
        Text('资料库为空。添加讲义摘录、外文段落等文本资料后即可按画像整理。')
          .fontSize(Theme.FS_SMALL).fontColor(Theme.TEXT_HINT).width('100%')
          .margin({ bottom: Theme.SP_MD })
      }

      ForEach(this.libItems, (m: MaterialItem) => {
        Column() {
          Row() {
            Text(m.title)
              .fontSize(Theme.FS_SMALL).fontColor(Theme.TEXT)
              .fontWeight(FontWeight.Medium).layoutWeight(1)
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(MaterialLang.label(m.lang))
              .fontSize(Theme.FS_TINY).fontColor(Theme.ACCENT)
              .backgroundColor(Theme.ACCENT_LIGHT)
              .padding({ left: 6, right: 6, top: 2, bottom: 2 }).borderRadius(8)
          }
          .width('100%')
          Row() {
            Text(SceneUtil.label(m.scene) + ' · ' +
              (m.category.length > 0 ? '分类：' + m.category : '未分类') +
              ' · ' + MaterialOrigin.label(m.origin))
              .fontSize(Theme.FS_TINY).fontColor(Theme.TEXT_SECONDARY)
              .layoutWeight(1)
            Text('改分类')
              .fontSize(Theme.FS_TINY).fontColor(Theme.PRIMARY)
              .onClick(() => { this.libEditId = m.id; this.libEditCategory = m.category; })
            Text('  删除')
              .fontSize(Theme.FS_TINY).fontColor(Theme.DANGER)
              .onClick(() => { this.removeItem(m.id); })
          }
          .width('100%').margin({ top: 4 })
          if (this.libEditId === m.id) {
            Row() {
              TextInput({ placeholder: '输入新分类名', text: this.libEditCategory })
                .layoutWeight(1).height(32).fontSize(Theme.FS_TINY)
                .backgroundColor(Theme.BG).borderRadius(6)
                .onChange((v: string) => { this.libEditCategory = v; })
              Button('保存')
                .fontSize(Theme.FS_TINY).height(32)
                .backgroundColor(Theme.PRIMARY)
                .margin({ left: 6 })
                .onClick(() => { this.saveItemCategory(); })
            }
            .width('100%').margin({ top: 6 })
          }
        }
        .width('100%').padding(Theme.SP_MD)
        .backgroundColor(Theme.CARD).borderRadius(10)
        .border({ width: 1, color: Theme.DIVIDER })
        .margin({ bottom: Theme.SP_SM })
      }, (m: MaterialItem) => m.id)

      // ===== 需求 2 主按钮 =====
      Button(this.libBusy ? '整理中…' : '按画像整理资料')
        .width('100%').height(44).fontSize(Theme.FS_BODY)
        .backgroundColor(this.libBusy ? Theme.TEXT_HINT : Theme.PRIMARY)
        .enabled(!this.libBusy && this.libItems.length > 0)
        .onClick(() => { this.organize(); })
        .margin({ top: Theme.SP_SM, bottom: Theme.SP_SM })

      Text('检索端点设置')
        .fontSize(Theme.FS_TINY).fontColor(Theme.PRIMARY)
        .onClick(() => { this.libShowSearch = !this.libShowSearch; })
        .margin({ bottom: Theme.SP_MD })

      if (this.libShowSearch) {
        Column() {
          Text('可选：填写你自己的检索端点（支持 GET ?q=关键词，返回 {results:[{title,url,snippet}]}）。' +
            '未配置时整理功能照常可用，但会明确标注「未联网检索」，不会假称搜索过。')
            .fontSize(Theme.FS_TINY).fontColor(Theme.TEXT_SECONDARY).width('100%')
          TextInput({ placeholder: 'https://your-search-endpoint/search', text: this.libEndpoint })
            .width('100%').height(38).fontSize(Theme.FS_TINY)
            .backgroundColor(Theme.BG).borderRadius(8)
            .margin({ top: 6 })
            .onChange((v: string) => { this.libEndpoint = v; })
          TextInput({ placeholder: 'Bearer Key（可选）', text: this.libSearchKey })
            .width('100%').height(38).fontSize(Theme.FS_TINY)
            .backgroundColor(Theme.BG).borderRadius(8)
            .margin({ top: 6 })
            .onChange((v: string) => { this.libSearchKey = v; })
          Row() {
            Button('保存')
              .fontSize(Theme.FS_TINY).height(32).layoutWeight(1)
              .backgroundColor(Theme.PRIMARY)
              .onClick(() => { this.saveSearchConfig(); })
            Blank().width(8)
            Button('清除')
              .fontSize(Theme.FS_TINY).height(32).layoutWeight(1)
              .backgroundColor(Theme.CARD).fontColor(Theme.DANGER)
              .border({ width: 1, color: Theme.DANGER })
              .onClick(() => { this.clearSearchConfig(); })
          }
          .width('100%').margin({ top: 6 })
        }
        .width('100%').padding(Theme.SP_MD)
        .backgroundColor(Theme.PRIMARY_LIGHT).borderRadius(10)
        .margin({ bottom: Theme.SP_MD })
      }

      // ===== 整理结果 =====
      if (this.libResult.source.length > 0) {
        Column() {
          Row() {
            Text(this.libResult.degraded ? '端侧规则 · 降级结果' : '云端生成 · 按画像整理')
              .fontSize(Theme.FS_TINY)
              .fontColor(this.libResult.degraded ? Theme.WARNING : Theme.PRIMARY)
              .fontWeight(FontWeight.Bold).layoutWeight(1)
            Text(this.libResult.webUsed ? '已联网检索' : '未联网检索')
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
            Text('检索：' + this.libResult.webSources.join(' / '))
              .fontSize(Theme.FS_TINY).fontColor(Theme.TEXT_HINT)
              .width('100%').margin({ top: 4 })
          }
        }
        .width('100%').padding(Theme.SP_MD)
        .backgroundColor(this.libResult.degraded ? '#FFF8E1' : Theme.PRIMARY_LIGHT)
        .borderRadius(10).margin({ bottom: Theme.SP_MD })

        // 分类卡片：名称可改、条目可移出
        ForEach(this.libResult.categories, (c: MaterialCategory, idx: number) => {
          Column() {
            TextInput({ placeholder: '分类名', text: c.name })
              .width('100%').height(34).fontSize(Theme.FS_SMALL)
              .backgroundColor(Theme.BG).borderRadius(6)
              .onChange((v: string) => { this.renameCategory(idx, v); })
            Text('依据：' + c.reason)
              .fontSize(Theme.FS_TINY).fontColor(Theme.TEXT_HINT)
              .width('100%').margin({ top: 4 })
            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(c.itemIds, (id: string) => {
                Row() {
                  Text(this.titleOf(id))
                    .fontSize(Theme.FS_TINY).fontColor(Theme.TEXT)
                  Text(' ×')
                    .fontSize(Theme.FS_TINY).fontColor(Theme.DANGER)
                    .onClick(() => { this.removeFromCategory(idx, id); })
                }
                .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                .backgroundColor(Theme.ACCENT_LIGHT).borderRadius(10)
                .margin({ right: 6, bottom: 6 })
              }, (id: string) => id)
            }
            .width('100%').margin({ top: 6 })
          }
          .width('100%').padding(Theme.SP_MD)
          .backgroundColor(Theme.CARD).borderRadius(10)
          .border({ width: 1, color: Theme.DIVIDER })
          .margin({ bottom: Theme.SP_SM })
        }, (c: MaterialCategory) => c.name + '-' + c.itemIds.length.toString())

        // 需求 6：外文摘要与术语对照
        if (this.libResult.foreignNotes.length > 0) {
          Column() {
            Text('外文资料 · 中文摘要与术语对照（云端生成）')
              .fontSize(Theme.FS_TINY).fontColor(Theme.ACCENT)
              .fontWeight(FontWeight.Bold).width('100%')
            ForEach(this.libResult.foreignNotes, (line: string) => {
              Text(line)
                .fontSize(Theme.FS_TINY).fontColor(Theme.TEXT_SECONDARY)
                .width('100%').margin({ top: 6 })
            }, (line: string) => line)
            Text('说明：摘要与释义由你接入的云端大模型生成，未经事实核验；本版本不解析视频/音频。')
              .fontSize(Theme.FS_TINY).fontColor(Theme.TEXT_HINT)
              .width('100%').margin({ top: 6 })
          }
          .width('100%').padding(Theme.SP_MD)
          .backgroundColor(Theme.ACCENT_LIGHT).borderRadius(10)
          .margin({ bottom: Theme.SP_MD })
        }

        Button('保存分类到资料库')
          .width('100%').height(40).fontSize(Theme.FS_SMALL)
          .backgroundColor(Theme.SUCCESS)
          .onClick(() => { this.applyCategories(); })
      }
    }
    .width('100%')
  }

  @Builder
  langChip(label: string, value: string) {
    Text(label)
      .fontSize(Theme.FS_TINY)
      .fontColor(this.libLang === value ? Color.White : Theme.TEXT_SECONDARY)
      .backgroundColor(this.libLang === value ? Theme.PRIMARY : Theme.BG)
      .padding({ left: 12, right: 12, top: 5, bottom: 5 })
      .borderRadius(12)
      .margin({ right: 8 })
      .onClick(() => { this.libLang = value; })
  }

  @Builder
  sceneChip(label: string, value: string) {
    Text(label)
      .fontSize(Theme.FS_TINY)
      .fontColor(this.libScene === value ? Color.White : Theme.TEXT_SECONDARY)
      .backgroundColor(this.libScene === value ? Theme.PRIMARY : Theme.BG)
      .padding({ left: 12, right: 12, top: 5, bottom: 5 })
      .borderRadius(12)
      .margin({ right: 8 })
      .onClick(() => { this.libScene = value; })
  }
}
