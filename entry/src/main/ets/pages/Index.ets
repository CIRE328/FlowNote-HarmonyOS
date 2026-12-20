// Index.ets
// 主入口：居中标题顶栏 + 左上角原生菜单 + 底部六 Tab。
// 视觉使用 HarmonyOS 原生浅色 + 品牌蓝，深色模式由颜色资源自动适配。

import { t } from '../model/I18nService';
import { StudySession } from '../model/DataModels';
// AppStorage 键使用字符串字面量，避免常量表达式在装饰器中的兼容问题
import { SeedData } from '../model/SeedData';
import { StorageService } from '../model/StorageService';
import { DeviceTypeService, DeviceOverride, DeviceCategory } from '../model/DeviceTypeService';
import { AppStateKeys } from '../model/AppState';
import { Theme } from '../components/Theme';
import { TipsPanel, SettingsPanel, HelpPanel, AboutPanel } from '../components/AppPanels';
import { CapturePage } from './CapturePage';
import { NotesPage } from './NotesPage';
import { RelayPage } from './RelayPage';
import { ReviewPage } from './ReviewPage';
import { ProfilePage } from './ProfilePage';
import { LibraryPage } from './LibraryPage';
import { curves, SymbolGlyphModifier } from '@kit.ArkUI';
import { HdsTabs, hdsMaterial } from '@kit.UIDesignKit';

const PAGE_TITLES: string[] = [
  t("学习采集"), t("结构化笔记"), t("跨设备接力"), t("复习闭环"), t("学习者画像"), t("资料与目标")
];

@Entry
@Component
struct Index {
  @StorageProp('flownote_lang') language: string = 'zh-CN';
  @State currentTab: number = 0;
  @State showPanel: boolean = false;
  @State panelType: string = 'tips';
  @State menuOpen: boolean = false;
  // 菜单按钮按压/拖动交互态：驱动克制光晕与跟手微位移/形变，松手后由弹簧动画回位
  @State menuPressed: boolean = false;
  @State dragX: number = 0;
  @State dragY: number = 0;
  @State dragSX: number = 1;
  @State dragSY: number = 1;
  @State dragRot: number = 0;
  @StorageLink('flownote_sessions') sessions: StudySession[] = [];
  @StorageLink('flownote_active_id') activeId: string = '';
  // 沉浸式布局下的安全避让高度（px，由 EntryAbility 从窗口避让区域读取）
  @StorageLink('flownote_avoid_top_px') avoidTopPx: number = 0;
  @StorageLink('flownote_avoid_bottom_px') avoidBottomPx: number = 0;

  aboutToAppear(): void {
    // 设备识别与接力相关的 AppStorage 键预初始化，保证 @StorageLink 有值。
    // 关键：仅在键不存在时才初始化，避免覆盖 EntryAbility.onCreate 中
    // 应用接续已恢复的 continue_device / relay_status 等结果。
    const profile = DeviceTypeService.detect();
    if (!AppStorage.has(AppStateKeys.DEVICE_CATEGORY)) {
      AppStorage.setOrCreate(AppStateKeys.DEVICE_CATEGORY, profile.autoCategory);
    }
    if (!AppStorage.has(AppStateKeys.DEVICE_OVERRIDE)) {
      AppStorage.setOrCreate(AppStateKeys.DEVICE_OVERRIDE, DeviceOverride.AUTO);
    }
    if (!AppStorage.has(AppStateKeys.DEVICE_RAW_TYPE)) {
      AppStorage.setOrCreate(AppStateKeys.DEVICE_RAW_TYPE, profile.rawType);
    }
    if (!AppStorage.has(AppStateKeys.DEVICE_FOLD_LABEL)) {
      AppStorage.setOrCreate(AppStateKeys.DEVICE_FOLD_LABEL, profile.foldLabel);
    }
    if (!AppStorage.has('flownote_continue_device')) {
      AppStorage.setOrCreate('flownote_continue_device', '');
    }
    if (!AppStorage.has(AppStateKeys.RELAY_STATUS)) {
      AppStorage.setOrCreate(AppStateKeys.RELAY_STATUS, '');
    }
    if (!AppStorage.has('flownote_avoid_top_px')) {
      AppStorage.setOrCreate('flownote_avoid_top_px', 0);
    }
    if (!AppStorage.has('flownote_avoid_bottom_px')) {
      AppStorage.setOrCreate('flownote_avoid_bottom_px', 0);
    }

    // 首次启动：初始化测试数据集（会话标题带「【测试数据集】」前缀，明确标注为演示数据）
    // 只在从未播种过演示数据时写入，避免用户清除全部信息/删除笔记后重启又被演示数据回灌
    if (this.sessions.length === 0) {
      this.seedDemoIfNeeded(profile.autoCategory);
    } else if (this.activeId.length === 0) {
      this.activeId = this.sessions[0].id;
    }
  }

  private async seedDemoIfNeeded(autoCategory: DeviceCategory): Promise<void> {
    const seeded: string = await StorageService.getString('flownote_demo_seeded', '');
    if (seeded === '1') {
      return;
    }
    // 用户可能在等待期间已经采集了笔记，此时不再灌入演示数据
    if (this.sessions.length > 0) {
      await StorageService.putString('flownote_demo_seeded', '1');
      return;
    }
    const demos: StudySession[] = SeedData.createDemoSessions();
    // 设备字段按自动识别结果写入，避免在平板/电脑上仍显示"手机"
    const label: string = DeviceTypeService.categoryLabel(autoCategory);
    for (const s of demos) {
      s.device = label;
    }
    this.sessions = demos;
    this.activeId = demos[0].id;
    await StorageService.saveSessions(this.sessions);
    await StorageService.putString('flownote_demo_seeded', '1');
  }

  // 打开某个菜单面板
  private openPanel(type: string): void {
    this.menuOpen = false;
    this.panelType = type;
    this.showPanel = true;
  }

  // 菜单项（左上角按钮点击弹出）：设置 - 快速上手 - 功能说明 - 关于
  private menuItems(): MenuElement[] {
    return [
      {
        value: t("设置"),
        symbolIcon: new SymbolGlyphModifier($r('sys.symbol.gearshape')),
        action: () => { this.openPanel('settings'); }
      },
      {
        value: t("快速上手"),
        symbolIcon: new SymbolGlyphModifier($r('sys.symbol.lightbulb')),
        action: () => { this.openPanel('tips'); }
      },
      {
        value: t("功能说明"),
        symbolIcon: new SymbolGlyphModifier($r('sys.symbol.info_circle')),
        action: () => { this.openPanel('help'); }
      },
      {
        value: t("关于"),
        symbolIcon: new SymbolGlyphModifier($r('sys.symbol.questionmark_circle')),
        action: () => { this.openPanel('about'); }
      }
    ];
  }

  // 菜单按钮展开 / 收起：三横线弹簧形变为「×」
  private toggleMenu(): void {
    animateTo({ duration: 280, curve: curves.springMotion(0.42, 0.85) }, () => {
      this.menuOpen = !this.menuOpen;
    });
  }

  private closeMenu(): void {
    animateTo({ duration: 240, curve: curves.springMotion(0.42, 0.85) }, () => {
      this.menuOpen = false;
    });
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      HdsTabs({ barPosition: BarPosition.End, index: this.currentTab }) {
        TabContent() {
          CapturePage({ onGoNotes: () => { this.currentTab = 1; } })
        }
        .tabBar(this.tabBarItem(0, t("采集")))

        TabContent() {
          NotesPage({ onGoLibrary: () => { this.currentTab = 5; } })
        }
        .tabBar(this.tabBarItem(1, t("笔记")))

        TabContent() {
          RelayPage({ onGoReview: () => { this.currentTab = 3; } })
        }
        .tabBar(this.tabBarItem(2, t("接力")))

        TabContent() {
          ReviewPage({ onGoNotes: () => { this.currentTab = 1; } })
        }
        .tabBar(this.tabBarItem(3, t("复习")))

        TabContent() {
          ProfilePage()
        }
        .tabBar(this.tabBarItem(4, t("画像")))

        TabContent() {
          LibraryPage()
        }
        .tabBar(this.tabBarItem(5, t("资料")))
      }
      .width('100%')
      .height('100%')
      .vertical(false)
      .barOverlap(true)
      .backgroundColor(Theme.BG)
      // 原生线性渐变模糊（对应官方标题栏“渐变模糊”规范）：顶部模糊最强，向下逐渐消退，
      // 顶部不使用任何底色，仅通过越来越重的模糊保证标题可读并与内容自然衔接
      .linearGradientBlur(40, {
        fractionStops: [[1, 0], [0.7, 0.08], [0, 0.14]],
        direction: GradientDirection.Bottom
      })
      // 鸿蒙官方悬浮胶囊页签样式：原生沉浸光感材质 + 渐变遮罩 + 官方默认尺寸与底部间距
      .barFloatingStyle({
        barBottomMargin: Theme.TAB_BAR_MARGIN,
        gradientMask: {
          maskColor: Theme.TAB_GRADIENT_MASK,
          maskHeight: 92
        },
        systemMaterialEffect: {
          materialType: hdsMaterial.MaterialType.IMMERSIVE,
          materialLevel: hdsMaterial.MaterialLevel.ADAPTIVE
        }
      })
      .onChange((index: number) => {
        this.currentTab = index;
        // 每次切换到画像页（索引 4）时通知画像页自动刷新一次
        if (index === 4) {
          const rev: number = AppStorage.get<number>('flownote_profile_enter_rev') ?? 0;
          AppStorage.setOrCreate('flownote_profile_enter_rev', rev + 1);
        }
        // 每次切换到资料页（索引 5）时刷新资料列表
        if (index === 5) {
          const libRev: number = AppStorage.get<number>('flownote_library_enter_rev') ?? 0;
          AppStorage.setOrCreate('flownote_library_enter_rev', libRev + 1);
        }
      })

      this.topHeader()
    }
    .opacity(this.language.length >= 0 ? 1 : 1)
    .width('100%')
    .height('100%')
    .backgroundColor(Theme.BG)
    .bindSheet($$this.showPanel, this.panelBuilder(), {
      // 提示/关于内容较少，用中等高度避免大片留白；设置/帮助/大模型内容多，用大高度
      height: (this.panelType === 'tips' || this.panelType === 'about')
        ? SheetSize.MEDIUM : SheetSize.LARGE,
      showClose: true,
      dragBar: true,
      preferType: SheetType.BOTTOM,
      backgroundColor: Theme.CARD
    })
  }

  // 顶部强调型大标题悬浮栏：左对齐大标题 + 最右侧圆形菜单按钮。
  // 遵循官方标题栏规范：Title_L（30vp Bold）大标题、标题区 72vp（含顶部 8vp 内边距），
  // 顶部不设底色，只依赖内容层的线性渐变模糊（linearGradientBlur），内容上滑时模糊逐渐加重。
  @Builder
  topHeader() {
    Column() {
      Row() {
        Text(PAGE_TITLES[this.currentTab])
          .fontSize(30)
          .fontWeight(FontWeight.Bold)
          .fontColor(Theme.TEXT)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        this.menuButton()
      }
      .width('100%')
      .height(Theme.HEADER_HEIGHT)
      .alignItems(VerticalAlign.Center)
      // 顶部 8vp 内边距（官方强调型标题栏规格），使标题与菜单按钮整体下移并与状态栏拉开距离
      .padding({ left: Theme.SP_LG, right: Theme.SP_LG, top: 8 })
    }
    .width('100%')
    .height(px2vp(this.avoidTopPx) + Theme.HEADER_HEIGHT + Theme.HEADER_FADE)
    .padding({ top: px2vp(this.avoidTopPx) })
    .backgroundColor(Color.Transparent)
  }

  // 底部页签项：HdsTabs 自定义页签内容（胶囊容器、材质、尺寸由官方组件负责）
  @Builder
  tabBarItem(index: number, name: string) {
    Column() {
      Row() {
        SymbolGlyph(this.tabIcon(index, this.currentTab === index))
          .fontSize(24)
          .fontColor([this.currentTab === index ? Theme.PRIMARY : Theme.TEXT])
          .scale({
            x: this.currentTab === index ? 1.06 : 1,
            y: this.currentTab === index ? 1.06 : 1
          })
          .animation({ duration: 280, curve: curves.springMotion(0.4, 0.8) })
      }
      .width('100%')
      .height(26)
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)

      Text(name)
        .fontSize(12)
        .minFontSize(9)
        .maxFontSize(12)
        .maxLines(1)
        .heightAdaptivePolicy(TextHeightAdaptivePolicy.MIN_FONT_SIZE_FIRST)
        .lineHeight(16)
        .height(16)
        .width('100%')
        .textAlign(TextAlign.Center)
        .fontColor(this.currentTab === index ? Theme.PRIMARY : Theme.TEXT)
        .fontWeight(this.currentTab === index ? FontWeight.Medium : FontWeight.Normal)
        .margin({ top: 2 })
    }
    .layoutWeight(1)
    .height(50)
    // 轻微上移，抵消图标字形自身下偏，使“图标 + 文字”作为一个整体在胶囊内垂直居中
    .padding({ bottom: 4 })
    .alignItems(HorizontalAlign.Center)
    .justifyContent(FlexAlign.Center)
  }

  // 菜单按钮：鸿蒙原生圆形描边按钮 + 系统 Symbol 图标（收起时为四个点，展开时为原生返回图标）。
  // 动效参考官方“动画衔接 / 光感形变交互”：
  // 1) 原生 clickEffect 提供点击回弹；
  // 2) 按压后跟手拖动：由 responsiveSpringMotion 跟手驱动微小位移 + 沿拖动方向拉伸形变；
  // 3) 松手：springMotion 弹簧动画（继承离手速度）回到原位并恢复形变；
  // 4) 光晕改为低透明度径向渐变，仅在按压时轻微显现。
  @Builder
  menuButton() {
    Stack({ alignContent: Alignment.Center }) {
      // 克制的按压光晕
      Column()
        .width(50)
        .height(50)
        .borderRadius(25)
        .radialGradient({
          center: ['50%', '50%'],
          radius: 25,
          colors: [
            ['#1F0A59F7', 0],
            ['#0D0A59F7', 0.6],
            ['#000A59F7', 1]
          ]
        })
        .opacity(this.menuPressed ? 0.55 : 0)
        .scale({
          x: this.menuPressed ? 1.05 : 0.85,
          y: this.menuPressed ? 1.05 : 0.85
        })
        .animation({ duration: 300, curve: curves.springMotion(0.35, 0.8) })

      Button({ type: ButtonType.Circle, stateEffect: false }) {
        SymbolGlyph(this.menuOpen ? $r('sys.symbol.chevron_left') : $r('sys.symbol.dot_grid_2x2'))
          .fontSize(20)
          .fontColor([Theme.TEXT])
      }
      .width(40)
      .height(40)
      .backgroundColor(Theme.TAB_BG)
      .border({ width: 1, color: Theme.DIVIDER })
      // 官方原生点击回弹（轻量）
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.96 })
      .offset({ x: this.dragX, y: this.dragY })
      .scale({ x: this.dragSX, y: this.dragSY })
      .rotate({ angle: this.dragRot })
      .onTouch((event: TouchEvent) => { this.handleMenuTouch(event); })
      .onClick(() => { this.toggleMenu(); })
      .bindMenu(this.menuOpen, this.menuItems(), {
        placement: Placement.BottomRight,
        onDisappear: () => { this.closeMenu(); }
      })
    }
  }

  // 菜单按钮触摸处理：按压跟手位移/形变，松手弹簧回位
  private handleMenuTouch(event: TouchEvent): void {
    if (event.type === TouchType.Down) {
      this.menuPressed = true;
      return;
    }
    if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      this.resetMenuDrag();
      return;
    }
    if (event.type === TouchType.Move && event.touches.length > 0) {
      const touch = event.touches[0];
      // 按钮尺寸 40vp，中心为 (20, 20)；x/y 为相对按钮左上角的坐标
      const dx: number = touch.x - 20;
      const dy: number = touch.y - 20;
      const dist: number = Math.sqrt(dx * dx + dy * dy);
      const ratio: number = Math.min(dist, 60) / 60;
      const dirX: number = dist > 0.001 ? dx / dist : 0;
      const dirY: number = dist > 0.001 ? dy / dist : 0;
      // 沿拖动方向微位移（最多 6vp）
      const targetX: number = dirX * ratio * 6;
      const targetY: number = dirY * ratio * 6;
      // 沿拖动方向拉伸、垂直方向轻微压缩，形成弹性形变
      const ax: number = Math.abs(dx);
      const ay: number = Math.abs(dy);
      const sum: number = ax + ay + 0.001;
      const targetSX: number = 1 + 0.10 * ratio * (ax / sum) - 0.03 * ratio * (ay / sum);
      const targetSY: number = 1 + 0.10 * ratio * (ay / sum) - 0.03 * ratio * (ax / sum);
      const targetRot: number = Math.max(-4, Math.min(4, dx * 0.12));
      // 跟手阶段使用官方 responsiveSpringMotion 曲线
      this.getUIContext().animateTo({
        duration: 260,
        curve: curves.responsiveSpringMotion(0.25, 1)
      }, () => {
        this.dragX = targetX;
        this.dragY = targetY;
        this.dragSX = targetSX;
        this.dragSY = targetSY;
        this.dragRot = targetRot;
      });
    }
  }

  // 松手：使用官方 springMotion 离手弹簧曲线，继承跟手速度并自然回弹到原位
  private resetMenuDrag(): void {
    this.getUIContext().animateTo({
      duration: 420,
      curve: curves.springMotion(0.35, 0.7)
    }, () => {
      this.menuPressed = false;
      this.dragX = 0;
      this.dragY = 0;
      this.dragSX = 1;
      this.dragSY = 1;
      this.dragRot = 0;
    });
  }

  @Builder
  panelBuilder() {
    Column() {
      if (this.panelType === 'settings') {
        SettingsPanel()
      } else if (this.panelType === 'help') {
        HelpPanel()
      } else if (this.panelType === 'about') {
        AboutPanel()
      } else {
        TipsPanel()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Theme.CARD)
  }

  private tabIcon(index: number, active: boolean): Resource {
    if (index === 0) {
      return active ? $r('sys.symbol.camera_fill') : $r('sys.symbol.camera');
    }
    if (index === 1) {
      return active ? $r('sys.symbol.doc_text_fill') : $r('sys.symbol.doc_text');
    }
    if (index === 2) {
      return $r('sys.symbol.arrow_left_arrow_right');
    }
    if (index === 3) {
      return active ? $r('sys.symbol.star_fill') : $r('sys.symbol.star');
    }
    if (index === 4) {
      return active ? $r('sys.symbol.person_fill') : $r('sys.symbol.person');
    }
    return active ? $r('sys.symbol.folder_fill') : $r('sys.symbol.folder');
  }
}
