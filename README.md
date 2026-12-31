# 音羽陪跑账号分析（iOS）

仅供内部使用的 iPhone 应用，服务于抖音账号「然羽的声音」。围绕二次元配音、声优小剧场、氛围感配音，提供账号体检、作品数据分析、粉丝画像、区间预测与原创文案创作，并把历史作品沉淀为账号长期记忆。

- 固定账号：`然羽的声音` / 初始密码：`1219962997`（仅本地校验，不开放注册）
- 技术栈：SwiftUI + Swift Charts + Vision OCR + SQLite3 + Keychain + CryptoKit，**零第三方依赖**
- 最低系统：iOS 16.0（iPhone 竖屏）
- AI 接口：DeepSeek（兼容 `/chat/completions` 协议，Base URL 可在设置页修改）

> ⚠️ 构建验证状态（如实说明）：
> - 已通过：全部 Swift 文件语法解析；纯逻辑层（模型 / 数据库 / 仓储 / 统计 / 知识库 / 预测 / 截图导入 / AI 客户端）在 Linux 上用 Swift 5.10 做了真实类型检查，并跑了 17 项运行时测试（全部通过），见 `scripts/linux-check/run.sh`。
> - 已修复的编译错误：`InspirationDirection.id` 被 `Identifiable` 的 `ID` 类型遮蔽；`PredictionTrack.byLevel` 类型与赋值/视图不一致。
> - **已通过 macOS 构建**：GitHub Actions `macos-15-intel`（Xcode 16.4）`xcodebuild archive` 成功，产出未签名 IPA（arm64，无签名文件）；构建仅 1 条无害告警（无 AppIntents）。首轮暴露并修复 2 个错误：`Scene` 业务枚举遮蔽 `SwiftUI.Scene`、`Optional.map` 闭包误用。
> - **模拟器测试已通过**（GitHub Actions，iOS 18.5 / iPhone 16）：单元测试 5/5 通过，其中真实 Vision OCR 把“作品播放 12.3万 / 点赞 4567 / 评论 321”渲染成图后识别出 `作品播放12.3万 | 点赞 4567 | 评论 321`；UI 冒烟测试登录并依次切换五个 Tab 全部通过，截图见 `simulator-screenshots/`。
> - **仍未验证**：真机运行、相册选图导入、DeepSeek 实际调用、AI 文案生成与录音/播放等需真机与密钥验证；当前数据为空账号的空状态界面已验证。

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

只覆盖不依赖 SwiftUI 的纯逻辑与 SQLite 数据链路，用于快速回归：建表、仓储读写、去重指纹、账号基准、知识库重建与检索、预测区间、回填命中、战绩统计、样本不足拒算。

### 模拟器测试（单元测试 + UI 冒烟）

`.github/workflows/simulator-tests.yml` 会在 macOS runner 的 iOS 18.5 模拟器（iPhone 16）上执行：

- `YinyuAccountTests`：建表与登录（PBKDF2 校验）、知识库重建与检索、预测区间与回填、数值/日期解析，以及**真实 Vision OCR**（把已知文字渲染成图片再走 `OCRService.recognizeText`）。
- `YinyuAccountUITests`：启动 → 输入密码登录 → 依次切换总览/作品/体检/文案/我的五个 Tab，并逐页截图。
- 产物：`simulator-screenshots`（UI 测试附件 + `simctl` 截图）与 `simulator-test-logs`。

---

## 二、目录结构

```
YinyuAccount/
├── YinyuAccount.xcodeproj/          # 工程文件（objectVersion 77）
├── .github/workflows/build-ipa.yml  # 自动构建未签名 IPA
├── scripts/build_unsigned_ipa.sh    # 本地构建脚本
├── scripts/linux-check/             # Linux 逻辑层类型检查 + 运行时回归测试
├── YinyuAccountTests/               # iOS 单元测试（核心逻辑 + Vision OCR）
├── YinyuAccountUITests/             # iOS UI 冒烟测试（登录 + 五栏切换）
└── YinyuAccount/
    ├── App/YinyuAccountApp.swift        # 入口、AppState、RootView、路径
    ├── Core/
    │   ├── Theme.swift                  # 黑紫科技风主题、粒子背景、评分环、通用组件
    │   ├── Models/Models.swift          # 全部领域模型、AI 设置、JSON 工具
    │   ├── Database/
    │   │   ├── SQLiteDatabase.swift     # SQLite3 封装（WAL、外键、参数绑定）
    │   │   ├── Migrations.swift         # v1 全部表结构（19 张表）
    │   │   └── Repositories.swift       # 各表 CRUD
    │   ├── Security/Security.swift      # PBKDF2 密码哈希、Keychain、AuthService
    │   └── Services/
    │       ├── StatsService.swift       # 账号统计、趋势、话题、覆盖率
    │       ├── KnowledgeService.swift   # 账号知识库：统计抽取、置信度、检索
    │       ├── AnalysisService.swift    # 单作品分析、账号体检、粉丝画像
    │       ├── PredictionService.swift  # 区间预测、回填误差、校准
    │       ├── StudioService.swift      # 灵感扩展、文案生成、改写
    │       ├── ScreenshotImporter.swift # 确认后的截图字段落库
    │       ├── BackupService.swift      # SQLite 备份 / JSON 导出 / 恢复 / 清空
    │       └── Dedupe.swift             # 作品去重指纹
    ├── Integrations/
    │   ├── AI/AIClient.swift            # Provider 抽象 + DeepSeek 实现 + 重试/日志/JSON 校验
    │   ├── AI/PromptTemplates.swift     # 各用途 Prompt、账号记忆注入、AI DTO 宽松解码
    │   └── OCR/OCRService.swift         # Vision OCR、字段字典、数值/日期标准化、截图解析流水线
    └── Features/
        ├── Login/                       # 登录页 + 五栏 Tab
        ├── Dashboard/                   # 总览（统计、趋势、待录入提示）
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

## 五、隐私与联网边界

- 本地：登录校验、截图 OCR（Vision）、全部统计、知识库、预测、文案库、备份。
- 联网（DeepSeek）：截图结构化（只发送 OCR 文字，不发送原图）、作品分析点评、账号体检点评、粉丝画像、灵感扩展、文案生成/改写、连通性测试。
- API Key 存 Keychain；导出与日志不包含 Key。
- 备份/导出/清除均可在「我的 → 备份与导出」完成。
