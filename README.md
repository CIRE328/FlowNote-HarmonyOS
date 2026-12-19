# FlowNote · 接力式 AI 学习流（HarmonyOS NEXT 可运行工程）

赛题一「AI 赋能学习生产力」参赛作品的可运行版本（当前版本 1.5.0）。工程为 HarmonyOS NEXT 原生应用（Stage 模型，兼容 HarmonyOS 26.0.0 / API 26），可直接导入 DevEco Studio 编译运行。

## 一、快速开始

1. 打开 DevEco Studio（建议 5.0 及以上），选择 `File > Open`，选中本目录 `FlowNote/`。
2. 等待依赖同步（首次需联网下载 hvigor 依赖）。
3. 连接真机或启动模拟器，选择 `entry` 模块，点击 Run。
4. 首次启动会自动生成一组**测试数据集 / 演示会话**（4 个会话、14 条记录，会话标题带「【测试数据集】」前缀；术语标签为人工预置以便模拟器验证，并非端侧 NLP 模型输出，符合赛题"数据诚实"要求）。配合一份已知答案的虚拟画像可逐项验证八维画像与确认入库闭环；笔记页顶部在多会话时会出现**会话切换条**，可切到指定会话逐条确认。
5. **（可选）接入云端大模型**：左上角菜单 →「设置」→「在线大模型」，填入兼容 OpenAI `/chat/completions` 协议的服务地址、API Key 与模型名并开启（输入框不预填默认值）。不填也能使用全部端侧功能；开关关闭时不会发出任何网络请求。
6. **（可选）联网检索**：资料整理默认使用内置必应 RSS 搜索（无需 Key）；如需自有检索服务，可在「资料」页 →「检索端点设置」填入支持 `GET ?q=关键词` 的端点（自定义端点优先）。内置与自定义检索均失败时会明确标注「未联网检索」。
7. **重新载入测试集**：左上角菜单 →「设置」→「清除所有信息」，然后**完全重启应用**即可重新生成这一组测试会话（全量清除会同时清空已确认库、接力记录、复习进度、资料库、目标与计划、画像快照与校准、云端与检索配置）。只想清学习记录、保留配置时用同页的「删除笔记、接力与复习进度」。

> 若使用模拟器：应用接续、跨设备协同、端侧 Kit 等能力需在真机上验证，但采集—笔记—复习—画像—资料的界面闭环在模拟器上即可跑通；云端问答与联网检索需联网并自行配置服务商。

## 二、工程结构

```
FlowNote/
├── AppScope/                        应用级配置（bundleName、图标、应用名）
├── entry/src/main/
│   ├── ets/
│   │   ├── entryability/EntryAbility.ets   入口；含应用接续 onContinue/onNewWant
│   │   ├── model/
│   │   │   ├── DataModels.ets       数据模型（来源/置信度/校验态/场景/修正历史/时间码）
│   │   │   ├── StorageService.ets    Preferences 持久化 + 通用 KV/序列化/清空
│   │   │   ├── AICapabilityService.ets 端侧 AI：OCR 识别、语音识别、语音朗读
│   │   │   ├── NlpService.ets        端侧 NLP：中文分词 + 实体抽取（术语标签）
│   │   │   ├── AIService.ets         入库时术语补齐 + 复习卡出题（规则，边界见第四节）
│   │   │   ├── DeviceService.ets     相机/相册/麦克风/文档选择与沙箱拷贝
│   │   │   ├── DocumentParseService.ets 端侧文档解析：PDF(PDFKit)/Word·PPT(zlib 解压+OOXML 抽文字)
│   │   │   ├── MediaImportService.ets 音视频元数据提取（AVMetadataExtractor）
│   │   │   ├── DeviceTypeService.ets 手机/平板/电脑识别 + 折叠状态 + 手动覆盖
│   │   │   ├── RelayService.ets      接力包（打包/100KB 校验/恢复/日志/阅读位置）
│   │   │   ├── DistributedSyncService.ets 分布式数据对象发布与订阅
│   │   │   ├── NotificationService.ets    复习提醒系统通知
│   │   │   ├── SeedData.ets          演示数据
│   │   │   ├── AppState.ets          AppStorage 键定义
│   │   │   ├── LLMConfigService.ets  云端大模型配置（用户自填，本机持久化）
│   │   │   ├── CloudLLMService.ets   OpenAI 兼容 /chat/completions 网关（含 tools）
│   │   │   ├── WebSearchService.ets  可选联网检索端点（未配置如实降级）
│   │   │   ├── EdgeSkill.ets         端侧技能 Registry + Executor（OCR/分词/TTS/统计）
│   │   │   ├── SkillOrchestrator.ets 云决策→端执行→回传 两阶段编排（含降级）
│   │   │   ├── ConfirmedNoteStore.ets 已确认记录「数据库」（仅入库数据参与画像）
│   │   │   ├── MaterialStore.ets     用户资料库 + 分类结果 + 语言/场景标记
│   │   │   ├── GoalStore.ets         定期目标 + 学习计划持久化
│   │   │   ├── LearnerProfile.ets    学习者画像数据模型 + 校准/反馈持久化
│   │   │   ├── ProfileEngine.ets     八维画像端侧统计引擎 + 紧凑上下文（无模型参与）
│   │   │   ├── ProfileSnapshotStore.ets 画像本机快照 + 版本签名 + 按需重算
│   │   │   ├── PromptBuilder.ets     紧凑画像注入 + 引用维度 + 整理/计划/疑点 Prompt
│   │   │   ├── DoubtDiscoveryService.ets 疑点发现：JSON/原文定位校验/降级/回流
│   │   │   ├── MaterialOrganizeService.ets 资料整理：联网可选/分类校验/外文摘要
│   │   │   └── GoalPlanService.ets   目标→计划：云端生成 + 端侧模板降级
│   │   ├── components/
│   │   │   ├── Theme.ets             统一视觉规范（浅色/深色语义色、圆角、间距、字号）
│   │   │   ├── AppPanels.ets         设置/快速上手/功能说明/关于 四个菜单面板（统一标题、功能说明分组折叠）
│   │   │   ├── LLMSettingsPanel.ets  大模型接入设置面板（自填 Key/测试连接/清除）
│   │   │   ├── HandwritingBoard.ets  Canvas 手写批注画板
│   │   │   ├── PieChart.ets          Canvas 自绘饼图（扇区点击 / 图例）
│   │   │   ├── DoubtPanel.ets        疑点确认面板（采纳/忽略 + 来源标注）
│   │   │   ├── MaterialPanel.ets     资料整理面板（添加/整理按钮/分类可改/外文摘要）
│   │   │   ├── GoalPanel.ets         目标与计划面板（新增/生成/回看/完成）
│   │   │   └── CommonComponents.ets  状态标签/章节标题/笔记卡片（入库状态 + 场景）
│   │   ├── entryformability/
│   │   │   └── EntryFormAbility.ets  元服务卡片提供方
│   │   ├── widget/pages/
│   │   │   └── WidgetCard.ets        桌面卡片（待复习数量，点击进入）
│   │   └── pages/
│   │       ├── Index.ets             主入口：右上角菜单 + 顶部渐进模糊大标题栏 + HdsTabs 悬浮胶囊底部六 Tab
│   │       ├── CapturePage.ets       ① 采集（OCR/语音/手写/存疑 + 文档/音视频导入 + 云端翻译 + 场景切换）
│   │       ├── NotesPage.ets         ② 笔记（确认/修正并入库 + 疑点确认）
│   │       ├── RelayPage.ets         ③ 跨设备接力（一行设备 + 方向可视化）
│   │       ├── ReviewPage.ets        ④ 复习闭环（复习卡/错题卡/提醒/掌握度）
│   │       ├── ProfilePage.ets       ⑤ 学习者画像 + 八维饼图 + 规划问答
│   │       └── LibraryPage.ets       ⑥ 资料与目标（资料整理 / 目标计划 子切换）
│   └── resources/                   base/ 与 dark/（字符串/浅深色颜色/页面配置/图标）
└── 各 json5 / hvigorfile.ts 工程配置
```

## 三、六步闭环与赛题要求的对应

| 页面 | 闭环环节 | 体现的赛题要求 |
|------|----------|----------------|
| ① 学习采集 | 理解需求 | 多模态采集、"存疑"显式标记、**课堂/课下场景切换**（方向 1） |
| ② 笔记入库 | 数据把关 | 逐条确认/修正，只有**已入库记录**参与画像；疑点由 AI 提出、用户确认（数据诚实） |
| ③ 跨设备接力 | 用户行动 | 鸿蒙应用接续、任务状态接续（方向 6） |
| ④ 复习闭环 | 反馈调整 | 掌握度回流校准、推送可关闭（用户可控） |
| ⑤ 学习者画像 | 理解个人节奏 | 八维画像 + 饼图 + 引用维度；**画像本机快照**减少云端上下文开销 |
| ⑥ 资料与目标 | 持续积累 / 个性化 | 上传资料按画像分类（可修改）、定期目标生成个性化计划、**课堂内外分别安排** |

**本轮六条需求的落点**（详见第四节）：

1. **画像闭环 + 本机持久化**：用户上传资料、已确认记录、疑点确认反馈共同生成画像；画像以 JSON 快照保存在本机，附带 `compact` 紧凑上下文（约 300~500 字）。每次调用大模型都用 `ProfileSnapshotStore.resolve()` 读本地快照，签名一致则不重算、不重传原始笔记 —— 显著减少上下文开销。确认/上传/反馈会让签名变化，自动重算落盘，形成「资料与确认 → 画像 → 更准的疑点/规划 → 再确认」的循环。
2. **资料整理**：`MaterialOrganizeService` 结合画像与**可选联网检索**输出结构化分类；`itemIds` 逐条校验，禁止编造资料；分类名可改、条目可移出、结果须用户点「保存」才写回资料库（允许用户修改）。
3. **定期目标与计划**：`GoalStore` 保存周期/科目/场景/时长，`GoalPlanService` 用云端按画像生成计划，强制分为【课堂内】【课下】两段；计划与引用维度落盘可回看。
4. **区分课堂与课下**：`StudyScene` 贯穿会话、笔记、资料、目标、画像（新增第 7 维）与计划；采集页可切换，笔记卡片显示场景。
5. **笔记页精简 + 确认入库**：移除「端侧整理」按钮与「核对提示」面板（及对应死代码），保留每条记录的「确认无误 / 我要修正」；确认后写入 `ConfirmedNoteStore` 数据库并刷新画像；入库状态可见、可撤销。
6. **跨越语言障碍（自酌，克制实现）**：见第四节末尾的研判说明。

新增功能对应赛题方向 2（个人学习资料持续积累）、方向 3（学习过程反馈、适合个人节奏）与方向 5（跨语言学习交流）：画像、疑点、资料整理均复用本机已确认数据，不另起炉灶。

### 真实设备采集 + 华为端侧 AI（已实现，无文字模拟）

采集页不再提供任何文字模拟，三个入口全部调用真实系统能力，并直接给出识别结果：

| 功能 | 实现方式 | 权限 | 产出 |
|------|----------|------|------|
| 拍照识别板书 | Camera Kit 底层接口（`CameraInput` + `ImageReceiver` + `PhotoOutput`）→ 端侧 OCR | `ohos.permission.CAMERA`，使用时动态申请 | 照片 + 识别出的文字，作为一条笔记 |
| 相册选图识别 | `PhotoViewPicker.select()` → 端侧 OCR | 无需相册权限 | 同上 |
| 语音转写 | `speechRecognizer`（离线端侧） | `ohos.permission.MICROPHONE`，使用时动态申请 | 实时转写文本，结束即生成笔记 |
| 导入文档（课下） | `DocumentViewPicker` → 端侧解析（PDFKit / zlib 解压 OOXML） | 无需权限（系统 Picker） | 文档纯文本，作为一条「文档解析」笔记 |
| 导入音视频（课下） | `DocumentViewPicker` → `AVMetadataExtractor` 取元数据；音频可选云端转写 | 无需权限 | 「媒体信息」笔记 + 音频可另生成「云端转写」笔记 |
| 采集后翻译 | 可选开关，走云端大模型 `/chat/completions` | 需联网并配置云端 | 每条采集文本另生成一条「云端翻译 · 待核对」译文笔记 |

**识别能力来源**：`Core Vision Kit`（`textRecognition`）与 `Core Speech Kit`（`speechRecognizer`）是 HarmonyOS 系统级端侧 AI，与小艺共用同一套端侧引擎——离线运行、数据不出设备、无需联网与密钥。语音引擎创建参数 `online: 1` 即「离线模式」（官方当前仅支持离线）。另外笔记页的分词与实体抽取来自 `Natural Language Kit`（`textProcessing`），同样是端侧模型，详见第四节的能力边界。

**识别结果的诚实处理**：OCR 成功且识别到文字时，笔记置信度记 0.9；未识别到文字时置信度记 0.4 并自动标记为「待确认」；语音转写置信度记 0.92。所有识别结果都保留来源标注（如「拍照 · 端侧OCR」），可在笔记页逐条核对修正。

**真机要求**：端侧模型与相机/麦克风依赖真机；模拟器可能不支持，失败时会明确提示（如「当前设备不支持端侧语音识别」），不会用假数据填充。

### 导航与界面（1.5.0 UI 重构）

- **顶部悬浮栏**：遵循官方强调型标题栏规范（Title_L 30vp Bold、标题区 72vp、顶部 8vp 内边距）；左侧显示当前页面大标题，最右侧为鸿蒙原生圆形描边菜单按钮（系统 `dot_grid_2x2` 四点图标，展开时切换为系统返回图标 `chevron_left`），具备原生点击回弹、按压后跟手拖动微位移/形变、松手弹簧回位与柔和光晕；顶部不设底色，由内容层 `linearGradientBlur` 实现自上而下逐渐加重的渐进模糊，无硬分隔线。
- **菜单**：右上角菜单为 设置 / 快速上手 / 功能说明 / 关于 四项，以原生 `Menu` 弹出、`bindSheet` 半模态展示；四个面板首行统一显示标题；「功能说明」采用原生分组列表折叠样式（白色圆角卡片、行间内缩分割线、chevron 旋转展开），默认全部折叠，承接从主界面迁出的说明文字。
- **底部悬浮胶囊 Tab**：采集 / 笔记 / 接力 / 复习 / 画像 / 资料，采用官方 UI Design Kit 的 `HdsTabs` + `barFloatingStyle` 悬浮胶囊样式（高度 56vp、底部间距 28vp、沉浸光感材质、底部渐变遮罩），页签使用自定义 `tabBar` 构建器 + 系统 Symbol 图标，均分胶囊宽度并居中，选中项品牌蓝高亮并带缩放弹簧动画。
- **主界面精简**：各主页面只保留核心操作；说明性文字统一收进「功能说明」折叠分节。
- **视觉体系**：HarmonyOS 原生浅色 + 品牌蓝（`#0A59F7`），通过 `resources/base/element/color.json` 与 `resources/dark/element/color.json` 自动适配深色模式；全局统一圆角（卡片 16vp、按钮/输入框 12vp、标签 8vp）；状态栏与导航栏图标随浅/深色模式反色（通过 `resourceManager` 实时配置与 `onConfigurationUpdate` 刷新）。
- **原生弹窗与过渡**：修正与疑点使用半模态 `bindSheet`，图片预览使用 `bindContentCover`，危险操作使用原生对话框；六个主页面与四个菜单面板统一启用 `EdgeEffect.Spring` 弹簧边缘拉伸回弹。
- **设置面板**：承载在线大模型、设备自动识别与手动校正、数据管理（详见下节）。
- **画像页**为 `Canvas` 自绘饼图，支持八维切换与扇区点击查看数据口径；**资料页**含「资料整理」与「目标与计划」两个子视图，采用原生风格分段切换。

### 设备识别与接力

**1. 识别手机 / 平板 / 电脑（折叠手机算手机，折叠电脑算电脑）**

判定依据只有硬件类型 `deviceInfo.deviceType`，**不使用屏幕宽度或断点**。有两类必须避免的误判：

- 折叠**手机**（大折叠 Mate X、阔折叠 Pura X、三折叠 Mate XT）展开后宽度接近平板，按宽度会被误判成平板；它们的 `deviceType` 恒为 `'phone'`，所以只看 `deviceType` 就天然算手机。
- 鸿蒙**电脑**（含折叠电脑 MateBook Fold）的 `deviceType` 是 `'2in1'`，屏幕同样很大；绝不能因为"不是 tablet"就兜底成手机，必须单独归为电脑。

| deviceType | 归类 | 说明 |
|-----------|------|------|
| `phone` / `default` | 手机 | 含全部折叠手机（大折叠/阔折叠/三折叠）与直板手机 |
| `tablet` | 平板 | — |
| `2in1`（部分版本为 `pc`） | 电脑 | 鸿蒙电脑、折叠电脑，**不按手机处理** |
| `tv` / `wearable` / `car` 等 | 手机（并如实标注） | 非手机/平板/电脑形态按最常见形态处理，可手动校正 |

折叠能力 `display.isFoldable()`、折叠状态 `display.getFoldStatus()`、`foldStatusChange` 监听只用于**辅助展示**（如"折叠电脑""三折展开态"），不改变归类。数值 ≥ 11 的 `FoldStatus` 为双折叠轴状态，据此识别三折叠。

> 分发配置：`module.json5` 的 `deviceTypes` 已声明 `default`（手机）、`tablet`（平板）、`2in1`（电脑）。不声明 `2in1` 时鸿蒙电脑端无法安装本应用。

**2. 手动校正（在「设置」中）**

设置面板提供「跟随自动 / 手机 / 平板 / 电脑」四选一，选择通过 Preferences 持久化，优先级高于自动识别。生效结果写入 AppStorage，接力页与 `onContinue` 共用。接力页顶部**只用一行**显示当前生效设备，不再堆叠识别详情。

**3. 接力的具体功能**

- **打包**：把完整会话（含全部笔记、来源、置信度、校验状态）连同设备画像序列化为接力包，用 `util.TextEncoder` 精确计算 UTF-8 字节数，按官方约束校验 **100KB 上限**；超限则自动降级为仅传会话 ID 并提示改用分布式数据对象。
- **持久化与恢复**：接力包存入 Preferences；点「接收接力」会反序列化重建 `StudySession` 与 `NoteItem` 实例，真正替换界面数据并更新"当前设备/已接续"状态，因此在**单台设备或模拟器上就能完整验证闭环**。
- **日志**：记录每次发起/接收的时间、源设备、目标设备、笔记数、字节数与结果。
- **真实应用接续**：`EntryAbility.onContinue()` 把同一份接力包写入 `wantParam['relayPackage']`；目标端 `onCreate`/`onNewWant` 检测 `LaunchReason.CONTINUATION` 后恢复，并调用 `setMissionContinueState(ACTIVE)` 支持迁回。`module.json5` 已配置 `continuable: true` 与 `continueType`。

**触发方式与边界（数据诚实）**：系统级应用接续由 **系统**（Dock 栏 / 超级终端 / 多设备协同）触发，应用侧只负责数据的保存与恢复。官方约束：双端需登录同一华为账号、开启 WLAN/蓝牙、开启「多设备协同 > 接续」、**不支持模拟器**；`wantParam` 数据需 < 100KB；自 API 12 起无需申请 `DISTRIBUTED_DATASYNC` 权限。本机 SDK 中旧 `continuationManager` 已 `deprecated since 22`，新版 `continueManager` 仅提供快速拉起结果监听——因此工程不调用任何"主动迁移"接口，接力页「接收接力」用于单机验证同一套打包—恢复逻辑。媒体素材仅保留来源路径，文件本体不随包迁移。

**关于"接入小艺"**：当前实现的是小艺同源的端侧 AI 识别能力（OCR/ASR），可直接运行。若要让用户"对小艺说一句话唤起本应用"，需通过意图框架（Intents Kit）注册预置意图（`insight_intent.json` + 意图执行器）并在 AppGallery Connect 提交审核，且意图名必须使用官方预置 Schema、不能自定义。这一路径已在本节与「关于」面板如实说明，当前版本未启用。

### 本轮补齐的能力

| 能力 | 实现位置 | 说明 |
|---|---|---|
| **多模态时间戳对齐** | CapturePage + DataModels | 课堂计时以会话创建为起点，每条笔记记录相对时间码；笔记页按时间码展示 |
| **来源锚点** | CommonComponents | 图片笔记点击可全屏查看；语音笔记点击可用端侧 TTS 朗读 |
| **修正留痕** | NoteItem.applyCorrection | 每次修正记录「原文→新文+时间」，卡片可展开查看历史 |
| **错题卡** | AIService + ReviewPage | 存疑 / 低置信度 / 被修正过的内容单独生成错题卡，与复习卡分组展示 |
| **掌握度回流** | ReviewPage | 掌握度写入 Preferences，重启与重新生成后保留 |
| **阅读位置恢复** | NotesPage + RelayService | 接力包记录笔记页滚动偏移，目标端自动滚回上次位置 |
| **手写批注** | HandwritingBoard | Canvas 绘制，导出 PNG 存入沙箱并生成手写笔记 |
| **文档解析** | DocumentParseService + CapturePage | 课下导入 PDF/DOCX/PPTX：PDF 用 PDFKit、Word/PPT 用 zlib 解压抽文字，端侧完成、数据不出设备；扫描件/图片型 PDF 文字层为空时自动逐页渲染走端侧 OCR（最多前 12 页） |
| **资料库文件导入** | MaterialPanel + DocumentParseService | 资料库支持从文件导入 PDF/Word/PPT/TXT/MD 并解析文本入库；扫描件 PDF 自动 OCR，仍识别不出时弹窗提示 |
| **音视频导入与转写** | MediaImportService + CapturePage + CloudLLMService | 课下导入 mp3/mp4/m4a 等：AVMetadataExtractor 取元数据；内容转写前自动探测所接模型是否支持 /audio/transcriptions，支持则生成待核对转写笔记，不支持或未配置时弹窗提示并暂不开放 |
| **采集后翻译与对照阅读** | CloudLLMService.translate + CapturePage + NoteCard + NotesPage | 可选开关 + 目标语言（中→英/英→中），译文保留原文；笔记卡双栏显示，笔记页提供「原文-译文对照阅读」模式，并保留确认入库 / 修订译文操作 |
| **间隔重复自动排程** | ReviewScheduler + ReviewPage | 简化 SM-2：已掌握按 1 天 → 3 天 → ×ease 递增，需巩固 1 小时后重排；提供今日到期统计、只看今日到期、到期排序，排程持久化 review_schedule_v1 |
| **内置联网搜索** | WebSearchService + MaterialPanel | 默认内置必应 RSS（cn/www 双源、无需 Key），自定义 GET ?q= 端点可选且优先；均失败时如实标注「未联网检索」 |
| **菜单与设置** | Index + AppPanels + LLMSettingsPanel | 菜单顺序 设置-快速上手-功能说明-关于；原「大模型」并入设置内「在线大模型」；顶部为渐进模糊大标题栏（无底色、不设品牌栏），状态栏按避让高度避让并随浅/深色反色 |
| **系统通知** | NotificationService | 复习提醒走系统通知，受「复习提醒」开关控制 |
| **元服务桌面卡片** | EntryFormAbility + WidgetCard | 2×2 卡片展示待复习数，点击进入应用 |
| **分布式数据对象** | DistributedSyncService | 接力时发布共享对象，目标端订阅同步（需双设备组网） |
| **数据管理** | SettingsPanel + DataResetService | 使用统计（会话/笔记/已修正/存疑）；「清除所有信息」清空本机全部数据，「删除笔记、接力与复习进度」只清学习过程数据（保留资料、目标、画像校准与配置），均二次确认 |
| **端侧 NLP 术语抽取** | NlpService + AIService | Natural Language Kit 中文分词 + 实体抽取，入库时静默补齐术语标签，复习卡用真实术语出题 |
| **云端大模型接入** | LLMConfigService + CloudLLMService + LLMSettingsPanel | 用户自填 OpenAI 兼容服务商配置；开关关闭即短路；超时/鉴权/限流返回可读错误 |
| **端侧技能化 + 两阶段编排** | EdgeSkill + SkillOrchestrator | 把 OCR / 分词 / TTS / 本机统计登记为 tools，云端决策、端侧执行、结果回传；不支持 tools 时自动降级 |
| **八维学习者画像** | LearnerProfile + ProfileEngine | 基于已确认记录与上传资料统计：VARK（推断可校准）、课程、知识点、薄弱环节、掌握度、时段、**课堂/课下**、**资料偏好** |
| **画像本机快照** | ProfileSnapshotStore + ProfileEngine.compact | 画像 JSON 落盘 + 版本签名；每次调用读取紧凑上下文，签名不变则不重算，减少上下文开销 |
| **画像驱动规划问答** | PromptBuilder + ProfilePage | 紧凑画像注入 Prompt，回答标注「云端生成」及引用维度；「有用/无用」回流权重 |
| **疑难点主动发现闭环** | DoubtDiscoveryService + DoubtPanel | 结构化 JSON 输出 + 原文逐字定位校验；用户采纳 → 待确认 → 错题卡；忽略 → 权重回流；均触发画像重算 |
| **已确认记录数据库** | ConfirmedNoteStore + NotesPage | 确认/修正才入库，入库状态可见、可撤销；只有入库数据参与画像（需求 5 数据诚实） |
| **资料库与整理** | MaterialStore + MaterialOrganizeService + MaterialPanel | 上传纯文本资料；可选联网检索；按画像分类、结果可改；外文资料云端中文摘要与术语对照 |
| **定期目标与计划** | GoalStore + GoalPlanService + GoalPanel | 周期目标 → 云端按画像生成计划，强制区分课堂内/课下；计划落盘可回看 |
| **课堂/课下场景** | DataModels + CapturePage + NotesPage + ProfileEngine | 场景贯穿会话、笔记、资料、目标、画像与计划（需求 4） |
| **Canvas 饼图可视化** | PieChart + ProfilePage | 零依赖自绘扇区，八维切换、扇区点击显示数据口径 |

**能力边界（已按真实实现逐处标注）**：见下一节。三层能力严格区分——端侧模型、端侧规则统计、云端 API 大模型；界面逐处标注来源，不把规则说成 AI，也不把云端生成说成端侧推理。

## 四、AI 能力边界：端侧模型 / 端侧规则 / 云端大模型

本工程采用**端云协同**：主推理为用户自行接入的云端 API 大模型，端侧模型降为辅助感知层。必须把三层能力分清，界面与文档都已按此表述。

**（1）端侧模型参与 —— 真模型推理，四类，离线**

| 能力 | Kit / 接口 | 产出 |
|---|---|---|
| 文字识别 OCR | Core Vision Kit `textRecognition` | 板书图片 → 文字 |
| 语音识别 ASR | Core Speech Kit `speechRecognizer`（离线） | 课堂录音 → 文字 |
| 语音朗读 TTS | Core Speech Kit `textToSpeech` | 笔记 → 朗读 |
| 中文分词 + 实体抽取 | Natural Language Kit `textProcessing` | 术语、时间/地点/人物标签 |

四类均离线运行、数据不出设备、无需密钥与权限。分词结果经词性过滤（`nz/nr/ns/nt/n/vn/an/i/l/v/a`）并按长度加权，去停用词后取前 6 个作为术语；实体抽取按 `DATETIME/LOCATION/NAME/URL` 四类转为「时间·xx」形式的标签。

**（2）端侧规则 / 统计 —— 无任何模型参与**

| 功能 | 实现 |
|---|---|
| 来源引用补齐 | 按来源类型拼「录音 mm:ss」「板书 #n」 |
| 置信度判定 | 命中「好像/大概/可能/似乎/不确定」等关键词则降到 0.68 并标待确认 |
| 错题卡分类 | 存疑 / 置信度 < 0.75 / 被修正过 |
| 复习卡出题 | 用端侧术语 + 固定句式（`请说明「X」在这条笔记中的作用`）；无术语时退化为首句复述 |
| 八维学习者画像 | `ProfileEngine` 只对**已确认入库记录**与**上传资料**计数：`source`/`course`/`tags`/`confidence`/`corrected`/`hadDoubt`/`mastery`/`createdAt`/`scene`/`lang` |
| 紧凑画像上下文 | `ProfileEngine.compact()` 把画像压成 300~500 字文本，随快照落盘；云端只接收它 |
| 资料整理分类校验 | `itemIds` 逐个比对资料库真实 id，无效 id 丢弃；未归类资料自动进「未分类」 |
| 计划端侧模板 | 云端不可用或失败时按周期/场景/科目拼出通用框架，不含个性化推理 |
| 画布饼图 | `PieChart` 用 `CanvasRenderingContext2D.arc()` 自绘扇区，无第三方图表库 |

画像不是模型生成，也不做语义归纳；VARK 是由记录方式**推断**的偏向（语音→听觉型、板书/拍照→视觉型、手写→读写型），界面标注「推断值 · 可校准」并提供手动修正。**需求 5 之后，未确认、待确认的记录不再进入画像**，画像反映的是用户认可的学习内容。

> **已移除**：笔记页「端侧整理」（一键分词）按钮、「核对提示」面板及其规则文案。术语标签改在用户确认/修正入库时由端侧 NLP 静默补齐，界面不再宣称存在页面级整理功能；`AIService.structureNotes()` / `reviewHint()` 及其死代码已删除。

**（3）云端 API 大模型 —— 用户自行接入，主推理层**

| 能力 | 实现 | 界面标注 |
|---|---|---|
| 学习规划问答 | `PromptBuilder.plan()` 注入紧凑画像 → `CloudLLMService.chat()` | 「云端生成 · AI 建议」+ 引用维度 |
| 疑难点主动发现 | `PromptBuilder.doubt()` 要求结构化 JSON → 逐条 `indexOf` 原文定位校验 | 「云端生成 · AI 推断」/「端侧规则 · 降级结果」 |
| 资料整理分类 | `PromptBuilder.organize()` + `MaterialOrganizeService` 校验 id | 「云端生成 · 按画像整理」/「端侧规则 · 降级结果」 |
| 定期目标计划 | `PromptBuilder.goalPlan()` 强制分课堂内 / 课下两段 | 「云端生成 · AI 计划」/「端侧模板 · 降级」 |
| 外文资料摘要 | 整理时对 `lang=en` 资料生成中文摘要 + 术语对照 | 「外文资料摘要 · 云端生成」 |
| 采集后翻译 | `CloudLLMService.translate()` 中→英 / 英→中，译文单独成笔记 | 「云端翻译 · 待核对」 |
| 音频内容转写 | `CloudLLMService.transcribeAudio()` 走 `/audio/transcriptions` | 「音频转写 · 云端生成」；服务商不支持时如实失败 |
| 端侧技能编排决策 | `SkillOrchestrator` 两阶段：云决策 → 端执行 → tool message 回传 | 列出本次调用的端侧技能 |
| 可选联网检索 | `WebSearchService` 调用用户自配 `GET ?q=` 端点 | 「已联网检索」/「未联网检索」，如实标注 |

协议为 OpenAI 兼容 `/v1/chat/completions`，用户自填 Base URL / Key / 模型名。密钥明文存于本机 Preferences 未加密，面板已明确提示；`enabled=false` 或配置不全时**直接短路，不发任何网络请求**。

**关键设计：画像本机快照 + 紧凑上下文（需求 1）**

- 画像由 `ProfileEngine` 统计后以 JSON 写入本机 `flownote_profile_snapshot_json`，附带版本签名（确认库版本 + 资料库版本 + 校准版本 + 掌握度内容）；
- `ProfileEngine.compact()` 生成 300~500 字的紧凑画像文本，随快照一起落盘。云端调用统一走 `ProfileSnapshotStore.resolve()`：**签名一致直接读本机快照**，不再重算八维、不展开全量明细、不重传原始笔记，显著减少上下文 token 与重复计算；
- 用户确认笔记 / 上传或整理资料 / 采纳忽略疑点 / 校准偏向 / 复习反馈变化 → 签名变化 → 下次调用自动重算并落盘，形成闭环；
- 疑点场景只发送用户主动选择的那一条记录，且要求 `quote` 必须是原文连续子串，否则丢弃；资料整理只发送标题 + 80 字摘录，不发送全文；
- 图片、录音等原始素材始终留在设备，端侧技能只输出文本结果。

**联网检索的诚实边界（需求 2）**：HarmonyOS 端没有开箱即用的搜索 Kit，用户自接的大模型也未必联网。因此本工程**不虚构联网能力**：默认使用内置必应 RSS 搜索（无需 Key），也保留自定义 `GET ?q=关键词`、返回 `{results:[{title,url,snippet}]}` 的检索端点且优先；两者均失败时界面明确显示「未联网检索」，整理仅基于本机资料与画像。联网与否以**本机是否真的取回结果**为准，不采信模型自报。

**替换契约**：`AIService` 现只保留 `enrichTags(notes)`（入库时静默补术语）与 `generateReviewCards(notes)`（同步、读 `NoteItem.tags`）。云端能力通过 `CloudLLMService` 独立接入；若要替换出题方式，改 `generateReviewCards` 方法体即可，页面代码无需改动。

**降级策略（三层都覆盖）**

- `NlpService` 先用 `canIUse('SystemCapability.AI.NaturalLanguage.TextProcessing')` 探测，再 `init()`；任一步失败返回 `ok=false`，入库时跳过术语补齐，画像的知识点维度可能为空，不填充假数据。
- 云端关闭 / 配置不全 / 网络失败 / 401 / 429 / 5xx → 返回可读错误，不生成假回答。
- 模型不支持 `tools`（HTTP 400）→ `SkillOrchestrator` 去掉 tools 重试一次，标记 `degraded`，不虚构技能执行结果。
- 疑点发现云端不可用 → 降级为端侧规则标记（不确定词 / 低置信度 / 术语标签），界面如实标注「端侧规则 · 降级结果」。
- 资料整理云端不可用 / JSON 解析失败 → 降级为按课程/语言/场景的端侧规则分类；外文资料**不生成**摘要（端侧无翻译能力），如实提示。
- 计划生成云端不可用 → 降级为端侧模板，明确标注「非 AI 生成」；模板仍按课堂内 / 课下分段，便于用户手动调整。
- 未配置检索端点 / 检索失败 → 资料整理标注「未联网检索」，不假称搜索过。

### 需求 6「跨越语言障碍」的研判与克制实现

赛题提到英语论文、外文教材、专业文献、课程视频、学术讲座。本轮对跨语言能力做了**分项落地与诚实标注**，能端侧做的做端侧、端侧做不了的明确走云端并如实提示：

- **文档解析与扫描件 OCR（端侧，已实现）**：采集页「课下」与资料库均支持导入 PDF / DOCX / PPTX（资料库另支持 TXT/MD）。PDF 走 `@kit.PDFKit` 的 `pdfService.PdfDocument.loadDocument()` + 逐页 `getTextContent()`；文字层为空（扫描件/图片型）时用 `PdfPage.getPagePixelMap()` 逐页渲染并走 Core Vision Kit 端侧 OCR（最多前 12 页），仍识别不出时弹窗提示；DOCX / PPTX 用 `@ohos.zlib.decompressFile` 解压后抽取 `<w:t>`（Word 正文）与 `<a:t>`（PPT 文本框）文本节点。
- **音视频与内容转写（已实现能力自检）**：采集页「课下」支持「导入音视频」，用 `AVMetadataExtractor` 提取元数据生成「媒体信息」笔记；内容转写前先探测所接大模型是否支持 `/audio/transcriptions`，支持则正常转写并生成待核对笔记，不支持或未配置时弹窗提示「内容转写暂不开放」。
- **端侧翻译（不存在）→ 云端翻译与对照阅读（可选，已实现）**：HarmonyOS 端没有可直接调用的端侧翻译模型。采集页「采集后翻译」走用户自接的云端大模型，译文保留原文；笔记卡双栏展示原文/译文，笔记页可开启「原文-译文对照阅读」模式，并支持确认入库与修订译文。
- **资料整理链路（复用需求 2）**：资料条目带 `lang` 与场景标记；资料库支持文件导入与扫描件 OCR；对外文资料由云端生成中文摘要与术语中外对照，校验 `itemId` 真实存在，界面标注「云端生成、未经事实核验」；语言分布作为画像第 8 维「资料偏好」。
- **仍受限的边界（如实标注）**：纯端侧离线翻译（无系统 API）、长视频转写的切分与进度提示、自动抓取外文原文（联网检索只补公开资料摘录）尚未实现；视频转写依赖服务商支持 `/audio/transcriptions`（不支持时弹窗并暂不开放）。

关键仍是「数据诚实」：端侧解析的文档文本标注「端侧解析」，云端转写标注「云端生成」，翻译标注「云端翻译」，视频与端侧翻译的边界在界面与本节如实说明，不把云端能力说成端侧能力。

**应用接续的真实触发方式**（`EntryAbility.ets` 已实现）：
- 真机、同一华为账号、开启 WLAN/蓝牙、开启「设置 > 多设备协同 > 接续」。
- 在源端打开应用并进入某个会话，从系统 Dock 栏 / 超级终端把它流转到目标设备（应用侧不能也不需主动调用迁移接口）。
- `onContinue` 会把**完整接力包**（`wantParam['relayPackage']`，< 100KB）写入 Want，目标端 `onCreate`/`onNewWant` 检测 `LaunchReason.CONTINUATION` 后反序列化恢复全部会话与笔记，并 `setMissionContinueState(ACTIVE)` 允许迁回。
- `RelayPage` 的「打包并发起接力 / 接收接力」按钮调用的是同一套 `RelayService`，可在单机/模拟器完整验证打包—恢复闭环；它不等同于系统级设备发现与组网。

## 五、已知限制（诚实说明）

- **端侧 NLP 本身仍只做切词与实体**：笔记页已不再提供页面级「端侧整理」；术语标签仅在用户确认 / 修正入库时由端侧 NLP 静默补齐，用于画像的知识点维度与复习卡出题。复习卡是「术语 + 固定句式」，不是模型命题。语义归纳与生成由用户自行接入的云端大模型承担；不接云端时规划问答、疑点发现、资料整理与计划生成不可用，界面不会假称具备。
- **云端能力完全取决于用户配置**：应用不内置任何服务端密钥或代理，需自行填写服务商地址、Key 与模型名。密钥目前**明文保存在本机 Preferences 且未加密**，请勿在公共设备填写；更安全的做法是后续升级为 `@kit.AssetStoreKit` 加密存储或团队服务端代理。
- **function calling 支持度差异**：端侧技能两阶段编排要求模型支持 OpenAI `tools` 协议；不支持时会自动降级为纯文本回答（不调用端侧技能），此时「端侧辅助云端」的价值无法体现。`jsonMode` 同理，部分服务商不支持 `response_format`，疑点发现会解析失败并降级为端侧规则。
- **疑点建议仍是 AI 推断**：虽已强制 `quote` 逐字定位校验，但 `reason` 的归纳可能不准确；采纳前需用户确认，采纳后只标记「待确认」并留痕，不自动改写笔记正文。
- **画像为统计而非测评**：VARK 仅由记录方式推断，术语热度来自端侧分词未做同义词合并，掌握度仅覆盖产生过复习反馈的卡片；样本（已确认记录 + 上传资料）不足 3 条时明确提示不稳定。画像可校准、可重置，但不宣称是心理学意义上的认知测评；快照按版本签名按需重算，签名不变时不重复统计。
- **端侧能力依赖真机**：OCR/ASR/TTS 与分词实体抽取均为系统端侧模型，模拟器可能不支持；`NlpService` 有 `canIUse` 探测与降级路径，失败会明确提示「端侧语言模型当前不可用」，不填充假数据。
- **演示数据**：`SeedData` 生成的会话为演示数据，真实使用时由用户采集替换。
- **系统级接续不支持模拟器**：华为官方明确说明应用接续暂不支持模拟器，需两台登录同一华为账号、开启 WLAN/蓝牙与「多设备协同 > 接续」的真机。模拟器上可用「接收接力」验证打包—恢复逻辑，但不会触发真实跨设备流转。
- **100KB 上限**：`wantParam` 数据需 < 100KB，超限会自动降级为仅传会话 ID；完整数据可走分布式数据对象（已接入，需双设备组网）。画像快照与校准**不写入接力包**，由目标端按本机数据重建快照，避免挤占配额。
- **媒体文件不随包迁移**：拍照/手写图片的 `mediaUri` 是源设备沙箱路径，跨设备后不可直接访问；接力包只保留路径作为来源标注。
- **持久化范围**：会话、修正历史、接力包、设备覆盖、掌握度、提醒开关、接力日志、云端配置、画像校准与反馈权重、**画像 JSON 快照与版本签名**、已确认记录数据库、资料库、目标与计划均用 Preferences 保存在本机。画像本体不再每次实时重算：`ProfileSnapshotStore` 按版本签名命中快照即直接复用紧凑上下文，签名变化才重算落盘。
- **分布式同步需组网**：`DistributedSyncService` 需要双端同账号 + WLAN/蓝牙组网，并申请 `DISTRIBUTED_DATASYNC` 权限；单机仅走本地接力包恢复。
- **未接入意图框架**：本版本未注册 `insight_intent.json`，因此暂不支持"对小艺说一句话唤起应用"；该能力需使用官方预置意图并在 AGC 审核。
- **文档解析为"抽取文字"而非还原排版**：PDF 优先取逐页文本，文字层为空时自动逐页渲染走端侧 OCR（最多前 12 页，OCR 失败弹窗提示）；Word/PPT 只取 `<w:t>`/`<a:t>` 文本节点，公式、批注、SmartArt 图形等不参与；超长文本会截断到约 3000 字。这些均非 AI 生成，是端侧规则解析与 OCR。
- **音视频内容转写有边界**：元数据提取是端侧能力；内容转写走云端 `/audio/transcriptions`，使用前自动探测模型是否支持，**多数国产服务商（如 DeepSeek）不提供该接口**，不支持或未配置时弹窗提示并暂不开放；单文件约 25MB 上限，长文件切分与进度提示后续优化。
- **翻译不是端侧能力**：HarmonyOS 无端侧翻译模型，采集页「翻译」走用户自接的云端大模型，译文为待核对笔记并保留原文，笔记卡双栏与笔记页「原文-译文对照阅读」并排展示；未配置云端时翻译会明确失败提示，不产生假译文。

## 六、技术栈

- ArkTS + ArkUI 声明式 UI（原生 `Menu` / `bindSheet` / `bindContentCover` + `Canvas` 自绘饼图/手写板）
- **原生界面与动效**：UI Design Kit `HdsTabs` + `barFloatingStyle` 悬浮胶囊页签、`linearGradientBlur` 渐进模糊标题栏、原生点击回弹/弹簧跟手动画、`EdgeEffect.Spring` 边缘回弹；浅色/深色双套颜色资源
- HarmonyOS NEXT Stage 模型（兼容 HarmonyOS 26.0.0 / API 26）
- @ohos.data.preferences 本地持久化（含画像 JSON 快照 + 版本签名、已确认记录库、资料库、目标库）
- AppStorage 跨页面状态共享（含 `@Watch` 驱动滚动恢复与饼图重绘）
- **云端接入**：`@kit.NetworkKit` 的 `http.createHttp()` + OpenAI 兼容 `/chat/completions`；`ohos.permission.INTERNET`
- **两阶段编排**：OpenAI `tools` 协议 + `tool` 消息回传，最多 3 轮，400 自动降级
- 应用接续（`continuable` + `continueType` + `onContinue` / `CONTINUATION` 恢复 + `setMissionContinueState`）
- 设备识别：Basic Services Kit（`deviceInfo.deviceType`）、ArkUI（`display.isFoldable` / `getFoldStatus` / `foldStatusChange`）
- **端侧 AI**：Core Vision Kit（`textRecognition` OCR）、Core Speech Kit（`speechRecognizer` 离线语音识别 / `textToSpeech` 朗读）、Natural Language Kit（`textProcessing` 中文分词 `getWordSegment` / 实体抽取 `getEntity`）
- **可视化**：`CanvasRenderingContext2D.arc()` 自绘环形饼图，零图表库依赖
- **画像快照**：`ProfileSnapshotStore` 落盘 JSON + 版本签名 + `ProfileEngine.compact()` 紧凑上下文
- **场景建模**：`StudyScene` 贯穿会话、笔记、资料、目标、画像第 7 维与计划
- **联网检索**：`WebSearchService` 默认内置必应 RSS，自定义 `GET ?q=` 端点可选且优先；均失败如实标注「未联网检索」「扫描件 OCR」：`DocumentParseService` 对无文字层 PDF 逐页 `getPagePixelMap()` + Core Vision Kit OCR（最多前 12 页）
- **跨设备同步**：ArkData（`distributedDataObject`）
- **系统触达**：Notification Kit（复习通知）、Form Kit（元服务卡片 `EntryFormAbility` + `WidgetCard`）
- **手写**：ArkUI Canvas（绘制 + `toDataURL` 导出 PNG）
- 100KB 精确字节校验：ArkTS（`util.TextEncoder`）
- 真实设备能力：Camera Kit（CameraInput / PhotoOutput / PhotoSession）、Core File Kit（PhotoViewPicker / fileIo）、Image Kit（ImageReceiver / PixelMap）、Ability Kit（动态权限申请）
