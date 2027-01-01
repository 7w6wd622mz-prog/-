import Foundation

/// 单次选择多张截图时的「作品类」合并分析：
/// - 单作品数据（work_detail）与作品分析列表（work_list）按「标题（含截断前缀）+ 发布时间窗口」归并为同一条作品
/// - 同一作品分散在多张截图里的字段按「非空补齐」合并，单作品详情字段优先于列表字段
/// - 纯 Foundation，不依赖 UIKit / Vision，可在 Linux 逻辑测试中直接验证
enum ScreenshotBatchMerger {

    struct Input {
        let screenshotId: String
        let screenType: String
        let values: [String: String]

        init(screenshotId: String, screenType: String, values: [String: String]) {
            self.screenshotId = screenshotId
            self.screenType = screenType
            self.values = values
        }
    }

    struct WorkGroup: Identifiable, Equatable {
        var id: String
        var title: String
        var publishTime: String
        var duration: String
        var topics: String
        var plays: String
        var likes: String
        var comments: String
        var shares: String
        var collects: String
        var completionRate: String
        var avgWatchTime: String
        var followersGained: String
        var followersLost: String
        var trafficIncentive: String
        var sourceScreenshotIds: [String]
        var sourceTypes: [String]

        /// 已填的指标键值对（按展示顺序）
        var metricPairs: [(key: String, label: String, value: String)] {
            let pairs: [(String, String, String)] = [
                ("plays", "播放", plays), ("likes", "点赞", likes), ("comments", "评论", comments),
                ("shares", "分享", shares), ("collects", "收藏", collects),
                ("completion_rate", "完播率", completionRate), ("avg_watch_time", "平均播放", avgWatchTime),
                ("followers_gained", "涨粉", followersGained), ("followers_lost", "脱粉", followersLost)
            ]
            return pairs.filter { !$0.2.isEmpty }.map { (key: $0.0, label: $0.1, value: $0.2) }
        }

        var missingMetricLabels: [String] {
            let pairs: [(String, String)] = [
                ("plays", "播放"), ("likes", "点赞"), ("comments", "评论"), ("shares", "分享"),
                ("collects", "收藏"), ("completion_rate", "完播率"), ("avg_watch_time", "平均播放"),
                ("followers_gained", "涨粉"), ("followers_lost", "脱粉")
            ]
            let filled = Set(metricPairs.map { $0.key })
            return pairs.filter { !filled.contains($0.0) }.map { $0.1 }
        }
    }

    struct Plan {
        let groups: [WorkGroup]
        let mergedScreenshotIds: [String]
        let otherScreenshotIds: [String]
        /// 跨截图合并后补齐的指标字段数
        let filledGapCount: Int

        var canMerge: Bool { mergedScreenshotIds.count >= 2 && !groups.isEmpty }
    }

    static let metricKeys: [String] = [
        "plays", "likes", "comments", "shares", "collects",
        "completion_rate", "avg_watch_time", "followers_gained", "followers_lost"
    ]

    static func isWorkType(_ type: String) -> Bool {
        type == "work_detail" || type == "work_list"
    }

    // MARK: 标题与时间匹配

    static func normalizedTitle(_ t: String) -> String {
        var s = t.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "\u{3000}", with: "")
        while s.hasSuffix(".") || s.hasSuffix("…") || s.hasSuffix("。") { s.removeLast() }
        return s
    }

    static func titlesCompatible(_ a: String, _ b: String) -> Bool {
        if a.isEmpty || b.isEmpty { return false }
        if a == b { return true }
        let short = a.count <= b.count ? a : b
        let long = a.count <= b.count ? b : a
        // 截断标题（前缀）才允许合并；过短的公共前缀容易误合并不同作品
        guard short.count >= 4, long.hasPrefix(short) else { return false }
        return true
    }

    static func timesCompatible(_ a: String, _ b: String) -> Bool {
        if a.isEmpty || b.isEmpty { return true }
        guard let da = ScreenshotParser.parseDate(a), let db = ScreenshotParser.parseDate(b) else { return true }
        return Int(da.timeIntervalSince1970 / 900) == Int(db.timeIntervalSince1970 / 900)
    }

    // MARK: 候选提取

    private struct Candidate {
        let priority: Int            // work_detail = 2, work_list = 1
        let screenshotId: String
        let screenType: String
        let title: String
        let fields: [String: String] // 包含 publish_time / duration / topics 与指标字段
    }

    private struct Builder {
        var title: String
        var normTitles: [String]
        var fields: [String: String]
        var priorities: [String: Int]
        var sourceIds: [String]
        var sourceTypes: [String]
        var candidateCount: Int
    }

    private static func clean(_ values: [String: String], _ key: String) -> String {
        (values[key] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func candidates(from input: Input) -> [Candidate] {
        var out: [Candidate] = []
        if input.screenType == "work_detail" {
            let title = clean(input.values, "title")
            guard !title.isEmpty else { return [] }
            var fields: [String: String] = [:]
            for key in ["publish_time", "duration", "topics"] + metricKeys {
                let v = clean(input.values, key)
                if !v.isEmpty { fields[key] = v }
            }
            out.append(Candidate(priority: 2, screenshotId: input.screenshotId, screenType: input.screenType,
                                 title: title, fields: fields))
        } else if input.screenType == "work_list" {
            for i in 1...60 {
                let title = clean(input.values, "work_title_\(i)")
                guard !title.isEmpty else { continue }
                var fields: [String: String] = [:]
                let publish = clean(input.values, "work_publish_time_\(i)")
                if !publish.isEmpty { fields["publish_time"] = publish }
                let duration = clean(input.values, "work_duration_\(i)")
                if !duration.isEmpty { fields["duration"] = duration }
                let mapping: [(String, String)] = [
                    ("work_plays_\(i)", "plays"), ("work_likes_\(i)", "likes"),
                    ("work_comments_\(i)", "comments"), ("work_shares_\(i)", "shares"),
                    ("work_collects_\(i)", "collects"), ("work_completion_rate_\(i)", "completion_rate"),
                    ("work_avg_watch_time_\(i)", "avg_watch_time"),
                    ("work_followers_gained_\(i)", "followers_gained"),
                    ("work_followers_lost_\(i)", "followers_lost"),
                    ("work_traffic_\(i)", "traffic_incentive")
                ]
                for (srcKey, dstKey) in mapping {
                    let v = clean(input.values, srcKey)
                    if !v.isEmpty { fields[dstKey] = v }
                }
                out.append(Candidate(priority: 1, screenshotId: input.screenshotId, screenType: input.screenType,
                                     title: title, fields: fields))
            }
        }
        return out
    }

    private static func matches(_ builder: Builder, _ candidate: Candidate) -> Bool {
        let candNorm = normalizedTitle(candidate.title)
        guard !candNorm.isEmpty else { return false }
        let candTime = candidate.fields["publish_time"] ?? ""
        for existingNorm in builder.normTitles {
            guard titlesCompatible(existingNorm, candNorm) else { continue }
            let existingTime = builder.fields["publish_time"] ?? ""
            if timesCompatible(existingTime, candTime) { return true }
        }
        return false
    }

    private static func makeBuilder(_ candidate: Candidate) -> Builder {
        let norm = normalizedTitle(candidate.title)
        return Builder(
            title: candidate.title,
            normTitles: norm.isEmpty ? [] : [norm],
            fields: candidate.fields,
            priorities: candidate.fields.reduce(into: [String: Int]()) { dict, pair in
                dict[pair.key] = candidate.priority
            },
            sourceIds: [candidate.screenshotId],
            sourceTypes: [candidate.screenType],
            candidateCount: 1
        )
    }

    private static func merge(_ candidate: Candidate, into builder: inout Builder, filledGap: inout Int) {
        let norm = normalizedTitle(candidate.title)
        if !norm.isEmpty && !builder.normTitles.contains(norm) { builder.normTitles.append(norm) }

        // 标题：同为前缀关系时保留更完整（更长）的那条
        if candidate.title.count > builder.title.count,
           titlesCompatible(normalizedTitle(builder.title), norm) {
            builder.title = candidate.title
        }

        let fromOtherScreenshot = !builder.sourceIds.contains(candidate.screenshotId)
        var addedGap = 0
        for (key, value) in candidate.fields where !value.isEmpty {
            let existing = builder.fields[key] ?? ""
            let existingPriority = builder.priorities[key] ?? 0
            if existing.isEmpty {
                builder.fields[key] = value
                builder.priorities[key] = candidate.priority
                if fromOtherScreenshot && metricKeys.contains(key) { addedGap += 1 }
            } else if candidate.priority > existingPriority {
                // 单作品详情页字段优先于作品列表字段
                builder.fields[key] = value
                builder.priorities[key] = candidate.priority
            }
        }
        filledGap += addedGap

        if !builder.sourceIds.contains(candidate.screenshotId) { builder.sourceIds.append(candidate.screenshotId) }
        if !builder.sourceTypes.contains(candidate.screenType) { builder.sourceTypes.append(candidate.screenType) }
        builder.candidateCount += 1
    }

    private static func buildGroup(_ builder: Builder, index: Int) -> WorkGroup {
        func f(_ key: String) -> String { builder.fields[key] ?? "" }
        let title = builder.title
        let topics: String
        if !f("topics").isEmpty {
            topics = f("topics")
        } else {
            topics = ScreenshotParser.extractTopics(title).joined(separator: " ")
        }
        return WorkGroup(
            id: "g\(index)-\(normalizedTitle(title).prefix(24))",
            title: title,
            publishTime: f("publish_time"),
            duration: f("duration"),
            topics: topics,
            plays: f("plays"),
            likes: f("likes"),
            comments: f("comments"),
            shares: f("shares"),
            collects: f("collects"),
            completionRate: f("completion_rate"),
            avgWatchTime: f("avg_watch_time"),
            followersGained: f("followers_gained"),
            followersLost: f("followers_lost"),
            trafficIncentive: f("traffic_incentive"),
            sourceScreenshotIds: builder.sourceIds,
            sourceTypes: builder.sourceTypes
        )
    }

    // MARK: 入口

    static func plan(inputs: [Input]) -> Plan {
        var builders: [Builder] = []
        var filledGap = 0
        for input in inputs where isWorkType(input.screenType) {
            for candidate in candidates(from: input) {
                if let idx = builders.firstIndex(where: { matches($0, candidate) }) {
                    merge(candidate, into: &builders[idx], filledGap: &filledGap)
                } else {
                    builders.append(makeBuilder(candidate))
                }
            }
        }
        let groups = builders.enumerated().map { buildGroup($1, index: $0) }
        let contributing = Set(groups.flatMap { $0.sourceScreenshotIds })
        var seen = Set<String>()
        var mergedIds: [String] = []
        var otherIds: [String] = []
        for input in inputs {
            if contributing.contains(input.screenshotId) {
                if seen.insert(input.screenshotId).inserted { mergedIds.append(input.screenshotId) }
            } else {
                otherIds.append(input.screenshotId)
            }
        }
        return Plan(groups: groups, mergedScreenshotIds: mergedIds, otherScreenshotIds: otherIds,
                    filledGapCount: filledGap)
    }
}
