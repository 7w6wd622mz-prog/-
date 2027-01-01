# 音羽陪跑账号分析（iOS v1.3）

仅供内部使用的 iPhone 应用，服务于抖音账号「然羽的声音」。围绕二次元配音、声优小剧场、氛围感配音，提供账号体检、作品数据分析、粉丝画像、区间预测、原创文案创作与**增长引擎**（涨粉漏斗、爆款基因、选题机会矩阵、发布热力图、涨粉目标、AI 增长策略），并把历史作品沉淀为账号长期记忆；支持从抖音真实截图（单作品数据详情 / 作品分析 / 粉丝分析 / 粉丝画像 / 粉丝兴趣）识别并落库，并新增「高低作品对比」自动挑出近期最高分与最低分作品诊断差距原因。

- 固定账号：`然羽的声音` / 初始密码：`1219962997`（仅本地校验，不开放注册）
- 技术栈：SwiftUI + Swift Charts + Vision OCR + SQLite3 + Keychain + CryptoKit，**零第三方依赖**
- 最低系统：iOS 16.0（iPhone 竖屏）
- AI 接口：DeepSeek（兼容 `/chat/completions` 协议，Base URL 可在设置页修改）
- 版本：v1.3（Build 7），数据库 `user_version = 3`（21 张表，v3 仅新增 `work_comparisons`）

> ⚠️ 构建验证状态（如实说明）：
> - **Linux 逻辑回归（v1.3 Build 7 已通过）**：模型 / 数据库 / 仓储 / 统计 / 知识库 / 预测 / 增长引擎 / 高低作品对比 / 截图解析器 / 截图导入 / AI 客户端在 Linux 上用 Swift 5.10 做真实类型检查，并运行 **133 项**运行时测试全部通过（含增长引擎 20 项、高低对比 21 项、五类真实截图解析 20 项、AI 解码与截断修复等），见 `scripts/linux-check/run.sh`。
> - **macOS 构建（v1.3 Build 7 已通过）**：GitHub Actions `macos-15-intel`（Xcode 16.4）构建未签名 IPA 成功：1,456,648 字节，arm64，无 `_CodeSignature` 与 `embedded.mobileprovision`，Info.plist 版本 `1.3 (7)`，最低 iOS 16.0。
> - **模拟器测试（v1.3 Build 7 已通过，iOS 18.5 / iPhone 16）**：单元测试 **16/16** 通过（含 5 项真实截图 Vision 端到端测试与 `testComparisonAnalysisAndPersistence`）；UI 冒烟测试 348.7 秒通过，产出 19 张截图（登录、总览、增长引擎四段、高低作品对比 3 张、作品、体检（含粉丝画像）、文案、我的）。
> - **仍未验证**：真机安装（全能签签名）、相册选图 + Vision OCR 真机导入、DeepSeek 实际调用（截图结构化 / 增长方案 / 高低对比归因 / 文案）、录音与播放；需真机与真实 Key 验证。

---

## 一、构建未签名 IPA（不代签名）

### 方式 A：GitHub Actions（推荐）

仓库内置 `.github/workflows/build-ipa.yml`：推送到 `main` 或在 Actions 页手动 `Run workflow`，macOS runner 会执行：

```bash
xcodebuild -project YinyuAccount.xcodeproj -scheme YinyuAccount \
  -configuration Release -sdk iphoneos -destination 'generic/platform=iOS' \
  -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" build
```

随后把 `YinyuAccount.app` 放入 `Payload/` 压缩为 `YinyuAccount-unsigned.ipa`，作为 artifact（`YinyuAccount-unsigned-ipa`）上传，下载后直接用**全能签**签名安装。

### 方式 B：本地 Mac

```bash
bash scripts/build_unsigned_ipa.sh
# 产出：YinyuAccount-unsigned.ipa（未签名）
```

前提：Xcode 16+（工程使用 objectVersion 77 的 FileSystemSynchronizedRootGroup）。

### 逻辑层回归检查（无需 Mac）

```bash
SWIFTC=/path/to/swiftc bash scripts/linux-check/run.sh
```

只覆盖不依赖 SwiftUI 的纯逻辑与 SQLite 数据链路，用于快速回归：建表与迁移（20 张表、`user_version = 2`）、仓储读写、去重指纹、账号基准、知识库重建与检索、预测区间、回填命中、战绩统计、样本不足拒算、增长引擎（漏斗、周期对比、爆款基因、热力图 28 格、机会矩阵、7 天方案、目标进度、AI 未配置拒算、报告读写与 JSON 往返），以及 **5 类真实截图解析**（单作品数据详情 / 作品分析列表 / 粉丝分析 / 粉丝画像 / 粉丝兴趣）、截图确认后的落库与粉丝数据汇总、本地与 AI 解析合并，共 **133 项**。

### 模拟器测试（单元测试 + UI 冒烟）

`.github/workflows/simulator-tests.yml` 会在 macOS runner 的 iOS 18.5 模拟器（iPhone 16）上执行：

- `YinyuAccountTests`（v1.3 Build 7 共 16 项，新增高低对比分析/落库测试）：建表与登录（PBKDF2 校验）、知识库重建与检索、预测区间与回填、增长分析/目标/落库、**五类真实截图解析**（含柱状图刻度不被当作占比、本地/AI 合并）、**截图确认落库与粉丝数据汇总**、**AI 输出解码容错与截断修复**、**OCR 合并行多列数值拆分**、数值/日期解析，**真实 Vision OCR**（把已知文字渲染成图片再走 `OCRService.recognizeText`），以及 `RealScreenshotVisionTests` 的 **5 项真实截图 Vision 端到端测试**（用用户上传的 5 张抖音截图跑真实 OCR + 本地解析，断言字段与截图一致）和 `testComparisonAnalysisAndPersistence`（高低作品自动挑选、归因、落库与清理）。
- `YinyuAccountUITests`：启动（`YINYU_UI_TEST_SEED=1` 演示数据：18 条作品 + 粉丝分析/画像/兴趣示例）→ 输入密码登录 → 总览 → 进入「增长引擎」依次切换涨粉漏斗/爆款基因/选题矩阵/增长策略并各上滑截图 → 返回后依次切换作品/体检（含「粉丝画像」分段截图）/文案/我的 Tab 截图。
- 产物：`simulator-screenshots`（UI 测试附件 + `simctl` 截图）与 `simulator-test-logs`。

---

## 二、目录结构

```
YinyuAccount/
├── YinyuAccount.xcodeproj/          # 工程文件（objectVersion 77）
├── .github/workflows/
│   ├── build-ipa.yml                # 自动构建未签名 IPA
│   └── simulator-tests.yml          # 模拟器单元测试 + UI 冒烟测试 + 产物上传
├── scripts/build_unsigned_ipa.sh    # 本地构建脚本
├── scripts/linux-check/             # Linux 逻辑层类型检查 + 运行时回归测试（45 项）
├── YinyuAccountTests/               # iOS 单元测试（核心逻辑 + 增长引擎 + Vision OCR）
├── YinyuAccountUITests/             # iOS UI 冒烟测试（登录 + 增长引擎四段 + 五栏切换）
└── YinyuAccount/
    ├── App/YinyuAccountApp.swift        # 入口、AppState、RootView、路径（含测试种子开关）
    ├── Core/
    │   ├── Theme.swift                  # 黑金主题（黑色为主、金色为辅）、金色微光/星屑背景、滚动数字等组件（已去音符）
    │   ├── Models/
    │   │   ├── Models.swift             # 领域模型、AI 设置、JSON 工具
    │   │   ├── GrowthModels.swift       # 增长引擎数据结构（漏斗/基因/热力图/矩阵/目标/方案/AI DTO）
    │   │   └── ComparisonModels.swift   # 高低作品对比数据结构（高/低作品、指标、差异因子、归因、报告）
    │   ├── Database/
    │   │   ├── SQLiteDatabase.swift     # SQLite3 封装（WAL、外键、参数绑定）
    │   │   ├── Migrations.swift         # v1 全部表 + v2 growth_reports + v3 work_comparisons（共 21 张表）
    │   │   └── Repositories.swift       # 各表 CRUD（含 GrowthRepo）
    │   ├── Security/Security.swift      # PBKDF2 密码哈希、Keychain、AuthService
    │   └── Services/
    │       ├── StatsService.swift       # 账号统计、趋势、话题、覆盖率
    │       ├── KnowledgeService.swift   # 账号知识库：统计抽取、置信度、检索
    │       ├── AnalysisService.swift    # 单作品分析、账号体检、粉丝画像
    │       ├── PredictionService.swift  # 区间预测、回填误差、校准
    │       ├── GrowthService.swift      # 增长引擎：漏斗、周期对比、爆款基因、热力图、机会矩阵、方案、目标、AI
    │       ├── ComparisonService.swift  # 高低作品对比：自动挑选、指标/内容归因、建议、AI 深入归因
    │       ├── StudioService.swift      # 灵感扩展、文案生成、改写
    │       ├── ScreenshotParser.swift   # 纯 Foundation 截图解析器：视觉行聚类 + 五类真实版式规则解析（与 Linux 测试共用）
    │       ├── ScreenshotImporter.swift # 确认后的截图字段落库（作品/快照/粉丝分析/画像/兴趣）
    │       ├── FanInsightStore.swift    # 粉丝分析 / 粉丝画像 / 粉丝兴趣（app_settings JSON）
    │       ├── BackupService.swift      # SQLite 备份 / JSON 导出 / 恢复 / 清空（含旧备份与粉丝数据清理）
    │       ├── UISeed.swift             # 仅 UI 测试用演示数据（YINYU_UI_TEST_SEED=1）
    │       └── Dedupe.swift             # 作品去重指纹
    ├── Integrations/
    │   ├── AI/AIClient.swift            # Provider 抽象 + DeepSeek 实现 + 重试/日志/JSON 校验
    │   ├── AI/PromptTemplates.swift     # 各用途 Prompt（含增长策略）、账号记忆注入、宽松解码
    │   └── OCR/OCRService.swift         # Vision OCR、字段字典、数值/日期标准化、截图解析流水线
    └── Features/
        ├── Login/                       # 登录页 + 五栏 Tab（毛玻璃 TabBar、滚动导航栏毛玻璃）
        ├── Dashboard/                   # 总览（品牌 Hero、指标块、趋势、增长入口）
        ├── Growth/                      # 增长引擎（目标、高低作品对比、漏斗、爆款基因、选题矩阵、增长策略）
        ├── Works/                       # 作品列表、详情、编辑、截图导入确认
        ├── Checkup/                     # 账号体检、粉丝画像、话题分析、知识库
        ├── Studio/                      # 灵感扩展、文案工坊、文案结果与改写、文案库
        ├── Prediction/                  # 作品预测、回填战绩
        └── Me/                          # 我的、AI 设置、备份与导出
```

---

## 三、补充设计建议的落地位置

| 建议 | 实现 |
|---|---|
| 账号长期记忆 | `KnowledgeService` + `knowledge_items` / `knowledge_evidence`：按场景、情绪、开头、话题、时段、时长分组统计，样本 ≥5 生成「已验证」，1~4 为「观察中」（置信度封顶 0.30），置信度 = `(1-e^(-n/8)) × 优于均值占比`，90 天半衰期；`StudioService.buildMemory` 检索 Top 经验注入 prompt，结果标注引用。知识库页可查看、重建、停用、删除。 |
| 灵感扩展模式 | `StudioService.expandInspiration`：种子 → 账号记忆检索 → 输出 3~4 个差异化方向（人物关系/叙事结构/配音形式不同），每个方向带 `rationale`、`isDataBacked`、`confidence`（无数据支撑时封顶 0.40 并在界面标注「通用建议」）→ 选定方向带入工坊生成完整文案。 |
| 预测真实性机制 | `PredictionService`：优先场景+情绪 → 场景 → 话题 → 全账号的同类样本；输出 P25–P75 区间与样本量、置信等级（≥15 高 / 8–14 中 / 3–7 低 / <3 拒绝预测）；修正因子来自知识库且限幅 x0.6~1.6；回填后计算区间命中、误差与偏差方向；某等级连续 4 次命中率 <35% 自动放宽区间系数并升级 `model_version`。 |

---

## 四、数据落库规则摘要

- 截图：`file_sha256` 唯一，重复导入直接拦截。
- 作品：`dedupe_key` 唯一（平台 ID 优先，否则 标题+15 分钟粒度发布时间+时长 的 SHA-256），重复识别合并到旧作品并追加快照。
- 截图字段：`ambiguity` 0 正常 / 1 模糊 / 2 缺失 / 3 歧义；缺失字段保存时留空，不填 0。
- 快照：同一作品+同一截图唯一；新快照写入时旧快照 `is_current=0`。
- 所有 AI 调用写入 `ai_requests`（用途、耗时、状态、错误），并可在 AI 设置页查看/清空。
- 增长报告：本地结果与 AI 结果写入 `growth_reports`，`ai_used` 标记是否包含 AI 方案；涨粉目标存 `app_settings.growth_goal_json`。
- 迁移：v2 只新增 `growth_reports` 表，不改旧表；更新与恢复保留历史作品与记录；旧备份缺少新表时自动跳过导入。

## 五、隐私与联网边界

- 本地：登录校验、截图 OCR（Vision）、全部统计、知识库、预测、增长引擎本地分析（漏斗/基因/热力图/矩阵/7 天方案/目标进度）、文案库、备份。
- 联网（DeepSeek）：截图结构化（只发送 OCR 文字，不发送原图）、作品分析点评、账号体检点评、粉丝画像、灵感扩展、文案生成/改写、增长策略方案（只发送本地统计文字，界面明示）、连通性测试。
- API Key 存 Keychain；导出与日志不包含 Key。
- 备份/导出/清除均可在「我的 → 备份与导出」完成。

---

## 六、v1.1 更新：视觉动效升级 + 增长引擎

> 注：v1.2 已将主题改为**黑金（黑色为主、金色为辅）并移除音符粒子**，多色渐变与音符描述为 v1.1 历史记录，详见第 7 节。

### 6.1 视觉与动效

- **主题**：粉 `#FF8FC7` / 天蓝 `#75D1FF` / 薄荷 `#78F0D1` / 金 `#FFD985` 多色渐变 + 深空底；`GlassCard` 液体玻璃（ultraThinMaterial + 渐变高光 + 顶部光斑 + 细描边）。
- **背景**：`AuroraField` 5 个漂移模糊光斑 + `ParticleField` 音符/星芒/光点；关闭动效时自动退化为静态 `RadialGradient` 极光。
- **组件**：按钮流光扫过、`RollingNumber` 数字滚动（紧凑格式自动保留有效精度，18,500 → `1.85万`）、`AnimatedProgressBar`、`ScoreRing` 旋转渐变、`PulseDot`/`PulseRings`、`EqualizerBars` 品牌均衡器、`GlassSegmentedPicker`（`matchedGeometryEffect`）、`.appear` 入场级联、登录页浮动图标、毛玻璃 TabBar 与滚动后毛玻璃导航栏。
- **动效开关**：`Theme.motionEnabled = !isUITestRun && !reduceMotion`，UI 测试（`YINYU_DISABLE_PARTICLES=1`）与系统「减弱动态效果」下关闭循环动画，避免 XCTest 空闲等待超时。
- **页面改造**：总览新增品牌 Hero（渐变头像、均衡器、粉丝数滚动、净涨粉徽章、今日增长提示、增长入口卡）、10 个图标配色指标块、渐变趋势图；我的、体检、文案、登录同步升级。

### 6.2 增长引擎（本地统计为主，AI 只做归纳与排期）

| 模块 | 说明 |
|---|---|
| 涨粉漏斗 | 播放曝光 → 互动 → 涨粉 → 净增留存；互动率健康区间 3%~12%，涨粉率 0.1%~0.5%；定位最大流失环节并给建议；综合置信度封顶 0.90 |
| 周期对比 | 近 N 天（7/30/90/全部）对比上一个 N 天：播放、净涨粉、发布数、互动率、涨粉率 |
| 爆款基因 | 8 维度（场景/情绪/开头方式/发布时段/发布日类型/作品时长/标题长度/话题数量）中位数 lift；指标可切 播放/涨粉率/互动率；置信度按样本量分级 |
| 发布热力图 | 7 天 × 4 时段 = 28 格；得分 = 0.5×播放比 + 0.25×互动比 + 0.25×涨粉比；最佳格金框标注 |
| 选题机会矩阵 | 场景×情绪（另含场景汇总、话题）；表现指数 100=账号均值，≥105 且产量低 = 高潜机会，≥105 = 已验证主力，<85 = 待优化；Swift Charts 散点图 + 均值线 |
| 涨粉目标 | 目标新增粉丝与截止日，进度环、日均需求、近 28 天实际日均净涨粉、预计达成日（仅作节奏参考） |
| 7 天增长方案 | 无需 AI 即可生成：诊断 + 7 条行动 + 选题想法 + 3 条排期 + 实验 + 风险 + 重点指标 |
| AI 深度方案 | DeepSeek `Purpose.growth`：引用数字与样本量、不编造未提供数据、不预测未发布作品播放量、样本 <5 在风险首条提示；结果落库可回显 |

> 详细口径、阈值、置信度分级、Prompt 约束与数据库迁移见《音羽陪跑账号分析-数据架构与AI机制设计.md》第 10 节。

### 6.3 测试专用演示数据

- `UISeed.seedIfNeeded` 仅在 `YINYU_UI_TEST_SEED=1` 且库中无真实作品时写入 18 条演示作品（`source = uitest_seed`）；日常启动、真机与用户数据不受影响，清空业务数据时一并移除。


---

## 七、v1.2 更新：黑金主题（去音符） + 五类真实截图识别

### 7.1 主题与动效调整

- **黑金主色**：背景近黑（`#060605` / `#020202`），卡片深炭黑 + 金色细描边，主强调色统一为金色系（`#E8C26B` / `#F7E3B0` / `#B0873B`）；`Theme.purple*` 旧调用名保留但已指向金色，页面无紫色残留。香槟金 / 古铜金 / 银灰作辅助，薄荷绿仅用于「正向 / 健康」状态。
- **去掉小音符粒子**：`ParticleField` 只保留四角星芒与细小光点（数量 26，低透明度）；`AuroraField` / `StaticAurora` 改为低饱和金色微光光斑。登录页、总览、增长引擎等动画不变。
- **TabBar / 导航栏**：毛玻璃底改近黑半透明，选中态与返回按钮改金色。
- **持续动效开关**：仍由 `Theme.motionEnabled = !isUITestRun && !reduceMotion` 控制，UI 测试与「减弱动态效果」下无循环动画。

### 7.2 五类真实截图识别（本地规则 + DeepSeek 可选补充）

| 截图类型（抖音页面） | `screen_type` | 主要识别字段 | 确认后落库 |
|---|---|---|---|
| 单作品数据详情 | `work_detail` | 标题与 # 话题、发布时间、播放量/点赞量/评论量/分享量/收藏量/弹幕量、完播率、2s 跳出率、流量激励、播放量较往期 | 作品（标题/话题/发布时间）+ 指标快照（播放/赞/评/分享/收藏/完播率） |
| 数据中心 · 作品分析（前几个作品） | `work_list` | 每个作品的标题、时长（mm:ss，含与发布日期同一行）、发布时间、播放/点赞/评论/分享、流量激励 | 逐条新建或合并作品（时长/话题/完整标题）+ 快照 |
| 数据中心 · 粉丝分析 | `fan_data` | 粉丝指数（优先折线 tooltip 精确值如 11751，否则卡片值）、近 7 日变化、30 日互动/净增/取关/回访粉丝及 7 日值、关注来源首位渠道与占比/对比变化、结论原句 | 账号粉丝数 + 粉丝分析汇总（体检页「粉丝画像」顶部展示） |
| 数据中心 · 粉丝画像 | `fan_portrait` | 核心结论、性别占比（男 27% / 女 73%）、人数最多年龄段、年龄区间顺序、人数最多城市、城市顺序 | 粉丝画像汇总（体检页展示） |
| 数据中心 · 粉丝兴趣 | `fan_interest` | 核心结论、最感兴趣内容、兴趣分布顺序、全部粉丝常搜词与热度 | 粉丝兴趣汇总（体检页展示） |

实现要点：

- **纯本地解析**：`ScreenshotParser` 用 Vision OCR 的 `boundingBox` 按 y 聚类为视觉行、行内按 x 排序；标签与数值支持「同一行右侧 / 下一行左边界对齐 / 合并数值行按顺序」三种布局；`leadingValueToken` 防止把「2s跳出率」「30日净增」误读为数值；变化小字按列 x 对齐并截断相邻单元格粘连（如「7日取关49」「7日回访51」）。
- **AI 仅作补充**：配置 DeepSeek 时再调用一次截图结构化，合并时**本地已有有效值的字段优先**，AI 只补缺失字段与未知类型；AI 失败或未配置时仍可完成识别与导入（`parserEngine` 记录 `vision+local` 或 `vision+local+deepseek`）。发送给接口的仍只有 OCR 文字，不发送原图。
- **不编造数据**：柱状图纵轴刻度（0% / 30% / 60% 等）明确不作为粉丝占比，年龄/城市/兴趣只记录最多项与标签顺序；缺失字段留空显示「未识别」，不填 0。
- **作品合并**：同一标题（或单作品页截断标题是完整标题的前缀）且发布时间在 15 分钟窗口内，即使时长不同也合并为同一作品，并保留更完整的标题。
- **体检页展示**：`账号体检 → 粉丝画像` 顶部新增「粉丝分析（截图识别）」「粉丝画像（截图识别）」「粉丝兴趣（截图识别）」三张卡片，数据来自 `app_settings` 的 `fan_analysis_json / fan_portrait_json / fan_interest_json`，清空业务数据时同步移除。
- **测试专用演示数据**：`UISeed` 额外写入上述三类示例（仅在 `YINYU_UI_TEST_SEED=1` 且库中无真实作品时），用于模拟器截图核验。

### 7.3 已知限制

- 本地规则按当前抖音版式设计（2027-01-01 截图）；若页面改版或截图被裁剪导致标签缺失，对应字段会显示「未识别」，可在确认页手动填写，或配置 DeepSeek 作为补充。
- 粉丝画像 / 粉丝兴趣截图中的柱状图没有数值标签，应用不推算各分段百分比。
- 本地解析按当前抖音版式（2027-01-01 截图）设计，页面改版后可能需要同步调整规则。

### 7.4 Build 5 修复：AI 截图解析失败与真实截图验证

- **根因**：截图结构化结果 `ScreenshotParseResult` 之前按 Swift 默认规则解码（要求 `screenType` 驼峰键），而提示词让 DeepSeek 返回 `screen_type`（下划线键）；同时 `fields` 中任一字段格式不合模板都会让整份 JSON 解码失败，导致旧包每次都会提示「AI 返回内容无法解析为预期 JSON」并让整张截图识别失败。
- **修复**：`ScreenshotParseResult` / `ParsedCandidate` 增加宽松解码：兼容 `screen_type` / `screenType`、`schema_version`、`data/result/output` 外层包裹、`fields` 字典形式、`warnings` 单字符串，逐项跳过坏字段；`AIClientJSON.repairTruncated` 对 max_tokens 截断的 JSON 截去最后一个不完整成员并补齐括号（无法修复时仍按失败处理，不伪造数据）；截图解析提示词精简输出（不要求 `raw`，`note` 可选，字段 ≤25）降低截断概率。AI 失败或未配置时只用本地规则结果继续识别，不再阻断。
- **解析器加固**（针对真实 Vision OCR 输出）：连字符/短横/长横归一为 `-`（年龄区间 `24–30`）；OCR 把一行多列合并成一个块时按保留空格的原文拆分数值（避免 `304 60` 被粘成 `30460`），`readAfterPrefix` 对合并块按字符比例估算列位置对齐变化小字；关注来源结论跨行拼接；tooltip 精确粉丝数允许分处 1~3 行；城市/兴趣标签单块粘连时按词表顺序拆分。
- **真实截图测试**：`YinyuAccountTests/Fixtures/real_*.png` 为 5 张真实截图，`RealScreenshotVisionTests` 在模拟器跑真实 Vision OCR 并对单作品 / 作品分析 / 粉丝分析 / 粉丝画像 / 粉丝兴趣逐一断言字段值。


---

## 八、v1.3 更新：高低作品对比诊断

### 8.1 功能

入口在「增长引擎」页顶部的「高低作品对比」卡片，打开后自动完成挑选与对比，不需要手动选作品。

| 模块 | 口径 |
|---|---|
| 自动挑选 | 在所选周期（近 7 / 30 / 90 天）带播放量的作品中，先排除发布不足 24 小时的作品（避免刚发布数据未稳定被误判；若排除后不足 4 条则不排除），按综合表现指数 = 0.5×播放比 + 0.25×互动率比 + 0.25×涨粉率比（相对这些作品的中位数，100 = 中位数，范围 0~200）取最高分为「高质量作品」、最低分为「低质量作品」；不足 4 条明确提示样本不足 |
| 指标对比 | 播放量 / 点赞 / 评论 / 分享 / 收藏 / 互动率 / 涨粉率 / 完播率 / 时长：高分值与低分值、倍数或差值，金色 = 高质量、银灰 = 低质量；互动率 =（赞+评+分享+收藏）/ 播放 |
| 内容特征差异 | 场景、情绪、开头方式、发布时段、工作日/周末、时长档、标题长度档、话题数量档；标注「不同 / 相同」，并用同维度基因 lift（含样本量 n）作为账号历史证据 |
| 差距归因（本地规则） | 类别为 流量 / 互动 / 涨粉 / 完播 / 内容，按权重排序（播放按倍数对数、互动与涨粉按比值、内容按 lift 差，内容维度最多保留 2 条），每条标注「有数据支持」或「待验证假设」 |
| 可执行建议 | 复刻结构/时段、分享与评论引导、完播优化、涨粉引导、2 条同类型小范围验证，共 4~6 条 |
| 样本与局限 | 明示自动挑选规则、排除的新作品数、n=1 vs n=1 不等于因果、缺失指标提示、置信度（上限 0.60，样本 <6 时不超过 0.40） |
| AI 深入归因 | DeepSeek `Purpose.compare`：只发送本地统计文字，不发送截图；要求引用数字与样本量、不得把相关当因果、不得编造数据或预测未发布作品；输出 summary / reasons（title、detail、evidence、confidence）/ actions / caveats；结果写入 `work_comparisons`（ai_used = 1），同周期再次进入可回显；样本 <4 不生成，未配置 Key 时按钮不可用并提示 |

数据层：迁移 v3 只新增 `work_comparisons` 表（共 21 张表），不改旧表；旧备份恢复缺少该表时自动跳过；JSON 导出增加 `work_comparisons`；清空业务数据同步清理。

### 8.2 诚实边界

- 对比只读取本机已录入的作品快照，不抓取平台实时数据、不编造热点；只说明这两条作品的差距体现在哪些指标与内容特征上，不能证明「场景 / 时段 / 时长」导致差距，需发 3 条以上同类作品验证。
- AI 归因为可选的归纳层，本地归因与建议在未配置 DeepSeek 时也能完整使用。
