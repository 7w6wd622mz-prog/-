import Foundation

struct AccountAverages {
    var plays: Double?
    var likes: Double?
    var comments: Double?
    var shares: Double?
    var collects: Double?
    var completionRate: Double?
    var engageRate: Double?
    var followRate: Double?
    var commentRate: Double?
    var netFollowers: Double?
    var sampleSize: Int
}

struct AccountStats {
    var workCount: Int
    var totalPlays: Int
    var totalLikes: Int
    var totalComments: Int
    var totalShares: Int
    var totalCollects: Int
    var netFollowers: Int
    var followers: Int?
    var avgCompletionRate: Double?
    var avgEngageRate: Double?
    var missingFields: [String]
    var periodDays: Int?
    /// 净涨粉口径来源，如「粉丝分析截图 · 近30日净增」「作品快照累计」；nil 表示待录入
    var netFollowersSource: String? = nil
    /// 粉丝数口径来源，如「粉丝分析截图」
    var followersSource: String? = nil
}

struct TopicStat: Identifiable {
    var id: String { topic }
    let topic: String
    let count: Int
    let avgPlays: Double
    let avgEngageRate: Double?
    let totalFollowersGained: Int
}

struct TrendPoint: Identifiable {
    var id: String { "\(date.timeIntervalSince1970)" }
    let date: Date
    let plays: Int
    let workCount: Int
}

struct StatsService {
    let db: SQLiteDatabase
    private let workRepo: WorkRepo
    private let snapshotRepo: SnapshotRepo

    init(db: SQLiteDatabase) {
        self.db = db
        self.workRepo = WorkRepo(db: db)
        self.snapshotRepo = SnapshotRepo(db: db)
    }

    // MARK: 基础数据

    func worksWithSnapshots(periodDays: Int?) throws -> [WorkWithSnapshot] {
        let works = try workRepo.fetchAll()
        let snaps = try snapshotRepo.currentAll()
        let cutoff: Date? = periodDays.map { Date().addingTimeInterval(-Double($0) * 86400) }
        let filtered = works.filter { w in
            guard let cutoff = cutoff else { return true }
            guard let pt = w.publishTime else { return false }
            return pt >= cutoff
        }
        return filtered.map { WorkWithSnapshot(work: $0, snapshot: snaps[$0.id]) }
    }

    func averages(_ items: [WorkWithSnapshot]) -> AccountAverages {
        let snaps = items.compactMap { $0.snapshot }
        return AccountAverages(
            plays: StatsService.median(snaps.compactMap { $0.plays.map(Double.init) }),
            likes: StatsService.median(snaps.compactMap { $0.likes.map(Double.init) }),
            comments: StatsService.median(snaps.compactMap { $0.comments.map(Double.init) }),
            shares: StatsService.median(snaps.compactMap { $0.shares.map(Double.init) }),
            collects: StatsService.median(snaps.compactMap { $0.collects.map(Double.init) }),
            completionRate: StatsService.median(snaps.compactMap { $0.completionRate }),
            engageRate: StatsService.median(snaps.compactMap { $0.engageRate }),
            followRate: StatsService.median(snaps.compactMap { $0.followRate }),
            commentRate: StatsService.median(snaps.compactMap { $0.commentRate }),
            netFollowers: StatsService.median(snaps.compactMap { $0.netFollowers.map(Double.init) }),
            sampleSize: snaps.count
        )
    }

    func stats(periodDays: Int?) throws -> AccountStats {
        let items = try worksWithSnapshots(periodDays: periodDays)
        let snaps = items.compactMap { $0.snapshot }
        let totalPlays = snaps.compactMap { $0.plays }.reduce(0, +)
        let totalLikes = snaps.compactMap { $0.likes }.reduce(0, +)
        let totalComments = snaps.compactMap { $0.comments }.reduce(0, +)
        let totalShares = snaps.compactMap { $0.shares }.reduce(0, +)
        let totalCollects = snaps.compactMap { $0.collects }.reduce(0, +)
        let snapshotNet = snaps.compactMap { $0.netFollowers }.reduce(0, +)
        let avgCompletion = StatsService.mean(snaps.compactMap { $0.completionRate })
        let avgEngage = StatsService.mean(snaps.compactMap { $0.engageRate })

        // 净涨粉与粉丝数：账号级数据优先用「粉丝分析」截图（粉丝指数 + 30日/7日净增粉丝），
        // 截图没有识别到这些字段时，才退回作品快照累计或已保存的账号粉丝数。
        let fan = FanInsightStore(db: db).latestAnalysis()
        var netFollowers = snapshotNet
        var netSource: String? = snapshotNet != 0 ? "作品快照累计" : nil
        if let fan = fan {
            if periodDays == 7, let v = fan.netGain7d {
                netFollowers = v
                netSource = "粉丝分析截图 · 近7日净增"
            } else if let v = fan.netGain30d {
                netFollowers = v
                netSource = "粉丝分析截图 · 近30日净增"
            } else if let v = fan.netGain7d {
                netFollowers = v
                netSource = "粉丝分析截图 · 近7日净增"
            }
        }
        let savedFollowers = try? accountFollowers()
        let followers: Int?
        let followersSource: String?
        if let saved = savedFollowers {
            followers = saved
            followersSource = "已保存"
        } else if let idx = fan?.fanIndex {
            followers = idx
            followersSource = "粉丝分析截图"
        } else {
            followers = nil
            followersSource = nil
        }

        var missing: [String] = []
        if totalPlays == 0 { missing.append("播放量") }
        if totalLikes == 0 { missing.append("点赞数") }
        if totalComments == 0 { missing.append("评论数") }
        if totalShares == 0 { missing.append("分享数") }
        if totalCollects == 0 { missing.append("收藏数") }
        if avgCompletion == nil { missing.append("完播率") }
        if netSource == nil { missing.append("涨粉/脱粉") }

        return AccountStats(
            workCount: items.count,
            totalPlays: totalPlays,
            totalLikes: totalLikes,
            totalComments: totalComments,
            totalShares: totalShares,
            totalCollects: totalCollects,
            netFollowers: netFollowers,
            followers: followers,
            avgCompletionRate: avgCompletion,
            avgEngageRate: avgEngage,
            missingFields: missing,
            periodDays: periodDays,
            netFollowersSource: netSource,
            followersSource: followersSource
        )
    }

    // MARK: 账号级数值（手动/主页截图录入，存 app_settings）

    func accountFollowers() throws -> Int? {
        guard let row = try db.query("SELECT value FROM app_settings WHERE key = 'account_followers'").first,
              let v = row.string("value") else { return nil }
        return Int(v)
    }

    func setAccountFollowers(_ value: Int?) throws {
        if let value = value {
            try db.run("INSERT OR REPLACE INTO app_settings (key, value, updated_at) VALUES ('account_followers', ?, ?)", [String(value), Date()])
        } else {
            try db.run("DELETE FROM app_settings WHERE key = 'account_followers'")
        }
        db.notifyChanged()
    }

    // MARK: 话题统计

    func topicStats(_ items: [WorkWithSnapshot]? = nil) throws -> [TopicStat] {
        let list = try items ?? worksWithSnapshots(periodDays: nil)
        var groups: [String: [WorkWithSnapshot]] = [:]
        for item in list {
            let topics = item.work.topics.isEmpty ? ["未标注话题"] : item.work.topics
            for t in topics {
                let key = t.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
                if key.isEmpty { continue }
                groups[key, default: []].append(item)
            }
        }
        return groups.map { topic, arr in
            let snaps = arr.compactMap { $0.snapshot }
            let avgPlays = StatsService.mean(snaps.compactMap { $0.plays.map(Double.init) }) ?? 0
            let avgEngage = StatsService.mean(snaps.compactMap { $0.engageRate })
            let gained = snaps.compactMap { $0.followersGained }.reduce(0, +)
            return TopicStat(topic: topic, count: arr.count, avgPlays: avgPlays, avgEngageRate: avgEngage, totalFollowersGained: gained)
        }
        .sorted { $0.count == $1.count ? $0.avgPlays > $1.avgPlays : $0.count > $1.count }
    }

    // MARK: 趋势

    func trend(periodDays: Int) throws -> [TrendPoint] {
        let items = try worksWithSnapshots(periodDays: periodDays)
        var groups: [Date: (plays: Int, count: Int)] = [:]
        let cal = Calendar.current
        for item in items {
            guard let date = item.work.publishTime else { continue }
            let day = cal.startOfDay(for: date)
            var current = groups[day] ?? (0, 0)
            current.plays += item.snapshot?.plays ?? 0
            current.count += 1
            groups[day] = current
        }
        return groups.map { TrendPoint(date: $0.key, plays: $0.value.plays, workCount: $0.value.count) }
            .sorted { $0.date < $1.date }
    }

    // MARK: 数据覆盖率

    func coverage(_ items: [WorkWithSnapshot]) -> [String: Double] {
        guard !items.isEmpty else { return [:] }
        let total = Double(items.count)
        func ratio(_ check: (MetricSnapshot) -> Bool) -> Double {
            Double(items.filter { $0.snapshot != nil && check($0.snapshot!) }.count) / total
        }
        return [
            "播放量": ratio { $0.plays != nil },
            "点赞": ratio { $0.likes != nil },
            "评论": ratio { $0.comments != nil },
            "分享": ratio { $0.shares != nil },
            "收藏": ratio { $0.collects != nil },
            "完播率": ratio { $0.completionRate != nil },
            "涨粉": ratio { $0.followersGained != nil },
            "发布时间": Double(items.filter { $0.work.publishTime != nil }.count) / total,
            "时长": Double(items.filter { $0.work.durationSec != nil }.count) / total
        ]
    }

    // MARK: 统计工具

    static func median(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        let mid = sorted.count / 2
        if sorted.count % 2 == 0 {
            return (sorted[mid - 1] + sorted[mid]) / 2
        }
        return sorted[mid]
    }

    static func mean(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        return values.reduce(0, +) / Double(values.count)
    }

    static func percentile(_ values: [Double], _ p: Double) -> Double? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        if sorted.count == 1 { return sorted[0] }
        let pos = p * Double(sorted.count - 1)
        let lower = Int(floor(pos))
        let upper = Int(ceil(pos))
        if lower == upper { return sorted[lower] }
        return sorted[lower] + (sorted[upper] - sorted[lower]) * (pos - Double(lower))
    }
}
