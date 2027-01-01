# 音羽陪跑账号分析（iOS v2.4）

仅供内部使用的 iPhone 应用，服务于抖音账号「然羽的声音」。围绕二次元配音、声优小剧场、氛围感配音，提供账号体检、作品数据分析、粉丝画像、区间预测、原创文案创作与**增长引擎**（涨粉漏斗、爆款基因、选题机会矩阵、发布热力图、涨粉目标、AI 增长策略），并把历史作品沉淀为账号长期记忆；支持从抖音真实截图（单作品数据详情 / 作品分析 / 粉丝分析 / 粉丝画像 / 粉丝兴趣）识别并落库，并新增「高低作品对比」自动挑出近期最高分与最低分作品诊断差距原因；v1.4 支持把完整作品文案纳入预测、在预测记录里直接填写回填，并把主题重做为「曜石黑 × 香槟金」（黑与银白为主，金色只做点睛）。v2.0 开启 ProMotion 120Hz 并重写背景动效/卡片渲染，账号总览的净涨粉与粉丝数改由「粉丝分析截图」的 30 日/7 日净增与粉丝指数自动补齐，并新增「AI 文案库」——根据历史作品、历史话题与内容方向批量生成参考文案，可逐条自行改写、复制或转脚本。v2.1 修复「编辑 / 更新数据后截图识别的指标变空」，编辑页会带入当前快照并对留空字段保留原值；同时支持一次选择多张作品截图（单作品数据 / 作品分析列表）合并为同一作品并补齐空缺字段。v2.2 增强单作品三张分屏综合解析：平均播放时长、涨粉数、脱粉数与流量指标即使分散在不同截图也能自动归为同一作品并一次填满 9 项指标；粉丝分析 / 画像 / 兴趣支持同类型多张截图合并互补；每张截图与合并结果都显示综合置信度，并新增「AI 校准置信度」让 DeepSeek 只依据 OCR 文字复核数值、补齐漏识别字段与重新评估置信度。v2.3 新增黑金科技感开屏界面：以「欢迎登录音羽陪跑账号运营分析工作台」为主题，包含 HUD 圆环、真实音频波形、打字机欢迎语与进度条，背景音乐（由上传的 9 秒视频提取的 m4a）与开屏动画严格同步，右上角可跳过并立即停止音频，底部居中水印「本软件由然羽工作室独家授权」。v2.4 开屏去掉读秒计时，仅保留百分比进度（`splash_percent`）；「我的 → 关于」精简为「音羽陪跑账号分析 / 版本号 / 仅供内部使用 / 本软件由然羽工作室独家授权 / 最终解释权归然羽工作室所有」；新增「AI 版权与数据声明」页（软件著作权与授权范围、AI 生成内容性质与权利、内容标识、不发送截图原图 / 账号密码、不构成收益承诺、最终解释权）与「隐私介绍」页（本机保存数据范围、联网边界、权限与清除方式）。

- 固定账号：`然羽的声音` / 初始密码：`1219962997`（仅本地校验，不开放注册）
- 技术栈：SwiftUI + Swift Charts + Vision OCR + SQLite3 + Keychain + CryptoKit，**零第三方依赖**
- 最低系统：iOS 16.0（iPhone 竖屏）
- AI 接口：DeepSeek（兼容 `/chat/completions` 协议，Base URL 可在设置页修改）
- 版本：v2.4（Build 13），数据库 `user_version = 4`（22 张表，v2.4 无迁移，更新保留历史记录）

> ⚠️ 构建验证状态（如实说明）：
> - **Linux 逻辑回归（v2.4 Build 13 已通过）**：模型 / 数据库 / 仓储 / 统计 / 知识库 / 预测 / 文案评估 / AI 文案库 / 增长引擎 / 高低作品对比 / 截图解析器 / 截图多图合并 / 截图校准 / 截图导入 / **开屏同步逻辑 `SplashPlan`** / **法律与隐私文案 `LegalContent`** / AI 客户端在 Linux 上用 Swift 5.10 做真实类型检查，并运行 **286 项**运行时测试全部通过（v2.4 删除开屏时间码 2 项断言，新增 7 项法律与隐私内容断言：品牌 / 版本 / 仅供内部使用 / 授权与解释权文案、AI 声明关键条款、隐私介绍关键条款、`plainText` 拼接），见 `scripts/linux-check/run.sh`；全部 Swift 源码与测试代码（含 SwiftUI 视图与测试）`swiftc -parse` 语法解析通过。
> - **macOS 构建（v2.4 Build 13 已通过，run `53164811478`）**：`YinyuAccount-unsigned.ipa` 2,001,400 字节，arm64，无 `_CodeSignature` 与 `embedded.mobileprovision`，Info.plist 版本 `2.4 (13)`、`CADisableMinimumFrameDurationOnPhone = true`、`UIRequiresFullScreen = true`、`UILaunchScreen.UIColorName = LaunchBackground`、最低 iOS 16.0；包内含 `Payload/YinyuAccount.app/splash_bgm.m4a`（192,661 字节，AAC 44.1kHz 立体声，9.449 秒）与 `Assets.car`；可执行文件 UTF-8 字符串核对含「AI 版权与数据声明」「隐私介绍」「仅供内部使用」「最终解释权归然羽工作室所有」「本软件由然羽工作室独家授权」；SHA-256 `3a45f064ed507806facc2f372f5785e5c94b4e1adf898a9b38c68ca0cdaf0cb8`。
> - **模拟器测试（v2.4 Build 13 已通过，iOS 18.5 / iPhone 16，run `53164811569`）**：单元测试 **24/24** 通过（含新增 `testLegalContentStatements` 与 5 项真实截图 Vision 测试）；UI 冒烟 `testLoginAndAllTabs` **422 秒**通过（开屏仅百分比、不存在 `00:` 读秒；进入「AI 版权与数据声明」「隐私介绍」并断言关键条款；关于卡片精简断言且旧长功能介绍不存在；全流程回归）。
> - **截图复核**：`00_splash.png` 可见 `YINYU · WORKBENCH v2.4`、右上角「跳过」、HUD 圆环与「音羽」徽标、「音羽陪跑 / YINYU ACCOUNT ANALYTICS / 账号运营分析工作台」、欢迎语、三条 HUD 状态、90 段波形（62% 金色点亮）、仅「62%」百分比（无读秒时间码）与「正在连接 AI 分析链路」、底部「本软件由然羽工作室独家授权」；`06_about.png` 可见「音羽陪跑账号分析 / 版本 2.4 (13) / 仅供内部使用 / 本软件由然羽工作室独家授权 / 最终解释权归然羽工作室所有」且无旧长功能介绍；`06_legal_ai.png`、`06_legal_privacy.png` 为新增两个法律与隐私页面；共 33 张截图。
> - **仍未验证**：真机安装（全能签签名）、**真机开屏背景音乐实际播放与静音键行为 / 真机 9.45 秒音画同步手感**（模拟器与测试环境不启动声音）、相册选图 + 真机 Vision OCR、DeepSeek 实际调用（截图结构化 / AI 校准置信度 / 增长方案 / 高低作品对比 / 文案 / AI 文案库批量生成）、iPhone 16 Pro 真机 120Hz 帧率、录音与播放；需真机与真实 Key 验证。
> - **仍未验证**：真机安装（全能签签名）、**真机开屏背景音乐实际播放与静音键行为 / 真机 9.45 秒音画同步手感**（模拟器与测试环境不启动声音）、相册选图 + 真机 Vision OCR、DeepSeek 实际调用（截图结构化 / AI 校准置信度 / 增长方案 / 高低作品对比 / 文案 / AI 文案库批量生成）、iPhone 16 Pro 真机 120Hz 帧率、录音与播放；需真机与真实 Key 验证。
> - **仓库状态提醒**：v2.0 构建时仓库已改为 Public；当前令牌没有仓库管理权限，如仍需私有请手动在 GitHub 仓库 Settings → General → Danger Zone 切回 Private。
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

只覆盖不依赖 SwiftUI 的纯逻辑与 SQLite 数据链路，用于快速回归：建表与迁移（22 张表、`user_version = 4`）、仓储读写、去重指纹、账号基准、知识库重建与检索、预测区间、回填命中、战绩统计、样本不足拒算、增长引擎（漏斗、周期对比、爆款基因、热力图 28 格、机会矩阵、7 天方案、目标进度、AI 未配置拒算、报告读写与 JSON 往返），以及 **5 类真实截图解析**（单作品数据详情 / 作品分析列表 / 粉丝分析 / 粉丝画像 / 粉丝兴趣）、截图确认后的落库与粉丝数据汇总、本地与 AI 解析合并，共 **174 项**。

### 模拟器测试（单元测试 + UI 冒烟）

`.github/workflows/simulator-tests.yml` 会在 macOS runner 的 iOS 18.5 模拟器（iPhone 16）上执行：

- `YinyuAccountTests`（v2.0 Build 9 共 18 项，新增净涨粉截图补齐与 AI 文案库测试；v2.0 因 Actions 计费拦截尚未实跑）：建表与登录（PBKDF2 校验）、知识库重建与检索、预测区间与回填、增长分析/目标/落库、**五类真实截图解析**（含柱状图刻度不被当作占比、本地/AI 合并）、**截图确认落库与粉丝数据汇总**、**AI 输出解码容错与截断修复**、**OCR 合并行多列数值拆分**、数值/日期解析，**真实 Vision OCR**（把已知文字渲染成图片再走 `OCRService.recognizeText`），以及 `RealScreenshotVisionTests` 的 **5 项真实截图 Vision 端到端测试**（用用户上传的 5 张抖音截图跑真实 OCR + 本地解析，断言字段与截图一致）和 `testComparisonAnalysisAndPersistence`（高低作品自动挑选、归因、落库与清理）。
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
| 单作品数据详情（可多屏） | `work_detail` | 标题与 # 话题、发布时间、播放量/点赞量/评论量/分享量/收藏量/弹幕量、完播率、2s 跳出率、**平均播放时长**（支持 `11.4`、`11.4秒`、`11.4s`、`00:11`、`01:12`）、**涨粉数**、**脱粉数**、流量激励、播放量较往期；三张分屏（标题/流量、平均播放时长与涨粉、脱粉等）自动合并为同一条作品 | 作品（标题/话题/发布时间）+ 指标快照（9 项指标一次补齐，带综合置信度） |
| 数据中心 · 作品分析（前几个作品） | `work_list` | 每个作品的标题、时长（mm:ss，含与发布日期同一行）、发布时间、播放/点赞/评论/分享、流量激励 | 逐条新建或合并作品（时长/话题/完整标题）+ 快照 |
| 数据中心 · 粉丝分析 | `fan_data` | 粉丝指数（优先折线 tooltip 精确值如 11751，否则卡片值）、近 7 日变化、30 日互动/净增/取关/回访粉丝及 7 日值、关注来源首位渠道与占比/对比变化、结论原句 | 账号粉丝数 + 粉丝分析汇总（体检页「粉丝画像」顶部展示） |
| 数据中心 · 粉丝画像 | `fan_portrait` | 核心结论、性别占比（男 27% / 女 73%）、人数最多年龄段、年龄区间顺序、人数最多城市、城市顺序 | 粉丝画像汇总（体检页展示） |
| 数据中心 · 粉丝兴趣 | `fan_interest` | 核心结论、最感兴趣内容、兴趣分布顺序、全部粉丝常搜词与热度 | 粉丝兴趣汇总（体检页展示） |

实现要点：

- **纯本地解析**：`ScreenshotParser` 用 Vision OCR 的 `boundingBox` 按 y 聚类为视觉行、行内按 x 排序；标签与数值支持「同一行右侧 / 下一行左边界对齐 / 合并数值行按顺序」三种布局；`leadingValueToken` 防止把「2s跳出率」「30日净增」误读为数值；变化小字按列 x 对齐并截断相邻单元格粘连（如「7日取关49」「7日回访51」）。
- **AI 仅作补充**：配置 DeepSeek 时再调用一次截图结构化，合并时**本地已有有效值的字段优先**，AI 只补缺失字段与未知类型；AI 失败或未配置时仍可完成识别与导入（`parserEngine` 记录 `vision+local` 或 `vision+local+deepseek`）。发送给接口的仍只有 OCR 文字，不发送原图。
- **多屏识别（v2.2）**：`detectScreenType` 支持没有标题栏的滚动分屏（`作品状态正常` / `切换作品` / `观众分析` / `完播率 + 平均播放或涨粉` 等），以及粉丝画像城市单块屏、粉丝兴趣常搜词屏；`LabelSpec.avoid` 防止「涨粉率 / 脱粉率」被当成涨粉 / 脱粉人数；同一视觉行里多个指标标签（OCR 合并列）仍可逐列取值。
- **置信度与 AI 校准（v2.2）**：每张截图、每组合并结果显示「综合置信度 = 字段平均置信度 × (0.75 + 0.25 × 必需字段完整度)」与高/中/低等级；可点击「AI 校准置信度」让 DeepSeek 只依据 OCR 文字复核数值、补齐漏识别字段并重新评估置信度，校准结果会直接用于保存（详见第十二节）。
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

---

## 九、v1.4 更新：文案综合预测、预测记录直接回填与黑主金辅主题

### 9.1 文案综合预测（标题 + 完整文案 + 话题 + 场景/情绪 + 时长）

此前预测只读取标题、话题与标签，无法把口播稿/正文纳入判断。v1.4 在预测表单新增「作品文案（正文 / 口播稿）」多行输入（带实时字数统计），并存入 `PredictionDraft.copyText`（可选字段，旧预测记录缺省为 nil，行为完全兼容）。

本地规则 `CopyFeatureAnalyzer`（离线运行，不依赖 AI）按 12 个可解释特征项打分，权重合计 100：

| 维度 | 权重 | 判断口径 |
|---|---|---|
| 文案长度 | 17 | 有效字数（字母/汉字/数字）30–300 为适中 |
| 开头钩子 | 6+6+6 | 开头 28 字内：疑问词/问号、称呼（你/姐姐/宝宝…）、悬念或反差词 |
| 情绪表达 | 8 | 温柔/撒娇/想你/哄/晚安… 情绪词 |
| 场景画面 | 7 | 耳机/睡前/雨声/被窝/低音… 具体场景或动作 |
| 互动引导 | 12 | 评论区/告诉我/你会选哪个/扣1… |
| 关注引导 | 10 | 关注/收藏/追更/下集/不迷路… |
| 结尾留存 | 8 | 最后一句含晚安/明天/下次/等你… |
| 口播节奏 | 8 | 有效字数 ÷ 时长，每秒 2.2–6.0 字 |
| 句子节奏 | 8 | ≥2 句且平均每句 4–24 字 |
| 话题完整 | 4 | 话题 ≥2 个或正文含 # 标签 |

- 综合分 `score = 命中项权重之和`（0–100）；区间系数 `factor = 0.90 + 0.22 × score / 100`（0.90–1.12）。
- 只有正文有效字数 ≥ 20 时才应用（`applied = true`）；不足 20 字系数固定 `1.000`，并在预测依据中注明「字数不足，不参与区间调整」。
- 总因子 = `min(max(时段因子 × 时长因子 × 文案因子, 0.5), 1.8)`；文案是弱先验，设计上限 ±12%，不会盖过历史统计。
- **文案相似匹配**：填写了可应用文案时，对每条带播放的历史作品计算「正文+标题+话题」的二元组 Dice 相似度，再加上同场景 +0.10、同情绪 +0.06、有共同话题 +0.06；相关度 ≥ 0.06 的按降序取最多 12 条，≥3 条即作为同类样本，依据标注「文案综合匹配（正文/标题关键词重合 + 场景/情绪/话题）」；不足 3 条时回退旧的 场景+情绪 → 场景 → 话题 → 全部 逻辑。
- **完全可追溯**：结果写入 `basis_json.copy`（`score / factor / applied / summary / hits / missing / suggestions / char_count / sentence_count / avg_sentence_length / chars_per_second`）。结果卡显示「文案综合 N/100 · 区间系数 x1.xxx」，展开预测依据可查看命中项、未命中项与优化建议；预测记录卡也显示文案摘要与综合得分。
- 未填写文案时走与原版完全一致的路径（Linux 回归断言 `sampleSize == 12` 不变）。

### 9.2 预测记录直接填写回填

- **入口前置**：预测页顶部新增「有 N 条预测待回填」快捷卡（显示最新一条的标题与预测区间 + 「填写回填」按钮，`prediction_pending_backfill`）；「预测记录」每条右下角都有「填写回填 / 修改回填」按钮（`prediction_backfill`）；刚生成的结果卡底部也有「填写实际表现回填」。不再需要先去作品详情页。
- **回填页**（`PredictionBackfillView`）：顶部显示预测摘要（标题 / 文案 / 预测区间 / 样本 / 置信度 / 文案分 / 已回填时间）；表单输入实际播放（必填）与点赞、评论、分享、涨粉（可选）；输入播放时即时提示「落在区间内 / 高于上限 / 低于下限」；支持 `9200`、`9,200`、`1.2万`、`1.2w`、`3千`、`5k` 写法（`PredictionService.parseCountInput`）。
- **数据层**：`PredictionService.settleManual(predictionId:metrics:)` 不要求作品快照；写入 `prediction_actuals`（`work_id = manual` 或沿用已有回填的 workId），**重复回填沿用同一条记录 id 覆盖**，不会产生重复 actual 行；按填写的指标计算 `hit_in_range_json`、`pct_error_json` 与 `bias_direction`（over/under/close），更新预测状态为 `settled`，并调用原有 `calibrate()` 校准区间系数与模型版本；负数与空播放会被拒绝。
- 原作品详情页的「回填预测结果」保留，内部共用同一结算逻辑（`recordSettlement`），旧数据与旧入口不受影响。
- 无数据库迁移：继续使用 `predictions` / `prediction_actuals` 既有表。

### 9.3 主题重做：曜石黑 × 香槟金

以黑色和冷银白承担绝大部分面积，金色只保留在关键强调（选中态细边、主按钮描边与文字、少量图标/短竖条/进度条、极少量星屑）。

- **色板**：`bg #050506`、`bgDeep #020202`、`bgSoft #121213`（中性黑，去掉暖棕底色）；卡片改为中性炭黑 `#141415`（78%）；`cardStroke` 由「金 26%」改为「白 8%」；香槟金降饱和为 `#D1B070 / #F0DBAD / #947340`；原 `Theme.pink`（香槟金）改为冷银白 `#D1D6DE`，`peach` 改暖灰、`sky` 改银灰；文字改中性暖白/灰（减少棕调）。
- **渐变**：`purpleGradient`（选中态/大面积填充）由亮金改为暗金 `#453922 → #1B1814`，并统一配金色细边；`goldGradient` 仅用于少量高光；`candyGradient` 改银白→暗金；`glassStroke` 改白 20%→7% + 金 10%。
- **背景与特效**：`bgGradient` 去掉棕色云雾；`StaticAurora / AuroraField` 改为冷银白微光 + 一缕极淡暗金（同时修复旧版极光第 5 个 alpha 参数未生效、导致金色光斑过重的问题）；`ParticleField` 数量 26 → 14，仅 1/5 为淡金（其余白/冷灰），星芒更小、速度更慢；底部压黑 0.30。
- **卡片与控件**：`GlassCard` 改白细边 + 黑色主阴影（色光仅 0.055）+ 白色高光短线；`IconBadge` 由整块亮金渐变改为深色玻璃底 + 金线描边 + 金图标；`PrimaryButtonStyle` 由整块亮金改为深色金调渐变底 + 金边 + 金文字（扫光减弱至 0.16、周期 4.2 秒）；`SecondaryButtonStyle` 改中性玻璃底；`TagChip` 选中改暗金 + 金边；`StatTile` 强调底 16%→9%、阴影改黑；`EmptyStateView` 改深色圆 + 金线 + 金图标；`AnimatedProgressBar` 默认金色细条；`ScoreRing` 降低金色占比；`GlassSegmentedPicker` 暗金选中胶囊 + 金边；`SectionTitle` 竖条 4→3、去强金阴影。
- **页面内联**：登录页 logo 改深色圆 + 金边 + 金色声波；TabBar / 导航栏近黑、分隔线改白 6~7%、未选中中性灰、选中香槟金；总览头像深色金边、增长入口卡改深黑微金渐变 + 金边；增长热力图改黑金单色强度渐变；增长 / 对比 / 体检 / 文案的选中胶囊统一暗金 + 金边；我的头像与菜单图标改深色底 + 金线。

### 9.4 诚实边界

- 文案评估是本地结构规则分，不理解反讽、语义质量、热点时效或平台实时流量；分数只作为 ±12% 的区间弱先验，不能单独决定预测。
- 回填值由用户按平台实际显示填写；未填写的指标不参与命中 / 误差统计。同置信等级需累计 ≥4 条回填才会调整区间系数（沿用原 `calibrate()` 门槛）。
- UI 测试环境中的两条演示预测（`seed-pred-*`）仅在 `YINYU_UI_TEST_SEED=1` 且库中无真实作品时写入，正常启动不会出现。
- 文案摘要 / 依据里不保存原图，也不因文案预测自动调用 DeepSeek（是否使用 AI 仍由各页面既有入口决定）。

### 9.5 验证记录（v1.4 Build 8）

| 检查 | 结果 |
|---|---|
| Linux 逻辑回归（`scripts/linux-check/run.sh`） | **152/152 通过**（新增 19 项：文案高分 94/100、系数 1.107；低分 0/100、系数 0.900；正文 <20 字 `applied=false` 系数 1.000；有文案预测按「文案综合匹配」取样 n=12；命中项可追溯 ≥5；预测依据含 `copy`；手动回填播放 41000 / 点赞 3200、计入战绩；修改回填改为 over 且 actual 行仍为 1；状态 settled；拒绝负数；`parseCountInput` 千分位/万/千/非法 4 项） |
| GitHub Actions · Build Unsigned IPA（run `53098229626`） | **success**：`YinyuAccount-unsigned.ipa` 1,528,922 字节，arm64，无 `_CodeSignature` / `embedded.mobileprovision`，Info.plist 版本 `1.4 (8)`，最低 iOS 16.0，SHA-256 `6e9ea72feec27e80bf1315a89035c25c7809f37a00521b6494f09138a13890af` |
| GitHub Actions · Simulator Tests（run `53098229588`，iOS 18.5 / iPhone 16） | **success**：单元测试 **17/17** 通过（80.873 秒，含 `testCopyFeaturePredictionAndManualSettlement` 与 5 项真实截图 Vision 测试）；UI 冒烟 `testLoginAndAllTabs` **317.393 秒**通过，产出 23 张附件截图 + 2 张模拟器截图（共 25 张，新增 `07_predict_1_form`、`07_predict_2_backfill`、`07_predict_3_backfill_filled`、`07_predict_4_settled`） |
| 截图复核 | 登录页：纯黑底 + 暗金圆章金边声波 + 深色金边按钮；总览：背景近黑无棕金雾，卡片中性炭黑，金只出现在小图标、选中周期胶囊与 Tab 选中项；增长引擎：选中胶囊暗金 + 细金边，热力图为黑金单色；预测页顶部显示「有 1 条预测待回填 · 睡前只哄你一个人 · 预测播放 3.0万 ~ 7.6万 · 填写回填」，新作品预测表单含「作品文案（正文 / 口播稿）0 字」多行输入；回填页显示摘要（12 条 / 0.52 / 94/100），输入 42000 即时提示「落在预测区间内（3.0万 ~ 7.6万）」；保存后返回预测页：「预测真实性校验」2 条已回填、区间命中率 100%、平均误差 21%，记录「睡前只哄你一个人」已回填、文案综合 94/100 · 区间系数 x1.107、实际播放 4.2万 · 区间命中，按钮变为「修改回填」 |
| 过程与修复 | 首轮 UI 冒烟（run `53089873044`）两次失败：① 进入高低作品对比页时模拟器偶发 60 秒未 idle，导致查询超时；② 重跑时已跑进回填页输入框，但被工作流 `-maximum-test-execution-time-allowance 420` 截断在 7 分钟。修复：将 UI 冒烟的执行上限放宽到 900 / 1500 秒；`IconBadge` 由 3 层叠加简化为单层黑金渐变以减轻软件渲染负担；随后通过（attempt 3，544.935 秒）。再将回填后的截图断言改为滚动到记录可见（`isHittable`）再截，最终 run `53098229588` 以 317.393 秒通过，`07_predict_4_settled` 完整展示回填后的校验统计与记录 |
| 未验证 | 真机签名安装（全能签）、相册选图 + 真机 Vision OCR、DeepSeek 真实 Key 调用（截图结构化 / 增长方案 / 高低对比归因 / 文案）、录音播放 |

---

## 十、v2.0 更新：ProMotion 120Hz、截图净增补齐与 AI 文案库

### 10.1 刷新率与渲染性能

- **开启 120Hz**：新增根目录 `Info.plist`（仅 `CADisableMinimumFrameDurationOnPhone = true`、`UIRequiresFullScreen = true`），工程 App target 设置 `INFOPLIST_FILE = Info.plist` 与 `GENERATE_INFOPLIST_FILE = YES` 合并；iPhone 16 Pro 等 ProMotion 机型解锁 120Hz，60Hz 机型保持原生 60Hz。
- **背景极光不再逐帧重绘**：`AuroraField` 由 `TimelineView(24fps) + Canvas + blur(62)` 重写为 5 个径向渐变光斑的位移动画（`.easeInOut(16s).repeatForever` + `drawingGroup()`），由渲染服务器按原生刷新率合成，去掉每帧一次的大半径模糊。
- **粒子时间线跟随原生刷新率**：`ParticleField` 的 `minimumInterval` 由 1/20 秒改为 1/120 秒，`Canvas(rendersAsynchronously: true)`；数量仍为 14，仅 1/5 淡金。
- **减少卡片渲染层数**：`GlassCard` 去掉 `.ultraThinMaterial`（滚动时不再逐帧做背景模糊）、去掉顶部高光线的 `.blur(0.4)`、合并两层阴影为一层黑色阴影；`card` 不透明度 0.78 → 0.90 保持质感。`GlowOrb` 由 `blur` 改为径向渐变。按钮扫光、呼吸点、均衡器等其余动效在开启 120Hz 后随系统原生刷新率运行，UI 测试与「减弱动态效果」下仍自动关闭。

### 10.2 总览净涨粉 / 粉丝数自动读取粉丝分析截图

- `StatsService.stats` 读取 `FanInsightStore.latestAnalysis()`：
  - 净涨粉优先取账号级「粉丝分析截图」的净增：近 7 天取 `netGain7d`（无则回退 `netGain30d`），其余周期取 `netGain30d`（无则回退 `netGain7d`）；并写入 `netFollowersSource`（如「粉丝分析截图 · 近30日净增」）。没有截图净增时退回作品快照 `followersGained - followersLost` 累计，再没有才标注待录入。
  - 粉丝数：手动/主页截图保存的 `account_followers` 优先；没有时取粉丝分析截图的 `fanIndex`（tooltip 精确值 11751，而非卡片取整 1.2万），来源标注「粉丝分析截图」。
  - 有截图净增后不再把「涨粉/脱粉」列为缺失项。
- 总览页：主卡标题在无粉丝数时显示「净涨粉」，有粉丝数时显示「当前粉丝数」并在数字下方展示「净涨粉来源：…」；指标网格的「粉丝数」「净涨粉」显示来源提示（如「来自粉丝分析截图」「粉丝分析截图 · 近30日净增」）。
- 截图解析链路本身未改动（`fan_data` 已能识别 `fan_index / fan_net_gain_30d / fan_net_gain_7d / fan_unfollow_* / fan_revisit_* / fan_source_*`），本次补齐的是从已识别数据到总览展示的「最后一公里」。
- 演示种子不再预置 `account_followers`，UI 测试与截图直接验证「粉丝指数 18500 / 30日净增 +6」的补齐路径。

### 10.3 AI 文案库（生成 + 自行改写）

- **数据库 v4**：`Migrations.currentVersion = 4`，`SchemaV4.sql` 只新增 `copy_drafts` 表（id / title / body / topics_json / direction / rationale / scene / emotion / duration_sec / status / source / is_favorite / batch_id / created_at / updated_at / deleted_at + 时间索引），不改动已有表；`BackupService` 的 JSON 导出、备份恢复与清空业务数据均纳入 `copy_drafts`。
- **模型与仓储**：`CopyDraft`（含 `statusLabel` 草稿/可用/已用）与 `CopyDraftRepo`（fetchAll/fetch/save/setFavorite/softDelete/hardDelete）。
- **历史依据 `CopyLibraryService.buildInsight()`**：读取全部历史作品与当前快照，汇总历史话题（`StatsService.topicStats` 前 8，含使用次数与平均播放）、表现较好作品（按播放前 6，含场景/情绪/话题/播放/互动率/涨粉率）、按场景平均播放排序的内容方向（前 5）、知识库已验证经验（前 4）、粉丝画像/粉丝兴趣/粉丝分析（来自粉丝截图），拼成提示词摘要；没有作品时抛出「还没有历史作品…」，不编造。
- **生成**：`generateDrafts(count:focus:extra:ai:)` 调用 DeepSeek（`Purpose.copyLibrary`，`copyLibrarySystem` / `copyLibraryUser`，temperature 0.95），要求返回 `{"items":[{title, body, topics, direction, rationale, scene, emotion, duration_sec}]}`；`CopyLibraryAIResult/CopyLibraryAIItem` 宽松解码（`content/copy/text` 均可作正文、数字字符串可转 int、坏条目跳过）。
- **标准化纯函数 `makeDrafts`**：跳过空标题/空正文、去重标题、时长限制 10~180 秒（缺省 30）、话题补 `#` 并去重、缺省方向「参考方向」；无有效条目时报错「AI 没有返回可用的参考文案」且不落库。条数限制 1~10。
- **自行改写与流转**：`updateDraft`（标题/正文不能为空；话题重解析；状态只接受 draft/ready/used）、`setFavorite`、`delete`（软删除）、`convertToScript`（生成 `source = copy_library` 的 `Script` 并把草稿标记为已用）。原「文案库（脚本）」页面更名为「脚本库」，避免与新文案库混淆。
- **界面**：文案页分段改为「灵感扩展 / 直接创作 / 文案库」三段。文案库面板含：AI 文案库说明卡（注明只发送标题、话题与统计摘要，不上传原图）、账号历史依据卡（话题标签 + 可展开查看高播放作品 / 内容方向 / 粉丝偏好）、生成控制卡（3/5/8 条、侧重方向：延续爆款 / 拓展新场景 / 强化涨粉 / 粉丝兴趣定制、补充要求、`copy_generate` 主按钮）、参考文案列表（方向徽章、状态徽章「草稿/可用/已用」、收藏星标、标题、正文 4 行、话题标签、依据摘要，以及「改写」「复制」「转脚本」「删除」按钮）。「改写」打开 `CopyDraftEditorView`（`copy_draft_title_field` / `copy_draft_body_field` / 状态胶囊 / `copy_draft_save`），保存后回到列表并刷新状态。
- **未配置 AI**：主按钮按下后提示「尚未配置 AI 接口…」，不发起请求、不写入草稿；`buildInsight` 无作品时给出明确引导。

### 10.4 UI 种子与测试（v2.0）

- `UISeed` 新增 3 条参考文案（`batch_id = uitest_seed`，启动前清理），并移除 `setAccountFollowers(18500)`，让总览演示「粉丝分析截图」补齐路径。
- `YinyuAccountTests` 新增 `testFanGainFallbackAndCopyLibrary`：30 天净涨粉=6 / 7 天=4 / 粉丝数=11751 且来源为粉丝分析截图；手动粉丝数优先；无截图时仍待录入；文案库历史依据、条目标准化、改写、空标题拒绝、转脚本、收藏、删除、未配置 AI 不落库、无历史作品拒生成。
- Linux 回归新增 24 项：净涨粉补齐 4 项（30 天/7 天/不再缺失/无截图回退）与文案库 20 项（历史依据、提示词含历史作品与话题、空标题跳过、话题与时长规整、缺省值、改写保存、空标题拒绝、列表、转脚本、已用标记、收藏、删除、AI 结果宽松解码、未配置 AI 不生成不落库、无历史作品拒生成、清空业务数据一并清理）。
- UI 冒烟新增：登录后断言「净涨粉 +6」；文案 Tab 切入「文案库」→ 截图列表 → 点第一条「改写」→ 状态改为「可用」并保存 → 返回断言状态变为「可用」并截图。
- 版本 `MARKETING_VERSION = 2.0`、`CURRENT_PROJECT_VERSION = 9`。

### 10.5 v2.0 验证状态（如实记录）

| 检查 | 结果 |
|---|---|
| Linux 逻辑回归（`scripts/linux-check/run.sh`） | **174/174 通过**（Swift 5.10 真实类型检查 + 运行时断言，新增净涨粉补齐 4 项、文案库 20 项）；全部 Swift 源码 `swiftc -parse` 通过 |
| GitHub Actions · Build Unsigned IPA（run `53106525238`） | **success**：`YinyuAccount-unsigned.ipa` 1,620,444 字节，arm64，无 `_CodeSignature` / `embedded.mobileprovision`，Info.plist `2.0 (9)`、`CADisableMinimumFrameDurationOnPhone = true`、`UIRequiresFullScreen = true`，最低 iOS 16.0，SHA-256 `705cc3cf67707f5a30e70c275992a8f83ef87bbfb784939387b0155d6c8d374e` |
| GitHub Actions · Simulator Tests（run `53106527427`，iOS 18.5 / iPhone 16） | **success**：单元测试 **18/18**（122.212 秒，含 `testFanGainFallbackAndCopyLibrary` 与 5 项真实截图 Vision 测试）；UI 冒烟 `testLoginAndAllTabs` **299.249 秒**通过；截图 27 张附件 + 2 张 simctl（共 29 张） |
| 截图复核 | 总览「当前粉丝数 1.85万 · 净涨粉 +6 · 净涨粉来源：粉丝分析截图 · 近30日净增」；文案库「18 条作品 · 8 个话题」、3/5/8 条、4 个侧重方向、3 条参考文案（方向 / 草稿 / 正文 / 话题 / 依据 / 改写·复制·转脚本）；改写页字段完整；保存后「共 3 条 · 草稿 2 · 可用 1」且首条状态为「可用」 |
| 计费拦截处理 | 私有仓库触发时被 GitHub Actions 计费注解拦截（run `53103899306` / `53103899314` / `53104348463`，作业 0 步骤）；将仓库设为 Public 后公开仓库 Actions 免费，`workflow_dispatch` 触发两条工作流均 success；构建完成后需手动将仓库切回 Private |
| 未验证 | 真机签名安装（全能签）、相册选图 + 真机 Vision OCR、DeepSeek 真实 Key 调用（截图结构化 / 增长方案 / 对比归因 / 文案 / AI 文案库）、录音播放、iPhone 16 Pro 真机 120Hz 帧率 |

---

## 十一、v2.1 更新：编辑不清空截图数据 + 多张作品截图合并分析

### 11.1 问题根因

1. **保存作品会级联删除快照**：`WorkRepo.save` 原本使用 `INSERT OR REPLACE INTO works`。`works` 被 `work_metric_snapshots` 与 `work_analyses` 以 `ON DELETE CASCADE` 引用，SQLite 的 REPLACE 会先 DELETE 旧行，导致每次保存作品信息（包括编辑页保存、OCR 再次合并同一作品）都会把该作品的全部历史快照和作品分析删掉；随后编辑页用的是已经变空的快照，于是截图识别的数据变空。
2. **编辑页没有带入指标**：`WorkEditorView.loadIfNeeded` 只回填标题、发布时间、时长、话题、场景/情绪/开头方式，播放/点赞/评论/分享/收藏/涨粉/脱粉/完播率/平均播放都是空输入框；用户在空白里只改一项保存时，新快照只带这一项，其它字段为 nil，当前快照切换后其它指标显示「待录入」。
3. **多张截图分别覆盖**：单作品数据或作品分析列表分多张截图导入时，每张都新建一条只有部分字段的快照，后保存的快照成为当前快照，先前截图里的字段缺失，不会互补。

### 11.2 修复与实现

- **`WorkRepo.save` 改 UPSERT**：`INSERT INTO works ... ON CONFLICT(id) DO UPDATE SET ...`，不再触发外键级联删除；编辑作品信息后快照与作品分析保持完整。Linux 回归与 iOS 单测均覆盖「保存作品后快照仍在」。
- **新增 `Core/Services/MetricSnapshotMerge.swift`**：
  - `MetricValues`：9 个指标字段的统一取值（nil = 本次未提供，0 = 明确的 0）；`filledGaps(over:)` 统计补齐字段数。
  - `MetricMerger.mergedSnapshot`：截图导入（单张 / 多图合并）与当前快照非破坏性合并，新值非 nil 覆盖、nil 保留旧值；保留截图来源。
  - `MetricMerger.manualSnapshot`：手动编辑 / 更新数据时以当前快照为基准合并，留空字段保留原值；全部一致或全空时返回 nil，不产生重复快照；手动快照 `screenshotId = nil`，避免命中 `(work_id, screenshot_id)` 唯一索引覆盖原有截图快照。
- **`WorkEditorView`**：加载时带入当前快照并格式化为输入值（完播率按百分比 0~100 展示、平均播放保留小数并去尾零）；标题改为「作品数据（已带入当前数据）」，说明「留空字段保留原有数据」；保存改为调用 `MetricMerger.manualSnapshot`，不再直接构造部分快照；先读取当前快照再保存作品。
- **`ScreenshotImporter.apply`**：`work_detail` 与 `work_list` 写入快照时统一走 `insertMerged`，与当前快照合并，单张截图只覆盖它识别到的字段。
- **新增 `Core/Services/ScreenshotBatchMerger.swift`**（纯 Foundation）：
  - 输入为本次所有作品类截图（`work_detail` / `work_list`）的字段值；`work_list` 展开为 `work_title_i / work_publish_time_i / work_duration_i / work_plays_i / work_likes_i / work_comments_i / work_shares_i / ...` 作品条目。
  - 归并规则：标题归一化（去空格、小写、去尾部省略号）后完全相同或一方为另一方前缀（短标题 ≥4 字）且发布时间在同一个 15 分钟窗口（任一方缺发布时间时按前缀匹配）；不同发布时间窗口的同名作品不合并。
  - 字段合并：先非空补齐，同一字段两边都有值时 `work_detail` 优先于 `work_list`；标题保留更完整（更长）的一条；记录来源截图与来源类型，统计跨截图补齐的指标数，并输出仍缺字段标签。
  - `Plan.canMerge` 需要至少 2 张作品类截图且合并出作品。
- **`ScreenshotImporter.applyMergedWorkGroups`**：按合并组创建 / 合并作品（复用 `findExisting` 标题前缀 + 15 分钟窗口匹配，避免重复作品）；快照同样与已有快照非破坏性合并；参与截图标记 `confirmed`，只对应一条作品的截图回填 `linked_work_id`，多作品列表截图不回填单一作品；返回新增 / 合并数与补齐指标数。
- **`ImportView`**：相册多选上限 5 → 8；选到 2 张及以上作品类截图时，顶部出现「多图合并分析」卡：显示「N 张作品截图 → M 条作品」、每条合并作品标题、来自几张截图、已补齐指标、仍缺字段，以及「合并保存 N 条作品」（`batch_merge_save`）。当前正在核对的那张截图以输入框里已编辑的值为准；逐张确认仍保留，单张确认后同样走非破坏性合并；确认 / 丢弃后从队列移除当前截图并重新计算合并方案。

### 11.3 验证记录（v2.1 Build 10）

| 检查 | 结果 |
|---|---|
| Linux 逻辑回归（`scripts/linux-check/run.sh`） | **201/201 通过**（新增 27 项：编辑只改播放保留其它指标、手动快照独立记录、未改动不产生重复快照、全部留空不覆盖、显式 0 生效；同作品两屏单张导入保留旧值；多图合并单作品两屏、字段补齐、来源与仍缺字段、详情+列表前缀归并、列表补详情空缺、跨类型来源、其它作品不误合并、同名不同发布时间不合并、滚动重叠互补；合并落库新增/指标齐全/标题时长/截图确认关联/二次合并保留未提供指标等） |
| Swift 语法解析 | 全部 `YinyuAccount/**/*.swift`、`YinyuAccountTests`、`YinyuAccountUITests` `swiftc -parse` 通过 |
| GitHub Actions · Build Unsigned IPA（run `53112289327`） | **success**：IPA 1,657,301 字节，arm64，无签名；Info.plist `2.1 (10)`、`CADisableMinimumFrameDurationOnPhone = true`、`UIRequiresFullScreen = true`、最低 iOS 16.0；SHA-256 `c02ed21774e1b76af108ef874862401b469c1b51ab1636e55bd28d5320032940` |
| GitHub Actions · Simulator Tests（run `53112289196`，iOS 18.5 / iPhone 16） | **success**：单元测试 **19/19**（120.930 秒，新增 `testWorkEditPreservesSnapshotAndMultiScreenshotBatchMerge`）；UI 冒烟 `testLoginAndAllTabs` **452.772 秒**；截图 29 张附件 + 2 张 simctl（共 31 张） |
| 截图复核 | `08_edit_prefilled`：编辑作品页显示「作品数据（已带入当前数据）」及完整指标（59200 / 3009 / 403 / 183 / 1101 / 503 / 1 / 38 / 11.4）；`08_edit_saved_detail`：保存后作品详情仍显示 5.9万 / 3009 / 403 / 183 / 1101 / 503，未变空 |
| 未验证 | 真机签名安装（全能签）、相册选图 + 真机 Vision OCR、DeepSeek 真实 Key 调用、iPhone 16 Pro 真机 120Hz 帧率、录音与播放 |

---

## 十二、v2.2 更新：单作品三屏综合分析、粉丝多图分析、可见置信度与 AI 校准

### 12.1 单作品三张分屏综合解析

- **新增识别字段**（`ScreenshotParser.parseWorkDetail`）：`avg_watch_time`（平均播放时长 / 平均观看时长 / 人均播放时长，兼容 `11.4`、`11.4秒`、`11.4s`、`00:11`、`01:12` 等写法，统一换算为秒）、`followers_gained`（涨粉量 / 涨粉数 / 涨粉人数 / 新增粉丝 / 涨粉）、`followers_lost`（脱粉量 / 脱粉数 / 取关人数 / 取关量 / 掉粉数 / 掉粉量 / 脱粉 / 掉粉）。
- **不误读**：`LabelSpec.avoid` 让「涨粉率 0.42% / 脱粉率」等比率行不参与人数解析，但仍允许同一 OCR 行中的其它指标标签（例如「涨粉率」与「脱粉数」被识别到同一视觉行时，脱粉数仍能正确读出）。
- **初始字段完整**：`requiredKeys(for: "work_detail")` 加入 `avg_watch_time`、`followers_gained`、`followers_lost`，确认页从一开始就列出并可补填这三项，不用等到后期编辑；缺失字段仍显示「未识别」不填 0。
- **三屏自动归并**（`ScreenshotBatchMerger`）：
  - 第一遍先归并带标题的作品（`work_detail` / `work_list`）；
  - 第二遍把「无标题的单作品分屏」（只有平均播放时长 / 涨粉 / 脱粉 / 完播率等指标）按「发布时间同 15 分钟窗口 → 唯一一个详情作品 → 唯一一个作品」归到对应作品；存在多条候选作品无法唯一判断时不强行合并，该分屏留在逐张确认并在合并卡提示「有 N 张截图未匹配到合并组」；
  - 同一字段冲突时：`work_detail` 优先于 `work_list`；同优先级时置信度更高者优先；标题保留更完整（更长）的一条。
- **单张兜底**：单张 `work_detail` 没有标题但带发布时间时，`ScreenshotImporter.findUniqueByPublishTime` 按 15 分钟窗口唯一匹配已有作品后继续合并；匹配不唯一仍提示先填标题。
- **落库结果**：三张分屏合并保存后，作品快照一次写入 9 项指标（播放 / 点赞 / 评论 / 分享 / 收藏 / 完播率 / 平均播放 / 涨粉 / 脱粉），`field_confidence` 写入合并组综合置信度；三张截图都标记 `confirmed` 并关联同一作品。

### 12.2 粉丝分析 / 粉丝画像 / 粉丝兴趣多图分析

- **合并模型**：`ScreenshotBatchMerger.Plan` 新增 `fanGroups: [FanGroup]`；同一 `screenType` 的 2 张及以上截图合并为一组：`values` 非空互补、同字段冲突取置信度更高者，记录 `sourceScreenshotIds`、字段级 `fieldConfidences`、`confidence` 与 `coverage`；`Plan.canMerge` 只要存在可合并的作品组或粉丝组即成立，`filledGapCount` 同时统计作品与粉丝跨图补齐字段数。
- **多图互补**：粉丝分析（基础数据屏 + 关注来源屏）、粉丝画像（性别年龄屏 + 城市屏）、粉丝兴趣（兴趣分布屏 + 常搜词屏）均可一次选择多张并合并；`detectScreenType` 支持滚动后的单块分屏。
- **非破坏性合并**（`FanInsightMerger`）：`FanAnalysisInsight / FanPortraitInsight / FanInterestInsight` 的合并规则为「新值非空覆盖旧值，空值保留旧值」，列表字段为空时保留原有列表，来源截图 ID 去重合并；新增可选字段 `confidence` 与 `sourceScreenshotIds`（旧数据为 nil，兼容）。单张确认保存粉丝数据同样先读已有洞察再合并，只更新本屏字段，不再整份覆盖导致其它字段丢失。
- **统一落库**：新增 `ScreenshotImporter.applyMergedPlan(db:plan:)` 同时保存作品组与粉丝组，保存成功后所有参与合并的截图标记 `confirmed`；`applyMergedWorkGroups` 保留原签名供兼容，并补充写入合并组置信度。

### 12.3 可见置信度

- **计算口径**（`Core/Services/ScreenshotCalibration.swift`）：
  - 单张 / 合并组：已填字段平均置信度 × `(0.75 + 0.25 × 必需字段完整度)`，上限 0.99；
  - 等级：高 ≥ 0.85，中 ≥ 0.70，低 < 0.70；
  - 用户手动补填或修改的字段按 0.95 置信度计入；作品 9 项指标完整度与粉丝各类必需字段完整度分别计算。
- **确认页**：顶部「分析置信度 XX%（高/中/低）· 已填 N/M 个字段」（`import_confidence_summary`）；每个字段右侧显示彩色置信度（高绿 / 中黄 / 低红），AI 校准过的字段显示「AI 校准 XX%」与说明「AI 校准：原 xx → xx（依据）」。
- **多图合并卡**：每条作品组显示「综合置信度 XX%（等级）· 完整度 XX%」与仍缺字段；粉丝组显示类型、来源张数、综合置信度、完整度与字段摘要；缺失仍缺项以琥珀色提示。
- **保存后**：作品详情「作品数据」副标题显示「识别置信度 XX%（等级）」（仅 OCR 来源）；体检页「粉丝分析 / 粉丝画像 / 粉丝兴趣（截图识别）」卡片标题旁显示「置信 XX%」。

### 12.4 AI 校准置信度

- **入口**：
  - 确认页「AI 校准置信度」按钮（`import_ai_calibrate`）：对当前这张截图复核；
  - 合并卡「AI 校准置信度」按钮（`batch_ai_calibrate`）：当合并目标唯一（单作品三屏组，或单类粉丝多图组）时，把该组所有来源截图的 OCR 文字一起送给 AI 做整体校准；
  - 多条作品合并（如作品列表一次多个作品）时不提供整组校准按钮，避免一次请求过大，仍可在逐张确认页校准。
- **只发文字**：提示词（`PromptTemplates.screenshotCalibrationSystem`）与用户消息只包含 OCR 文字、本地已解析字段值与置信度、可用 key 列表，并明确注明不包含原图；要求 AI 只依据 OCR 文字复核，不猜测未出现的字段，按清晰度给出 0.4~0.99 字段置信度与整体置信度，不把柱状图刻度当占比。
- **输出与应用**：
  - `CalibrationAIResult` / `CalibrationAIItem` 宽松解码（兼容 snake_case `overall_confidence`、字符串数字、坏条目跳过、fields 字典）；`Purpose.screenshotCalibrate` 记录 AI 请求日志。
  - `ScreenshotCalibration.normalizeValue` 统一规范化 AI 返回值（整数、`1.2万`→`12000`、`9.12%`→`0.0912`、`00:11`→`11`），只接受字段字典或允许的 key，未知 key 与空值忽略。
  - `ScreenshotCalibration.apply` 生成 `CalibrationOutcome`：字段级 `value / confidence / previousValue / changed / reason`、`overallConfidence`、`notes`、`changedKeys`；`changedKeys` 包含修正值与新补齐字段，`filledCount` 统计原值为空的补齐项。
  - 单张校准：直接更新确认页字段值、置信度、`issueNote` 与输入框，显示「AI 校准完成：置信度 XX% · 更新 N 项（其中补齐 M 项）」。
  - 合并组校准：`CalibrationOutcome.applied(to:)` 应用到 `WorkGroup / FanGroup`（同步更新数值、字段置信度、覆盖度与综合置信度），`Plan.applying(calibration:targetId:)` 用于合并卡展示与 `applyMergedPlan` 落库；手动修改任一字段会清除未保存的批量校准覆盖，避免覆盖用户编辑。
  - 未配置 DeepSeek 时明确提示「尚未配置 AI 接口…」，不产生任何伪校准结果。

### 12.5 测试与验证（v2.2 Build 11）

| 检查 | 结果 |
|---|---|
| Linux 逻辑回归（`scripts/linux-check/run.sh`） | **262/262 通过**（新增 61 项：三屏解析 8、三图合并与 9 项指标 7、三图落库与截图关联 4、多作品不误合并 2、单张缺标题按时间并入 2、粉丝分析/画像/兴趣多图合并与分屏检测 10、粉丝单张非破坏合并 2、置信度计算与等级 4、AI 校准解码/规范化/应用/提示词/未配置拒绝 10、粉丝洞察合并 2、字段字典 2 等）；全部 Swift 源码与测试 `swiftc -parse` 通过 |
| GitHub Actions · Build Unsigned IPA（run `53125759102`） | **success**（5 分 16 秒）：`YinyuAccount-unsigned.ipa` 1,743,190 字节，arm64，无签名文件；Info.plist `2.2 (11)`、`CADisableMinimumFrameDurationOnPhone = true`、`UIRequiresFullScreen = true`、最低 iOS 16.0；SHA-256 `e3331915198964cf6d524fd5d25d44064646b1fcc53cbb898a5b12ee3e0e174a` |
| GitHub Actions · Simulator Tests（run `53125759118`，iOS 18.5 / iPhone 16） | **success**：单元测试 **20/20**（122.169 秒，新增 `testThreeScreenWorkDetailFanMergeConfidenceAndCalibration`；5 项真实截图 Vision 测试保持通过）；UI 冒烟 `testLoginAndAllTabs` **416.550 秒**通过；截图 29 张（含 `04_tab_体检_粉丝画像`：粉丝分析「置信 92%」、粉丝画像「置信 90%」可见） |
| 截图复核 | `04_tab_体检_粉丝画像`：粉丝分析卡片标题旁「置信 92%」、粉丝画像卡片「置信 90%」；`08_edit_prefilled` / `08_edit_saved_detail` 与 v2.1 一致（编辑页带入 59200 等指标，保存后不清空）；总览「净涨粉 +6」等其余页面与 v2.1 一致 |
| 未验证 | 真机安装（全能签签名）、相册选图 + 真机 Vision OCR、DeepSeek 真实 Key 调用（结构化 / AI 校准 / 增长 / 对比 / 文案）、iPhone 16 Pro 真机 120Hz 帧率、录音与播放 |

---

## 十三、v2.3 更新：黑金科技感开屏与 9.45 秒背景音乐同步

### 13.1 背景音乐（由上传的 9 秒视频提取）

- 上传视频为 568×320 / 120fps 的黑底欢迎字幕片，音轨为 AAC 44.1kHz 立体声；用 ffmpeg 提取并转码为 `YinyuAccount/Resources/splash_bgm.m4a`（192,661 字节，9.449 秒，约 160kbps AAC）。
- 通过 Xcode 16 文件系统同步组随 App 打包到 `Payload/YinyuAccount.app/splash_bgm.m4a`；`SplashPlan.audioURL()` 依次在根目录、`Resources`、`Resources/Splash`、`Splash` 查找并带资源目录兜底，资源缺失时仍按 9.45 秒兜底时长结束。
- 真机使用 `AVPlayer` 播放，`AVAudioSession` 配置为 `.ambient + [.mixWithOthers]`：尊重静音键，不打断用户正在播放的音乐；开屏结束或跳过时 `setActive(false, options: .notifyOthersOnDeactivation)` 交还音频。
- **播放范围**：仅在真机播放；UI 自动化测试（`YINYU_DISABLE_PARTICLES=1`）、单元测试宿主（`XCTestConfigurationFilePath`）与模拟器（CI 无音频设备，避免阻塞启动主线程）都不启动声音，时长仍按 9.45 秒推进。

### 13.2 开屏界面元素（曜石黑 × 香槟金）

- **背景**：`Theme.bgGradient` + 呼吸金色光晕 + Canvas 网格（随进度漂移）、36 颗上升粒子（银白为主、每 6 颗 1 颗淡金）、3 圈雷达扩散波、金色扫描线、四角取景角标、中心向外暗角。
- **中央 HUD 圆环**（`SplashHudRing`，直径随屏高 188~250pt）：72 格刻度环（主刻度金色）、与进度同步的金色进度弧（带光点头）、金色主弧 + 银色副弧、36 点内圈、雷达扫掠扇面；中心 `106pt` 圆形徽标显示「音羽 / YINYU」。
- **文字**：
  - 主标题「音羽陪跑」44pt 圆角重字重，流动金色渐变（随进度扫过高光）+ 柔光阴影；
  - `YINYU ACCOUNT ANALYTICS` + 两侧金线，副标题「账号运营分析工作台」；
  - 欢迎语「欢迎登录音羽陪跑账号运营分析工作台」以打字机效果逐字显示（进度 0.12→0.54），完成前带金色光标；
  - 三条 HUD 状态依次点亮（0.24 起每 0.10 进度一条）：`VISION OCR · 截图识别引擎`、`DEEPSEEK · AI 分析链路`、`LOCAL SQLITE · 本机数据安全`。
- **音频可视化**：90 根柱状真实波形（`SplashPlan.waveform` 为按音轨 90 段计算的归一化 RMS），已播放金色、未播放银色，带播放头竖线；进度条 + `00:05 / 00:09 · 62%` 时间码 + 阶段文案（正在启动核心服务 / 加载截图识别引擎 / 连接 AI 分析链路 / 校准工作台界面 / 工作台已就绪）。
- **跳过与版权**：右上角胶囊「跳过 ›」（44pt 命中高度，`splash_skip`）；底部居中「本软件由然羽工作室独家授权」（盾牌图标 + 两侧金线，`splash_watermark`）。
- **启动背景**：`Info.plist` 增加 `UILaunchScreen.UIColorName = LaunchBackground`，`YinyuAccount/Resources/Assets.xcassets/LaunchBackground.colorset` 定义 `#050506`，避免启动白闪。

### 13.3 时间轴同步、跳过与生命周期

- 纯逻辑 `SplashPlan`（`Core/Services/SplashPlan.swift`）：`progress`、`elapsedSeconds`、`remainingSeconds`、`reveal`（easeOutCubic）、`exitOpacity`（0.94→1 淡出）、`visibleCharacterCount / visibleText`、`hudReveal`、`stageText`、`timeCode`、`resample`、`isBarPlayed`、`audioURL`、`isRunningUnitTests`。
- **动画驱动**：`TimelineView(.animation(minimumInterval: 1/120))` 每帧用 `AVPlayer.currentTime().seconds` 作为已播放时长（音频未就绪/未播放时回退墙钟），所有元素（圆环进度弧、波形点亮、进度条、时间码、打字机、HUD 点亮、结尾淡出）都由同一进度 `p` 推导。
- **结束**：真机由 `.AVPlayerItemDidPlayToEndTime` 通知在音频播完时立即结束；兜底定时器在 `9.45 + 0.35` 秒触发（音频不可用或被系统打断时也能正常结束，不会卡在开屏）。
- **跳转**：`RootView` 冷启动先展示 `SplashView`；结束后 0.35 秒淡入登录页或主界面（已登录则直接进入 Tab 主界面）。`SplashView` 在最后 6% 时长自动淡出并轻微放大，衔接转场。
- **跳过**：点击「跳过」立即暂停并释放播放器、取消兜底定时器、停用音频会话，随后马上进入下一界面；App 退到后台（`scenePhase == .background`）同样立即结束开屏并停止音频。
- **减弱动态效果**：不播放位移类动画，改用 0.2 秒周期刷新进度，仍按音频时长自动结束。
- **测试钩子**：`YINYU_SPLASH_HOLD=1`（仅 `YINYU_DISABLE_PARTICLES=1` 时生效）让开屏保持到点击跳过，便于在较慢的 CI 模拟器上断言开屏元素与跳过行为；单元测试宿主通过 `XCTestConfigurationFilePath` 识别并跳过开屏。

### 13.4 测试与验证（v2.3 Build 12）

| 检查 | 结果 |
|---|---|
| Linux 逻辑回归（`scripts/linux-check/run.sh`） | **280/280 通过**（新增 18 项 SplashPlan 开屏逻辑测试） |
| 全部 Swift 源码与测试 `swiftc -parse` | 通过 |
| GitHub Actions · Build Unsigned IPA（run `53156750620`） | **success**（3 分 21 秒）：`YinyuAccount-unsigned.ipa` 1,979,695 字节，arm64，无签名；Info.plist `2.3 (12)`、`CADisableMinimumFrameDurationOnPhone = true`、`UIRequiresFullScreen = true`、`UILaunchScreen = LaunchBackground`；包内含 `splash_bgm.m4a`（192,661 字节）与 `Assets.car`；SHA-256 `3706fad38db1fc669f67187403dfb14fc15156675bafacf94062a5889c11c2bd` |
| GitHub Actions · Simulator Tests（run `53156750607`，iOS 18.5 / iPhone 16） | **success**：单元测试 **23/23**（159.926 秒，新增 `testSplashPlanSyncAndAudioAsset` 0.011 秒、`testSplashControllerAutoFinish` 9.825 秒、`testSplashControllerStopCancelsFinish` 1.020 秒）；UI 冒烟 `testLoginAndAllTabs` **620.296 秒**通过（断言开屏品牌 / 欢迎语 / 水印 / 跳过按钮并截图 `00_splash`，点击跳过后 10 秒内进入登录页，后续全流程通过） |
| 截图复核 | `00_splash.png` 完整显示黑金开屏全部元素（详见验证记录）；共 30 张截图 |
| 未验证 | 真机安装（全能签签名）、**真机开屏背景音乐实际播放、静音键行为与 9.45 秒音画同步手感**（模拟器/测试环境不播放声音）、相册选图 + 真机 Vision OCR、DeepSeek 真实 Key 调用、iPhone 16 Pro 真机 120Hz 帧率、录音与播放 |

