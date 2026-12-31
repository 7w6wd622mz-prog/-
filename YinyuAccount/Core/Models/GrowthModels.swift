import Foundation

// MARK: - 增长引擎：基础枚举

enum GrowthMetric: String, CaseIterable, Codable, Hashable {
    case plays
    case followRate
    case engageRate

    var label: String {
        switch self {
        case .plays: return "播放"
        case .followRate: return "涨粉率"
        case .engageRate: return "互动率"
        }
    }
}

enum TimeBucket: String, CaseIterable, Codable {
    case early = "早间 5-11"
    case noon = "午间 11-17"
    case evening = "晚间 17-23"
    case late = "深夜 23-5"

    static func from(hour: Int) -> TimeBucket {
        if hour >= 5 && hour < 11 { return .early }
        if hour >= 11 && hour < 17 { return .noon }
        if hour >= 17 && hour < 23 { return .evening }
        return .late
    }

    var shortLabel: String {
        switch self {
        case .early: return "早间"
        case .noon: return "午间"
        case .evening: return "晚间"
        case .late: return "深夜"
        }
    }

    var recommendedClock: String {
        switch self {
        case .early: return "09:30"
        case .noon: return "12:30"
        case .evening: return "20:30"
        case .late: return "23:30"
        }
    }
}

// MARK: - 涨粉漏斗

struct FunnelStage: Identifiable, Codable, Hashable {
    var id: String { key }
    let key: String
    let name: String
    let value: Double
    let rate: Double?          // 相对播放的比例；播放阶段为 nil
    let benchmarkLow: Double?
    let benchmarkHigh: Double?
    let status: String         // good | great | weak | unknown
    let note: String
}

struct GrowthFunnel: Codable {
    let stages: [FunnelStage]
    let bottleneckKey: String?
    let bottleneckTitle: String
    let bottleneckAdvice: String
    let sampleSize: Int
    let confidence: Double
}

// MARK: - 周期对比

struct PeriodSlice: Codable, Hashable {
    let workCount: Int
    let totalPlays: Int
    let netFollowers: Int
    let avgEngageRate: Double?
    let avgFollowRate: Double?
}

struct GrowthComparison: Codable {
    let periodDays: Int
    let current: PeriodSlice
    let previous: PeriodSlice
}

// MARK: - 爆款基因

struct GeneFactor: Identifiable, Codable, Hashable {
    var id: String { dimension + "|" + value }
    let dimension: String
    let value: String
    let sampleSize: Int
    let medianValue: Double
    let lift: Double
    let confidence: Double
    let statement: String
}

struct GeneAnalysis {
    let metric: GrowthMetric
    let overallMedian: Double?
    let sampleSize: Int
    let factors: [GeneFactor]
    let highlights: [GeneFactor]
    let lowlights: [GeneFactor]
    let confidence: Double
}

// MARK: - 发布热力图

struct PublishSlot: Identifiable, Codable, Hashable {
    var id: String { "\(weekday)-\(bucket.rawValue)" }
    let weekday: Int            // 1=周日 ... 7=周六
    let bucket: TimeBucket
    let count: Int
    let medianPlays: Double?
    let medianEngageRate: Double?
    let medianFollowRate: Double?
    let score: Double?          // 综合表现指数，账号均值约 1.0
    let intensity: Double       // 0~1，热力图着色
    let isBest: Bool
}

struct PublishHeatmap: Codable {
    let cells: [PublishSlot]
    let bestSlots: [PublishSlot]
    let overallMedianPlays: Double?
    let overallMedianFollowRate: Double?
    let statements: [String]
    let sampleSize: Int
    let confidence: Double
}

// MARK: - 选题机会矩阵

struct OpportunityCell: Identifiable, Codable, Hashable {
    var id: String { "\(scene)|\(emotion)" }
    let scene: String
    let emotion: String
    let count: Int
    let medianPlays: Double?
    let medianEngageRate: Double?
    let medianFollowRate: Double?
    let performanceIndex: Double   // 100 = 账号均值
    let tag: String                // 高潜机会 | 已验证主力 | 待优化 | 常规
    let rationale: String
    let confidence: Double
}

struct TopicOpportunity: Identifiable, Codable, Hashable {
    var id: String { topic }
    let topic: String
    let count: Int
    let medianPlays: Double?
    let medianEngageRate: Double?
    let medianFollowRate: Double?
    let performanceIndex: Double
    let tag: String
}

struct OpportunityMatrix: Codable {
    let cells: [OpportunityCell]
    let sceneSummary: [OpportunityCell]
    let topics: [TopicOpportunity]
    let overallMedianPlays: Double?
    let sampleSize: Int
    let confidence: Double
    let note: String
}

// MARK: - 涨粉目标

struct GrowthGoal: Codable, Equatable {
    var targetFollowersGain: Int
    var deadline: Date
    var baseFollowers: Int?
    var createdAt: Date
}

struct GrowthGoalProgress: Codable {
    let goal: GrowthGoal
    let currentFollowers: Int?
    let gainedSinceStart: Int?
    let progress: Double?           // 0~1.2
    let daysLeft: Int
    let requiredDaily: Double?
    let actualDaily: Double?
    let projectedDate: Date?
    let statusText: String
    let caveat: String?
}

// MARK: - 增长方案（本地规则 / AI 共用结构）

struct GrowthPlanAction: Codable, Hashable, Identifiable {
    var id: String { "\(day)-\(task)" }
    var day: Int
    var focus: String
    var task: String
    var metric: String

    init(day: Int, focus: String, task: String, metric: String) {
        self.day = day
        self.focus = focus
        self.task = task
        self.metric = metric
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        day = c.flexInt(.day) ?? 1
        focus = c.flexString(.focus) ?? "行动"
        task = c.flexString(.task) ?? ""
        metric = c.flexString(.metric) ?? ""
    }

    enum CodingKeys: String, CodingKey { case day, focus, task, metric }
}

struct GrowthPlanIdea: Codable, Hashable, Identifiable {
    var id: String { title + "|" + angle }
    var title: String
    var angle: String
    var scene: String
    var emotion: String
    var hook: String
    var reason: String

    init(title: String, angle: String, scene: String, emotion: String, hook: String, reason: String) {
        self.title = title
        self.angle = angle
        self.scene = scene
        self.emotion = emotion
        self.hook = hook
        self.reason = reason
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        title = c.flexString(.title) ?? ""
        angle = c.flexString(.angle) ?? ""
        scene = c.flexString(.scene) ?? ""
        emotion = c.flexString(.emotion) ?? ""
        hook = c.flexString(.hook) ?? ""
        reason = c.flexString(.reason) ?? ""
    }

    enum CodingKeys: String, CodingKey { case title, angle, scene, emotion, hook, reason }
}

struct GrowthPlanSchedule: Codable, Hashable, Identifiable {
    var id: String { "\(day)-\(time)" }
    var day: String
    var time: String
    var scene: String
    var emotion: String
    var note: String

    init(day: String, time: String, scene: String, emotion: String, note: String) {
        self.day = day
        self.time = time
        self.scene = scene
        self.emotion = emotion
        self.note = note
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        day = c.flexString(.day) ?? ""
        time = c.flexString(.time) ?? ""
        scene = c.flexString(.scene) ?? ""
        emotion = c.flexString(.emotion) ?? ""
        note = c.flexString(.note) ?? ""
    }

    enum CodingKeys: String, CodingKey { case day, time, scene, emotion, note }
}

struct LocalGrowthPlan: Codable {
    let headline: String
    let diagnosis: [String]
    let actions: [GrowthPlanAction]
    let ideas: [GrowthPlanIdea]
    let schedule: [GrowthPlanSchedule]
    let experiments: [String]
    let risks: [String]
    let metricFocus: String
}

struct GrowthAnalysis {
    let items: [WorkWithSnapshot]
    let funnel: GrowthFunnel
    let comparison: GrowthComparison?
    let playGenes: GeneAnalysis
    let followGenes: GeneAnalysis
    let engageGenes: GeneAnalysis
    let heatmap: PublishHeatmap
    let matrix: OpportunityMatrix
    let plan: LocalGrowthPlan
    let confidence: Double
    let sampleSize: Int

    func genes(for metric: GrowthMetric) -> GeneAnalysis {
        switch metric {
        case .plays: return playGenes
        case .followRate: return followGenes
        case .engageRate: return engageGenes
        }
    }
}

// MARK: - 增长报告（持久化 + AI 深度方案）

struct GrowthReport: Identifiable, Codable {
    var id: String
    var createdAt: Date
    var periodDays: Int?
    var localJson: String
    var aiJson: String?
    var confidence: Double
    var sampleSize: Int
    var modelVersion: String?
    var aiUsed: Bool
}
