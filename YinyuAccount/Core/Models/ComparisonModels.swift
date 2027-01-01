import Foundation

/// 一条被对比的作品（高/低质量各一条），只保留展示与对比需要的字段
struct ComparedWork: Codable, Hashable {
    let workId: String
    let title: String
    let publishTime: Date?
    let durationSec: Int?
    let scene: String?
    let emotion: String?
    let openingStyle: String?
    let topics: [String]
    let plays: Int?
    let likes: Int?
    let comments: Int?
    let shares: Int?
    let collects: Int?
    let followersGained: Int?
    let completionRate: Double?
    let engageRate: Double?
    let followRate: Double?
}

/// 作品综合表现评分（100 = 账号近期中位数水平）
struct WorkQualityScore: Codable, Hashable {
    let index: Double
    let playsRatio: Double?
    let engageRatio: Double?
    let followRatio: Double?
}

/// 一条指标对比行
struct ComparisonMetric: Identifiable, Codable, Hashable {
    var id: String { key }
    let key: String
    let label: String
    let icon: String
    let highText: String
    let lowText: String
    /// 倍数或差值描述，例如「5.1 倍」「高 3.4 个百分点」「持平」
    let verdict: String
    /// 低/高 的进度条比例（0~1），用于对比条展示；缺失为 nil
    let highFraction: Double?
    let lowFraction: Double?
    let note: String?
}

/// 内容特征维度的差异（场景 / 情绪 / 开头 / 时段 / 时长 / 标题 / 话题）
struct ComparisonFactor: Identifiable, Codable, Hashable {
    var id: String { dimension }
    let dimension: String
    let highValue: String
    let lowValue: String
    let different: Bool
    let note: String
    let evidence: String?
}

/// 本地归因的一条原因
struct ComparisonReason: Identifiable, Codable, Hashable {
    var id: String { category + "|" + text }
    let category: String
    let text: String
    let supported: Bool
    let weight: Double
}

/// 高/低质量作品对比分析结果
struct WorkComparison: Codable, Hashable {
    let periodDays: Int
    let poolSize: Int
    let excludedRecentCount: Int
    let high: ComparedWork
    let low: ComparedWork
    let highScore: WorkQualityScore
    let lowScore: WorkQualityScore
    let metrics: [ComparisonMetric]
    let factors: [ComparisonFactor]
    let reasons: [ComparisonReason]
    let actions: [String]
    let caveats: [String]
    let headline: String
    let rule: String
    let confidence: Double
    let sampleSize: Int
}

/// 对比报告（持久化，含可选 AI 深度归因）
struct ComparisonReport: Identifiable, Codable {
    var id: String
    var createdAt: Date
    var periodDays: Int
    var poolSize: Int
    var highWorkId: String
    var lowWorkId: String
    var localJson: String
    var aiJson: String?
    var confidence: Double
    var sampleSize: Int
    var modelVersion: String?
    var aiUsed: Bool
}
