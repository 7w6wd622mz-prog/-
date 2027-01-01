import Foundation

/// 作品指标的统一取值结构（非破坏性合并用）：nil 表示「本次没有该字段」，不等于 0
struct MetricValues: Equatable {
    var plays: Int?
    var likes: Int?
    var comments: Int?
    var shares: Int?
    var collects: Int?
    var followersGained: Int?
    var followersLost: Int?
    var completionRate: Double?
    var avgWatchSec: Double?

    init(plays: Int? = nil, likes: Int? = nil, comments: Int? = nil, shares: Int? = nil,
         collects: Int? = nil, followersGained: Int? = nil, followersLost: Int? = nil,
         completionRate: Double? = nil, avgWatchSec: Double? = nil) {
        self.plays = plays
        self.likes = likes
        self.comments = comments
        self.shares = shares
        self.collects = collects
        self.followersGained = followersGained
        self.followersLost = followersLost
        self.completionRate = completionRate
        self.avgWatchSec = avgWatchSec
    }

    init(_ s: MetricSnapshot) {
        plays = s.plays
        likes = s.likes
        comments = s.comments
        shares = s.shares
        collects = s.collects
        followersGained = s.followersGained
        followersLost = s.followersLost
        completionRate = s.completionRate
        avgWatchSec = s.avgWatchSec
    }

    var isEmpty: Bool {
        plays == nil && likes == nil && comments == nil && shares == nil && collects == nil &&
            followersGained == nil && followersLost == nil && completionRate == nil && avgWatchSec == nil
    }

    /// 非空字段数量
    var filledCount: Int {
        var n = 0
        if plays != nil { n += 1 }
        if likes != nil { n += 1 }
        if comments != nil { n += 1 }
        if shares != nil { n += 1 }
        if collects != nil { n += 1 }
        if followersGained != nil { n += 1 }
        if followersLost != nil { n += 1 }
        if completionRate != nil { n += 1 }
        if avgWatchSec != nil { n += 1 }
        return n
    }

    static let totalFieldCount = 9

    /// 相对 base 新增补齐了几个原本为空、本次有值的字段
    func filledGaps(over base: MetricValues) -> Int {
        var n = 0
        if plays != nil && base.plays == nil { n += 1 }
        if likes != nil && base.likes == nil { n += 1 }
        if comments != nil && base.comments == nil { n += 1 }
        if shares != nil && base.shares == nil { n += 1 }
        if collects != nil && base.collects == nil { n += 1 }
        if followersGained != nil && base.followersGained == nil { n += 1 }
        if followersLost != nil && base.followersLost == nil { n += 1 }
        if completionRate != nil && base.completionRate == nil { n += 1 }
        if avgWatchSec != nil && base.avgWatchSec == nil { n += 1 }
        return n
    }
}

/// 快照非破坏性合并：
/// - 新值非 nil 时覆盖旧值（0 也是有效新值）
/// - 新值为 nil 时保留旧值，避免截图只覆盖部分字段或编辑页只改一项时把其它已填数据清空
enum MetricMerger {

    static func merge(base: MetricValues, incoming: MetricValues) -> MetricValues {
        MetricValues(
            plays: incoming.plays ?? base.plays,
            likes: incoming.likes ?? base.likes,
            comments: incoming.comments ?? base.comments,
            shares: incoming.shares ?? base.shares,
            collects: incoming.collects ?? base.collects,
            followersGained: incoming.followersGained ?? base.followersGained,
            followersLost: incoming.followersLost ?? base.followersLost,
            completionRate: incoming.completionRate ?? base.completionRate,
            avgWatchSec: incoming.avgWatchSec ?? base.avgWatchSec
        )
    }

    /// 截图导入（单作品 / 作品列表 / 合并导入）时与当前快照合并
    static func mergedSnapshot(workId: String, existing: MetricSnapshot?, incoming: MetricSnapshot,
                               capturedAt: Date = Date()) -> MetricSnapshot {
        let base = existing.map(MetricValues.init) ?? MetricValues()
        let merged = merge(base: base, incoming: MetricValues(incoming))
        return MetricSnapshot(
            id: ID.new(), workId: workId, capturedAt: capturedAt,
            plays: merged.plays, likes: merged.likes, comments: merged.comments,
            shares: merged.shares, collects: merged.collects,
            followersGained: merged.followersGained, followersLost: merged.followersLost,
            completionRate: merged.completionRate, avgWatchSec: merged.avgWatchSec,
            source: incoming.source, screenshotId: incoming.screenshotId ?? existing?.screenshotId,
            fieldConfidence: incoming.fieldConfidence, isCurrent: true
        )
    }

    /// 手动编辑 / 更新数据：
    /// - 输入框留空的字段保留当前快照原值（不会被清空）
    /// - 所有字段与当前快照一致（或没有任何数据）时返回 nil，不生成重复快照
    static func manualSnapshot(workId: String, existing: MetricSnapshot?, entered: MetricValues,
                               capturedAt: Date = Date()) -> MetricSnapshot? {
        let base = existing.map(MetricValues.init) ?? MetricValues()
        let merged = merge(base: base, incoming: entered)
        if merged.isEmpty { return nil }
        if existing != nil, merged == base { return nil }
        return MetricSnapshot(
            id: ID.new(), workId: workId, capturedAt: capturedAt,
            plays: merged.plays, likes: merged.likes, comments: merged.comments,
            shares: merged.shares, collects: merged.collects,
            followersGained: merged.followersGained, followersLost: merged.followersLost,
            completionRate: merged.completionRate, avgWatchSec: merged.avgWatchSec,
            source: "manual", screenshotId: nil,
            fieldConfidence: 1.0, isCurrent: true
        )
    }
}
