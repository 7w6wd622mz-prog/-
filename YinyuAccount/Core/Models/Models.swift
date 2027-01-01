import Foundation

enum ID {
    static func new() -> String { UUID().uuidString }
}

// MARK: - 业务枚举

enum Scene: String, CaseIterable, Identifiable {
    case youngerBoy = "年下弟弟"
    case clingyPuppy = "粘人小狗"
    case voiceBoyfriend = "声控男友"
    case coupleDaily = "情侣日常"
    case cuteInteraction = "撒娇互动"
    case gentleSleep = "温柔哄睡"
    case atmosphereMonologue = "氛围感独白"
    case twoPersonDialogue = "双人对话"
    case voiceDrama = "声优小剧场"
    case custom = "自定义"
    var id: String { rawValue }
}

enum EmotionTag: String, CaseIterable, Identifiable {
    case gentle = "温柔"
    case dependent = "依赖"
    case heartFlutter = "心动"
    case cute = "撒娇"
    case slightJealous = "轻微吃醋"
    case aggrieved = "委屈"
    case healing = "治愈"
    case sweet = "甜蜜"
    case restrained = "克制"
    case deepLove = "深情"
    case tsundere = "傲娇"
    var id: String { rawValue }
}

enum OpeningStyle: String, CaseIterable, Identifiable {
    case direct = "直给"
    case suspense = "悬念"
    case dialogue = "对话开场"
    case whisper = "耳边低语"
    case question = "提问式"
    case scene = "场景描写"
    case custom = "自定义"
    var id: String { rawValue }
}

enum Purpose: String, Codable {
    case screenshotParse
    case workAnalysis
    case checkup
    case persona
    case prediction
    case inspiration
    case scriptGenerate
    case scriptRewrite
    case memoryExtract
    case growth
    case compare
    case copyLibrary
    case screenshotCalibrate
}

// MARK: - 作品与指标

struct Work: Identifiable, Codable, Hashable {
    var id: String
    var platformWorkId: String?
    var title: String
    var dedupeKey: String
    var publishTime: Date?
    var durationSec: Int?
    var topics: [String]
    var scene: String?
    var emotion: String?
    var openingStyle: String?
    var coverText: String?
    var scriptId: String?
    var source: String
    var createdAt: Date
    var updatedAt: Date
    var deletedAt: Date?
}

struct MetricSnapshot: Identifiable, Codable, Hashable {
    var id: String
    var workId: String
    var capturedAt: Date
    var plays: Int?
    var likes: Int?
    var comments: Int?
    var shares: Int?
    var collects: Int?
    var followersGained: Int?
    var followersLost: Int?
    var completionRate: Double?   // 0~1
    var avgWatchSec: Double?
    var source: String
    var screenshotId: String?
    var fieldConfidence: Double
    var isCurrent: Bool
}

extension MetricSnapshot {
    var engageRate: Double? {
        guard let plays = plays, plays > 0 else { return nil }
        let l = Double(likes ?? 0), c = Double(comments ?? 0), s = Double(shares ?? 0), f = Double(collects ?? 0)
        return (l + c + s + f) / Double(plays)
    }
    var followRate: Double? {
        guard let plays = plays, plays > 0, let gained = followersGained else { return nil }
        return Double(gained) / Double(plays)
    }
    var commentRate: Double? {
        guard let plays = plays, plays > 0, let c = comments else { return nil }
        return Double(c) / Double(plays)
    }
    var netFollowers: Int? {
        guard followersGained != nil || followersLost != nil else { return nil }
        return (followersGained ?? 0) - (followersLost ?? 0)
    }
}

struct WorkWithSnapshot: Identifiable {
    var work: Work
    var snapshot: MetricSnapshot?
    var id: String { work.id }
}

// MARK: - 截图识别

struct ScreenshotRecord: Identifiable, Codable, Hashable {
    var id: String
    var fileName: String?
    var localPath: String
    var fileSha256: String
    var screenType: String?
    var importedAt: Date
    var ocrStatus: String
    var ocrText: String?
    var parsedJson: String?
    var parserEngine: String?
    var parserVer: String?
    var linkedWorkId: String?
    var reviewStatus: String
}

struct ParsedField: Codable, Hashable {
    var key: String
    var value: String?
    var raw: String?
    var confidence: Double
    var ambiguity: Int      // 0 正常 1 模糊 2 缺失 3 歧义
    var note: String?
    var bbox: [Double]?

    enum CodingKeys: String, CodingKey {
        case key, value, raw, confidence, ambiguity, note, bbox
    }

    init(key: String, value: String? = nil, raw: String? = nil, confidence: Double = 0.6,
         ambiguity: Int = 0, note: String? = nil, bbox: [Double]? = nil) {
        self.key = key
        self.value = value
        self.raw = raw
        self.confidence = confidence
        self.ambiguity = ambiguity
        self.note = note
        self.bbox = bbox
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        key = (try? c.decode(String.self, forKey: .key)) ?? ""
        value = c.flexString(.value)
        raw = c.flexString(.raw)
        confidence = c.flexDouble(.confidence) ?? 0.6
        ambiguity = c.flexInt(.ambiguity) ?? 0
        note = c.flexString(.note)
        if let arr = try? c.decode([Double].self, forKey: .bbox) {
            bbox = arr
        } else if let arr = try? c.decode([Int].self, forKey: .bbox) {
            bbox = arr.map { Double($0) }
        } else {
            bbox = nil
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(key, forKey: .key)
        try c.encodeIfPresent(value, forKey: .value)
        try c.encodeIfPresent(raw, forKey: .raw)
        try c.encode(confidence, forKey: .confidence)
        try c.encode(ambiguity, forKey: .ambiguity)
        try c.encodeIfPresent(note, forKey: .note)
        try c.encodeIfPresent(bbox, forKey: .bbox)
    }
}

/// 解码时跳过无法解析的数组元素（用于对 AI 输出做逐项容错）
private struct SkipJSONItem: Decodable {
    init(from decoder: Decoder) throws {}
}

struct ParsedCandidate: Codable, Hashable {
    var key: String
    var values: [String]

    init(key: String, values: [String]) {
        self.key = key
        self.values = values
    }

    enum CodingKeys: String, CodingKey { case key, values }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        key = c.flexString(.key) ?? ""
        values = c.flexStringArray(.values) ?? []
    }
}

/// 截图结构化解析结果。
/// 兼容 AI 输出的 snake_case（screen_type / schema_version）与本地 camelCase，
/// 并对字段数组逐项容错：单个字段格式异常不会导致整份结果解码失败。
struct ScreenshotParseResult: Codable, Hashable {
    var schemaVersion: Int?
    var screenType: String
    var fields: [ParsedField]
    var candidates: [ParsedCandidate]?
    var warnings: [String]?

    init(schemaVersion: Int? = 1, screenType: String, fields: [ParsedField],
         candidates: [ParsedCandidate]? = nil, warnings: [String]? = nil) {
        self.schemaVersion = schemaVersion
        self.screenType = screenType
        self.fields = fields
        self.candidates = candidates
        self.warnings = warnings
    }

    enum CodingKeys: String, CodingKey {
        case schemaVersion, schema_version
        case screenType, screen_type
        case fields, candidates, warnings
        case data, result, output
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        // 兼容被包裹在 data / result / output 里的结构
        var target = c
        for key in [CodingKeys.data, .result, .output] {
            if let nested = try? c.nestedContainer(keyedBy: CodingKeys.self, forKey: key),
               nested.contains(.fields) || nested.contains(.screen_type) || nested.contains(.screenType) {
                target = nested
                break
            }
        }
        schemaVersion = target.flexInt(.schemaVersion) ?? target.flexInt(.schema_version)
        let rawType = target.flexString(.screenType) ?? target.flexString(.screen_type) ?? ""
        screenType = rawType.trimmingCharacters(in: .whitespacesAndNewlines)

        var parsed: [ParsedField] = []
        if var arr = try? target.nestedUnkeyedContainer(forKey: .fields) {
            while !arr.isAtEnd {
                if let f = try? arr.decode(ParsedField.self) {
                    if !f.key.isEmpty { parsed.append(f) }
                } else {
                    _ = try? arr.decode(SkipJSONItem.self)
                }
            }
        }
        // 容错：AI 把 fields 写成 {"title": "xxx"} 字典的情况
        if parsed.isEmpty, let dict = try? target.decode([String: String].self, forKey: .fields) {
            parsed = dict.map { ParsedField(key: $0.key, value: $0.value, confidence: 0.8) }
        }
        fields = parsed

        if var carr = try? target.nestedUnkeyedContainer(forKey: .candidates) {
            var list: [ParsedCandidate] = []
            while !carr.isAtEnd {
                if let cand = try? carr.decode(ParsedCandidate.self) {
                    if !cand.key.isEmpty { list.append(cand) }
                } else {
                    _ = try? carr.decode(SkipJSONItem.self)
                }
            }
            candidates = list.isEmpty ? nil : list
        } else {
            candidates = nil
        }
        warnings = target.flexStringArray(.warnings)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(schemaVersion, forKey: .schemaVersion)
        try c.encode(screenType, forKey: .screenType)
        try c.encode(fields, forKey: .fields)
        try c.encodeIfPresent(candidates, forKey: .candidates)
        try c.encodeIfPresent(warnings, forKey: .warnings)
    }
}

struct ScreenshotField: Identifiable, Codable, Hashable {
    var id: String
    var screenshotId: String
    var fieldKey: String
    var rawValue: String?
    var parsedValue: String?
    var normalizedNum: Double?
    var confidence: Double
    var ambiguity: Int
    var issueNote: String?
    var confirmedValue: String?
    var isConfirmed: Bool
    var bboxJson: String?
}

// MARK: - 分析 / 体检 / 画像

struct WorkAnalysis: Identifiable, Codable {
    var id: String
    var workId: String
    var analyzedAt: Date
    var overallScore: Double
    var openingScore: Double
    var emotionScore: Double
    var interactionScore: Double
    var followScore: Double
    var scoresJson: String
    var comparisonJson: String
    var sampleSize: Int
    var confidence: Double
    var modelVersion: String?
}

struct CheckupDimension: Codable, Hashable {
    var name: String
    var score: Double
    var evidence: String
}

struct AccountCheckup: Identifiable, Codable {
    var id: String
    var createdAt: Date
    var periodDays: Int?
    var overallScore: Double
    var dimensions: [CheckupDimension]
    var strengths: [String]
    var issues: [String]
    var risks: [String]
    var suggestions: [String]
    var sampleSize: Int
    var dataCoverage: [String: Double]
    var confidence: Double
}

struct FanPersonaSnapshot: Identifiable, Codable {
    var id: String
    var capturedAt: Date
    var source: String
    var screenshotId: String?
    var sampleSize: Int
    var interests: [String]
    var voicePrefs: [String]
    var emotionPrefs: [String]
    var titleStyles: [String]
    var keywords: [String]
    var habits: [String]
    var confidence: Double
    var caveats: [String]
}

struct CommentSample: Identifiable, Codable {
    var id: String
    var workId: String?
    var content: String
    var sentiment: String?
    var keywords: [String]
    var likeCount: Int?
    var sourceScreenshotId: String?
    var createdAt: Date
}

// MARK: - 文案库

struct Script: Identifiable, Codable, Hashable {
    var id: String
    var title: String
    var body: String
    var performanceGuide: String
    var coverText: String
    var publishCopy: String
    var topics: [String]
    var scene: String
    var emotion: String
    var durationSec: Int
    var characterRelation: String
    var intensity: String
    var openingStyle: String
    var endingHook: String
    var targetAudience: String
    var category: String
    var isFavorite: Bool
    var source: String              // manual | ocr | import | ai
    var sourceWorkId: String?
    var parentScriptId: String?
    var inspirationSessionId: String?
    var createdAt: Date
    var updatedAt: Date
    var deletedAt: Date?
}

struct ScriptVersion: Identifiable, Codable {
    var id: String
    var scriptId: String
    var versionNo: Int
    var snapshotJson: String
    var changeSummary: String
    var aiRequestId: String?
    var createdAt: Date
}

// MARK: - AI 文案库（参考文案草稿，可自行改写）

struct CopyDraft: Identifiable, Codable, Hashable {
    var id: String
    var title: String
    var body: String
    var topics: [String]
    var direction: String       // 内容创作方向
    var rationale: String       // 参考依据（引用历史作品 / 话题 / 粉丝画像）
    var scene: String
    var emotion: String
    var durationSec: Int
    var status: String          // draft | ready | used
    var source: String          // ai | manual
    var isFavorite: Bool
    var batchId: String?
    var createdAt: Date
    var updatedAt: Date
    var deletedAt: Date?

    var statusLabel: String {
        switch status {
        case "ready": return "可用"
        case "used": return "已用"
        default: return "草稿"
        }
    }
}

// MARK: - 账号知识库

enum KnowledgeCategory: String, CaseIterable, Codable {
    case opening
    case voiceScene
    case emotion
    case topic
    case copyPattern
    case followGain
    case commentTrigger
    case publishTime
    case duration
    case titleStyle

    var label: String {
        switch self {
        case .opening: return "开头方式"
        case .voiceScene: return "配音场景"
        case .emotion: return "情绪偏好"
        case .topic: return "话题"
        case .copyPattern: return "文案模式"
        case .followGain: return "涨粉表现"
        case .commentTrigger: return "评论触发"
        case .publishTime: return "发布时间"
        case .duration: return "作品时长"
        case .titleStyle: return "标题风格"
        }
    }
}

struct KnowledgeItem: Identifiable, Codable, Hashable {
    var id: String
    var category: String            // KnowledgeCategory.rawValue
    var itemKey: String
    var statement: String           // 由模板生成的可读经验陈述
    var effectMetric: String        // plays | engageRate | followRate | commentRate
    var effectSize: Double
    var direction: String           // positive | negative | neutral
    var sampleSize: Int
    var supportWorks: [String]
    var confidence: Double
    var status: String              // active | observing | weakening | archived
    var validFrom: Date
    var lastConfirmedAt: Date
    var halfLifeDays: Double
    var generatedBy: String         // stats | manual
}

// MARK: - 灵感扩展

struct InspirationDirection: Identifiable, Codable, Hashable {
    // 注意：Identifiable 会合成嵌套的 ID = String，这里必须用 UUID 而不是 ID.new()，否则会被遮蔽。
    var id: String = UUID().uuidString
    var name: String
    var styleTags: [String]
    var emotion: String
    var relation: String
    var suggestedDurationSec: Int
    var rationale: String
    var confidence: Double
    var isDataBacked: Bool
}

struct InspirationSession: Identifiable, Codable {
    var id: String
    var seedText: String
    var contextJson: String
    var memoryUsedJson: String
    var createdAt: Date
}

struct InspirationOption: Identifiable, Codable, Hashable {
    var id: String
    var sessionId: String
    var name: String
    var styleTags: [String]
    var emotion: String
    var relation: String
    var suggestedDurationSec: Int
    var rationale: String
    var isDataBacked: Bool
    var confidence: Double
    var isSelected: Bool
    var createdScriptId: String?
}

// MARK: - 预测

struct PredictionDraft: Codable, Hashable {
    var title: String
    var topics: [String]
    var publishTime: Date
    var durationSec: Int
    var scene: String
    var emotion: String
    var scriptId: String?
    /// 完整作品文案（口播稿 / 发布正文）。缺省为 nil，兼容旧记录。
    var copyText: String? = nil
}

/// 手动回填的真实表现（不要求先录入作品，直接在预测记录里填写）
struct PredictionMetrics: Codable, Hashable {
    var plays: Int
    var likes: Int? = nil
    var comments: Int? = nil
    var shares: Int? = nil
    var followersGained: Int? = nil
}

/// 文案结构评估的单项特征（规则评估，可解释）
struct CopyFeatureItem: Codable, Hashable, Identifiable {
    var id: String { key }
    var key: String
    var label: String
    var hit: Bool
    var weight: Int
    var detail: String
}

/// 文案综合评估结果：用于预测时作为弱先验调整区间，并写入 basis 供追溯
struct CopyFeatureReport: Codable, Hashable {
    var charCount: Int
    var sentenceCount: Int
    var avgSentenceLength: Double
    var charsPerSecond: Double?
    var score: Int
    var factor: Double
    var items: [CopyFeatureItem]
    var suggestions: [String]
    var summary: String
    var applied: Bool
}

struct PredictionRecord: Identifiable, Codable {
    var id: String
    var draftJson: String
    var createdAt: Date
    var horizon: String
    var playsLow: Int?
    var playsHigh: Int?
    var likesLow: Int?
    var likesHigh: Int?
    var commentsLow: Int?
    var commentsHigh: Int?
    var sharesLow: Int?
    var sharesHigh: Int?
    var followersLow: Int?
    var followersHigh: Int?
    var expectedPlays: Double?
    var basisJson: String
    var sampleSize: Int
    var confidence: Double
    var confidenceLevel: String
    var modelVersion: String
    var status: String
}

struct PredictionActual: Identifiable, Codable {
    var id: String
    var predictionId: String
    var workId: String
    var settledAt: Date
    var actualJson: String
    var hitInRangeJson: String
    var pctErrorJson: String
    var biasDirection: String
}

// MARK: - AI 设置与日志

struct AISettings: Codable, Equatable {
    var baseURL: String
    var model: String
    var timeout: Double
    var maxTokens: Int
    var temperature: Double
    var apiKey: String

    static let `default` = AISettings(
        baseURL: "https://api.deepseek.com",
        model: "deepseek-chat",
        timeout: 60,
        maxTokens: 4096,
        temperature: 0.8,
        apiKey: ""
    )

    var isConfigured: Bool {
        !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !baseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        URL(string: baseURL) != nil
    }
}

struct AIRequestLog: Identifiable, Codable {
    var id: String
    var provider: String
    var model: String?
    var purpose: String
    var requestSummary: String?
    var latencyMs: Int
    var status: String
    var errorMessage: String?
    var createdAt: Date
}

enum SettingsStore {
    static let key = "ai_settings_json"

    static func load() -> AISettings {
        var s = AISettings.default
        if let data = UserDefaults.standard.data(forKey: key),
           let saved = try? JSONDecoder().decode(AISettings.self, from: data) {
            s.baseURL = saved.baseURL
            s.model = saved.model
            s.timeout = saved.timeout
            s.maxTokens = saved.maxTokens
            s.temperature = saved.temperature
        }
        s.apiKey = KeychainStore.read(key: "ai_api_key") ?? ""
        return s
    }

    static func save(_ s: AISettings) {
        var copy = s
        copy.apiKey = ""
        if let data = try? JSONEncoder().encode(copy) {
            UserDefaults.standard.set(data, forKey: key)
        }
        if s.apiKey.isEmpty {
            KeychainStore.delete(key: "ai_api_key")
        } else {
            KeychainStore.save(key: "ai_api_key", value: s.apiKey)
        }
    }
}

// MARK: - JSON 工具

enum JSONCoding {
    static func encode<T: Encodable>(_ value: T) -> String {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        guard let data = try? encoder.encode(value),
              let text = String(data: data, encoding: .utf8) else { return "{}" }
        return text
    }

    static func decode<T: Decodable>(_ type: T.Type, from json: String?) -> T? {
        guard let json = json, let data = json.data(using: .utf8) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return try? decoder.decode(type, from: data)
    }
}
