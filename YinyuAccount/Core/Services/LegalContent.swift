import Foundation

struct LegalSection: Equatable {
    let title: String
    let paragraphs: [String]
}

/// 关于 / 法律声明 / 隐私介绍的统一文案与版本信息（纯 Foundation，可在 Linux 做逻辑回归）
enum LegalContent {
    static let appName = "音羽陪跑账号分析"
    static let studioName = "然羽工作室"
    static let internalUse = "仅供内部使用"
    static let licenseLine = "本软件由然羽工作室独家授权"
    static let rightsLine = "最终解释权归然羽工作室所有"

    static let fallbackVersion = "2.4"
    static let fallbackBuild = "13"
    static let legalUpdatedNote = "适用版本：v2.4 及后续版本"

    private static var bundleVersion: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? fallbackVersion
    }

    private static var bundleBuild: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String) ?? fallbackBuild
    }

    /// 短版本号，如 v2.4
    static var versionShort: String { "v\(bundleVersion)" }

    /// 完整版本号，如 版本 2.4 (13)
    static var versionText: String { "版本 \(bundleVersion) (\(bundleBuild))" }

    // MARK: AI 版权与数据声明

    static let aiCopyrightTitle = "AI 版权与数据声明"
    static let aiCopyrightSubtitle = "软件著作权 · AI 生成内容 · 数据使用规则"

    static let aiCopyrightSections: [LegalSection] = [
        LegalSection(title: "一、软件著作权与授权范围", paragraphs: [
            "「音羽陪跑账号分析」的软件程序、界面设计、图标与视觉风格、数据模型、提示词模板及配套文档，均由然羽工作室独立开发并享有著作权等合法权益。",
            "本软件仅授权指定内部账号在约定范围内使用。未经然羽工作室书面许可，任何单位或个人不得复制、修改、反编译、反向工程、二次打包、出租、出售、分发或以其他方式用于商业用途。",
            "「音羽陪跑」「然羽工作室」等名称、标识与开屏水印受法律保护，不得删除、遮挡、篡改或用于误导性宣传。"
        ]),
        LegalSection(title: "二、AI 生成内容的性质与权利", paragraphs: [
            "文案库、增长策略、高低作品对比、截图校准与数据预测等 AI 输出，基于 DeepSeek 等大模型能力生成，仅作为账号运营的辅助参考，不构成对内容原创性、唯一性、商业价值或收益的保证。",
            "AI 生成内容的最终使用、发布与合规责任由使用者承担。发布前应自行核查事实、著作权、肖像权、名誉权与平台规则，不得用于生成或传播违法违规、侵权、虚假、低俗或违背公序良俗的内容。",
            "使用者自行录入的作品标题、文案、话题、截图与账号数据，其原始权利仍归原权利人所有；本软件不主张对使用者原始数据的所有权。",
            "依据《中华人民共和国著作权法》《生成式人工智能服务管理暂行办法》等规定，使用者通过本软件生成并公开发布的内容，应依法履行人工智能生成内容标识义务（如适用），不得删除、篡改或隐匿依法添加的标识。"
        ]),
        LegalSection(title: "三、数据权属与使用边界", paragraphs: [
            "作品、指标快照、截图识别结果、粉丝洞察、文案草稿、知识库与预测记录保存在本机 SQLite 数据库；本软件不设云端账号系统，然羽工作室不收集、不存储、不出售使用者的业务数据。",
            "仅当使用者主动配置并触发 AI 功能时，本软件才向 DeepSeek 接口发送必要的文字内容（OCR 识别文字、已解析字段值、提示词及使用者填写的文字）；不发送截图原图，不发送账号密码。",
            "数据导出、备份与清空均由使用者在本机自行操作；导出文件请妥善保管，因设备丢失、误删、未备份或第三方工具导致的损失由使用者自行承担。"
        ]),
        LegalSection(title: "四、使用规范与免责", paragraphs: [
            "本软件用于账号运营分析与内部辅助决策，不是抖音平台官方工具，也不构成任何收益承诺或经营保证；截图识别、模型预测与增长建议可能存在误差，请结合实际情况判断。",
            "不得将本软件用于刷量、虚假流量、侵犯他人合法权益、规避平台规则或其他违法违规用途。",
            "因使用者违反法律法规、平台规则或本声明造成的损失与责任，由使用者自行承担；本软件按现状提供，在法律允许范围内不承担间接损失、可得利益损失及数据丢失责任。"
        ]),
        LegalSection(title: "五、知识产权保护", paragraphs: [
            "任何未经授权的破解、反编译、二次打包、去除授权水印、盗用界面设计或文案模板的行为，均构成对然羽工作室合法权益的侵害，然羽工作室保留依法追究民事、行政及刑事责任的权利。",
            "发现侵权行为或需要授权合作，可通过内部使用渠道联系然羽工作室。"
        ]),
        LegalSection(title: "六、声明更新与解释", paragraphs: [
            "本声明随软件版本更新而调整，更新后在软件内公布；继续使用即视为接受更新后的声明内容。",
            "本声明最终解释权归然羽工作室所有；未尽事宜，适用中华人民共和国法律。"
        ])
    ]

    // MARK: 隐私介绍

    static let privacyTitle = "隐私介绍"
    static let privacySubtitle = "本机保存范围 · 联网边界 · 权限与清除方式"

    static let privacySections: [LegalSection] = [
        LegalSection(title: "一、总则", paragraphs: [
            "本软件为内部使用的单机分析工具，不设开放式注册，不接入广告、统计或第三方追踪 SDK；除使用者主动触发的 AI 请求外，业务数据均保存在本机。",
            "本介绍说明本软件保存哪些数据、何时联网、申请哪些系统权限，以及如何导出和清除数据。"
        ]),
        LegalSection(title: "二、保存在本机的数据", paragraphs: [
            "账号信息：登录账号与密码仅在本机校验，密码使用加盐哈希（PBKDF2-HMAC-SHA256）保存在本机数据库，不保存明文密码；登录会话状态保存在本机偏好设置。",
            "作品与指标：作品标题、话题、发布时间、9 项指标快照、截图 OCR 文字、字段置信度、识别分析与对比结果。",
            "粉丝洞察：粉丝分析、粉丝画像、粉丝兴趣的识别结果与置信度。",
            "文案与知识库：文案草稿、改写内容、脚本、AI 文案库批次、账号知识库条目与增长报告。",
            "AI 配置：DeepSeek 接口地址、模型名称保存在本机偏好设置，API Key 保存在系统钥匙串（Keychain）；AI 请求日志与错误摘要保存在本机数据库。",
            "截图副本：通过系统相册选择器选取的截图会复制到 App 沙盒的 Screenshots 目录，用于本地 OCR 识别与留档。"
        ]),
        LegalSection(title: "三、何时联网与发送内容", paragraphs: [
            "仅当使用者配置 DeepSeek 接口并主动点击 AI 功能（截图结构化、AI 校准置信度、增长策略、高低作品对比、文案库生成、作品数据预测等）时，本软件才向使用者配置的 DeepSeek 接口发起 HTTPS 请求。",
            "发送内容仅包括：提示词、OCR 识别出的文字与已解析字段值、使用者填写的标题/文案/话题等文字；不发送截图原图，不发送相册原图，不发送账号密码。",
            "接收方为 DeepSeek 及其接口服务提供方，其数据处理适用其自身隐私政策；使用者可在「AI 接口设置」中随时更换接口地址、清除 API Key 或停用 AI 功能。",
            "除上述 AI 请求与系统网络能力外，本软件不向任何第三方上传或共享数据。"
        ]),
        LegalSection(title: "四、系统权限说明", paragraphs: [
            "相册（读取）：通过系统照片选择器由使用者逐张选择截图，仅读取所选图片，不读取无关照片，不访问全部相册列表。",
            "网络：仅用于使用者主动触发的 DeepSeek API 请求。",
            "本版本不申请麦克风、相机、定位、通讯录、通话记录、健康数据等权限，也不在后台采集位置信息或剪贴板内容。"
        ]),
        LegalSection(title: "五、数据导出、备份与清除", paragraphs: [
            "数据导出与备份：可在「备份与导出」生成 SQLite 备份或 JSON 导出文件，保存在本机 Backups 目录，由使用者自行决定保存或分享；导出文件可能包含作品、指标、截图识别字段、粉丝洞察、文案与预测等数据。",
            "清空全部业务数据：会删除数据库中的作品、快照、截图识别字段与截图记录、分析、粉丝洞察、文案、知识库、预测、增长报告、对比与 AI 请求日志，并重置部分统计设置；登录账号与 AI 设置会保留。",
            "清空操作不会删除系统相册中的原始截图，也不会删除 App 沙盒 Screenshots 目录中的截图副本与已导出的备份文件；如需彻底清理，请同时删除这些文件或卸载 App。",
            "卸载 App 会删除 App 沙盒内的数据库、截图副本与备份文件；系统相册中的原始截图与使用者另行保存的导出文件不受影响。"
        ]),
        LegalSection(title: "六、数据安全", paragraphs: [
            "本机数据库位于 App 沙盒内，仅本 App 可访问；API Key 保存在系统钥匙串；发送给 DeepSeek 的请求使用 HTTPS 加密传输。",
            "请妥善保管设备与解锁密码，避免在公共设备上登录或导出含敏感数据的备份。任何安全措施均无法保证绝对安全，如发现异常请及时修改 API Key 并清除本机数据。"
        ]),
        LegalSection(title: "七、未成年人保护", paragraphs: [
            "本软件仅供内部运营人员使用，不面向未成年人提供服务；未成年人请勿使用本软件或向本软件提供任何信息。"
        ]),
        LegalSection(title: "八、隐私介绍更新", paragraphs: [
            "本介绍随软件版本更新；如数据处理方式发生重大变化，将在本页面更新说明并标注适用版本。",
            "本介绍最终解释权归然羽工作室所有。"
        ])
    ]

    /// 便于逻辑回归的纯文本拼接
    static func plainText(_ sections: [LegalSection]) -> String {
        sections.map { $0.title + "\n" + $0.paragraphs.joined(separator: "\n") }.joined(separator: "\n\n")
    }
}
