// AppPanels.ets
// 左上角菜单对应的四个面板：提示 / 设置 / 帮助 / 关于。
// 设计目标：把原先散落在各主页面的说明性小字集中到这里，让主界面只保留核心功能。
// 设置面板承载「设备自动识别 + 手动校正」（原先在接力页）。

import { t, I18nService, LANG_ZH, LANG_EN } from '../model/I18nService';
import { DeviceTypeService, DeviceProfile, DeviceCategory, DeviceOverride } from '../model/DeviceTypeService';
import { StorageService, KEY_DEVICE_OVERRIDE } from '../model/StorageService';
import { DataResetService } from '../model/DataResetService';
import { DistributedSyncService } from '../model/DistributedSyncService';
import { StudySession } from '../model/DataModels';
import { ThemeModeService } from '../model/ThemeModeService';
import { Theme } from './Theme';
import { Want } from '@kit.AbilityKit';
import { LLMSettingsPanel } from './LLMSettingsPanel';
import { showToast, hostAbilityContext } from './SafeUi';

const APP_VERSION: string = '1.7.0';

// 全局 @Builder 按引用传参的对象：language 变化时触发面板内文案刷新
export interface PanelLocale {
  language: string;
}

// 按面板语言翻译文案：显式读取 language 参与 ArkUI 依赖收集，保证面板打开时语言变化可刷新
function panelText(language: string, zh: string): string {
  return language === LANG_EN ? t(zh) : zh;
}

// ============ 提示：三句话上手 ============
@Builder
export function TipsPanel($$: PanelLocale) {
  Scroll() {
    Column() {
      Text(panelText($$.language, "快速上手"))
        .fontSize(Theme.FS_H2)
        .fontWeight(FontWeight.Bold)
        .fontColor(Theme.TEXT)
        .width('100%')
        .margin({ bottom: Theme.SP_MD })

      TipStep($$, '1', "采集", "在「采集」页先选「课堂内 / 课下」，再拍照识别板书或开启语音转写；内容自动成为笔记。")
      TipStep($$, '2', "确认入库", "在「笔记」页逐条「确认无误并入库」或「我要修正」；只有入库记录参与画像，可撤销。")
      TipStep($$, '3', "复习", "在「复习」页生成复习卡与错题卡，按掌握度持续巩固；反馈会回流画像。")
      TipStep($$, '4', "画像", "在「画像」页查看八维饼图；学习规划问答引用本机画像快照，可校准学习偏向。")
      TipStep($$, '5', "资料与目标", "在「资料」页上传资料并按画像整理（分类可改），设置定期目标生成个性化计划。")
      TipStep($$, '6', "接入", "左上角菜单「设置」内的「在线大模型」自填服务地址、Key 与模型名，其下方可另配检索端点。随时可关闭。")

      Text(panelText($$.language, "提示：识别结果来自端侧 AI，可能存在误差，请以确认后的内容为准；") +
        panelText($$.language, "云端回答、疑点、整理结果与计划均为 AI 推断，界面已逐处标注来源，请自行判断。") +
        panelText($$.language, "未接入云端时不会发起任何网络请求。"))
        .fontSize(Theme.FS_SMALL)
        .fontColor(Theme.TEXT_SECONDARY)
        .width('100%')
        .margin({ top: Theme.SP_MD })
    }
    .width('100%')
    .padding(Theme.SP_LG)
  }
  .opacity($$.language.length >= 0 ? 1 : 1)
  .width('100%')
  .height('100%')
  // 官方原生弹簧边缘效果：上下滑到尽头时内容拉伸并回弹
  .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
}

@Builder
function TipStep(locale: PanelLocale, no: string, title: string, desc: string) {
  Row() {
    Text(no)
      .fontSize(Theme.FS_BODY)
      .fontWeight(FontWeight.Bold)
      .fontColor(Theme.ON_PRIMARY)
      .width(24)
      .height(24)
      .textAlign(TextAlign.Center)
      .backgroundColor(Theme.PRIMARY)
      .borderRadius(Theme.RADIUS_MD)
    Column() {
      Text(panelText(locale.language, title))
        .fontSize(Theme.FS_BODY)
        .fontWeight(FontWeight.Medium)
        .fontColor(Theme.TEXT)
        .width('100%')
      Text(panelText(locale.language, desc))
        .fontSize(Theme.FS_SMALL)
        .fontColor(Theme.TEXT_SECONDARY)
        .width('100%')
        .margin({ top: 2 })
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)
    .margin({ left: Theme.SP_MD })
  }
  .width('100%')
  .alignItems(VerticalAlign.Top)
  .margin({ bottom: Theme.SP_LG })
}

// ============ 设置：设备识别 + 手动校正 ============
@Component
export struct SettingsPanel {
  @StorageProp('flownote_lang') language: string = 'zh-CN';
  @StorageLink('flownote_device_override') override: string = DeviceOverride.AUTO;
  @StorageLink('flownote_device_category') effectiveCategory: string = DeviceCategory.PHONE;
  @StorageLink('flownote_sessions') sessions: StudySession[] = [];
  // 外观模式：system（默认跟随系统）/ light / dark
  @StorageLink('flownote_theme_mode') themeMode: string = ThemeModeService.SYSTEM;

  @State profile: DeviceProfile = new DeviceProfile();
  @State foldLive: string = '';

  private cancelFold: (() => void) | null = null;
  // 用户已手动切换外观模式：过期的异步加载结果不得覆盖当前选择
  private themeTouched: boolean = false;

  // 使用统计（作为验证数据的来源）
  private totalNotes(): number {
    let count = 0;
    for (const s of this.sessions) {
      count += s.notes.length;
    }
    return count;
  }

  private correctedCount(): number {
    let count = 0;
    for (const s of this.sessions) {
      for (const n of s.notes) {
        if (n.hasHistory()) {
          count++;
        }
      }
    }
    return count;
  }

  private doubtCount(): number {
    let count = 0;
    for (const s of this.sessions) {
      count += s.doubtCount();
    }
    return count;
  }

  // 第一档：清除本机全部信息（二次确认）
  private async clearAllInformation(): Promise<void> {
    try {
      const result = await this.getUIContext().getPromptAction().showDialog({
        title: t("清除所有信息"),
        message: t("将清空本机全部数据：所有笔记与已确认入库记录、接力记录、复习进度、") +
          t("学习者画像与快照、资料库、目标与计划、云端大模型与检索配置及密钥、设备校正设置。") +
          t("清除成功后程序会自动重启，是否继续？"),
        buttons: [
          { text: t("取消"), color: Theme.TEXT_SECONDARY },
          { text: t("确认清除"), color: Theme.DANGER }
        ]
      });
      if (result.index !== 1) {
        return;
      }
      const context = hostAbilityContext(this.getUIContext());
      const ok = await DataResetService.clearAllInformation(context !== null ? context : undefined);
      if (ok) {
        // 设备校正与外观设置本身已被清除，运行时状态同步回到默认值
        this.override = DeviceOverride.AUTO;
        this.applyCategory();
        this.themeMode = ThemeModeService.SYSTEM;
        if (context !== null) {
          ThemeModeService.apply(ThemeModeService.SYSTEM, context);
        }
        this.resetRuntimeState();
        // 清除成功后重启应用，避免界面停留在旧语言/旧状态
        await this.restartApplication();
      } else {
        showToast(this.getUIContext(), { message: t("清除失败，请稍后重试"), duration: 2000 });
      }
    } catch (error) {
      // 用户取消对话框
    }
  }

  // 第二档：只删笔记、接力与复习进度（二次确认）
  private async clearLearningData(): Promise<void> {
    try {
      const result = await this.getUIContext().getPromptAction().showDialog({
        title: t("删除笔记、接力与复习进度"),
        message: t("将删除本机所有笔记（含已确认入库记录）、接力记录与复习进度，不可恢复；") +
          t("资料库、目标与计划、画像校准、云端配置与设备设置会保留。是否继续？"),
        buttons: [
          { text: t("取消"), color: Theme.TEXT_SECONDARY },
          { text: t("确认删除"), color: Theme.DANGER }
        ]
      });
      if (result.index !== 1) {
        return;
      }
      const context = hostAbilityContext(this.getUIContext());
      const ok = await DataResetService.clearLearningData(context !== null ? context : undefined);
      if (ok) {
        this.resetRuntimeState();
        showToast(this.getUIContext(), { message: t("已删除笔记、接力与复习进度"), duration: 2200 });
      } else {
        showToast(this.getUIContext(), { message: t("删除失败，请稍后重试"), duration: 2000 });
      }
    } catch (error) {
      // 用户取消对话框
    }
  }

  // 清除后复位内存状态，并通过 data_rev 通知各页重新读取本机数据
  private resetRuntimeState(): void {
    AppStorage.setOrCreate('flownote_sessions', []);
    AppStorage.setOrCreate('flownote_active_id', '');
    AppStorage.setOrCreate('flownote_continue_device', '');
    AppStorage.setOrCreate('flownote_relay_status', '');
    AppStorage.setOrCreate('flownote_notes_offset', 0);
    AppStorage.setOrCreate('flownote_pending_scroll', 0);
    AppStorage.setOrCreate('flownote_pending_dosync', '');
    DistributedSyncService.resetAll();
    const rev: number = AppStorage.get<number>('flownote_data_rev') ?? 0;
    AppStorage.setOrCreate('flownote_data_rev', rev + 1);
    this.sessions = [];
  }

  aboutToAppear(): void {
    this.profile = DeviceTypeService.detect();
    this.foldLive = this.profile.foldLabel;
    // 规范化持久化值（非法值回落为「跟随自动」）
    this.override = DeviceTypeService.parseOverride(this.override);
    this.applyCategory();
    ThemeModeService.load().then((mode: string) => {
      if (!this.themeTouched) {
        this.themeMode = mode;
      }
    }).catch(() => {
      // 读取失败保留默认跟随系统
    });
    this.cancelFold = DeviceTypeService.registerFoldListener((status: number) => {
      this.foldLive = DeviceTypeService.foldLabel(status, true);
    });
  }

  aboutToDisappear(): void {
    if (this.cancelFold !== null) {
      this.cancelFold();
      this.cancelFold = null;
    }
  }

  private applyCategory(): void {
    const ov = DeviceTypeService.parseOverride(this.override);
    const cat: DeviceCategory = DeviceTypeService.effectiveCategory(this.profile, ov);
    this.effectiveCategory = cat;
    AppStorage.setOrCreate('flownote_device_raw_type', this.profile.rawType);
    AppStorage.setOrCreate('flownote_device_fold_label', this.profile.foldLabel);
  }

  private async choose(v: DeviceOverride): Promise<void> {
    const prevOverride: string = this.override;
    const prevCategory: string = this.effectiveCategory;
    this.override = v;
    this.applyCategory();
    const saved: boolean = await StorageService.putStringChecked(KEY_DEVICE_OVERRIDE, v);
    if (!saved) {
      this.override = prevOverride;
      this.effectiveCategory = prevCategory;
      this.applyCategory();
      showToast(this.getUIContext(), { message: t("设置保存失败，请重试"), duration: 1800 });
    }
  }

  // 切换外观模式：立即应用到全局颜色资源并持久化
  private async chooseTheme(mode: string): Promise<void> {
    const normalized: string = ThemeModeService.parse(mode);
    const prevMode: string = this.themeMode;
    this.themeTouched = true;
    const context = hostAbilityContext(this.getUIContext());
    this.themeMode = normalized;
    if (context !== null) {
      ThemeModeService.apply(normalized, context);
    }
    const saved: boolean = await ThemeModeService.save(normalized);
    if (!saved) {
      this.themeMode = prevMode;
      if (context !== null) {
        ThemeModeService.apply(prevMode, context);
      }
      showToast(this.getUIContext(), { message: t("设置保存失败，请重试"), duration: 1800 });
    }
  }

  // 切换界面语言：弹窗提示需重启应用；取消则保持原语言，确定后保存并自动重启以全面切换语言
  private chooseLanguage(lang: string): void {
    const next: string = lang === LANG_EN ? LANG_EN : LANG_ZH;
    if (next === this.language) {
      return;
    }
    this.getUIContext().showAlertDialog({
      title: t('需要重新启动应用'),
      message: t('切换语言需要重新启动应用才能生效，是否立即重启？'),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: t('取消'),
        action: () => {
          // 取消：不写入语言设置，保持当前语言
        }
      },
      secondaryButton: {
        value: t('确定'),
        action: () => {
          this.applyLanguageAndRestart(next);
        }
      }
    });
  }

  private async applyLanguageAndRestart(lang: string): Promise<void> {
    const saved: boolean = await I18nService.save(lang);
    if (!saved) {
      showToast(this.getUIContext(), { message: t("设置保存失败，请重试"), duration: 1800 });
      return;
    }
    await this.restartApplication();
  }

  private async restartApplication(): Promise<void> {
    const ctx = hostAbilityContext(this.getUIContext());
    if (ctx === null) {
      console.warn('[FlowNote] host context unavailable, skip restart');
      return;
    }
    const want: Want = {
      bundleName: ctx.abilityInfo.bundleName,
      abilityName: ctx.abilityInfo.name
    };
    try {
      // @SuppressWarnings syscap
      // restartApp 在 tablet/2in1 上不可用；已由 catch 回退 terminateSelf，功能路径不变
      await ctx.restartApp(want);
    } catch (e) {
      try {
        await ctx.terminateSelf();
      } catch (e2) {
        // 忽略重启失败
      }
    }
  }

  build() {
    Scroll() {
      Column() {
        // 与其他菜单一致：第一行显示面板标题
        Text(t("设置"))
          .fontSize(Theme.FS_H2)
          .fontWeight(FontWeight.Bold)
          .fontColor(Theme.TEXT)
          .width('100%')
          .margin({ bottom: Theme.SP_MD })

        // 在线大模型（原「大模型」独立菜单，现合入设置）
        LLMSettingsPanel()

        Divider().color(Theme.DIVIDER).margin({ top: Theme.SP_LG, bottom: Theme.SP_LG })

        Text(t("外观"))
          .fontSize(Theme.FS_H2)
          .fontWeight(FontWeight.Bold)
          .fontColor(Theme.TEXT)
          .width('100%')
          .margin({ bottom: 4 })
        Text(t("默认跟随系统，也可手动指定浅色或深色。"))
          .fontSize(Theme.FS_SMALL)
          .fontColor(Theme.TEXT_SECONDARY)
          .width('100%')
          .margin({ bottom: Theme.SP_MD })

        Row() {
          this.themeOption(t("跟随系统"), ThemeModeService.SYSTEM)
          Blank().width(8)
          this.themeOption(t("浅色"), ThemeModeService.LIGHT)
          Blank().width(8)
          this.themeOption(t("深色"), ThemeModeService.DARK)
        }
        .width('100%')

        Divider().color(Theme.DIVIDER).margin({ top: Theme.SP_LG, bottom: Theme.SP_LG })

        Text(t("语言"))
          .fontSize(Theme.FS_H2)
          .fontWeight(FontWeight.Bold)
          .fontColor(Theme.TEXT)
          .width('100%')
          .margin({ bottom: 4 })
        Text(t("选择界面显示语言，切换后需重启应用生效。"))
          .fontSize(Theme.FS_SMALL)
          .fontColor(Theme.TEXT_SECONDARY)
          .width('100%')
          .margin({ bottom: Theme.SP_MD })

        Row() {
          this.languageOption('简体中文', LANG_ZH)
          Blank().width(8)
          this.languageOption('English', LANG_EN)
        }
        .width('100%')

        Divider().color(Theme.DIVIDER).margin({ top: Theme.SP_LG, bottom: Theme.SP_LG })

        Text(t("设备识别"))
          .fontSize(Theme.FS_H2)
          .fontWeight(FontWeight.Bold)
          .fontColor(Theme.TEXT)
          .width('100%')
          .margin({ bottom: Theme.SP_MD })

        Row() {
          Text(DeviceTypeService.categorySymbol(
            DeviceTypeService.parseCategory(this.effectiveCategory)))
            .fontSize(32)
            .fontColor(Theme.PRIMARY)
            .margin({ right: Theme.SP_MD })
          Column() {
            Text(t("当前设备：") + t(DeviceTypeService.categoryLabel(
              DeviceTypeService.parseCategory(this.effectiveCategory))))
              .fontSize(Theme.FS_BODY)
              .fontWeight(FontWeight.Bold)
              .fontColor(Theme.PRIMARY)
            Text(this.profile.foldForm)
              .fontSize(Theme.FS_SMALL)
              .fontColor(Theme.ACCENT)
              .margin({ top: 2 })
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
        }
        .width('100%')
        .margin({ bottom: Theme.SP_MD })

        this.infoRow('deviceType', this.profile.rawType)
        this.infoRow(t("折叠状态"), this.foldLive.length > 0 ? this.foldLive : this.profile.foldLabel)

        Divider().color(Theme.DIVIDER).margin({ top: Theme.SP_LG, bottom: Theme.SP_LG })

        Text(t("手动校正"))
          .fontSize(Theme.FS_H2)
          .fontWeight(FontWeight.Bold)
          .fontColor(Theme.TEXT)
          .width('100%')
          .margin({ bottom: 4 })
        Text(t("自动识别有误时可强制指定，设置会被记住。"))
          .fontSize(Theme.FS_SMALL)
          .fontColor(Theme.TEXT_SECONDARY)
          .width('100%')
          .margin({ bottom: Theme.SP_MD })

        Row() {
          this.option(t("跟随自动"), DeviceOverride.AUTO)
          Blank().width(8)
          this.option(t("手机"), DeviceOverride.PHONE)
        }
        .width('100%')
        .margin({ bottom: 8 })
        Row() {
          this.option(t("平板"), DeviceOverride.TABLET)
          Blank().width(8)
          this.option(t("电脑"), DeviceOverride.PC)
        }
        .width('100%')

        Text(t("当前生效：") + DeviceTypeService.overrideLabel(
          DeviceTypeService.parseOverride(this.override)))
          .fontSize(Theme.FS_SMALL)
          .fontColor(Theme.PRIMARY)
          .width('100%')
          .margin({ top: Theme.SP_MD })

        Divider().color(Theme.DIVIDER).margin({ top: Theme.SP_LG, bottom: Theme.SP_LG })

        Text(t("使用统计"))
          .fontSize(Theme.FS_H2)
          .fontWeight(FontWeight.Bold)
          .fontColor(Theme.TEXT)
          .width('100%')
          .margin({ bottom: Theme.SP_SM })
        Row() {
          this.statItem(t("会话"), this.sessions.length)
          this.statItem(t("笔记"), this.totalNotes())
          this.statItem(t("已修正"), this.correctedCount())
          this.statItem(t("存疑"), this.doubtCount())
        }
        .width('100%')
        .padding({ top: Theme.SP_SM, bottom: Theme.SP_SM })

        Divider().color(Theme.DIVIDER).margin({ top: Theme.SP_LG, bottom: Theme.SP_LG })

        Text(t("数据管理"))
          .fontSize(Theme.FS_H2)
          .fontWeight(FontWeight.Bold)
          .fontColor(Theme.TEXT)
          .width('100%')
          .margin({ bottom: 4 })
        Text(t("两档清除都只作用于本机，不会改动云端账号里的数据，都需二次确认。"))
          .fontSize(Theme.FS_SMALL)
          .fontColor(Theme.TEXT_SECONDARY)
          .width('100%')
          .margin({ bottom: Theme.SP_MD })

        Button(t("清除所有信息"))
          .width('100%')
          .height(42)
          .fontSize(Theme.FS_SMALL)
          .backgroundColor(Theme.DANGER)
          .fontColor(Theme.ON_PRIMARY)
          .borderRadius(Theme.RADIUS_MD)
          .onClick(() => { this.clearAllInformation(); })
        Text(t("清空本机全部数据：笔记与已确认入库记录、接力记录、复习进度、画像与快照、") +
          t("资料库、目标与计划、云端与检索配置、设备校正设置。"))
          .fontSize(Theme.FS_TINY)
          .fontColor(Theme.TEXT_SECONDARY)
          .width('100%')
          .margin({ top: 6, bottom: Theme.SP_MD })

        Button(t("删除笔记、接力与复习进度"))
          .width('100%')
          .height(42)
          .fontSize(Theme.FS_SMALL)
          .backgroundColor(Theme.CARD)
          .fontColor(Theme.DANGER)
          .border({ width: 1, color: Theme.DANGER })
          .borderRadius(Theme.RADIUS_MD)
          .onClick(() => { this.clearLearningData(); })
        Text(t("只删学习过程数据；资料库、目标与计划、画像校准、云端配置与设备设置会保留。"))
          .fontSize(Theme.FS_TINY)
          .fontColor(Theme.TEXT_SECONDARY)
          .width('100%')
          .margin({ top: 6 })
      }
      .width('100%')
      .padding(Theme.SP_LG)
    }
    .opacity(this.language.length >= 0 ? 1 : 1)
    .width('100%')
    .height('100%')
    // 官方原生弹簧边缘效果：上下滑到尽头时内容拉伸并回弹
    .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
  }

  @Builder
  option(label: string, value: DeviceOverride) {
    Button(label)
      .fontSize(Theme.FS_SMALL)
      .layoutWeight(1)
      .height(38)
      .backgroundColor(this.override === value ? Theme.PRIMARY : Theme.CARD)
      .fontColor(this.override === value ? Theme.ON_PRIMARY : Theme.TEXT_SECONDARY)
      .border({ width: 1, color: this.override === value ? Theme.PRIMARY : Theme.DIVIDER })
      .borderRadius(Theme.RADIUS_MD)
      .onClick(() => { this.choose(value); })
  }

  @Builder
  themeOption(label: string, value: string) {
    Button(label)
      .fontSize(Theme.FS_SMALL)
      .layoutWeight(1)
      .height(38)
      .backgroundColor(this.themeMode === value ? Theme.PRIMARY : Theme.CARD)
      .fontColor(this.themeMode === value ? Theme.ON_PRIMARY : Theme.TEXT_SECONDARY)
      .border({ width: 1, color: this.themeMode === value ? Theme.PRIMARY : Theme.DIVIDER })
      .borderRadius(Theme.RADIUS_MD)
      .onClick(() => { this.chooseTheme(value); })
  }

  @Builder
  languageOption(label: string, value: string) {
    Button(label)
      .fontSize(Theme.FS_SMALL)
      .layoutWeight(1)
      .height(38)
      .backgroundColor(this.language === value ? Theme.PRIMARY : Theme.CARD)
      .fontColor(this.language === value ? Theme.ON_PRIMARY : Theme.TEXT_SECONDARY)
      .border({ width: 1, color: this.language === value ? Theme.PRIMARY : Theme.DIVIDER })
      .borderRadius(Theme.RADIUS_MD)
      .onClick(() => { this.chooseLanguage(value); })
  }

  @Builder
  infoRow(label: string, value: string) {
    Row() {
      Text(label)
        .fontSize(Theme.FS_SMALL)
        .fontColor(Theme.TEXT_SECONDARY)
        .width(80)
      Text(value)
        .fontSize(Theme.FS_SMALL)
        .fontColor(Theme.TEXT)
        .layoutWeight(1)
    }
    .width('100%')
    .padding({ top: 4, bottom: 4 })
  }

  @Builder
  statItem(label: string, value: number) {
    Column() {
      Text(value.toString())
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor(Theme.PRIMARY)
      Text(label)
        .fontSize(Theme.FS_TINY)
        .fontColor(Theme.TEXT_SECONDARY)
        .margin({ top: 2 })
    }
    .layoutWeight(1)
  }
}

// ============ 功能说明：折叠分节，承接主界面迁出的全部说明 ============
interface HelpTopic {
  key: string;
  title: string;
  body: string;
}

@Component
export struct HelpPanel {
  @StorageProp('flownote_lang') language: string = 'zh-CN';
  @State openKey: string = '';

  private topics(): HelpTopic[] {
    return [
      {
        key: 'capture',
        title: t("采集与识别"),
        body: t("采集前可先选择本节属于「课堂内」还是「课下」，该场景会贯穿笔记、资料、目标、画像与计划。\n\n") +
          t("拍照与相册选图经端侧 OCR 识别为文字；语音经端侧离线语音识别实时转写；手写批注保存为图片笔记。") +
          t("识别结果可能不完整，可在笔记页手动修正。\n\n") +
          t("「采集后翻译」由云端大模型生成译文，译文单独记为「待核对」笔记，可与原文对照阅读；") +
          t("未配置云端时不会产生译文。\n\n") +
          t("「课下导入」中，PDF / Word / PPT 由端侧解析文字（扫描件 PDF 自动逐页 OCR，最多前 12 页）；") +
          t("音视频通过系统能力读取元数据，内容转写需云端大模型支持音频转写接口，") +
          t("不支持或未配置时会明确提示并暂不开放。")
      },
      {
        key: 'notes',
        title: t("笔记与确认入库"),
        body: t("每条笔记标注来源、时间码、场景、置信度与校验状态；存疑、低置信度会标为「待确认」。\n\n") +
          t("逐条点「确认无误并入库」或「我要修正」后，记录才写入本机已确认记录数据库并参与画像统计；") +
          t("未确认、待确认的记录不会影响画像。入库状态可见、可撤销，修正会留下历史记录；") +
          t("术语标签在入库时由端侧 NLP 静默补齐。\n\n") +
          t("场景可在采集页切换，笔记会继承当前会话场景。开启「原文-译文对照阅读」后，") +
          t("译文笔记会与对应原文并排展示。")
      },
      {
        key: 'relay',
        title: t("跨设备接力"),
        body: t("学习任务打包后在设备间迁移：手机适合采集、平板适合整理、电脑适合桌面复盘。\n\n") +
          t("接力包按官方约束限制在 100KB 内，超出时会降级为仅传递任务标识；同时记录阅读位置，") +
          t("切换设备后自动回到上次看到的地方。接力数据可发布到分布式数据对象，供其他设备同步，") +
          t("需双端同账号、开启 WLAN/蓝牙并完成组网。\n\n") +
          t("系统级跨设备接续需两台登录同一华为账号、开启 WLAN/蓝牙与「多设备协同 > 接续」的真机，") +
          t("模拟器不支持；设备识别与手动校正可在「设置」中调整。")
      },
      {
        key: 'review',
        title: t("复习与间隔重复"),
        body: t("复习卡由已核对 / 已修正的笔记生成；存疑、低置信度或被修正过的内容单独生成「错题卡」。\n\n") +
          t("间隔重复自动排程：标记「已掌握」后按 1 天 → 3 天 → 间隔 × 难度因子递增；") +
          t("「需巩固」则 1 小时后重排。掌握度与排程会持久化保存。\n\n") +
          t("「只看今日到期」可只显示到期卡片；复习提醒受开关控制，关闭后不再发送系统通知与桌面提醒，") +
          t("开启后可手动立即发送提醒，并在桌面元服务卡片查看待复习数量。")
      },
      {
        key: 'profile',
        title: t("画像与规划问答"),
        body: t("画像由已确认入库记录、上传资料与本机复习反馈确定性统计生成，不是云端模型推理；") +
          t("包含学习偏向（VARK，由记录方式推断）、课程分布、知识点热度、薄弱环节、掌握度、学习时段、") +
          t("课堂/课下分布、资料偏好八个维度，页面可查看各维度「数据口径」。\n\n") +
          t("画像以 JSON 快照保存在本机并附版本签名，云端调用读取约 300~500 字紧凑上下文，") +
          t("签名不变时不重算、不重传原始笔记；确认、上传或反馈变化后自动重算。\n\n") +
          t("样本不足 3 条（已确认记录 + 资料）时画像与建议可能不稳定。VARK 可手动校准，") +
          t("校准只影响排序与注入，不改动原始证据。\n\n") +
          t("学习规划问答由云端大模型生成，回答标注「云端生成」并列出引用维度与调用的端侧技能，") +
          t("原始笔记不会随问答上传；「有用 / 无用」反馈会回流调整相关维度权重。") +
          t("启用端侧技能辅助后，云端可决定调用端侧 OCR、分词、统计等技能，") +
          t("模型不支持工具调用时自动降级为纯文本回答。")
      },
      {
        key: 'doubt',
        title: t("疑难发现"),
        body: t("在笔记页对某条记录点「结合画像找疑点」，云端大模型结合本机画像给出最多 3 条疑点。") +
          t("每条都必须引用笔记原文片段并通过逐字校验，通不过的会被丢弃。\n\n") +
          t("采纳后该笔记标为「待确认」并留下修正痕迹，复习页据此生成错题卡；") +
          t("忽略或采纳都会回流调整画像维度权重并触发快照重算。云端未开启、配置不全或调用失败时，") +
          t("自动改用端侧多信号加权（疑问/转折词、低置信度与存疑标记、术语低频/未确认、复习遗忘记录），") +
          t("保留原文定位校验、去重与 Top N 排序，界面如实标注「端侧规则与学习统计」。")
      },
      {
        key: 'material',
        title: t("资料整理"),
        body: t("资料库支持粘贴纯文本，也支持从文件导入 PDF / Word / PPT / TXT / MD 并由端侧解析为文本；") +
          t("扫描件与图片内文字无法直接提取（PDF 会自动 OCR，仍失败会弹窗提示）。\n\n") +
          t("点「一键分类资料」后，云端结合画像（可选联网检索）输出分类结果，并逐条校验资料 id，") +
          t("禁止编造条目；分类名可改、条目可移出，须点「保存分类结果」才写回。\n\n") +
          t("联网检索默认使用内置必应 RSS（无需 Key），可在「设置 → 在线大模型」下方自配 GET ?q= 端点并优先使用，") +
          t("自定义端点不可用时如实提示失败、不再自动回退内置必应；均失败时标注「未联网检索」。外文资料的中文摘要与术语对照由云端生成，") +
          t("仅供参考、未经事实核验。云端不可用时改用端侧 NlpService 分词（失败回退正则+停用词）") +
          t("做 TF-IDF 关键词权重与余弦/Jaccard 聚簇归类，并为长文本生成抽取式摘要（2~3 句）、") +
          t("提示疑似重复资料，标注「端侧关键词聚簇/抽取式摘要」；分类仍需用户确认后写回。")
      },
      {
        key: 'goal',
        title: t("目标与计划"),
        body: t("在「资料」页的「目标与计划」中设置周期、科目、课堂/课下场景与每次时长；") +
          t("云端按画像生成计划并强制分为【课堂内】与【课下】两段，计划落盘可回看。") +
          t("云端不可用时改用确定性「本地排期算法」：结合目标周期/时长/科目/场景、") +
          t("ReviewScheduler 到期卡与高 lapses 遗忘卡、画像薄弱维度，按时间预算拆分") +
          t("课堂内（轻量采集/存疑）与课下（到期复习→遗忘疑点→未确认入库→新资料阅读）任务。")
      },
      {
        key: 'llm',
        title: t("在线大模型与技能编排"),
        body: t("主推理采用云端 API 大模型，在「设置 → 在线大模型」中填写兼容 OpenAI /chat/completions ") +
          t("协议的服务地址、API Key 与模型名。端侧模型仅承担识图、语音、分词等辅助感知。") +
          t("开关关闭或配置不全时不会发出任何网络请求；无网、鉴权失败、限流等都会返回可读错误，不填充假数据。\n\n") +
          t("密钥通过系统安全存储（Asset Store）加密保存在本机，不写入 Preferences，可随时清除。\n\n") +
          t("端侧技能采用 Registry + 两阶段编排：把 OCR、分词实体抽取、TTS 朗读、本机笔记统计登记为技能，") +
          t("由云端模型决定是否调用，App 在本地执行后回传结果，再由云端生成回答；") +
          t("模型不支持工具调用时自动降级为纯文本回答。")
      },
      {
        key: 'ai',
        title: t("AI 能力来源与数据说明"),
        body: t("端侧模型（由 HarmonyOS 提供，离线运行、数据不出设备）：Core Vision Kit 文字识别 OCR、") +
          t("Core Speech Kit 语音识别与朗读、Natural Language Kit 中文分词与实体抽取。\n\n") +
          t("端侧规则代码（非模型）：来源引用补齐、置信度判定、错题卡分类、复习卡固定句式出题、") +
          t("八维画像与紧凑上下文统计、资料分类 id 校验、计划本地排期算法、疑点多信号加权、") +
          t("资料 TF-IDF 聚簇与抽取式摘要、导入音频端侧离线转写（writeAudio 喂流）。\n\n") +
          t("云端大模型（用户自行配置）：学习规划问答、疑点推理、资料整理、目标计划与外文摘要，") +
          t("所有云端输出均标注「云端生成」。\n\n") +
          t("会话、修正历史、接力包、掌握度、画像快照、已确认记录、资料库、目标与计划等均保存在本机；") +
          t("云端只接收紧凑画像、用户主动选择的那一条记录文本、资料标题与摘录及可选的检索关键词。\n\n") +
          t("「设置」中两档清除均需二次确认且只作用于本机：「清除所有信息」清空全部数据；") +
          t("「删除笔记、接力与复习进度」只清学习过程数据，保留资料、目标、画像校准与配置。")
      }
    ];
  }

  build() {
    Scroll() {
      Column() {
        // 与其他菜单一致：第一行显示面板标题
        Text(t("功能说明"))
          .fontSize(Theme.FS_H2)
          .fontWeight(FontWeight.Bold)
          .fontColor(Theme.TEXT)
          .width('100%')
          .margin({ bottom: Theme.SP_MD })

        // 原生分组列表风格：白色圆角卡片承载折叠项，行间为内缩细分割线
        Column() {
          ForEach(this.topics(), (item: HelpTopic, index: number) => {
            Column() {
              Row() {
                Text(item.title)
                  .fontSize(Theme.FS_BODY)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(Theme.TEXT)
                  .layoutWeight(1)
                SymbolGlyph($r('sys.symbol.chevron_right'))
                  .fontSize(16)
                  .fontColor([Theme.TEXT_HINT])
                  .rotate({ angle: this.openKey === item.key ? 90 : 0 })
                  .animation({ duration: 240, curve: Curve.EaseInOut })
              }
              .width('100%')
              .height(56)
              .padding({ left: Theme.SP_LG, right: Theme.SP_LG })
              .alignItems(VerticalAlign.Center)
              .onClick(() => {
                this.openKey = this.openKey === item.key ? '' : item.key;
              })

              if (this.openKey === item.key) {
                // 展开内容直接显示在白色卡片内，与原生列表副文本风格一致
                Text(item.body)
                  .fontSize(Theme.FS_SMALL)
                  .fontColor(Theme.TEXT_SECONDARY)
                  .lineHeight(20)
                  .width('100%')
                  .padding({ left: Theme.SP_LG, right: Theme.SP_LG, bottom: Theme.SP_LG })
                  .transition(TransitionEffect.OPACITY.animation({ duration: 200, curve: Curve.EaseOut }))
              }

              if (index < this.topics().length - 1) {
                Divider()
                  .strokeWidth(0.5)
                  .color(Theme.DIVIDER)
                  .margin({ left: Theme.SP_LG })
              }
            }
            .width('100%')
          }, (item: HelpTopic) => item.key)
        }
        .width('100%')
        .backgroundColor(Theme.CARD)
        .borderRadius(Theme.RADIUS_LG)
        .clip(true)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding(Theme.SP_LG)
    }
    .opacity(this.language.length >= 0 ? 1 : 1)
    .width('100%')
    .height('100%')
    // 选项全部折叠时内容顶部对齐，不再垂直居中
    .align(Alignment.Top)
    // 官方原生弹簧边缘效果：上下滑到尽头时内容拉伸并回弹
    .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
  }
}

// ============ 关于 ============
@Builder
export function AboutPanel($$: PanelLocale) {
  Scroll() {
    Column() {
      // 与其他菜单一致：第一行显示面板标题
      Text(panelText($$.language, "关于"))
        .fontSize(Theme.FS_H2)
        .fontWeight(FontWeight.Bold)
        .fontColor(Theme.TEXT)
        .width('100%')
        .margin({ bottom: Theme.SP_MD })

      Text(panelText($$.language, "接力式 AI 学习流"))
        .fontSize(Theme.FS_TITLE)
        .fontWeight(FontWeight.Bold)
        .fontColor(Theme.PRIMARY)
        .width('100%')
      Text(panelText($$.language, "FlowNote · 让学习跨设备不中断"))
        .fontSize(Theme.FS_SMALL)
        .fontColor(Theme.TEXT_SECONDARY)
        .width('100%')
        .margin({ top: 4, bottom: Theme.SP_LG })

      AboutRow($$, "版本", APP_VERSION)
      AboutRow($$, "运行平台", 'HarmonyOS NEXT 7.0（API 26）')
      AboutRow($$, "核心能力", "端侧 OCR / 语音 / 朗读 / 分词实体、手写批注、跨设备接力、八维画像与饼图（本机快照）、确认入库数据库、资料整理与目标计划、课堂/课下场景、云端大模型规划问答与疑点发现")

      Divider().color(Theme.DIVIDER).margin({ top: Theme.SP_LG, bottom: Theme.SP_LG })

      Text(panelText($$.language, "AI 说明"))
        .fontSize(Theme.FS_BODY)
        .fontWeight(FontWeight.Medium)
        .fontColor(Theme.TEXT)
        .width('100%')
        .margin({ bottom: 4 })
      Text(panelText($$.language, "端侧模型：OCR（Core Vision Kit）、语音识别与朗读（Core Speech Kit）、") +
        panelText($$.language, "中文分词与实体抽取（Natural Language Kit），均离线运行、数据不出设备；") +
        panelText($$.language, "在两阶段编排中作为可被云端调用的端侧技能。") +
        panelText($$.language, "端侧统计：八维学习者画像只由已确认入库记录、上传资料与本机复习反馈确定性统计生成，") +
        panelText($$.language, "以 JSON 快照落盘并附版本签名，云端只读取 300~500 字紧凑上下文，非模型推理。") +
        panelText($$.language, "规则与统计代码：来源补齐、置信度判定、错题卡分类、出题句式、画像统计、资料分类 id 校验、计划本地排期算法、疑点多信号加权、资料 TF-IDF 聚簇与抽取式摘要、音频离线转写切片；") +
        panelText($$.language, "笔记页「端侧整理」与「核对提示」已移除。") +
        panelText($$.language, "云端大模型：由用户自行接入兼容 OpenAI 协议的 API，负责学习规划问答、结合画像的疑难点发现、") +
        panelText($$.language, "资料整理、目标计划与外文摘要；所有云端输出在界面标注「云端生成」，") +
        panelText($$.language, "并列出引用的画像维度与调用的端侧技能。云端可随时关闭，关闭后不发起任何请求。"))
        .fontSize(Theme.FS_SMALL)
        .fontColor(Theme.TEXT_SECONDARY)
        .width('100%')

      Text(panelText($$.language, "团队成员：孟科企、曹家齐"))
        .fontSize(Theme.FS_SMALL)
        .fontColor(Theme.TEXT_HINT)
        .width('100%')
        .margin({ top: Theme.SP_LG })

      Text(panelText($$.language, "负责人邮箱：mengkeqi@mails.neu.edu.cn"))
        .fontSize(Theme.FS_SMALL)
        .fontColor(Theme.TEXT_HINT)
        .width('100%')
        .margin({ top: Theme.SP_LG })

      Text(panelText($$.language, "第二十届全国大学生软件创新大赛作品，赛题一：AI 赋能学习生产力——面向移动终端的场景创新"))
        .fontSize(Theme.FS_SMALL)
        .fontColor(Theme.TEXT_HINT)
        .width('100%')
        .margin({ top: Theme.SP_LG })
    }
    .width('100%')
    .padding(Theme.SP_LG)
  }
  .opacity($$.language.length >= 0 ? 1 : 1)
  .width('100%')
  .height('100%')
  // 官方原生弹簧边缘效果：上下滑到尽头时内容拉伸并回弹
  .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
}

@Builder
function AboutRow(locale: PanelLocale, label: string, value: string) {
  Row() {
    Text(panelText(locale.language, label))
      .fontSize(Theme.FS_SMALL)
      .fontColor(Theme.TEXT_SECONDARY)
      .width(80)
    Text(panelText(locale.language, value))
      .fontSize(Theme.FS_SMALL)
      .fontColor(Theme.TEXT)
      .layoutWeight(1)
  }
  .width('100%')
  .padding({ top: 5, bottom: 5 })
}
