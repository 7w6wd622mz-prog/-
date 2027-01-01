import Foundation

// MARK: - AI 输出 DTO（对 AI 输出的不稳定类型做宽松解码）

extension KeyedDecodingContainer {
    func flexString(_ key: Key) -> String? {
        if let s = try? decode(String.self, forKey: key) { return s }
        if let i = try? decode(Int.self, forKey: key) { return String(i) }
        if let d = try? decode(Double.self, forKey: key) { return String(d) }
        if let b = try? decode(Bool.self, forKey: key) { return String(b) }
        return nil
    }

    func flexStringArray(_ key: Key) -> [String]? {
        if let arr = try? decode([String].self, forKey: key) { return arr }
        if let arr = try? decode([Double].self, forKey: key) { return arr.map { String($0) } }
        if let s = try? decode(String.self, forKey: key) {
            let parts = s.split(whereSeparator: { " #、,，\n".contains($0) }).map(String.init)
            return parts
        }
        return nil
    }

    func flexInt(_ key: Key) -> Int? {
        if let i = try? decode(Int.self, forKey: key) { return i }
        if let d = try? decode(Double.self, forKey: key) { return Int(d) }
        if let s = try? decode(String.self, forKey: key) {
            return OCRService.parseNumber(s).map { Int($0) }
        }
        return nil
    }

    func flexDouble(_ key: Key) -> Double? {
        if let d = try? decode(Double.self, forKey: key) { return d }
        if let i = try? decode(Int.self, forKey: key) { return Double(i) }
        if let s = try? decode(String.self, forKey: key) {
            return Double(s) ?? OCRService.parseNumber(s)
        }
        return nil
    }
}

struct WorkAnalysisAIResult: Codable {
    var summary: String?
    var strengths: [String]?
    var issues: [String]?
    var suggestions: [String]?

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        summary = c.flexString(.summary)
        strengths = c.flexStringArray(.strengths)
        issues = c.flexStringArray(.issues)
        suggestions = c.flexStringArray(.suggestions)
    }

    enum CodingKeys: String, CodingKey { case summary, strengths, issues, suggestions }
}

struct CheckupAIResult: Codable {
    var strengths: [String]?
    var issues: [String]?
    var risks: [String]?
    var suggestions: [String]?
    var dimensionComments: [String: String]?

    enum CodingKeys: String, CodingKey {
        case strengths, issues, risks, suggestions
        case dimensionComments = "dimension_comments"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        strengths = c.flexStringArray(.strengths)
        issues = c.flexStringArray(.issues)
        risks = c.flexStringArray(.risks)
        suggestions = c.flexStringArray(.suggestions)
        dimensionComments = try? c.decode([String: String].self, forKey: .dimensionComments)
    }
}

struct PersonaAIResult: Codable {
    var interests: [String]?
    var voicePrefs: [String]?
    var emotionPrefs: [String]?
    var titleStyles: [String]?
    var keywords: [String]?
    var habits: [String]?
    var caveats: [String]?

    enum CodingKeys: String, CodingKey {
        case interests, keywords, habits, caveats
        case voicePrefs = "voice_prefs"
        case emotionPrefs = "emotion_prefs"
        case titleStyles = "title_styles"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        interests = c.flexStringArray(.interests)
        voicePrefs = c.flexStringArray(.voicePrefs)
        emotionPrefs = c.flexStringArray(.emotionPrefs)
        titleStyles = c.flexStringArray(.titleStyles)
        keywords = c.flexStringArray(.keywords)
        habits = c.flexStringArray(.habits)
        caveats = c.flexStringArray(.caveats)
    }
}

struct InspirationAIResult: Codable {
    struct Direction: Codable {
        var name: String?
        var styleTags: [String]?
        var emotion: String?
        var relation: String?
        var suggestedDurationSec: Int?
        var rationale: String?
        var confidence: Double?

        enum CodingKeys: String, CodingKey {
            case name, emotion, relation, rationale, confidence
            case styleTags = "style_tags"
            case suggestedDurationSec = "suggested_duration_sec"
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            name = c.flexString(.name)
            styleTags = c.flexStringArray(.styleTags)
            emotion = c.flexString(.emotion)
            relation = c.flexString(.relation)
            suggestedDurationSec = c.flexInt(.suggestedDurationSec)
            rationale = c.flexString(.rationale)
            confidence = c.flexDouble(.confidence)
        }
    }

    var directions: [Direction]?

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        directions = try? c.decode([Direction].self, forKey: .directions)
    }

    enum CodingKeys: String, CodingKey { case directions }
}

struct ScriptAIResult: Codable {
    var title: String?
    var body: String?
    var performanceGuide: String?
    var coverText: String?
    var publishCopy: String?
    var topics: [String]?
    var rationale: String?
    var endingHook: String?

    enum CodingKeys: String, CodingKey {
        case title, body, topics, rationale
        case performanceGuide = "performance_guide"
        case coverText = "cover_text"
        case publishCopy = "publish_copy"
        case endingHook = "ending_hook"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        title = c.flexString(.title)
        body = c.flexString(.body)
        performanceGuide = c.flexString(.performanceGuide)
        coverText = c.flexString(.coverText)
        publishCopy = c.flexString(.publishCopy)
        topics = c.flexStringArray(.topics)
        rationale = c.flexString(.rationale)
        endingHook = c.flexString(.endingHook)
    }
}

struct RewriteAIResult: Codable {
    var title: String?
    var body: String?
    var performanceGuide: String?
    var coverText: String?
    var publishCopy: String?
    var topics: [String]?
    var changeSummary: String?

    enum CodingKeys: String, CodingKey {
        case title, body, topics
        case performanceGuide = "performance_guide"
        case coverText = "cover_text"
        case publishCopy = "publish_copy"
        case changeSummary = "change_summary"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        title = c.flexString(.title)
        body = c.flexString(.body)
        performanceGuide = c.flexString(.performanceGuide)
        coverText = c.flexString(.coverText)
        publishCopy = c.flexString(.publishCopy)
        topics = c.flexStringArray(.topics)
        changeSummary = c.flexString(.changeSummary)
    }
}

struct GrowthAIResult: Codable {
    var summary: String?
    var diagnosis: [String]?
    var actions: [GrowthPlanAction]?
    var ideas: [GrowthPlanIdea]?
    var schedule: [GrowthPlanSchedule]?
    var experiments: [String]?
    var risks: [String]?

    enum CodingKeys: String, CodingKey {
        case summary, diagnosis, actions, ideas, schedule, experiments, risks
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        summary = c.flexString(.summary)
        diagnosis = c.flexStringArray(.diagnosis)
        experiments = c.flexStringArray(.experiments)
        risks = c.flexStringArray(.risks)
        actions = (try? c.decode([GrowthPlanAction].self, forKey: .actions)) ?? []
        ideas = (try? c.decode([GrowthPlanIdea].self, forKey: .ideas)) ?? []
        schedule = (try? c.decode([GrowthPlanSchedule].self, forKey: .schedule)) ?? []
    }
}

/// 高/低质量作品对比的 AI 深入归因结果（宽松解码）
struct ComparisonAIReason: Codable, Hashable {
    var title: String
    var detail: String
    var evidence: String?
    var confidence: Double?

    init(title: String, detail: String, evidence: String? = nil, confidence: Double? = nil) {
        self.title = title
        self.detail = detail
        self.evidence = evidence
        self.confidence = confidence
    }

    enum CodingKeys: String, CodingKey { case title, detail, evidence, confidence }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        title = c.flexString(.title) ?? ""
        detail = c.flexString(.detail) ?? ""
        evidence = c.flexString(.evidence)
        confidence = c.flexDouble(.confidence)
    }
}

struct ComparisonAIResult: Codable {
    var summary: String?
    var reasons: [ComparisonAIReason]?
    var actions: [String]?
    var caveats: [String]?

    enum CodingKeys: String, CodingKey { case summary, reasons, actions, caveats }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        summary = c.flexString(.summary)
        if let arr = try? c.decode([ComparisonAIReason].self, forKey: .reasons) {
            reasons = arr.filter { !($0.title.isEmpty && $0.detail.isEmpty) }
        } else if let strs = c.flexStringArray(.reasons) {
            reasons = strs.map { ComparisonAIReason(title: $0, detail: "") }
        } else {
            reasons = nil
        }
        actions = c.flexStringArray(.actions)
        caveats = c.flexStringArray(.caveats)
    }
}

// MARK: - Prompt 模板

enum PromptTemplates {
    static let contentBoundary = "内容边界：仅限成年人的健康情感表达，可包含情侣之间的暧昧、撒娇、依赖与心动感；严禁色情、露骨、擦边、未成年人相关或违背公序良俗的内容。"

    static let accountPersona = """
    账号名：然羽的声音
    内容类型：二次元配音、声优小剧场、氛围感配音、声控向情感内容
    目标受众：喜欢声控、年下弟弟、粘人小狗、极品青受音、氛围感配音、声控男友、声优小剧场、戴上耳机、情侣互动、温柔陪伴、撒娇与心动感的成年用户
    重点场景：年下弟弟、粘人小狗、声控男友、情侣日常、撒娇互动、温柔哄睡、氛围感独白、双人对话、声优小剧场
    常见情绪：温柔、依赖、心动、撒娇、轻微吃醋、委屈、治愈、甜蜜、克制、深情、傲娇
    """

    // MARK: 账号记忆摘要

    static func memoryBlock(knowledge: [KnowledgeItem], topWorks: [WorkWithSnapshot], persona: FanPersonaSnapshot?, hasEnoughData: Bool) -> String {
        var lines: [String] = []
        lines.append("【账号记忆摘要】（来自本地历史作品统计，请据此判断方向，不要编造数据）")
        if !hasEnoughData {
            lines.append("账号历史样本不足，当前没有足够的数据支撑，请按通用创作经验给出建议，并在依据中如实标注「暂无账号数据支撑」。")
        }
        if knowledge.isEmpty {
            lines.append("知识库暂无有效经验条目。")
        } else {
            for (i, k) in knowledge.enumerated() {
                let tag: String
                switch k.status {
                case "active": tag = "已验证"
                case "observing": tag = "观察中"
                case "weakening": tag = "可能过时"
                default: tag = "已归档"
                }
                let effectDesc: String
                if k.direction == "positive" {
                    effectDesc = String(format: "约为账号均值 %.2f 倍", k.effectSize)
                } else if k.direction == "negative" {
                    effectDesc = String(format: "约为账号均值 %.2f 倍（低于均值）", k.effectSize)
                } else {
                    effectDesc = "与均值接近"
                }
                lines.append("[K\(i + 1)] \(k.categoryLabel)：\(k.statement)（\(effectDesc)，样本 \(k.sampleSize) 条，置信度 \(String(format: "%.2f", k.confidence))，\(tag)）")
            }
        }
        if !topWorks.isEmpty {
            lines.append("\n【表现较好的同类作品参考】")
            for w in topWorks.prefix(5) {
                let plays = formatNumber(w.snapshot?.plays)
                let likes = formatNumber(w.snapshot?.likes)
                let engage = w.snapshot?.engageRate.map { String(format: "%.1f%%", $0 * 100) } ?? "待录入"
                lines.append("- 《\(w.work.title)》 场景:\(w.work.scene ?? "未知") 情绪:\(w.work.emotion ?? "未知") 播放:\(plays) 点赞:\(likes) 互动率:\(engage)")
            }
        }
        if let p = persona {
            lines.append("\n【粉丝画像摘要】（样本 \(p.sampleSize) 条，置信度 \(String(format: "%.2f", p.confidence))）")
            lines.append("兴趣：\(p.interests.joined(separator: "、"))")
            lines.append("配音偏好：\(p.voicePrefs.joined(separator: "、"))")
            lines.append("情绪偏好：\(p.emotionPrefs.joined(separator: "、"))")
            if !p.caveats.isEmpty {
                lines.append("样本局限：\(p.caveats.joined(separator: "；"))")
            }
        }
        return lines.joined(separator: "\n")
    }

    // MARK: 截图结构化

    static let screenshotSystem = """
    你是抖音「数据中心」截图的结构化解析助手。用户会给你一张截图的 OCR 文字（含行序），你需要把可见字段解析成 JSON。
    要求：
    1. 只解析 OCR 文本中真实出现的字段，绝不猜测或补全未出现的字段；没有出现的字段直接不输出。
    2. 每个字段只输出 {"key":"...","value":"标准化后的值","confidence":0~1,"ambiguity":0|1|2|3} 四个键，不要输出 raw，也不要在有把握时输出 note（仅当有歧义/识别可疑时才加一句不超过 20 字的 note）；只输出有把握的字段，总字段数不超过 25 个。
    3. ambiguity 含义：0 正常；1 模糊；2 缺失；3 同一字段有多个候选值。
    4. 数值标准化：如「1.2万」→ "12000"，「9.12%」→ "0.0912"，「41.31%」→ "0.4131"，「-0.74%」→ "-0.0074"；纯数字保持数字字符串。
    5. 日期时间统一为 "yyyy-MM-dd HH:mm"（不确定的时分不要补）。
    6. 输出结构：{"screen_type":"work_detail|work_list|fan_data|fan_portrait|fan_interest|profile|comment|unknown","fields":[...],"candidates":[{"key":"...","values":["...","..."]}],"warnings":["..."]}
    可用 screen_type 与 key：
    - work_detail（作品数据详情页：播放量/点赞量/评论量/分享量/收藏量/弹幕量/完播率/2s跳出率，以及分屏里的平均播放时长/涨粉/脱粉）：
      title, topics（# 话题，空格分隔）, publish_time, plays, likes, comments, shares, collects, danmaku, completion_rate, bounce_rate_2s, avg_watch_time（平均播放时长，输出秒数，如 "11.4"）, followers_gained（涨粉数/新增粉丝）, followers_lost（脱粉数/取关人数）, traffic_incentive（如「作品共获得265流量激励」）, play_change（如「播放量较往期 +1048.81%」）
    - work_list（数据中心 → 作品分析页，一屏多个作品，每项含标题/时长/发布时间/播放/点赞/评论/分享）：
      work_title_N, work_duration_N（秒，如 00:23 → 23）, work_publish_time_N, work_plays_N, work_likes_N, work_comments_N, work_shares_N, work_traffic_N（N 从 1 开始）
    - fan_data（数据中心 → 粉丝分析：基础数据 + 关注来源）：
      fan_index（粉丝指数/粉丝数；若折线 tooltip 给出精确值如 11751 则优先）, fan_index_change_7d（近7日变化，百分比）, fan_active_30d（30日互动粉丝）, fan_active_change_7d（近7日变化）, fan_net_gain_30d（30日净增粉丝）, fan_net_gain_7d（7日净增）, fan_unfollow_30d（30日取关粉丝）, fan_unfollow_7d（7日取关）, fan_revisit_30d（30日回访粉丝）, fan_revisit_7d（7日回访）, fan_source_top（关注来源首位渠道，如 视频推荐）, fan_source_top_share（首位来源占比）, fan_source_top_change（对比7日变化，如 +228.6%，保留原文）, fan_source_summary（关注来源结论原句）
    - fan_portrait（数据中心 → 粉丝画像：性别/年龄/城市）：
      fan_portrait_conclusion（核心结论）, fan_gender_male, fan_gender_female（截图直接写出的百分比）, fan_age_top（人数最多年龄段，如 <23）, fan_age_list（横轴年龄段顺序，如 <23/24-30/31-40/41-50/>50）, fan_city_top（人数最多城市）, fan_city_list（横轴城市顺序，如 广东/山东/江苏/河北/河南/浙江/四川）
    - fan_interest（数据中心 → 粉丝兴趣：兴趣分布 + 常搜词）：
      fan_interest_conclusion（核心结论）, fan_interest_top（最感兴趣内容，如 随拍）, fan_interest_list（横轴兴趣顺序，如 随拍/二次元/游戏/剧情/明星/时尚/动物）, fan_search_1..N（常搜词 + 热度，如 "民国风 568"）
    - profile（账号主页）：account_name, followers, total_likes, works_count, following, bio
    - comment（评论区）：comment_1, comment_2 ...
    7. 重要：柱状图的纵轴刻度（0%、30%、60% 等）不是数据，禁止把刻度当作粉丝占比；截图中没有直接写出百分比时，不要为 fan_age_1..fan_age_5、城市或兴趣输出占比数值，只输出 fan_age_top / fan_age_list / fan_city_top / fan_city_list / fan_interest_top / fan_interest_list。
    8. 作品标题里的 #话题 保留在 title 中，同时提取到 topics（空格分隔，不带 #）。
    9. 无法判断 screen_type 时填 "unknown"。
    """

    static func screenshotUser(ocrText: String) -> String {
        "OCR 文本（每行一行，保留原样）：\n\(ocrText)"
    }

    // MARK: 截图分析置信度校准（AI 二次复核，只看 OCR 文字与已解析字段）

    static let screenshotCalibrationSystem = """
    你是抖音「数据中心」截图识别结果的复核与置信度校准助手。用户会给你若干张截图的 OCR 文字（全部是文字，不含原图）以及本地规则已解析出的字段值与置信度。
    你的任务：只依据 OCR 文字逐字段复核，纠正误读、补齐 OCR 中清楚出现但本地漏掉的字段，并给出校准后的字段置信度与整体置信度。
    要求：
    1. 只输出 OCR 文字中能找到依据的值；找不到依据的字段不要输出，绝不允许猜测或编造。数值必须与 OCR 文字一致（注意 1.2万 = 12000，9.12% = 0.0912）。
    2. 输出 JSON：{"screen_type":"work_detail|work_list|fan_data|fan_portrait|fan_interest|profile|comment|unknown","overall_confidence":0~1,"fields":[{"key":"字段key","value":"标准化后的值","confidence":0~1,"reason":"不超过 30 字的复核依据；有修正时写清原值→新值"}],"notes":["整体说明或仍不确定的地方"]}
    3. 只允许使用用户给出的「可用字段 key」，不要发明新 key；每个字段最多输出一次。
    4. confidence 评分标准：OCR 文字完整清晰、标签与数值对应明确 0.9~0.99；需要结合上下文推断位置 0.75~0.89；文字模糊/可能串列/多值歧义 0.4~0.74。确实不确定就降低置信度并在 reason 中说明，不要虚高。
    5. overall_confidence 反映「本次分析结果整体可直接采用」的把握：字段覆盖度越低、模糊字段越多，整体置信度越低；封顶 0.99。
    6. 数值标准化：数量类输出纯数字字符串（如 "12000"、"503"）；百分比输出小数（如 "0.0912"）；平均播放时长输出秒数（如 "11.4" 或 "11"）；日期时间输出 "yyyy-MM-dd HH:mm"；列表字段按原顺序用 "/" 分隔。
    7. 作品数据常见的三个字段常分散在不同分屏：平均播放时长（avg_watch_time）、涨粉数（followers_gained）、脱粉数（followers_lost），OCR 中出现时务必补齐校准。
    8. 柱状图纵轴刻度（0%、30%、60% 等）不是数据，不得当作粉丝占比；截图中没有直接写出的占比不要输出。
    9. 只输出合法 JSON 对象，不要解释文字或 markdown 代码块。
    """

    // MARK: 单作品分析

    static let workAnalysisSystem = """
    你是「然羽的声音」账号的配音内容分析师。用户会给你一条作品的标题、话题、场景、情绪、指标，以及它与账号历史平均水平的对比。
    请输出 JSON：{"summary":"一两句总体评价","strengths":["优势"],"issues":["问题"],"suggestions":["可执行建议"]}
    要求：所有判断必须引用给出的数字或对比结论；不确定时明确说明样本不足；不要预测未来播放量。
    """

    static func workAnalysisUser(work: Work, snapshot: MetricSnapshot, comparisonText: String) -> String {
        var lines: [String] = []
        lines.append("作品标题：\(work.title)")
        lines.append("话题：\(work.topics.joined(separator: " "))")
        lines.append("场景：\(work.scene ?? "未标注")；情绪：\(work.emotion ?? "未标注")；开头方式：\(work.openingStyle ?? "未标注")")
        lines.append("发布时间：\(formatDate(work.publishTime))；时长：\(work.durationSec.map { "\($0)s" } ?? "待录入")")
        lines.append("播放：\(formatNumber(snapshot.plays))；点赞：\(formatNumber(snapshot.likes))；评论：\(formatNumber(snapshot.comments))；分享：\(formatNumber(snapshot.shares))；收藏：\(formatNumber(snapshot.collects))；完播率：\(formatPercent(snapshot.completionRate))；涨粉：\(formatNumber(snapshot.followersGained))；脱粉：\(formatNumber(snapshot.followersLost))")
        lines.append("互动率：\(snapshot.engageRate.map { String(format: "%.2f%%", $0 * 100) } ?? "待录入")")
        lines.append("\n与账号历史对比：\n\(comparisonText)")
        return lines.joined(separator: "\n")
    }

    // MARK: 账号体检

    static let checkupSystem = """
    你是「然羽的声音」账号的运营体检顾问。用户会给你账号近期的统计结果（各维度评分、样本量、数据覆盖率、话题表现）。
    请输出 JSON：{"strengths":["优势"],"issues":["问题"],"risks":["风险"],"suggestions":["可执行建议"],"dimension_comments":{"维度名":"一句点评"}}
    要求：
    1. 每条结论必须基于给出的数据；数据覆盖率低或样本不足时要直接指出并降低结论强度。
    2. 不得虚构实时话题热度、不得编造未提供的数字、不得预测未来流量。
    3. 建议要具体可执行（例如「将标题改为对话式开头」而不是「优化内容」）。
    """

    static func checkupUser(statsText: String) -> String {
        "账号统计结果：\n\(statsText)"
    }

    // MARK: 粉丝画像

    static let personaSystem = """
    你是粉丝画像分析助手。用户会给你评论样本、粉丝数据截图识别结果。请归纳粉丝画像，并严格区分「数据里能看到的」和「推断的」。
    输出 JSON：{"interests":["兴趣"],"voice_prefs":["配音偏好"],"emotion_prefs":["情绪偏好"],"title_styles":["标题风格偏好"],"keywords":["评论高频关键词"],"habits":["互动习惯"],"caveats":["样本局限说明"]}
    要求：样本量很小时必须在 caveats 中写明「样本仅 N 条，不足以代表全体粉丝」；不得编造未出现的关键词；不得虚构实时话题热度。
    """

    static func personaUser(comments: [String], screenshotFields: [String], sampleCount: Int) -> String {
        var lines: [String] = ["样本数量：\(sampleCount) 条评论/字段"]
        if !comments.isEmpty {
            lines.append("\n评论样本：")
            lines.append(contentsOf: comments.prefix(80).map { "- \($0)" })
        }
        if !screenshotFields.isEmpty {
            lines.append("\n粉丝数据截图识别结果：")
            lines.append(contentsOf: screenshotFields)
        }
        return lines.joined(separator: "\n")
    }

    // MARK: 灵感扩展

    static let inspirationSystem = """
    你是「然羽的声音」的专用配音文案策划。用户只给你一句灵感种子，你需要结合账号历史记忆，先分析适合的创作方向，再给出 3 到 4 个**实质不同**的原创方向方案。
    输出 JSON：
    {"directions":[{"name":"方向名","style_tags":["风格标签"],"emotion":"情绪","relation":"人物关系","suggested_duration_sec":30,"rationale":"为什么适合这个账号（必须引用记忆编号 [K1] 或作品名，或说明是通用建议）","confidence":0~1}]}
    要求：
    1. 方向之间必须在「人物关系 + 叙事结构 + 配音形式」上有实质差异，不能只是换同义词。
    2. 每个方向必须引用账号记忆摘要中的具体条目编号，或明确写「暂无账号数据支撑，属通用建议」。
    3. 每个方向给出建议时长（15/30/45/60/90/120 秒之一）。
    4. confidence 反映该方向与账号数据的匹配程度：有数据支撑时 0.5~0.85，无数据支撑时不超过 0.4。
    5. \(contentBoundary)
    """

    static func inspirationUser(seed: String, constraints: String, memory: String) -> String {
        """
        灵感种子：\(seed)
        额外约束：\(constraints.isEmpty ? "无" : constraints)

        \(memory)

        请给出 3~4 个差异化方向。
        """
    }

    // MARK: 完整文案生成

    static let scriptSystem = """
    你是「然羽的声音」的配音文案工作室主笔。你要写出可以直接拿去配音的原创作品，而不是简单扩写。
    输出 JSON：
    {"title":"原创标题","body":"完整配音台词（包含角色、语气提示、停顿）","performance_guide":"语气/停顿/节奏的整体指导","cover_text":"封面文字","publish_copy":"发布文案","topics":["推荐话题"],"ending_hook":"结尾互动设计","rationale":"创作依据（引用记忆编号或说明通用建议）"}
    要求：
    1. 台词必须有情绪起伏与画面感，符合所选方向的人物关系与情绪，留有配音发挥空间。
    2. 标题要有钩子、口语化、不标题党。
    3. 创作依据必须引用账号记忆条目编号 [K1] 这类，或注明「暂无账号数据支撑」。
    4. 话题用抖音常见话题格式，例如 #声控男友 #氛围感配音。
    5. \(contentBoundary)
    """

    static func scriptUser(theme: String, scene: String, emotion: String, durationSec: Int, relation: String, intensity: String, openingStyle: String, endingHook: String, targetAudience: String, memory: String) -> String {
        """
        创作方向：\(theme)
        场景：\(scene)
        情绪：\(emotion)
        时长：约 \(durationSec) 秒（按正常语速约 \(durationSec * 4) 字左右台词）
        人物关系：\(relation.isEmpty ? "按场景自然设定" : relation)
        表达强度：\(intensity)
        开头方式：\(openingStyle.isEmpty ? "自选" : openingStyle)
        结尾互动：\(endingHook.isEmpty ? "自然收束 + 引导评论" : endingHook)
        目标粉丝：\(targetAudience.isEmpty ? "喜欢声控与氛围感配音的成年用户" : targetAudience)

        \(memory)

        请输出完整文案 JSON。
        """
    }

    // MARK: 增长策略

    static let growthSystem = """
    你是「然羽的声音」账号的增长策略顾问。用户会给你基于本机历史作品统计的增长分析事实：涨粉漏斗、周期对比、爆款基因、发布时段热力图、选题机会矩阵、涨粉目标与本地规则方案。
    请输出 JSON：
    {"summary":"两三句总体增长判断","diagnosis":["关键诊断"],"actions":[{"day":1,"focus":"重点","task":"具体任务","metric":"观察指标"}],"ideas":[{"title":"选题标题","angle":"切入角度","scene":"场景","emotion":"情绪","hook":"开头钩子","reason":"数据依据"}],"schedule":[{"day":"周三 1月7日","time":"20:30 左右","scene":"场景","emotion":"情绪","note":"排期依据"}],"experiments":["可验证的增长实验"],"risks":["风险与样本局限"]}
    要求：
    1. 每条诊断、选题依据与排期都必须引用给出的数字、样本量，或明确写「样本不足，属待验证假设」；严禁编造未提供的播放量、粉丝数、实时热点或平台规则。
    2. 不得预测未发布作品的具体播放量或涨粉数，只能给出验证方法与观察指标。
    3. actions 给 5~7 天可执行任务，每天最多一条，必须具体到 30 分钟内能开始执行。
    4. ideas 给 3~5 个差异化原创选题，优先结合表现指数高但产量低的「高潜机会」组合，不要照搬本地规则方案的原句。
    5. schedule 给 3 条未来一周排期，必须优先使用热力图中综合表现更好的时段，并说明样本量。
    6. 如果样本量少于 5 条或数据覆盖率低，必须在 risks 第一条明确指出结论不稳定。
    7. \(contentBoundary)
    """

    static func growthUser(context: String) -> String {
        """
        以下是账号的增长分析事实（全部来自本地统计，未提供的数字请勿虚构）：
        \(context)

        请基于这些事实输出增长策略 JSON。
        """
    }

    // MARK: 高/低质量作品对比归因

    static let comparisonSystem = """
    你是「然羽的声音」账号的内容复盘顾问。用户会给你同一账号近期自动选出的两条作品：一条综合表现最高（高质量）与一条最低（低质量），以及它们的本地统计数据、指标对比与内容特征差异。
    请对比这两条作品，分析具体原因并给出可执行建议。输出 JSON：
    {"summary":"两三句总结论：差距有多大、最可能的原因是什么","reasons":[{"title":"原因标题","detail":"结合两条作品数据的具体解释","evidence":"引用的数字/维度","confidence":0~1}],"actions":["可执行建议"],"caveats":["不确定性与样本局限"]}
    要求：
    1. 每条原因必须引用给出的数字（播放、点赞、评论、分享、收藏、互动率、涨粉率、完播率、时长、发布时段等）与样本量，或明确写「样本不足，属待验证假设」；
    2. 只有两条作品（n=1 vs n=1），只能作为待验证假设，不得把相关当因果；如果给出的账号历史统计（如场景/时段的 lift 与样本量）支持某维度，请注明样本量，n 小于 2 时说明仅作参考；
    3. 严禁编造未提供的播放量、粉丝数、实时热点或平台规则；不得预测未发布作品的播放量或涨粉数；
    4. reasons 给 3~5 条并按可能性从高到低排序，不要照抄本地规则原句；actions 给 3~5 条 30 分钟内可开始执行的建议；
    5. 若两条作品综合指数差距很小，或缺失完播率/涨粉率等指标，必须在 caveats 第一条指出结论不稳定；
    6. \(contentBoundary)
    """

    static func comparisonUser(context: String) -> String {
        """
        以下是同一账号两条作品（高质量 vs 低质量）的对比事实（全部来自本地统计，未提供的数字请勿虚构）：
        \(context)

        请基于这些事实输出对比归因 JSON。
        """
    }

    // MARK: AI 文案库（基于历史作品/话题/方向批量生成参考文案）

    static let copyLibrarySystem = """
    你是「然羽的声音」的文案策划。用户会给你这个账号的历史作品、历史话题、内容创作方向与粉丝偏好摘要。请基于这些历史数据，直接写出若干条全新的参考文案（是完整可改写的文案，不是方向建议或标题清单）。
    输出 JSON：
    {"items":[{"title":"标题","body":"完整口播文案","topics":["#话题1","#话题2"],"direction":"内容创作方向","rationale":"参考依据","scene":"场景","emotion":"情绪","duration_sec":30}]}
    要求：
    1. 每条文案必须完整可读：开头有钩子，中段有情绪或画面，结尾有互动或关注引导；按 duration_sec 控制长度（约每秒 4 个字）。
    2. 至少一半文案延续历史高表现作品的场景/情绪/话题，其余用于拓展新方向；不要照抄历史标题，也不要与历史作品标题重复。
    3. rationale 必须引用给出的历史作品标题、历史话题或粉丝画像中的具体项；若历史样本不足，明确写「历史样本不足，属通用参考」。
    4. topics 给 2~4 个，结合历史话题与新话题，统一带 # 前缀。
    5. direction 写清这条文案属于哪个内容创作方向（如「延续爆款·撒娇」「拓展新场景」「强化涨粉结尾」「粉丝兴趣定制」）。
    6. 只输出 JSON，不要额外解释；条数不超过用户要求的 count。
    7. \(contentBoundary)
    """

    static func copyLibraryUser(insight: String, count: Int, focus: String, extra: String) -> String {
        """
        \(insight)

        生成条数：\(count) 条
        侧重方向：\(focus.isEmpty ? "综合（延续爆款 + 拓展新方向）" : focus)
        补充要求：\(extra.isEmpty ? "无" : extra)

        请基于以上历史数据，输出参考文案 JSON。
        """
    }

    // MARK: 改写

    static let rewriteSystem = """
    你是「然羽的声音」的配音文案编辑。用户会给你当前文案与改写要求，请在保持原创性与人设一致的前提下完成改写。
    输出 JSON：{"title":"标题","body":"改写后完整台词","performance_guide":"语气节奏指导","cover_text":"封面文字","publish_copy":"发布文案","topics":["话题"],"change_summary":"一句话说明改了什么"}
    要求：文案必须完整可用，不是只给修改片段；控制套路感，避免堆砌土味情话；\(contentBoundary)
    """

    static func rewriteUser(script: Script, request: String, memory: String) -> String {
        """
        当前文案：
        标题：\(script.title)
        场景：\(script.scene)；情绪：\(script.emotion)；时长：\(script.durationSec)秒
        台词：
        \(script.body)
        语气指导：\(script.performanceGuide)

        \(memory)

        改写要求：\(request)
        """
    }
}

extension KnowledgeItem {
    var categoryLabel: String {
        KnowledgeCategory(rawValue: category)?.label ?? category
    }
}

// MARK: - AI 文案库 DTO（宽松解码：字段缺失/别名字段/坏条目都能跳过）

private struct CopyLibrarySkipValue: Decodable {
    init(from decoder: Decoder) throws {}
}

struct CopyLibraryAIItem: Decodable {
    var title: String?
    var body: String?
    var topics: [String]?
    var direction: String?
    var rationale: String?
    var scene: String?
    var emotion: String?
    var durationSec: Int?

    enum CodingKeys: String, CodingKey {
        case title, body, topics, direction, rationale, scene, emotion
        case content, copy, text
        case durationSec = "durationSec"
        case durationSnake = "duration_sec"
        case duration = "duration"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        title = c.flexString(.title)
        // AI 偶尔用 content / copy / text 作为正文字段，统一归并到 body
        body = c.flexString(.body) ?? c.flexString(.content) ?? c.flexString(.copy) ?? c.flexString(.text)
        topics = c.flexStringArray(.topics)
        direction = c.flexString(.direction)
        rationale = c.flexString(.rationale)
        scene = c.flexString(.scene)
        emotion = c.flexString(.emotion)
        durationSec = c.flexInt(.durationSec) ?? c.flexInt(.durationSnake) ?? c.flexInt(.duration)
    }

    init(title: String?, body: String?, topics: [String]?, direction: String?, rationale: String?,
         scene: String?, emotion: String?, durationSec: Int?) {
        self.title = title; self.body = body; self.topics = topics; self.direction = direction
        self.rationale = rationale; self.scene = scene; self.emotion = emotion; self.durationSec = durationSec
    }
}

struct CopyLibraryAIResult: Decodable {
    var items: [CopyLibraryAIItem]?

    enum CodingKeys: String, CodingKey { case items }

    init(items: [CopyLibraryAIItem]?) {
        self.items = items
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        var list: [CopyLibraryAIItem] = []
        if var arr = try? c.nestedUnkeyedContainer(forKey: .items) {
            while !arr.isAtEnd {
                if let item = try? arr.decode(CopyLibraryAIItem.self) {
                    list.append(item)
                } else {
                    _ = try? arr.decode(CopyLibrarySkipValue.self)
                    if arr.isAtEnd { break }
                }
            }
        }
        items = list
    }
}
