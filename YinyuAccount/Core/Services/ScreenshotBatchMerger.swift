import Foundation

/// 单次选择多张截图时的合并分析：
/// - 作品类（work_detail / work_list）按「标题（含截断前缀）+ 发布时间窗口」归并为同一条作品；
///   三张单作品数据截图里只有第一张带标题时，其余「无标题分屏」会自动归到唯一的那条作品下
/// - 同一作品分散在多张截图里的字段按「非空补齐 + 置信度更高优先」合并，单作品详情字段优先于列表字段
/// - 粉丝类（fan_data / fan_portrait / fan_interest）同一类型的多张截图合并为一组（如基础数据 + 关注来源）
/// - 纯 Foundation，不依赖 UIKit / Vision，可在 Linux 逻辑测试中直接验证
enum ScreenshotBatchMerger {

    struct Input {
        let screenshotId: String
        let screenType: String
        let values: [String: String]
        let fieldConfidences: [String: Double]
        let ambiguities: [String: Int]

        init(screenshotId: String, screenType: String, values: [String: String],
             fieldConfidences: [String: Double] = [:], ambiguities: [String: Int] = [:]) {
            self.screenshotId = screenshotId
            self.screenType = screenType
            self.values = values
            self.fieldConfidences = fieldConfidences
            self.ambiguities = ambiguities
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
        /// 合并后的综合置信度（字段平均置信度 × 完整度系数，0~0.99）
        var confidence: Double = 0
        /// 9 项核心指标覆盖度（0~1）
        var coverage: Double = 0
        /// 每个字段的置信度（用于展示与二次合并时高置信度优先）
        var fieldConfidences: [String: Double] = [:]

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

        /// 保存到快照时可用的字段字典
        var valueDictionary: [String: String] {
            var d: [String: String] = [:]
            let pairs: [(String, String)] = [
                ("title", title), ("publish_time", publishTime), ("duration", duration), ("topics", topics),
                ("plays", plays), ("likes", likes), ("comments", comments), ("shares", shares),
                ("collects", collects), ("completion_rate", completionRate), ("avg_watch_time", avgWatchTime),
                ("followers_gained", followersGained), ("followers_lost", followersLost),
                ("traffic_incentive", trafficIncentive)
            ]
            for (k, v) in pairs where !v.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                d[k] = v.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            return d
        }
    }

    /// 粉丝类多张截图合并后的一组（同一 screenType 归为一组）
    struct FanGroup: Identifiable, Equatable {
        var id: String
        var screenType: String
        var values: [String: String]
        var fieldConfidences: [String: Double]
        var sourceScreenshotIds: [String]
        var confidence: Double
        var coverage: Double

        var kindLabel: String { ScreenshotSchema.screenTypeLabel(screenType) }

        var fieldPairs: [(key: String, label: String, value: String)] {
            ScreenshotBatchMerger.fanKeys(for: screenType).compactMap { key in
                let v = (values[key] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                guard !v.isEmpty else { return nil }
                return (key, ScreenshotSchema.fieldLabel(key), v)
            }
        }

        var missingLabels: [String] {
            ScreenshotSchema.requiredKeys(for: screenType).filter {
                (values[$0] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }.map { ScreenshotSchema.fieldLabel($0) }
        }
    }

    struct Plan {
        let groups: [WorkGroup]
        let mergedScreenshotIds: [String]
        let otherScreenshotIds: [String]
        /// 跨截图合并后补齐的字段数（作品与粉丝）
        let filledGapCount: Int
        /// 粉丝类多张截图合并出的组（单张粉丝截图不进入这里，仍走逐张确认）
        let fanGroups: [FanGroup]

        init(groups: [WorkGroup], mergedScreenshotIds: [String], otherScreenshotIds: [String],
             filledGapCount: Int, fanGroups: [FanGroup] = []) {
            self.groups = groups
            self.mergedScreenshotIds = mergedScreenshotIds
            self.otherScreenshotIds = otherScreenshotIds
            self.filledGapCount = filledGapCount
            self.fanGroups = fanGroups
        }

        var canMerge: Bool { mergedScreenshotIds.count >= 2 && (!groups.isEmpty || !fanGroups.isEmpty) }
    }

    static let metricKeys: [String] = [
        "plays", "likes", "comments", "shares", "collects",
        "completion_rate", "avg_watch_time", "followers_gained", "followers_lost"
    ]

    static let workMetaKeys: [String] = ["title", "publish_time", "duration", "topics", "traffic_incentive"]

    /// 参与作品综合置信度计算的字段
    static let workConfidenceKeys: [String] = ["title", "publish_time", "duration", "topics"] + metricKeys

    /// AI 校准作品时允许使用的 key
    static let workAllowedKeys: Set<String> = Set(workMetaKeys + metricKeys)

    static func isWorkType(_ type: String) -> Bool {
        type == "work_detail" || type == "work_list"
    }

    static func isFanType(_ type: String) -> Bool {
        type == "fan_data" || type == "fan_portrait" || type == "fan_interest"
    }

    /// 粉丝类各页面的字段顺序（用于展示与合并）
    static func fanKeys(for type: String) -> [String] {
        switch type {
        case "fan_data":
            return ["fan_index", "fan_index_change_7d", "fan_active_30d", "fan_active_change_7d",
                    "fan_net_gain_30d", "fan_net_gain_7d", "fan_unfollow_30d", "fan_unfollow_7d",
                    "fan_revisit_30d", "fan_revisit_7d", "fan_source_top", "fan_source_top_share",
                    "fan_source_top_change", "fan_source_summary"]
        case "fan_portrait":
            return ["fan_portrait_conclusion", "fan_gender_male", "fan_gender_female",
                    "fan_age_top", "fan_age_list", "fan_city_top", "fan_city_list"]
        case "fan_interest":
            var keys = ["fan_interest_conclusion", "fan_interest_top", "fan_interest_list"]
            for i in 1...8 { keys.append("fan_search_\(i)") }
            return keys
        default:
            return []
        }
    }

    // MARK: 置信度

    static func round2(_ v: Double) -> Double { (v * 100).rounded() / 100 }

    /// 综合置信度 = 已识别字段平均置信度 × (0.75 + 0.25 × 必需字段完整度)，封顶 0.99
    static func confidenceFor(values: [String: String], confidences: [String: Double],
                              requiredKeys: [String], allKeys: [String]) -> (confidence: Double, coverage: Double) {
        let filled = allKeys.filter { !(values[$0] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard !filled.isEmpty else { return (0, 0) }
        let avg = filled.reduce(0.0) { $0 + (confidences[$1] ?? 0.84) } / Double(filled.count)
        let req = requiredKeys.isEmpty ? filled : requiredKeys
        let okCount = req.filter { !(values[$0] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count
        let coverage = Double(okCount) / Double(max(1, req.count))
        let conf = min(0.99, max(0, avg * (0.75 + 0.25 * coverage)))
        return (round2(conf), round2(coverage))
    }

    static func workConfidence(values: [String: String], confidences: [String: Double]) -> (confidence: Double, coverage: Double) {
        confidenceFor(values: values, confidences: confidences, requiredKeys: metricKeys, allKeys: workConfidenceKeys)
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
        let fields: [String: String]
        let confidences: [String: Double]
    }

    private struct Builder {
        var title: String
        var normTitles: [String]
        var fields: [String: String]
        var fieldConfidences: [String: Double]
        var priorities: [String: Int]
        var sourceIds: [String]
        var sourceTypes: [String]
        var candidateCount: Int
    }

    private static func clean(_ values: [String: String], _ key: String) -> String {
        (values[key] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func detailCandidate(from input: Input, requireTitle: Bool) -> Candidate? {
        let title = clean(input.values, "title")
        if requireTitle && title.isEmpty { return nil }
        var fields: [String: String] = [:]
        var confidences: [String: Double] = [:]
        for key in ["publish_time", "duration", "topics"] + metricKeys {
            let v = clean(input.values, key)
            if !v.isEmpty {
                fields[key] = v
                confidences[key] = input.fieldConfidences[key] ?? 0.86
            }
        }
        if title.isEmpty && fields.isEmpty { return nil }
        return Candidate(priority: 2, screenshotId: input.screenshotId, screenType: input.screenType,
                         title: title, fields: fields, confidences: confidences)
    }

    private static func listCandidates(from input: Input) -> [Candidate] {
        var out: [Candidate] = []
        for i in 1...60 {
            let title = clean(input.values, "work_title_\(i)")
            guard !title.isEmpty else { continue }
            var fields: [String: String] = [:]
            var confidences: [String: Double] = [:]
            let publish = clean(input.values, "work_publish_time_\(i)")
            if !publish.isEmpty {
                fields["publish_time"] = publish
                confidences["publish_time"] = input.fieldConfidences["work_publish_time_\(i)"] ?? 0.86
            }
            let duration = clean(input.values, "work_duration_\(i)")
            if !duration.isEmpty {
                fields["duration"] = duration
                confidences["duration"] = input.fieldConfidences["work_duration_\(i)"] ?? 0.82
            }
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
                if !v.isEmpty {
                    fields[dstKey] = v
                    confidences[dstKey] = input.fieldConfidences[srcKey] ?? 0.82
                }
            }
            out.append(Candidate(priority: 1, screenshotId: input.screenshotId, screenType: input.screenType,
                                 title: title, fields: fields, confidences: confidences))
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
            fieldConfidences: candidate.confidences,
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
        if !candidate.title.isEmpty, candidate.title.count > builder.title.count,
           titlesCompatible(normalizedTitle(builder.title), norm) {
            builder.title = candidate.title
            builder.fieldConfidences["title"] = candidate.confidences["title"] ?? 0.86
        }

        let fromOtherScreenshot = !builder.sourceIds.contains(candidate.screenshotId)
        var addedGap = 0
        for (key, value) in candidate.fields where !value.isEmpty {
            let existing = builder.fields[key] ?? ""
            let existingPriority = builder.priorities[key] ?? 0
            let newConf = candidate.confidences[key] ?? 0.84
            let oldConf = builder.fieldConfidences[key] ?? 0.84
            if existing.isEmpty {
                builder.fields[key] = value
                builder.priorities[key] = candidate.priority
                builder.fieldConfidences[key] = newConf
                if fromOtherScreenshot && metricKeys.contains(key) { addedGap += 1 }
            } else if candidate.priority > existingPriority {
                // 单作品详情页字段优先于作品列表字段
                builder.fields[key] = value
                builder.priorities[key] = candidate.priority
                builder.fieldConfidences[key] = newConf
            } else if candidate.priority == existingPriority && newConf > oldConf + 0.001 {
                // 同一优先级时置信度更高（如 AI 校准后）的数值优先
                builder.fields[key] = value
                builder.fieldConfidences[key] = newConf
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
        let conf = workConfidence(values: builder.fields, confidences: builder.fieldConfidences)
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
            sourceTypes: builder.sourceTypes,
            confidence: conf.confidence,
            coverage: conf.coverage,
            fieldConfidences: builder.fieldConfidences
        )
    }

    private static func buildFanGroup(type: String, inputs: [Input], filledGap: inout Int) -> FanGroup {
        var fields: [String: String] = [:]
        var confidences: [String: Double] = [:]
        var ids: [String] = []
        let orderedKeys = fanKeys(for: type)
        var extraKeys = Set<String>()
        for input in inputs {
            for (k, v) in input.values where !v.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                if ScreenshotSchema.fieldCatalog[k] != nil && !orderedKeys.contains(k) { extraKeys.insert(k) }
            }
        }
        let keys = orderedKeys + extraKeys.sorted()
        var added = 0
        for (idx, input) in inputs.enumerated() {
            ids.append(input.screenshotId)
            for key in keys {
                let v = clean(input.values, key)
                guard !v.isEmpty else { continue }
                let c = input.fieldConfidences[key] ?? 0.84
                if (fields[key] ?? "").isEmpty {
                    fields[key] = v
                    confidences[key] = c
                    if idx > 0 { added += 1 }
                } else if c > (confidences[key] ?? 0) + 0.001 {
                    fields[key] = v
                    confidences[key] = c
                }
            }
        }
        filledGap += added
        let conf = confidenceFor(values: fields, confidences: confidences,
                                 requiredKeys: ScreenshotSchema.requiredKeys(for: type), allKeys: keys)
        return FanGroup(id: "\(type)-fan", screenType: type, values: fields, fieldConfidences: confidences,
                        sourceScreenshotIds: ids, confidence: conf.confidence, coverage: conf.coverage)
    }

    // MARK: 入口

    static func plan(inputs: [Input]) -> Plan {
        var builders: [Builder] = []
        var filledGap = 0
        var anonymousDetails: [Input] = []

        // 1) 先归并带标题的作品候选（work_detail 或 work_list）
        for input in inputs where isWorkType(input.screenType) {
            if input.screenType == "work_detail" {
                if clean(input.values, "title").isEmpty {
                    anonymousDetails.append(input)
                    continue
                }
                guard let c = detailCandidate(from: input, requireTitle: true) else { continue }
                if let idx = builders.firstIndex(where: { matches($0, c) }) {
                    merge(c, into: &builders[idx], filledGap: &filledGap)
                } else {
                    builders.append(makeBuilder(c))
                }
            } else if input.screenType == "work_list" {
                for c in listCandidates(from: input) {
                    if let idx = builders.firstIndex(where: { matches($0, c) }) {
                        merge(c, into: &builders[idx], filledGap: &filledGap)
                    } else {
                        builders.append(makeBuilder(c))
                    }
                }
            }
        }

        // 2) 无标题的单作品分屏：归到唯一匹配的作品（按发布时间窗口 → 唯一详情作品 → 唯一作品）
        for input in anonymousDetails {
            guard let c = detailCandidate(from: input, requireTitle: false) else { continue }
            let candTime = c.fields["publish_time"] ?? ""
            let timeMatches: [Int] = builders.enumerated().compactMap { idx, b in
                let bt = b.fields["publish_time"] ?? ""
                guard !bt.isEmpty, !candTime.isEmpty, timesCompatible(bt, candTime) else { return nil }
                return idx
            }
            let detailBuilders: [Int] = builders.enumerated().compactMap { idx, b in
                b.sourceTypes.contains("work_detail") ? idx : nil
            }
            var target: Int? = nil
            if timeMatches.count == 1 {
                target = timeMatches[0]
            } else if detailBuilders.count == 1 {
                target = detailBuilders[0]
            } else if builders.count == 1 {
                target = 0
            }
            if let idx = target {
                merge(c, into: &builders[idx], filledGap: &filledGap)
            }
            // 无法唯一判断时不强行合并，留给用户逐张确认
        }

        let groups = builders.enumerated().map { buildGroup($1, index: $0) }

        // 3) 粉丝类：同一类型的多张截图合并为一组（单张不合并，仍走逐张确认）
        var fanGroups: [FanGroup] = []
        let fanInputs = inputs.filter { isFanType($0.screenType) }
        var fanTypesInOrder: [String] = []
        for f in fanInputs where !fanTypesInOrder.contains(f.screenType) { fanTypesInOrder.append(f.screenType) }
        for type in fanTypesInOrder {
            let sameType = fanInputs.filter { $0.screenType == type }
            guard sameType.count >= 2 else { continue }
            fanGroups.append(buildFanGroup(type: type, inputs: sameType, filledGap: &filledGap))
        }

        let contributing = Set(groups.flatMap { $0.sourceScreenshotIds } + fanGroups.flatMap { $0.sourceScreenshotIds })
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
                    filledGapCount: filledGap, fanGroups: fanGroups)
    }
}
