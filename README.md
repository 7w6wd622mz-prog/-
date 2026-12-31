# 音羽陪跑账号分析（iOS v1.1）

仅供内部使用的 iPhone 应用，服务于抖音账号「然羽的声音」。围绕二次元配音、声优小剧场、氛围感配音，提供账号体检、作品数据分析、粉丝画像、区间预测、原创文案创作与**增长引擎**（涨粉漏斗、爆款基因、选题机会矩阵、发布热力图、涨粉目标、AI 增长策略），并把历史作品沉淀为账号长期记忆。

- 固定账号：`然羽的声音` / 初始密码：`1219962997`（仅本地校验，不开放注册）
- 技术栈：SwiftUI + Swift Charts + Vision OCR + SQLite3 + Keychain + CryptoKit，**零第三方依赖**
- 最低系统：iOS 16.0（iPhone 竖屏）
- AI 接口：DeepSeek（兼容 `/chat/completions` 协议，Base URL 可在设置页修改）
- 版本：v1.1（Build 3），数据库 `user_version = 2`（20 张表，v2 仅新增 `growth_reports`）

> ⚠️ 构建验证状态（如实说明）：
> - **Linux 逻辑回归**：模型 / 数据库 / 仓储 / 统计 / 知识库 / 预测 / 增长引擎 / 截图导入 / AI 客户端在 Linux 上用 Swift 5.10 做真实类型检查，并运行 **45 项**运行时测试全部通过（含增长引擎 20 项：漏斗、爆款基因、热力图、机会矩阵、7 天方案、目标进度、周期对比、AI 未配置拒算与报告落库），见 `scripts/linux-check/run.sh`。
> - **macOS 构建**：GitHub Actions `macos-15-intel`（Xcode 16.4）`xcodebuild archive` + 打包未签名 IPA（arm64，无 `_CodeSignature` / `embedded.mobileprovision`，Info.plist 版本 `1.1 (3)`）已通过。
> - **模拟器测试**（GitHub Actions，iOS 18.5 / iPhone 16）：单元测试 **6/6** 通过（建表与登录、知识库、预测、增长分析/目标/落库、真实 Vision OCR）；UI 冒烟测试通过——登录 → 带演示数据的总览 → 进入「增长引擎」依次切换「涨粉漏斗 / 爆款基因 / 选题矩阵 / 增长策略」并各上滑截图 → 返回后切换五个 Tab 截图，共 14 张截图，见 `simulator-screenshots/`。
> - **仍未验证**：真机安装（全能签签名）、相册选图导入、DeepSeek 实际调用（增长方案 / 文案）、录音与播放；需真机与真实 Key 验证。
> - UI 测试通过环境变量 `YINYU_UI_TEST_SEED=1` 注入 `source = uitest_seed` 的演示作品（仅当库中无真实作品），不影响日常使用与真实数据。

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

只覆盖不依赖 SwiftUI 的纯逻辑与 SQLite 数据链路，用于快速回归：建表与迁移（20 张表、`user_version = 2`）、仓储读写、去重指纹、账号基准、知识库重建与检索、预测区间、回填命中、战绩统计、样本不足拒算，以及增长引擎（漏斗、周期对比、爆款基因、热力图 28 格、机会矩阵、7 天方案、目标进度、AI 未配置拒算、报告读写与 JSON 往返），共 **45 项**。

### 模拟器测试（单元测试 + UI 冒烟）

`.github/workflows/simulator-tests.yml` 会在 macOS runner 的 iOS 18.5 模拟器（iPhone 16）上执行：

- `YinyuAccountTests`（6 项）：建表与登录（PBKDF2 校验）、知识库重建与检索、预测区间与回填、数值/日期解析、增长分析/目标/落库，以及**真实 Vision OCR**（把已知文字渲染成图片再走 `OCRService.recognizeText`）。
- `YinyuAccountUITests`：启动（`YINYU_UI_TEST_SEED=1` 演示数据）→ 输入密码登录 → 总览 → 进入「增长引擎」依次切换涨粉漏斗/爆款基因/选题矩阵/增长策略并各上滑截图 → 返回后依次切换总览/作品/体检/文案/我的五个 Tab 截图。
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
    │   ├── Theme.swift                  # 多色渐变 + 液体玻璃主题、极光/粒子背景、滚动数字等组件
    │   ├── Models/
    │   │   ├── Models.swift             # 领域模型、AI 设置、JSON 工具
    │   │   └── GrowthModels.swift       # 增长引擎数据结构（漏斗/基因/热力图/矩阵/目标/方案/AI DTO）
    │   ├── Database/
    │   │   ├── SQLiteDatabase.swift     # SQLite3 封装（WAL、外键、参数绑定）
    │   │   ├── Migrations.swift         # v1 全部表 + v2 growth_reports（共 20 张表）
    │   │   └── Repositories.swift       # 各表 CRUD（含 GrowthRepo）
    │   ├── Security/Security.swift      # PBKDF2 密码哈希、Keychain、AuthService
    │   └── Services/
    │       ├── StatsService.swift       # 账号统计、趋势、话题、覆盖率
    │       ├── KnowledgeService.swift   # 账号知识库：统计抽取、置信度、检索
    │       ├── AnalysisService.swift    # 单作品分析、账号体检、粉丝画像
    │       ├── PredictionService.swift  # 区间预测、回填误差、校准
    │       ├── GrowthService.swift      # 增长引擎：漏斗、周期对比、爆款基因、热力图、机会矩阵、方案、目标、AI
    │       ├── StudioService.swift      # 灵感扩展、文案生成、改写
    │       ├── ScreenshotImporter.swift # 确认后的截图字段落库
    │       ├── BackupService.swift      # SQLite 备份 / JSON 导出 / 恢复 / 清空（含旧备份兼容）
    │       ├── UISeed.swift             # 仅 UI 测试用演示数据（YINYU_UI_TEST_SEED=1）
    │       └── Dedupe.swift             # 作品去重指纹
    ├── Integrations/
    │   ├── AI/AIClient.swift            # Provider 抽象 + DeepSeek 实现 + 重试/日志/JSON 校验
    │   ├── AI/PromptTemplates.swift     # 各用途 Prompt（含增长策略）、账号记忆注入、宽松解码
    │   └── OCR/OCRService.swift         # Vision OCR、字段字典、数值/日期标准化、截图解析流水线
    └── Features/
        ├── Login/                       # 登录页 + 五栏 Tab（毛玻璃 TabBar、滚动导航栏毛玻璃）
        ├── Dashboard/                   # 总览（品牌 Hero、指标块、趋势、增长入口）
        ├── Growth/                      # 增长引擎（目标、漏斗、爆款基因、选题矩阵、增长策略）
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
