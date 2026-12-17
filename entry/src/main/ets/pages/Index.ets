// Index.ets
// 主入口：左上角菜单（提示/设置/大模型/关于/帮助）+ 底部六 Tab。
// 主界面只保留核心功能，说明性文字统一收进菜单面板（见 AppPanels.ets）。

import { StudySession } from '../model/DataModels';
// AppStorage 键使用字符串字面量，避免常量表达式在装饰器中的兼容问题
import { SeedData } from '../model/SeedData';
import { StorageService } from '../model/StorageService';
import { DeviceTypeService, DeviceOverride } from '../model/DeviceTypeService';
import { AppStateKeys } from '../model/AppState';
import { Theme } from '../components/Theme';
import { TipsPanel, SettingsPanel, HelpPanel, AboutPanel } from '../components/AppPanels';
import { LLMSettingsPanel } from '../components/LLMSettingsPanel';
import { CapturePage } from './CapturePage';
import { NotesPage } from './NotesPage';
import { RelayPage } from './RelayPage';
import { ReviewPage } from './ReviewPage';
import { ProfilePage } from './ProfilePage';
import { LibraryPage } from './LibraryPage';

@Entry
@Component
struct Index {
  @State currentTab: number = 0;
  @State showPanel: boolean = false;
  @State panelType: string = 'tips';
  @StorageLink('flownote_sessions') sessions: StudySession[] = [];
  @StorageLink('flownote_active_id') activeId: string = '';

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

    // 首次启动：初始化测试数据集（会话标题带「【测试数据集】」前缀，明确标注为演示数据）
    if (this.sessions.length === 0) {
      const demos: StudySession[] = SeedData.createDemoSessions();
      // 设备字段按自动识别结果写入，避免在平板/电脑上仍显示"手机"
      const label: string = DeviceTypeService.categoryLabel(profile.autoCategory);
      for (const s of demos) {
        s.device = label;
      }
      this.sessions = demos;
      this.activeId = demos[0].id;
      StorageService.saveSessions(this.sessions);
    } else if (this.activeId.length === 0) {
      this.activeId = this.sessions[0].id;
    }
  }

  // 打开某个菜单面板
  private openPanel(type: string): void {
    this.panelType = type;
    this.showPanel = true;
  }

  // 菜单项（左上角按钮点击弹出）
  private menuItems(): MenuElement[] {
    return [
      { value: '提示', action: () => { this.openPanel('tips'); } },
      { value: '设置', action: () => { this.openPanel('settings'); } },
      { value: '大模型', action: () => { this.openPanel('llm'); } },
      { value: '关于', action: () => { this.openPanel('about'); } },
      { value: '帮助', action: () => { this.openPanel('help'); } }
    ];
  }

  build() {
    Column() {
      // 顶部品牌栏（左侧菜单按钮）
      Row() {
        Text('☰')
          .fontSize(22)
          .fontColor(Color.White)
          .padding({ left: 2, right: Theme.SP_MD, top: 4, bottom: 4 })
          .bindMenu(this.menuItems())
        Text('接力式 AI 学习流')
          .fontSize(Theme.FS_TITLE)
          .fontWeight(FontWeight.Bold)
          .fontColor(Color.White)
          .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .padding({ left: Theme.SP_LG, right: Theme.SP_LG, top: Theme.SP_LG, bottom: Theme.SP_LG })
      .backgroundColor(Theme.PRIMARY_DARK)

      Tabs({ barPosition: BarPosition.End, index: this.currentTab }) {
        TabContent() {
          CapturePage({ onGoNotes: () => { this.currentTab = 1; } })
        }
        .tabBar(this.tabBuilder(0, '采集'))

        TabContent() {
          NotesPage({ onGoLibrary: () => { this.currentTab = 5; } })
        }
        .tabBar(this.tabBuilder(1, '笔记'))

        TabContent() {
          RelayPage({ onGoReview: () => { this.currentTab = 3; } })
        }
        .tabBar(this.tabBuilder(2, '接力'))

        TabContent() {
          ReviewPage({ onGoNotes: () => { this.currentTab = 1; } })
        }
        .tabBar(this.tabBuilder(3, '复习'))

        TabContent() {
          ProfilePage()
        }
        .tabBar(this.tabBuilder(4, '画像'))

        TabContent() {
          LibraryPage()
        }
        .tabBar(this.tabBuilder(5, '资料'))
      }
      .width('100%')
      .layoutWeight(1)
      .barHeight(64)
      .backgroundColor(Theme.CARD)
      // 让 Tab 栏背景延伸进底部手势条区域，消除底部白色断层
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
      .onChange((index: number) => { this.currentTab = index; })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Theme.BG)
    .bindSheet($$this.showPanel, this.panelBuilder(), {
      // 提示/关于内容较少，用中等高度避免大片留白；设置/帮助/大模型内容多，用大高度
      height: (this.panelType === 'tips' || this.panelType === 'about')
        ? SheetSize.MEDIUM : SheetSize.LARGE,
      showClose: true,
      dragBar: true
    })
  }

  @Builder
  panelBuilder() {
    Column() {
      if (this.panelType === 'settings') {
        SettingsPanel()
      } else if (this.panelType === 'llm') {
        LLMSettingsPanel()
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
  }

  @Builder
  tabBuilder(index: number, name: string) {
    Column() {
      // 用文字符号代替图标资源，保证零资源依赖也能运行
      Text(this.tabSymbol(index))
        .fontSize(20)
        .fontColor(this.currentTab === index ? Theme.PRIMARY : Theme.TEXT_HINT)
      Text(name)
        .fontSize(Theme.FS_TINY)
        .fontColor(this.currentTab === index ? Theme.PRIMARY : Theme.TEXT_HINT)
        .margin({ top: 2 })
    }
    .width('100%')
    .height(56)
    .justifyContent(FlexAlign.Center)
  }

  private tabSymbol(index: number): string {
    if (index === 0) {
      return '◎';
    }
    if (index === 1) {
      return '≡';
    }
    if (index === 2) {
      return '⇄';
    }
    if (index === 3) {
      return '★';
    }
    if (index === 4) {
      return '◔';
    }
    return '▤';
  }
}
