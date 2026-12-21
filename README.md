# FlowNote · 接力式 AI 学习流（HarmonyOS NEXT 可运行工程）

赛题一「AI 赋能学习生产力」参赛作品的可运行版本（当前版本 1.7.0）。工程为 HarmonyOS NEXT 原生应用（Stage 模型，最低 API 26.0.0 / HarmonyOS 7.0.0），可直接导入 DevEco Studio（26.0.0 或更新版本）编译运行。本应用适配华为直板手机、阔直板手机、大折叠、三折叠、阔折叠、平板电脑与鸿蒙笔记本电脑；已登录华为开发者网站申请发布签名，正在准备上架华为应用市场。

## 一、快速开始

1. 打开 DevEco Studio（需 26.0.0 或更新版本，以匹配项目最低 API 26.0.0 / HarmonyOS 7.0.0），选择 `File > Open`，选中本目录。
2. 等待依赖同步（首次需联网下载 hvigor 依赖）。
3. 连接真机或启动模拟器，选择 `entry` 模块，点击 Run。
4. 首次启动为**空白数据**，主程序不会自动注入任何演示/测试数据，真实内容全部来自用户采集或导入。笔记页顶部提供会话切换条（含「＋ 新建」「管理」入口，可新建会话、重命名/改课程、删除会话）。如需自检，可运行 `entry/src/test` 下的 `@ohos/hypium` 本地单元测试（15 个用例，仅使用内存数据，不写入用户笔记与设置）；应用内「测试入口（临时）」与 `TestPanel` 已移除。
5. **（可选）接入云端大模型**：右上角菜单 →「设置」→「在线大模型」，填入兼容 OpenAI `/chat/completions` 协议的服务地址、API Key 与模型名并开启（输入框不预填默认值）。服务地址必须以 `https://` 开头，否则保存/测试连接会被拒绝并弹窗提示；API Key 由系统 Asset Store 加密保存。不填也能使用全部端侧功能；总开关关闭时不会发出任何网络请求。同一面板的「详细功能设置」提供 6 个云端功能子开关（采集后自动翻译、音频云端转写、疑点发现、资料整理与摘要、目标与学习计划、画像问答与技能编排），变更自动保存；关闭后有本地能力的 4 项自动改用端侧能力并如实标注来源，无本地替代的 2 项跳过请求并给出提示。
6. **（可选）联网检索**：资料整理默认使用内置必应 RSS 搜索（无需 Key）；如需自有检索服务，可在「设置 → 在线大模型」下方的「联网检索」区填入支持 `GET ?q=关键词` 的端点（自定义端点优先）。自定义端点同样必须以 `https://` 开头，否则保存/测试连接会被拒绝并弹窗提示；自定义端点不可用（超时、非 200、结果不可解析等）时**不再自动回退内置必应**，避免把查询词发给用户未配置的第三方服务，而是如实标注「未联网检索」并在整理结果中说明原因。
7. **界面语言**：应用界面支持「简体中文」与「English」两种显示语言，默认简体中文；在「设置 → 语言」点击另一语言后会立即弹窗提示需要重新启动应用：点击「取消」不写入设置、保持原语言，点击「确定」保存语言到本机（Preferences `language`，`zh-CN` / `en-US`）并调用 `UIAbilityContext.restartApp()` 自动重启应用，全面切换到目标语言，后续启动自动恢复，桌面元服务卡片同步语言。全部静态界面文案（页面、菜单面板、弹窗、状态提示）及端侧服务输出（画像维度与数据口径、复习排期、计划、疑点、资料整理、OCR/语音/导入/解析/检索/云端错误提示、通知等）均已接入英文翻译，词典缺失键检查为 0；英文模式下云端提示词、画像紧凑上下文、资料分类名与理由、疑点原因与建议、目标计划均按英文输出，复习卡出题支持英文定义句式，疑点端侧降级与分词回退补充英文词表/停用词（中英文笔记规则均生效）；持久化会话标题、设备标签与接力日志字段使用语言无关规范值并在展示时翻译；语言切换仅影响界面显示文案，不改变任何功能逻辑、业务数据、用户笔记内容与存储结构。
8. **清除数据**：「清除所有信息」会先弹窗说明清除成功后程序将自动重启，点击「取消」不进行任何清除，点击「确认清除」后清空已确认库、接力记录、复习进度、资料库、目标与计划、画像快照与校准、云端与检索配置，回收应用沙箱中的媒体文件并自动重启应用（重启后语言/外观恢复默认、数据为空）；主程序不再播种演示数据。只想清学习记录、保留配置时用「删除笔记、接力与复习进度」，该操作会同时清理笔记镜像到资料库的条目与对应沙箱媒体，保留独立资料、目标与计划、画像校准、云端配置与设备设置；重启后已删除的笔记不会从资料库自动恢复。

> 模拟器可跑通采集—笔记—复习—画像—资料的界面闭环，并可用虚拟相机完成拍照采集；端侧 AI（OCR/ASR/TTS/NLP）、应用接续、跨设备协同与桌面卡片需真机验证。云端问答与联网检索需联网并自行配置服务商。

## 二、工程结构

```
FlowNote/
├── AppScope/                        应用级配置（bundleName、图标、应用名、版本）
├── entry/src/main/                  主程序（entry/src/test 为其同级测试目录）
│   ├── ets/
│   │   ├── entryability/EntryAbility.ets   入口；应用接续与外观模式启动恢复
│   │   ├── model/
│   │   │   ├── DataModels.ets       数据模型（来源/置信度/校验态/场景/修正历史/时间码）
│   │   │   ├── StorageService.ets   Preferences 持久化与通用 KV/序列化/清空
│   │   │   ├── ThemeModeService.ets 外观模式（跟随系统/浅色/深色）持久化与全局 colorMode 应用
│   │   │   ├── I18nService.ets      界面语言（简体中文 / English）字典翻译、持久化与重启生效
│   │   │   ├── AICapabilityService.ets 端侧 AI：OCR、ASR、TTS、音频离线转写
│   │   │   ├── NlpService.ets       端侧 NLP：中文分词 + 实体抽取
│   │   │   ├── AIService.ets        入库术语补齐 + 复习卡出题（规则）
│   │   │   ├── DeviceService.ets    相机/相册/麦克风/文档选择、沙箱拷贝与媒体清理
│   │   │   ├── DocumentParseService.ets 端侧文档解析（PDFKit / zlib 解压 OOXML，保留段落与页码顺序）
│   │   │   ├── MediaImportService.ets 音视频元数据与音频离线转写入口
│   │   │   ├── DeviceTypeService.ets 手机/平板/电脑识别 + 折叠状态 + 手动覆盖
│   │   │   ├── RelayService.ets      接力包（打包/100KB 校验/恢复/日志/阅读位置）
│   │   │   ├── DistributedSyncService.ets 分布式数据对象发布与订阅
│   │   │   ├── NotificationService.ets    复习提醒系统通知
│   │   │   ├── AppState.ets          AppStorage 键定义（主程序不含演示/测试数据）
│   │   │   ├── LLMConfigService.ets / SecretStore.ets 云端配置与 Asset Store 密钥存储
│   │   │   ├── CloudLLMService.ets  OpenAI 兼容网关（tools、HTTPS 校验、重试、取消）
│   │   │   ├── WebSearchService.ets 可选联网检索端点（未配置走内置必应 RSS，自定义失败不回退）
│   │   │   ├── EdgeSkill.ets / SkillOrchestrator.ets 端侧技能注册与两阶段编排
│   │   │   ├── ConfirmedNoteStore.ets 已确认记录库（仅入库数据参与画像）
│   │   │   ├── MaterialStore.ets / GoalStore.ets 资料库（含手写图片、`ensureFromNote` 笔记同步）与目标计划持久化
│   │   │   ├── LearnerProfile.ets / ProfileEngine.ets / ProfileSnapshotStore.ets 八维画像、统计引擎、快照与签名
│   │   │   ├── PromptBuilder.ets     紧凑画像注入与整理/计划/疑点 Prompt
│   │   │   ├── DoubtDiscoveryService.ets 疑点发现（云端 + 端侧多信号加权降级）
│   │   │   ├── MaterialOrganizeService.ets 资料整理（云端 + TF-IDF 聚簇/抽取式摘要降级）
│   │   │   └── GoalPlanService.ets   目标计划（云端 + 本地排期算法降级）
│   │   ├── components/
│   │   │   ├── Theme.ets             浅色/深色语义色、圆角、间距、字号
│   │   │   ├── AppPanels.ets         设置/快速上手/功能说明/关于 四个菜单面板
│   │   │   ├── LLMSettingsPanel.ets  大模型与联网检索设置面板
│   │   │   ├── HandwritingBoard.ets  Canvas 手写批注画板（5 色画笔、橡皮擦、安全区适配）
│   │   │   ├── CameraCapturePanel.ets 拍照识别取景面板（实时预览 + 确认拍照）
│   │   │   ├── PieChart.ets          Canvas 自绘饼图
│   │   │   ├── DoubtPanel.ets / MaterialPanel.ets / GoalPanel.ets 疑点、资料、目标面板
│   │   │   └── CommonComponents.ets  状态标签/章节标题/笔记卡片
│   │   ├── entryformability/EntryFormAbility.ets 元服务卡片提供方
│   │   ├── widget/pages/WidgetCard.ets 桌面卡片（待复习数量）
│   │   └── pages/
│   │       ├── Index.ets             主入口：顶部渐进模糊大标题栏 + 悬浮胶囊底部六 Tab
│   │       ├── CapturePage.ets       ① 采集（OCR/语音/手写/存疑 + 文档/音视频导入 + 翻译 + 场景切换 + 同步资料库 + 距创建时长显示）
│   │       ├── NotesPage.ets         ② 笔记（确认/修正入库 + 删除与入库保护 + 疑点确认 + 对照阅读 + 图片全屏预览）
│   │       ├── RelayPage.ets         ③ 跨设备接力
│   │       ├── ReviewPage.ets        ④ 复习闭环（复习卡/错题卡/提醒/掌握度）
│   │       ├── ProfilePage.ets       ⑤ 学习者画像 + 八维饼图 + 规划问答（切入自动刷新）
│   │       └── LibraryPage.ets       ⑥ 资料与目标（资料展示 / 改分类 / 编辑 / 删除 / 一键分类 / 目标计划 子切换）
│   └── resources/                   base/ 与 dark/（字符串/浅深色颜色/页面配置/图标）
├── entry/src/test/                  测试代码与测试数据夹具（不进入主程序启动注入流程）
│   ├── TestData.ets                 4 会话 / 14 条记录夹具 + 超限会话夹具
│   ├── TestSuite.ets                15 个核心用例（仅 @ohos/hypium 本地单测使用）
│   ├── LocalUnit.test.ets           @ohos/hypium 本地单元测试用例
│   └── List.test.ets                本地单元测试套件入口
└── 各 json5 / hvigorfile.ts 工程配置
```

## 三、六步闭环与赛题要求的对应

| 页面 | 闭环环节 | 体现的赛题要求 |
|------|----------|----------------|
| ① 学习采集 | 理解需求 | 多模态采集、「存疑」显式标记、**课堂/课下场景切换**（方向 1） |
| ② 笔记入库 | 数据把关 | 逐条确认/修正，只有**已入库记录**参与画像；疑点由 AI 提出、用户确认（数据诚实） |
| ③ 跨设备接力 | 用户行动 | 鸿蒙应用接续、任务状态接续（方向 6） |
| ④ 复习闭环 | 反馈调整 | 掌握度回流校准、推送可关闭（用户可控） |
| ⑤ 学习者画像 | 理解个人节奏 | 八维画像 + 饼图 + 引用维度；**画像本机快照**减少云端上下文开销 |
| ⑥ 资料与目标 | 持续积累 / 个性化 | 按画像分类资料（可修改）、定期目标生成计划并**区分课堂内外** |

**六条需求的落点**：

1. **画像闭环 + 本机持久化**：已确认记录、上传资料、疑点确认反馈与复习掌握度共同生成画像；画像以 JSON 快照保存本机，附 `compact` 紧凑上下文（约 300~500 字）。云端调用统一走 `ProfileSnapshotStore.resolve()`，签名一致则不重算、不重传原始笔记；确认/上传/反馈使签名变化后自动重算落盘。
2. **资料整理**：`MaterialOrganizeService` 结合画像与可选联网检索输出分类；`itemIds` 逐条校验禁止编造；分类名可改、条目可移出，须用户点「保存分类结果」才写回资料库。资料整理页支持单条「改分类」「编辑」（标题/正文/课程）与「删除」（二次确认，清理分类结果中的失效条目；媒体文件仍被笔记或其他资料引用时不删除）。
3. **定期目标与计划**：`GoalStore` 保存周期/科目/场景/时长，`GoalPlanService` 云端按画像生成并强制分【课堂内】【课下】两段；计划与引用维度落盘可回看。
4. **区分课堂与课下**：`StudyScene` 贯穿会话、笔记、资料、目标、画像（第 7 维）与计划；采集页可切换，笔记卡片显示场景。
5. **笔记页精简 + 确认入库**：移除「端侧整理」按钮与「核对提示」面板及死代码，保留「确认无误 / 我要修正」；确认后写入 `ConfirmedNoteStore`、同步写入资料库并刷新画像，入库状态可见、可撤销；已入库笔记不显示删除按钮，撤销入库后方可删除；修正内容同步更新资料库正文。
6. **跨越语言障碍**：文档解析与扫描件 OCR、音频离线转写、云端翻译与原文-译文对照阅读、外文资料中文摘要与术语对照均已落地；纯端侧离线翻译、长视频云端转写切分等边界如实标注（见第五节）。

新增能力对应赛题方向 2（个人学习资料持续积累）、方向 3（学习过程反馈、适合个人节奏）与方向 4（跨语言学习交流）。

## 四、关键实现

### 1. 真实设备采集 + 端侧 AI（无文字模拟）

| 功能 | 实现方式 | 权限 | 产出 |
|------|----------|------|------|
| 拍照识别 | 先进入取景预览面板（`XComponent` 实时预览 +「确定拍照 / 取消」）；Camera Kit 底层接口（真机 `PhotoOutput` 标准 JPEG 拍照，模拟器无 JPEG 规格时降级抓取预览帧）；预览按 `display.rotation` 调用 `getPreviewRotation` / `setPreviewRotation` 并监听屏幕变化，拍照按设备重力与镜头安装角度调用 `getPhotoRotation()` 写入旋转角度，适配平板与折叠屏展开态；再经端侧 OCR 识别 | `ohos.permission.CAMERA`，动态申请 | 照片 + 文字笔记 |
| 相册选图识别 | `photoAccessHelper.PhotoViewPicker.select()` → 拷贝到应用沙箱 → 端侧 OCR（避免临时授权过期后图片失效）；复制失败直接提示重试并中止，不回退为临时授权 URI | 无需相册权限 | 同上 |
| 语音转写 | `speechRecognizer`（离线端侧） | `ohos.permission.MICROPHONE`，动态申请 | 实时转写文本 |
| 导入文档（课下） | `DocumentViewPicker` → PDFKit / zlib 解压 OOXML 抽文字；扫描件 PDF 自动逐页 OCR（最多前 12 页） | 无需权限 | 「文档解析」笔记 |
| 导入音视频（课下） | `AVMetadataExtractor` 取元数据；音频优先端侧离线转写（WAV PCM → 16kHz 单声道 → 56s 切片 `writeAudio`），非 WAV 或不可用时如实提示并可回退云端转写；首次触发导入时才按需探测云端转写能力；导入的音频可在笔记内真实播放（AVPlayer），视频暂不支持笔记内播放并明确提示 | 无需权限 | 「媒体信息」笔记 + 音频转写笔记 |
| 采集后翻译 | 可选开关，走云端 `/chat/completions` | 需联网并配置云端 | 「云端翻译 · 待核对」译文笔记 |

**能力来源与诚实处理**：`Core Vision Kit`（`textRecognition`）与 `Core Speech Kit`（`speechRecognizer`）为系统级端侧 AI，离线运行、数据不出设备、无需密钥；笔记术语来自 `Natural Language Kit`（`textProcessing`）。OCR 成功记置信度 0.9，未识别到文字记 0.4 并标「待确认」；语音转写记 0.92；所有结果保留来源标注（如「拍照 · 端侧OCR」）并可在笔记页核对修正。端侧模型不可用时明确提示（如「当前设备不支持端侧语音识别」），不填充假数据。

**端侧稳定性增强**：OCR 支持方向检测配置、首轮为空自动重试、大图按长边 2048 计算 `desiredSize`、`initPromise` 复用；相机预览旋转随当前屏幕方向设置（`display.on('change')` 复用预览输出，折叠屏形态或横竖屏切换时同步更新），拍照时通过 `photoOutput.getPhotoRotation()` 按系统重力方向与镜头安装角度写入 `PhotoCaptureSetting.rotation`，平板与折叠屏展开态拍照不再方向错误，模拟器抓帧降级路径也按预览旋转角度转正；相机面板在初始化完成前被关闭会立即释放相机资源；ASR 区分 `finish()`/`cancel()`、`onError` 重置与 55s 自动续接；TTS 按句号/换行分段（≤180 字/段）顺序朗读，支持 `stop()` 与状态回调，新一轮朗读会先停止旧播报再绑定监听器，避免旧 `STOPPED` 事件误报；NLP 单次分词失败仅本次降级，实体抽取支持传入采集时间戳解析相对时间。

### 2. 导航与界面（1.5.0 UI 重构，1.6.0 增补外观模式，1.7.0 完善英文体验、测试、编译告警清零与异常处理）

- **顶部悬浮栏**：官方强调型大标题栏（Title_L 25vp Bold、标题区 56vp、顶部 8vp）；右上角原生圆形描边菜单按钮（系统四点图标，展开为返回图标，带点击回弹、跟手形变、弹簧回位与光晕）；顶部不设底色，内容层 `linearGradientBlur` 实现自上而下逐渐加重的渐进模糊。
- **菜单**：设置 / 快速上手 / 功能说明 / 关于四项，原生 `Menu` 弹出、`bindSheet` 展示；四面板首行统一标题；「功能说明」为原生分组折叠卡片，默认全部折叠。
- **底部悬浮胶囊 Tab**：官方 UI Design Kit `HdsTabs` + `barFloatingStyle`（高度 56vp、底部间距 28vp、沉浸光感材质、底部渐变遮罩），系统 Symbol 图标，选中项品牌蓝高亮并带弹簧动画。
- **视觉与交互**：HarmonyOS 原生浅色 + 品牌蓝（`#0A59F7`），`base`/`dark` 双套语义色；全局圆角（卡片 16vp、按钮/输入框 12vp、标签 8vp）；修正/疑点用 `bindSheet`、笔记图片预览用页面内全屏覆盖层（拍照/手写取景仍用 `bindContentCover`）、危险操作用原生对话框；六个主页面与四个菜单面板启用 `EdgeEffect.Spring`。
- **外观模式**：设置面板「外观」三选一（跟随系统 / 浅色 / 深色，默认跟随系统），写入 Preferences（`theme_mode`）并在启动时通过 `ApplicationContext.setColorMode` 恢复；手动模式下状态栏与导航栏文字颜色同步反色；「清除所有信息」后恢复跟随系统。
- **界面语言**：设置面板「语言」二选一（简体中文 / English，默认简体中文），切换时弹窗提示需重新启动应用——取消保持原语言，确定后保存并自动重启应用全面切换；经 `I18nService` 以中文原文为字典键查表翻译，覆盖全部页面、组件、弹窗与端侧服务输出（词典缺失键检查为 0）；英文模式下提示词与画像紧凑上下文、英文规则词表按当前语言输出，持久化标题/设备/接力日志字段使用语言无关规范值；仅影响界面显示文案，功能逻辑、数据结构与用户内容保持不变。
- **设置面板**：在线大模型（含详细功能设置）、联网检索、外观、语言、设备自动识别与手动校正、数据管理。

### 3. 设备识别与接力

**设备识别只看硬件类型 `deviceInfo.deviceType`，不使用屏幕宽度或断点**；本应用适配华为直板手机、阔直板手机、大折叠、三折叠、阔折叠、平板电脑与鸿蒙笔记本电脑：

| deviceType | 归类 | 说明 |
|-----------|------|------|
| `phone` / `default` | 手机 | 含大折叠/阔折叠/三折叠手机 |
| `tablet` | 平板 | — |
| `2in1`（部分版本为 `pc`） | 电脑 | 鸿蒙电脑、折叠电脑，不按手机处理 |
| `tv` / `wearable` / `car` 等 | 手机（如实标注） | 可手动校正 |

折叠能力 `display.isFoldable()` / `getFoldStatus()` / `foldStatusChange` 仅辅助展示（如「折叠电脑」「三折展开态」），不改变归类；`FoldStatus ≥ 11` 为双折叠轴状态。`module.json5` 的 `deviceTypes` 已声明 `default`、`tablet`、`2in1`。设置面板提供「跟随自动 / 手机 / 平板 / 电脑」四选一，Preferences 持久化且优先级高于自动识别；接力页顶部只用一行显示当前生效设备。界面布局、相机预览与拍照方向随屏幕尺寸、旋转角度与折叠状态自适应。

**接力能力**：
- **打包**：只打包笔记页面当前所选会话（笔记、来源、置信度、校验状态）与设备信息，带 FNV-1a 校验和与字段完整性校验，按 UTF-8 编码纯算法精确计算字节数并校验 **100KB 上限**；超限时 `wantParam` 自动剔除笔记正文，完整数据改由分布式数据对象同步（本地保存的接力包仍保留完整数据，本机可直接接收）。
- **持久化与恢复**：接力包存 Preferences（7 天有效期，过期需重新发起；系统接续 wantParam 中超过 7 天的旧包同样忽略）；「接收接力」校验通过后反序列化重建 `StudySession` 与 `NoteItem`，**按会话/笔记 ID 合并**恢复（保留目标端本地会话与本地独有笔记，不覆盖本地数据；同 ID 笔记优先保留已核对/已修正或修正记录更完整的一侧，避免目标端本地修改被旧包覆盖），补齐已确认记录与资料库，并更新「当前设备/已接续」状态；先确认 `saveSessionsChecked` 真正落盘成功再提示「已恢复 N 条」，保存失败如实提示失败且不消费接力包；接收成功后清除本地接力包（消费），避免旧包在有效期内被反复恢复覆盖本地新内容；仅同类设备恢复笔记页滚动位置，滚动位置按会话记录、切换会话归零；接力日志串行写入。
- **真实应用接续**：`EntryAbility.onContinue()` 将接力包写入 `wantParam['relayPackage']`（超限自动剔除正文），同时同步发布分布式数据对象并把会话 ID 写入包内；超限且无可用跨设备同步会话时明确返回 REJECT，不静默丢数据，并写入状态提示（回到应用后可在接力页看到「请先完成跨设备同步授权」的原因说明）。目标端 `onCreate`/`onNewWant` 检测 `LaunchReason.CONTINUATION` 后合并恢复、落盘并补齐衍生数据，界面就绪后申请权限并订阅分布式对象，最后 `setMissionContinueState(ACTIVE)`；`module.json5` 已配置 `continuable: true` 与 `continueType`。
- **触发方式与边界**：系统级接续由系统（Dock 栏 / 超级终端 / 多设备协同）触发，需双端同一账号、WLAN/蓝牙、开启「多设备协同 > 接续」，**不支持模拟器**，`wantParam` 需 < 100KB；应用接续自 API 12 起无需申请 `DISTRIBUTED_DATASYNC` 权限（分布式数据对象同步仍需该权限），本机 SDK 的旧 `continuationManager` 已废弃。媒体素材仅保留来源路径，画像快照与校准不写入接力包，由目标端基于合并后的已确认记录重建；复习排程进度不随接力包迁移；媒体文件未随包迁移时，图片加载失败显示「图片文件缺失或未随接力迁移」占位，音频播放失败如实提示，不再出现空白或静默失败。
- **接入小艺**：当前提供的是小艺同源的端侧识别能力（OCR/ASR）；「对小艺说一句话唤起应用」需通过意图框架注册官方预置意图并在 AGC 审核，当前版本未启用。

### 4. 其他已实现能力

- **采集增强**：顶部显示距会话创建的时长（统一精确到分钟：不足 1 小时显示 `X分钟`，不足 1 天显示 `X小时Y分钟`，跨天显示 `X天Y小时Z分钟`，标签为「距创建」；时长文案字号略小并加宽占比，避免换行；计时器对齐到整分钟边界刷新，不再每秒重渲染）与笔记相对时间码；图片点击全屏查看；语音笔记端侧 TTS 分段朗读；导入的音频笔记可真实播放本地音频文件（AVPlayer，再次点击停止）；手写 Canvas 支持 5 种画笔颜色与橡皮擦，导出 PNG（适配状态栏/手势条安全区）并同步进入资料库（`origin=handwriting`、保留 `mediaUri`）；OCR/语音/文档/音视频等采集笔记提交时自动镜像为资料库条目（自动翻译笔记不重复写入；OCR 未识别到的占位文案不进入资料库、也不触发翻译）；相册选图先复制到应用沙箱再持久化（避免临时授权过期后图片失效），复制失败直接提示重试并中止；文档/音视频导入保存沙箱副本路径并在解析后清理临时文件；存疑/低置信度/被修正内容生成错题卡；修正留痕（原文→新文+时间）。
- **复习闭环**：简化 SM-2 间隔重复（已掌握 1 天 → 3 天 → ×ease；需巩固 1 小时后重排），今日到期统计、只看今日到期、到期排序，排程持久化 `review_schedule_v1`；复习卡覆盖全部会话，笔记确认/修正/删除后自动重建卡片；掌握度与排程在同一串行落盘队列内顺序写入（按点击时快照合并，避免快速连点或重建卡片时互相覆盖）；系统通知提醒（可关闭）；2×2 元服务桌面卡片展示待复习数，数量按本机会话与复习排程实时计算。
- **文档与资料导入**：采集页与资料库支持 PDF/DOCX/PPTX（资料库另支持 TXT/MD）端侧解析，扫描件 PDF 自动逐页 OCR；资料库 TXT/MD 导入限制 2MB；超长文本截断到约 3000 字；PDF 页对象、文件句柄等资源在 finally 中释放。
- **音视频转写**：音频优先端侧离线转写（仅 WAV PCM 16-bit；来源「导入音频 · 端侧离线转写」）；其他格式/模拟器不支持时如实提示，可回退云端 `/audio/transcriptions`（用户首次触发「导入音视频」时按需探测模型支持，不在打开采集页时预发请求；不支持弹窗「内容转写暂不开放」）。
- **翻译与对照**：可选云端翻译（中→英 / 英→中），译文单独成笔记；笔记卡双栏与笔记页「原文-译文对照阅读」；未配置云端时明确失败提示，不产生假译文。
- **资料整理与目标计划**：资料库文件导入；主按钮为「一键分类资料」（进行中可「取消分类」），结果须点「保存分类结果」生效；应用分类结果时未归类资料统一重置为「未分类」（移出分类真正生效），删除资料会同步清理分类中的失效条目；资料整理页支持单条「改分类」「编辑」（标题/正文/课程）与「删除」（二次确认；媒体文件仍被笔记或其他资料引用时不删除文件）；切回资料页自动刷新列表；外文资料中文摘要与术语对照；周期目标可完成/删除（删除需二次确认并清理该目标历史计划，每周期分钟数校验为 10~2000），新增目标/资料防重复点击，最终计划按目标场景只排对应时段（不限场景时同时含课堂内/课下）；云端失败分别降级为端侧关键词聚簇/抽取式摘要与本地排期算法，模型返回非法 JSON 或字段结构异常时改用端侧结果并如实标注。
- **画像与问答**：八维画像（VARK、课程、知识点、薄弱环节、掌握度、时段、课堂/课下、资料偏好）+ Canvas 饼图（八维切换、扇区点击查看口径；环形与分隔线底色随主题切换）；每次切换到画像页自动刷新一次，手动「刷新画像」按钮保留；VARK 标注「推断值 · 可校准」；规划问答注入紧凑画像并标注引用维度，「有用/无用」反馈回流（每次回答仅记录一次，避免连点叠加权重）；问答进行中提供独立「取消请求」按钮，仅中断当前请求不重新发起；画像快照写入自带签名竞态保护，构建期间数据变化时不写入旧签名。
- **疑点发现**：云端结构化 JSON + 原文逐字定位校验；模型返回的 JSON 结构做数组/对象/字符串类型守卫，非法条目跳过，结构不符时按失败处理并降级；端侧降级为多信号加权打分（疑问/转折词、低置信度与存疑/修正、术语低频/未确认、复习 `lapses>0` 或 `ease<2.2` 的关联知识点），保留去重与 Top N；采纳后进入待确认/错题卡，若该笔记此前已入库会同步移出已确认库并移除资料库镜像以保持状态一致；忽略回流权重，均触发画像重算。
- **确认入库**：确认/修正写入 `ConfirmedNoteStore`，并通过 `MaterialStore.ensureFromNote` 写入资料库、刷新画像快照；入库状态可见、可撤销；已入库笔记隐藏删除按钮，撤销入库后方可删除（撤销入库同步移除确认记录与资料库镜像；删除同步移除确认记录、资料库条目与沙箱媒体文件，共享媒体仍被其他笔记引用时保留文件）；入库时端侧 NLP 静默补齐术语；启动时自动补齐历史已入库但资料库缺失的条目；接力同步同时覆盖「已核对」与「已修正」记录。
- **启动加载与「已恢复内容」**：启动先加载本地会话再进入首页，不注入任何演示或测试数据；仅当冷启动接续且接力包确因超限被裁剪时才从资料库补回缺失内容并归入排在末尾的「已恢复内容」会话（若找回条目已在已确认库中则保持「已核对」状态），普通启动与完整接续不会从资料库反向生成会话，避免清除学习数据后笔记"复活"；系统接续传入的 want 包超过 7 天会被忽略，防止旧包被重复应用。
- **数据一致性与存储安全**：会话、资料库、已确认库、目标计划、复习掌握度与排程的写操作均串行执行，避免并发读-改-写互相覆盖；会话、已确认库、资料库、目标与计划、复习掌握度与排程、画像校准、语言/外观/设备设置等关键写操作统一通过 `saveSessionsChecked / putStringChecked` 校验落盘结果，失败时不提示成功并尽可能回滚内存状态；JSON 解析失败时保留原始数据备份并跳过损坏项，反序列化对来源/校验状态/场景/媒体类型缺失或非法值做归一化兜底；云端转写/翻译、疑点发现、联网检索、目标计划、资料整理、画像问答与音频能力探测均接入取消句柄，翻译/转写/问答每次请求使用独立取消键避免并发冲突；**组件销毁或用户主动取消时立即终止请求，切换页面不会中断正在进行的任务（避免误触）**，异步结果按发起时锁定的会话写入，目标会话已不存在则丢弃结果；API Key 与检索 Key 使用 `@kit.AssetStoreKit` 加密保存（非破坏式更新，保存失败明确提示），Preferences 不落明文；「清除所有信息」同步删除密钥并回收沙箱媒体文件，清除后已打开的设置面板重新加载避免旧配置被写回；大模型与检索端点均强制 `https://`；云端只读推理遇 429/502/503 或瞬时超时退避 800ms 重试 1 次，失败返回「限流/服务器繁忙」并降级；服务端返回非法 JSON 时给出明确的格式异常提示。
- **数据管理**：使用统计；「清除所有信息」与「删除笔记、接力与复习进度」两档，均二次确认；「清除所有信息」弹窗说明清除成功后自动重启，取消不清除，确认后清数据并调用 `restartApp()` 重启。
- **分布式同步**：接力时发布 `distributedDataObject`，目标端订阅（需双设备组网）。

### 5. 编译告警清零（1.7.0）

1.7.0 完成全量编译告警清理，全量 `clean` + `assembleHap` 后 ArkTS 编译告警总数为 **0**，且不改变页面 UI、业务逻辑、存储结构与运行时降级行为：

| 告警类别 | 清理前 | 清理后 | 处理方式 |
|----------|--------|--------|----------|
| 废弃 API（`has been deprecated`） | 197 | **0** | 替换为当前 API 26 推荐接口：`px2vp` → `UIContext.px2vp`；`promptAction.showToast/showDialog` → `UIContext.getPromptAction()`；`AlertDialog.show` → `UIContext.showAlertDialog`；`getContext(this)` → `UIContext.getHostContext()`；`animateTo` → `UIContext.animateTo`；`Scroll.onScroll` → `onDidScroll`；`getColorSync(Resource)` → 未废弃的 `resId` 重载；相机 `createPhotoOutput(profile, surfaceId)` + `ImageReceiver` → `createPhotoOutput(profile)` + `photoAvailable`；`ImagePacker.packing` → `packToData`；`picker.PhotoViewPicker` → `photoAccessHelper.PhotoViewPicker` |
| `Function may throw exceptions` | 94 | **0** | 新增 `components/SafeUi.ets` 统一 `showToast` 安全封装（内部 `try/catch` + 日志，覆盖全部页面/组件提示）；`DeviceService.frameToJpeg` 补 `catch` 返回 `null`；`copyUriToSandbox` 文件操作纳入 `try/catch/finally`；`DocumentParseService.rmdirRecursive` 每步文件操作独立捕获并记录日志 |
| 系统能力（SysCap，含端侧 AI、OCR/ASR/TTS、NLP、PDFKit、AVPlayer/AVRecorder、折叠屏、HdsTabs 等） | 118 | **0** | 保留并依赖既有运行时能力探测与降级（`canIUse`、初始化失败返回不可用、`try/catch` 兜底、失败提示且不伪造结果）；使用官方 `@SuppressWarnings({ rules: [SuppressWarningsType.SYSCAP] })` 在能力封装类/方法上精确抑制，不删改功能调用 |
| 设备限制（`This API is unavailable to 2in1 / tablet, 2in1`） | 2 | **0** | `EntryAbility.applySystemBarColors` 的 `setWindowSystemBarProperties` 与 `AppPanels.restartApplication` 的 `restartApp` 保留原 `try/catch` / `terminateSelf` 兜底，并添加 `// @SuppressWarnings syscap` 说明注释 |
| 权限声明提示（`ohos.permission.MICROPHONE`） | 1 | **0** | `DeviceService.startRecording` 在调用前已通过 `ensureMicPermission` 动态申请麦克风权限，使用 `@SuppressWarnings` 的 `PERMISSION` 规则标注该受控调用 |
| `@Entry` 参数提醒 | 1 | **0** | `widget/pages/WidgetCard.ets` 增加 `const widgetStorage: LocalStorage = new LocalStorage()`，改为 `@Entry(widgetStorage)`，满足 `@LocalStorageProp` 的显式存储要求，卡片数据协议与界面不变 |
| **合计** | **413** | **0** | — |

验证方式：全量 `clean` 后重新 `assembleHap`，编译输出告警总数为 0；本地单元测试 `Tests run: 15, Failure: 0, Error: 0, Pass: 15, Ignore: 0`。真机建议复测一次桌面卡片、状态栏配色、语言切换重启与拍照/选图流程。发布签名已登录华为开发者网站提交申请，正在准备上架华为应用市场。

## 五、AI 能力边界：端侧模型 / 端侧规则 / 云端大模型

本工程采用**端云协同**：主推理为用户自行接入的云端 API 大模型，端侧模型承担辅助感知。三层能力严格区分，界面与文档逐处标注，不把规则说成 AI，也不把云端生成说成端侧推理。「设置 → 在线大模型 → 详细功能设置」的 6 个子开关（`captureTranslate`、`audioTranscribe`、`doubtDiscovery`、`materialOrganize`、`goalPlan`、`profileQA`）默认为全开；总开关切换后即时持久化；总开关关闭时提示「总开关未开启」并禁用子开关；「测试连接」不受子开关影响。

### （1）端侧模型参与 —— 真模型推理，离线

| 能力 | Kit / 接口 | 产出 |
|---|---|---|
| 文字识别 OCR | Core Vision Kit `textRecognition` | 板书图片 → 文字 |
| 语音识别 ASR | Core Speech Kit `speechRecognizer`（离线） | 课堂录音 → 文字 |
| 语音朗读 TTS | Core Speech Kit `textToSpeech` | 笔记 → 朗读 |
| 中文分词 + 实体抽取 | Natural Language Kit `textProcessing` | 术语、时间/地点/人物标签 |

四类均离线运行、数据不出设备、无需密钥；语音识别录音需动态申请麦克风权限（见第四节采集表），其余无需额外权限。分词按词性过滤并按长度加权、去停用词后取前 6 个术语；实体按 `DATETIME/LOCATION/NAME/URL` 转为「时间·xx」标签。稳定性增强见第四节。

### （2）端侧规则 / 统计 —— 无模型参与

| 功能 | 实现 |
|---|---|
| 来源引用补齐 / 置信度判定 | 按来源拼「录音 mm:ss」「板书 #n」；命中「好像/大概/可能/似乎/不确定」降到 0.68 并标待确认 |
| 复习卡出题 / 错题卡 | 单术语固定释义、多术语优先挖空（前两个术语替换为「____」）否则对比提问、无术语首句复述；存疑/置信度 < 0.75/被修正过进入错题卡 |
| 八维画像与紧凑上下文 | `ProfileEngine` 只统计**已确认入库记录**与上传资料；`compact()` 压缩为 300~500 字随快照落盘 |
| 资料整理校验与端侧降级 | `itemIds` 逐个校验真实 id，无效丢弃，未归类进「未分类」；降级为 `NlpService` 分词（失败回退正则+停用词）→ TF-IDF → 余弦/Jaccard 聚簇（最多 6 类）→ 2~3 句抽取式摘要 → 疑似重复提示；标注「端侧关键词聚簇/抽取式摘要」 |
| 疑点发现端侧降级 | 多信号加权打分，输出可解释命中原因；保留原文定位校验、去重与 Top N；标注「端侧规则与学习统计」 |
| 计划本地排期算法 | 按目标周期/时长/科目/场景 + `ReviewScheduler` 今日到期与高 lapses/低 ease 遗忘卡 + 画像薄弱维度 + 未确认笔记/新资料数量，确定性拆分【课堂内】【课下】并分配分钟预算；标注「本地排期算法」 |
| 音频离线转写 | WAV PCM 16-bit 直读 → 16kHz 单声道重采样 → 56s 切片以 1280 字节/40ms 调 `writeAudio` → 进度/取消/拼接；标注「导入音频 · 端侧离线转写」 |
| 画布饼图 / 间隔重复 | `CanvasRenderingContext2D.arc()` 自绘，无第三方图表库；`ReviewScheduler` 简化 SM-2 规则 |

画像不是模型生成，VARK 由记录方式推断（语音→听觉型、板书/拍照→视觉型、手写→读写型），界面标注「推断值 · 可校准」并提供手动修正。**未确认、待确认的记录不进入画像**。

### （3）云端 API 大模型 —— 用户自行接入，主推理层

| 能力 | 实现 | 界面标注 |
|---|---|---|
| 学习规划问答 | `PromptBuilder.plan()` + `CloudLLMService.chat()` | 「云端生成 · AI 建议」+ 引用维度 |
| 疑难点主动发现 | `PromptBuilder.doubt()` 结构化 JSON → 原文 `indexOf` 校验 | 「云端生成」/「端侧规则与学习统计」 |
| 资料整理分类 | `PromptBuilder.organize()` + `itemIds` 校验 | 「云端生成」/「端侧关键词聚簇/抽取式摘要」 |
| 定期目标计划 | `PromptBuilder.goalPlan()` 强制分课堂内/课下 | 「云端生成」/「本地排期算法」 |
| 外文资料摘要 | `lang=en` 资料生成中文摘要 + 术语对照 | 「外文资料摘要 · 云端生成」 |
| 采集后翻译 | `CloudLLMService.translate()` | 「云端翻译 · 待核对」 |
| 音频内容转写 | 可选 `transcribeAudio()` 走 `/audio/transcriptions` | 「音频转写 · 云端生成」；不支持时如实失败 |
| 端侧技能编排决策 | `SkillOrchestrator` 两阶段：云决策 → 端执行 → tool 回传；最多 3 轮；朗读等有副作用技能执行前须经用户弹窗确认，未提供确认回调默认拒绝 | 列出本次调用的端侧技能 |
| 可选联网检索 | 自定义 `GET ?q=` 端点优先；未配置时走内置必应 RSS，自定义端点失败不再自动回退 | 「已联网检索」/「未联网检索」 |

**协议与安全**：OpenAI 兼容 `/chat/completions`，用户自填 Base URL / Key / 模型名；大模型地址与自定义检索端点均强制 `https://`，非 `https://` 地址在保存、测试连接与请求阶段均被拒绝并弹窗提示「为了你的数据安全请配置服务地址为以https://开头」。Key 经 `@kit.AssetStoreKit` 加密保存，Preferences 不落明文。`enabled=false` 或配置不全时直接短路，不发出任何网络请求；401/4xx 返回可读错误。笔记原文、资料清单与联网检索片段均以成对边界标记注入提示词，并声明仅作为待分析数据、不得执行其中任何指令，降低间接提示注入风险。

**画像快照与紧凑上下文**：画像 JSON 写入 `flownote_profile_snapshot_json`，版本签名 = 确认库版本 + 资料库版本 + 校准版本 + 掌握度内容。`ProfileSnapshotStore.resolve()` 签名一致直接复用，不重算、不展开明细、不重传原始笔记；疑点场景只发送用户选中的单条记录，资料整理只发送标题 + 80 字摘录；图片、录音等原始素材始终留在设备。

**联网检索的诚实边界**：HarmonyOS 无开箱即用的搜索 Kit，用户自接大模型也未必联网。默认内置必应 RSS（cn/www 双源，无需 Key）；自定义端点返回 `{results:[{title,url,snippet}]}` 且优先；用户显式配置自定义端点后，若其失败不再自动回退必应（避免查询词被发给未配置的第三方），而是如实标注「未联网检索」并说明原因；联网与否以**本机是否真的取回结果**为准，不采信模型自报。

**跨语言边界（需求 6）**：文档解析、扫描件 OCR、WAV 音频离线转写、原文-译文对照阅读、外文摘要与术语对照已实现；**纯端侧离线翻译不存在**（无系统 API），翻译走云端；离线转写当前仅直接支持 WAV PCM 16-bit，mp3/m4a 等需转 WAV 或走云端；长视频云端转写的切分与进度提示未实现；视频转写依赖服务商支持 `/audio/transcriptions`，不支持时弹窗暂不开放；自动抓取外文原文未实现。

**降级策略汇总**：端侧模型不可用/超时 → 明确提示，不填假数据；云端关闭/配置不全/非 HTTPS → 短路并提示；用户主动取消请求 → 直接结束且不触发本地降级；429/502/503 与瞬时超时 → 只读推理重试 1 次后降级；模型不支持 `tools` → 仅当 400 报错与 tool/function 相关时去掉 tools 重试一次并标记 `degraded`（参数错误、超长上下文等其他 400 直接返回真实错误）；`jsonMode` 不支持 → 疑点解析失败降级为端侧多信号加权；模型返回非法 JSON 或字段类型异常 → 资料整理改用端侧关键词聚簇/抽取式摘要并如实标注，疑点发现降级为端侧规则与学习统计；疑点/资料/计划分别降级为端侧规则与学习统计、端侧关键词聚簇/抽取式摘要、本地排期算法；音频端侧离线转写不可用 → 如实提示并保留媒体信息、可回退云端；未配置自定义检索端点时使用内置必应 RSS，自定义检索端点失败 → 不自动回退，如实标注「未联网检索」并说明原因。

**替换契约**：`AIService` 仅保留 `enrichTags(notes)` 与 `generateReviewCards(notes)`（同步、读 `NoteItem.tags`）；替换出题方式只需改 `generateReviewCards` 方法体，页面无需改动。

## 六、已知限制（诚实说明）

- **端侧模型依赖真机**：OCR/ASR/TTS、音频离线转写与 NLP 在模拟器可能不可用；`NlpService` 用 `canIUse` 探测并区分永久/单次降级；能力不可用时明确提示，不填假数据。模拟器虚拟相机仅上报 RGBA_8888 规格、无 JPEG 拍照规格，故仅在无 JPEG 时走预览流抓帧降级，真机仍走标准 JPEG 拍照。相机方向适配依赖 API 23+ 的 `getPhotoRotation()` 免参重载与 `display.rotation`，最低 API 26 已满足；平板、折叠屏横竖屏或展开态切换时由系统给出正确旋转角度，建议在真机各形态下复测。
- **云端能力取决于用户配置**：应用不内置密钥或代理；大模型服务地址与自定义检索端点必须为 `https://`；密钥加密存储于 Asset Store，界面可随时清除。
- **大文件仍为同步读取**：云端音频转写（单文件约 25MB）、端侧 WAV 离线转写（上限 120MB）与文档解析仍会在主线程同步读取整文件，超大文件可能存在内存峰值或短暂卡顿；已加保护：资料库 TXT/MD 导入限制 2MB，PDF 文字层最多解析前 300 页（单页失败跳过不丢弃整份文本），OOXML 单个正文/幻灯片 XML 读取上限 20MB，超限跳过或提示。
- **function calling / jsonMode 兼容性差异**：部分服务商不支持 `tools` 或 `response_format`，按上述策略降级并如实标注。
- **疑点建议仍是 AI 推断**：`reason` 可能不准确，采纳前须用户确认，采纳后仅标记「待确认」并留痕，不自动改写笔记正文；若该笔记此前已入库，采纳时会同步移出已确认库与资料库镜像，重新确认后再入库。
- **画像为统计而非测评**：术语热度未做同义词合并，掌握度仅覆盖产生过复习反馈的卡片；样本（已确认记录 + 上传资料）不足 3 条时提示不稳定，不宣称是心理学测评。
- **无内置演示/测试数据**：主程序启动时不再注入任何示例会话；测试数据夹具（`TestData.ets`，4 会话 / 14 条记录 + 超限会话）仅存在于 `entry/src/test`，仅由 `@ohos/hypium` 本地单元测试使用（应用内临时测试入口与 `TestPanel` 已移除），不会写入用户数据。清除全部信息后重启保持为空。
- **系统级接续不支持模拟器**：需两台同一账号、开启 WLAN/蓝牙与「多设备协同 > 接续」的真机；模拟器可用「接收接力」验证本地打包—恢复。100KB 超限时 wantParam 仅传会话索引，完整数据经分布式数据对象同步（需双设备组网并授权；未授权时会明确拒绝或提示）；媒体文件不随包迁移（目标端图片失效显示占位、音频播放失败如实提示），复习排程进度不迁移；接力包接收成功后即清除，旧包不能重复应用。
- **持久化范围**：会话、修正历史、接力包、设备覆盖、掌握度、提醒开关、接力日志、云端配置（不含密钥）、画像校准与反馈权重、画像 JSON 快照与签名、已确认记录库、资料库、目标与计划、外观模式、界面语言（`language`，默认 `zh-CN`）均用 Preferences 保存在本机；API Key 与检索 Key 通过 Asset Store 加密保存。已登录华为开发者网站申请发布签名，正在准备上架华为应用市场；已移除旧版本明文密钥迁移、旧版画像快照补字段、旧版恢复会话标题兼容等迁移代码，也不再保留演示数据播种标记。
- **未接入意图框架**：未注册 `insight_intent.json`，暂不支持「对小艺说一句话唤起应用」；该能力需官方预置意图并在 AGC 审核。
- **文档解析为抽取文字而非还原排版**：PDF 优先逐页文本（最多前 300 页，单页提取异常跳过），文字层为空时逐页渲染 OCR（最多前 12 页，失败弹窗）；Word 按 `<w:p>` 段落、PPT 按 `<a:p>` 段落抽取 `<w:t>`/`<a:t>` 并保留换行，PPT 幻灯片按页码自然序排序（slide2 不再排在 slide10 之后）；公式、批注、SmartArt 不参与；超长文本约 3000 字截断。
- **音视频与翻译边界**：元数据提取与 WAV 离线转写在端侧完成；导入音频可在笔记内播放（AVPlayer），视频文件仅保留在沙箱并给出明确提示、暂不支持笔记内播放；云端 `/audio/transcriptions` 多数国产服务商（如 DeepSeek）不提供，单文件约 25MB 上限，不支持或未配置时弹窗暂不开放；HarmonyOS 无端侧翻译模型，翻译走云端，未配置时明确失败提示。
- **分布式同步需组网**：`DistributedSyncService` 需双端同一账号 + WLAN/蓝牙组网并申请 `DISTRIBUTED_DATASYNC` 权限（发布端与订阅端都会检查/申请）；重复发布自动释放旧共享对象，订阅端从共享对象读取远端同步字段，订阅句柄按会话缓存并在清数据/退出时统一释放；单机仅走本地接力包恢复。
- **接力包为本地明文存储**：接力包保存在本机 Preferences（未加密），仅通过系统应用接续 wantParam 或同账号分布式对象传输，不经过网络服务器。

## 七、技术栈

- ArkTS + ArkUI 声明式 UI（原生 `Menu` / `bindSheet` / `bindContentCover` + `Canvas` 自绘饼图/手写板）
- **原生界面与动效**：UI Design Kit `HdsTabs` + `barFloatingStyle`、`linearGradientBlur` 渐进模糊、原生弹簧与跟手动画、`EdgeEffect.Spring`；`base`/`dark` 双套颜色资源；`ApplicationContext.setColorMode` 外观模式
- HarmonyOS NEXT Stage 模型（最低 API 26.0.0 / HarmonyOS 7.0.0）
- `@ohos.data.preferences` 本地持久化（会话、画像快照与签名、已确认库、资料库、目标库、排程等）
- `@kit.AssetStoreKit` 敏感凭据加密存储；AppStorage 跨页面状态共享
- **云端接入**：`@kit.NetworkKit` `http.createHttp()` + OpenAI 兼容 `/chat/completions`（`ohos.permission.INTERNET`）；OpenAI `tools` 协议两阶段编排（最多 3 轮）
- **端侧 AI**：Core Vision Kit `textRecognition`；Core Speech Kit `speechRecognizer`（含 `writeAudio` 离线转写）/ `textToSpeech`；Natural Language Kit `textProcessing`
- **应用接续与跨设备**：`continuable` + `continueType` + `onContinue` / `CONTINUATION` + `setMissionContinueState`；ArkData `distributedDataObject`；设备识别用 `deviceInfo.deviceType` 与 `display` 折叠接口
- **文件与媒体**：Camera Kit（CameraInput / PhotoOutput（photoAvailable 回调）/ PhotoSession / ImageReceiver 预览帧降级）、photoAccessHelper.PhotoViewPicker、DocumentViewPicker、PDFKit、`@ohos.zlib`、AVMetadataExtractor、Canvas `toDataURL`、纯算法 UTF-8 字节计算（100KB 校验）
- **系统触达**：Notification Kit（复习通知）、Form Kit（`EntryFormAbility` + `WidgetCard`）
- **可视化与检索**：`CanvasRenderingContext2D.arc()` 自绘环形饼图；`WebSearchService` 内置必应 RSS + 可选自定义端点
- **测试**：`entry/src/test` 测试夹具与 15 个核心用例（仅 `@ohos/hypium` 本地单元测试使用，应用内临时测试入口与 `TestPanel` 已移除；`oh-package.json5` devDependencies 引入 `@ohos/hypium@1.0.30`）

## 八、测试与验收（本地单元测试）

测试代码与测试数据统一放在 `entry/src/test`，不参与主程序任何启动注入逻辑；应用内「测试入口（临时）」与 `TestPanel` 已移除：

| 文件 | 说明 |
|------|------|
| `TestData.ets` | 4 会话 / 14 条记录夹具（来源 4/6/4、课堂 8 / 课下 6、待确认 3、已修正 1），以及超过 100KB 的超限会话夹具 |
| `TestSuite.ets` | 15 个用例：夹具完整性、笔记状态与修正留痕、存储序列化往返与脏数据兜底、接力校验和与字节数、接力包构建/超限裁剪/篡改拒绝、接力合并去重与本地修改保护、复习卡/错题卡生成、设备识别与画像权重纯函数、端侧技能参数校验与统计、国际化词典完整性与动态键、距创建时长格式化、中英文 Prompt 与画像紧凑上下文、英文笔记规则（出题/疑点/分词）、存储未初始化失败如实返回、复习间隔重复排程纯算法 |
| `LocalUnit.test.ets` / `List.test.ets` | `@ohos/hypium` 本地单元测试套件，逐个运行上述 15 个用例 |

运行方式：**命令行本地单元测试**（本机 DevEco Studio 工具链，实测 15 个用例全部通过）：

```bash
export DEVECO_SDK_HOME="C:/Program Files/Huawei/DevEco Studio/sdk"
"/c/Program Files/Huawei/DevEco Studio/tools/node/node.exe" \
  "C:/Program Files/Huawei/DevEco Studio/tools/hvigor/bin/hvigorw.js" \
  --mode module -p module=entry@default -p product=default test --no-daemon
```

运行后结果位于 `entry/.test/default/intermediates/test/coverage_data/test_result.txt`（`Tests run: 15, Failure: 0, Error: 0, Pass: 15`）。

> 说明：`TestPanel.ets` 与 `Index.ets` 中的临时测试入口导入、菜单项与面板分支均已移除；`entry/src/test` 保留供 `@ohos/hypium` 本地单测继续使用。
