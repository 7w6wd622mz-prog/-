import Foundation

enum ScreenshotImporter {
    struct ImportResult {
        let message: String
        let workId: String?
    }

    struct BatchImportResult {
        let message: String
        let workIds: [String]
        let created: Int
        let merged: Int
        let filledGapCount: Int
    }

    // MARK: 通用匹配工具（单张导入与多图合并导入共用）

    static func normalizeTitle(_ t: String) -> String {
        var s = t.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().replacingOccurrences(of: " ", with: "")
        while s.hasSuffix(".") || s.hasSuffix("…") { s.removeLast() }
        return s
    }

    /// 已有标题更长且以新标题为前缀（例如列表里的完整标题 vs 单作品页的截断标题）时保留更完整的那条
    static func keptTitle(_ existing: String, _ incoming: String) -> String {
        if existing.hasPrefix(incoming) && existing.count > incoming.count { return existing }
        return incoming
    }

    /// 标题与发布时间相同（15 分钟窗口）时即使时长不同也视为同一作品
    static func findExisting(workRepo: WorkRepo, title: String, publishTime: Date?, duration: Int?) throws -> Work? {
        let keyWithDuration = Dedupe.workKey(title: title, publishTime: publishTime, duration: duration, platformId: nil)
        if let w = try workRepo.fetchByDedupe(keyWithDuration) { return w }
        let keyNoDuration = Dedupe.workKey(title: title, publishTime: publishTime, duration: nil, platformId: nil)
        if let w = try workRepo.fetchByDedupe(keyNoDuration) { return w }
        // 兜底：同一标题（或一方是另一方的前缀，如单作品页截断标题）且 15 分钟窗口相同（时长不同）也合并
        if let pt = publishTime {
            let all = try workRepo.fetchAll()
            let normNew = normalizeTitle(title)
            for w in all {
                guard let wp = w.publishTime else { continue }
                let sameWindow = Int(wp.timeIntervalSince1970 / 900) == Int(pt.timeIntervalSince1970 / 900)
                guard sameWindow else { continue }
                let normOld = normalizeTitle(w.title)
                if normOld == normNew || normOld.hasPrefix(normNew) || normNew.hasPrefix(normOld) { return w }
            }
        }
        return nil
    }

    static func extractTopics(topicsRaw: String?, title: String) -> [String] {
        var out: [String] = []
        if let raw = topicsRaw, !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let parts = raw.split(whereSeparator: { " #、,，\n".contains($0) }).map(String.init).filter { !$0.isEmpty }
            out = parts
            if out.isEmpty { out = ScreenshotParser.extractTopics(raw) }
        }
        if out.isEmpty { out = ScreenshotParser.extractTopics(title) }
        return out
    }

    // MARK: 单张截图落库

    /// 把确认后的截图字段落库（作品 / 快照 / 评论 / 粉丝数 / 粉丝分析 / 粉丝画像 / 粉丝兴趣）
    static func apply(db: SQLiteDatabase, screenshot: ScreenshotRecord, screenType: String,
                      fields: [ScreenshotField], values: [String: String]) throws -> ImportResult {
        let workRepo = WorkRepo(db: db)
        let snapRepo = SnapshotRepo(db: db)
        let screenshotRepo = ScreenshotRepo(db: db)
        let analysisRepo = AnalysisRepo(db: db)

        // 回写字段确认值
        var updatedFields = fields
        for i in updatedFields.indices {
            let key = updatedFields[i].fieldKey
            if let v = values[key] {
                updatedFields[i].confirmedValue = v
                updatedFields[i].isConfirmed = true
            } else if updatedFields[i].ambiguity != 2 {
                updatedFields[i].confirmedValue = updatedFields[i].parsedValue
                updatedFields[i].isConfirmed = true
            }
        }
        try screenshotRepo.replaceFields(screenshotId: screenshot.id, fields: updatedFields)

        func raw(_ key: String) -> String? {
            if let v = values[key] { return v.trimmingCharacters(in: .whitespacesAndNewlines) }
            if let f = fields.first(where: { $0.fieldKey == key }) {
                return (f.confirmedValue ?? f.parsedValue ?? f.rawValue)?.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            return nil
        }
        func nonEmpty(_ key: String) -> String? {
            guard let v = raw(key), !v.isEmpty else { return nil }
            return v
        }
        func intValue(_ key: String) -> Int? {
            nonEmpty(key).flatMap { OCRService.parseNumber($0) }.map { Int($0.rounded()) }
        }
        func doubleValue(_ key: String) -> Double? {
            nonEmpty(key).flatMap { OCRService.parseNumber($0) }
        }
        func percentValue(_ key: String) -> Double? {
            guard let v = doubleValue(key) else { return nil }
            return v > 1 ? v / 100 : v
        }
        func listValue(_ key: String) -> [String] {
            guard let t = nonEmpty(key) else { return [] }
            return t.split(whereSeparator: { "/、,，|".contains($0) })
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
        }
        /// 新快照与当前快照非破坏性合并：本次截图里没有的字段保留已有值，避免多张截图互相覆盖成空白
        func insertMerged(_ incoming: MetricSnapshot, workId: String) throws {
            guard !MetricValues(incoming).isEmpty else { return }
            let current = try? snapRepo.current(workId: workId)
            let merged = MetricMerger.mergedSnapshot(workId: workId, existing: current, incoming: incoming)
            try snapRepo.insert(merged)
        }

        var workId: String? = nil
        var message = "已保存截图识别结果"

        switch screenType {
        case "work_detail":
            guard let title = nonEmpty("title") else {
                throw ServiceError.noData("请先填写作品标题再保存")
            }
            let publishTime = OCRService.parseDate(raw("publish_time"))
            let duration = intValue("duration")
            let key = Dedupe.workKey(title: title, publishTime: publishTime, duration: duration, platformId: nil)
            let existing = try findExisting(workRepo: workRepo, title: title, publishTime: publishTime, duration: duration)
            let id = existing?.id ?? ID.new()
            var work = existing ?? Work(
                id: id, platformWorkId: nil, title: title, dedupeKey: key,
                publishTime: publishTime, durationSec: duration, topics: extractTopics(topicsRaw: nonEmpty("topics"), title: title),
                scene: nil, emotion: nil, openingStyle: nil, coverText: nil, scriptId: nil,
                source: "ocr", createdAt: Date(), updatedAt: Date(), deletedAt: nil
            )
            work.title = keptTitle(work.title, title)
            work.publishTime = publishTime ?? work.publishTime
            work.durationSec = duration ?? work.durationSec
            let topics = extractTopics(topicsRaw: nonEmpty("topics"), title: title)
            if !topics.isEmpty { work.topics = topics }
            if existing == nil { work.source = "ocr" }
            work.updatedAt = Date()
            try workRepo.save(work)

            let snap = MetricSnapshot(
                id: ID.new(), workId: id, capturedAt: Date(),
                plays: intValue("plays"), likes: intValue("likes"), comments: intValue("comments"),
                shares: intValue("shares"), collects: intValue("collects"),
                followersGained: intValue("followers_gained"), followersLost: intValue("followers_lost"),
                completionRate: percentValue("completion_rate"), avgWatchSec: doubleValue("avg_watch_time"),
                source: "ocr", screenshotId: screenshot.id, fieldConfidence: 0.85, isCurrent: true
            )
            try insertMerged(snap, workId: id)
            workId = id
            message = existing == nil ? "已新增作品并保存指标" : "已合并到已有作品并记录新快照"

        case "work_list":
            var created = 0
            var merged = 0
            for i in 1...60 {
                guard let title = nonEmpty("work_title_\(i)") else { continue }
                let publishTime = OCRService.parseDate(raw("work_publish_time_\(i)"))
                let duration = intValue("work_duration_\(i)")
                let plays = intValue("work_plays_\(i)")
                let likes = intValue("work_likes_\(i)")
                let comments = intValue("work_comments_\(i)")
                let shares = intValue("work_shares_\(i)")
                let topics = ScreenshotParser.extractTopics(title)
                if let existing = try findExisting(workRepo: workRepo, title: title, publishTime: publishTime, duration: duration) {
                    var work = existing
                    work.title = keptTitle(work.title, title)
                    work.publishTime = publishTime ?? work.publishTime
                    work.durationSec = duration ?? work.durationSec
                    if !topics.isEmpty { work.topics = topics }
                    work.updatedAt = Date()
                    try workRepo.save(work)
                    let snap = MetricSnapshot(
                        id: ID.new(), workId: existing.id, capturedAt: Date(),
                        plays: plays, likes: likes, comments: comments, shares: shares, collects: nil,
                        followersGained: nil, followersLost: nil, completionRate: nil, avgWatchSec: nil,
                        source: "ocr", screenshotId: screenshot.id, fieldConfidence: 0.8, isCurrent: true
                    )
                    try? insertMerged(snap, workId: existing.id)
                    merged += 1
                    continue
                }
                let id = ID.new()
                let key = Dedupe.workKey(title: title, publishTime: publishTime, duration: duration, platformId: nil)
                let work = Work(
                    id: id, platformWorkId: nil, title: title, dedupeKey: key,
                    publishTime: publishTime, durationSec: duration, topics: topics,
                    scene: nil, emotion: nil, openingStyle: nil, coverText: nil, scriptId: nil,
                    source: "ocr", createdAt: Date(), updatedAt: Date(), deletedAt: nil
                )
                try workRepo.save(work)
                let snap = MetricSnapshot(
                    id: ID.new(), workId: id, capturedAt: Date(),
                    plays: plays, likes: likes, comments: comments, shares: shares, collects: nil,
                    followersGained: nil, followersLost: nil, completionRate: nil, avgWatchSec: nil,
                    source: "ocr", screenshotId: screenshot.id, fieldConfidence: 0.8, isCurrent: true
                )
                try? insertMerged(snap, workId: id)
                created += 1
            }
            if created == 0 && merged == 0 {
                message = "作品分析未识别到可用的作品条目"
            } else if merged > 0 {
                message = "已从作品分析识别：新增 \(created) 条、合并 \(merged) 条"
            } else {
                message = "已从作品分析识别并新增 \(created) 条作品"
            }

        case "profile":
            if let followers = intValue("followers") {
                try StatsService(db: db).setAccountFollowers(followers)
                message = "已保存账号粉丝数：\(followers)"
            } else {
                message = "已保存账号主页识别结果（未识别到粉丝数）"
            }

        case "comment":
            var items: [CommentSample] = []
            for i in 1...100 {
                guard let content = nonEmpty("comment_\(i)") else { continue }
                items.append(CommentSample(
                    id: ID.new(), workId: screenshot.linkedWorkId, content: content,
                    sentiment: nil, keywords: [], likeCount: nil,
                    sourceScreenshotId: screenshot.id, createdAt: Date()
                ))
            }
            if !items.isEmpty {
                try analysisRepo.insertComments(items)
                message = "已保存 \(items.count) 条评论样本"
            } else {
                message = "未识别到可用的评论内容"
            }

        case "fan_data":
            let insight = FanAnalysisInsight(
                capturedAt: Date(), screenshotId: screenshot.id,
                fanIndex: intValue("fan_index"),
                fanIndexChange7d: percentValue("fan_index_change_7d"),
                active30d: intValue("fan_active_30d"),
                activeChange7d: percentValue("fan_active_change_7d"),
                netGain30d: intValue("fan_net_gain_30d"),
                netGain7d: intValue("fan_net_gain_7d"),
                unfollow30d: intValue("fan_unfollow_30d"),
                unfollow7d: intValue("fan_unfollow_7d"),
                revisit30d: intValue("fan_revisit_30d"),
                revisit7d: intValue("fan_revisit_7d"),
                sourceTop: nonEmpty("fan_source_top"),
                sourceTopShare: percentValue("fan_source_top_share"),
                sourceTopChange: nonEmpty("fan_source_top_change"),
                sourceSummary: nonEmpty("fan_source_summary")
            )
            let hasAny = insight.fanIndex != nil || insight.active30d != nil || insight.netGain30d != nil ||
                insight.unfollow30d != nil || insight.revisit30d != nil || insight.sourceTop != nil
            guard hasAny else { throw ServiceError.noData("没有识别到可保存的粉丝分析数据") }
            try FanInsightStore(db: db).saveAnalysis(insight)
            if let idx = insight.fanIndex {
                try StatsService(db: db).setAccountFollowers(idx)
                message = "已保存粉丝分析：粉丝指数 \(idx)，30日互动 \(insight.active30d ?? 0)、净增 \(insight.netGain30d ?? 0)"
            } else {
                message = "已保存粉丝分析数据"
            }

        case "fan_portrait":
            let insight = FanPortraitInsight(
                capturedAt: Date(), screenshotId: screenshot.id,
                genderMale: percentValue("fan_gender_male"),
                genderFemale: percentValue("fan_gender_female"),
                ageTop: nonEmpty("fan_age_top"),
                ageList: listValue("fan_age_list"),
                cityTop: nonEmpty("fan_city_top"),
                cityList: listValue("fan_city_list"),
                conclusion: nonEmpty("fan_portrait_conclusion")
            )
            let hasAny = insight.genderMale != nil || insight.genderFemale != nil || insight.ageTop != nil ||
                insight.cityTop != nil || insight.conclusion != nil
            guard hasAny else { throw ServiceError.noData("没有识别到可保存的粉丝画像数据") }
            try FanInsightStore(db: db).savePortrait(insight)
            message = "已保存粉丝画像：性别占比、最多年龄段与城市"

        case "fan_interest":
            var searches: [String] = []
            for i in 1...8 {
                if let v = nonEmpty("fan_search_\(i)") { searches.append(v) }
            }
            let insight = FanInterestInsight(
                capturedAt: Date(), screenshotId: screenshot.id,
                top: nonEmpty("fan_interest_top"),
                list: listValue("fan_interest_list"),
                searches: searches,
                conclusion: nonEmpty("fan_interest_conclusion")
            )
            let hasAny = insight.top != nil || !insight.list.isEmpty || !insight.searches.isEmpty
            guard hasAny else { throw ServiceError.noData("没有识别到可保存的粉丝兴趣数据") }
            try FanInsightStore(db: db).saveInterest(insight)
            message = "已保存粉丝兴趣：最感兴趣内容、兴趣分布与常搜词"

        default:
            message = "已保存该截图的识别结果（不生成作品数据）"
        }

        try screenshotRepo.updateReview(id: screenshot.id, status: "confirmed", linkedWorkId: workId)
        return ImportResult(message: message, workId: workId)
    }

    // MARK: 多张截图合并落库（单作品数据 + 作品分析列表跨图合并）

    static func applyMergedWorkGroups(db: SQLiteDatabase, groups: [ScreenshotBatchMerger.WorkGroup],
                                      screenshotIds: [String]) throws -> BatchImportResult {
        guard !groups.isEmpty else {
            throw ServiceError.noData("没有可合并保存的作品数据")
        }
        let workRepo = WorkRepo(db: db)
        let snapRepo = SnapshotRepo(db: db)
        let screenshotRepo = ScreenshotRepo(db: db)

        func int(_ raw: String) -> Int? {
            ScreenshotParser.parseNumber(raw).map { Int($0.rounded()) }
        }
        func double(_ raw: String) -> Double? {
            ScreenshotParser.parseNumber(raw)
        }
        func percent(_ raw: String) -> Double? {
            guard let v = double(raw) else { return nil }
            return v > 1 ? v / 100 : v
        }

        var created = 0
        var mergedCount = 0
        var filledGap = 0
        var workIds: [String] = []
        var contributions: [String: [String]] = [:]

        for group in groups {
            let title = group.title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { continue }
            let publishTime = OCRService.parseDate(group.publishTime)
            let duration = int(group.duration)
            let topics = extractTopics(topicsRaw: group.topics, title: title)
            let existing = try findExisting(workRepo: workRepo, title: title, publishTime: publishTime, duration: duration)
            let id = existing?.id ?? ID.new()
            var work = existing ?? Work(
                id: id, platformWorkId: nil, title: title,
                dedupeKey: Dedupe.workKey(title: title, publishTime: publishTime, duration: duration, platformId: nil),
                publishTime: publishTime, durationSec: duration, topics: topics,
                scene: nil, emotion: nil, openingStyle: nil, coverText: nil, scriptId: nil,
                source: "ocr", createdAt: Date(), updatedAt: Date(), deletedAt: nil
            )
            work.title = keptTitle(work.title, title)
            work.publishTime = publishTime ?? work.publishTime
            work.durationSec = duration ?? work.durationSec
            if !topics.isEmpty { work.topics = topics }
            if existing == nil { work.source = "ocr" }
            work.updatedAt = Date()
            try workRepo.save(work)

            let current = try? snapRepo.current(workId: id)
            let incoming = MetricSnapshot(
                id: ID.new(), workId: id, capturedAt: Date(),
                plays: int(group.plays), likes: int(group.likes), comments: int(group.comments),
                shares: int(group.shares), collects: int(group.collects),
                followersGained: int(group.followersGained), followersLost: int(group.followersLost),
                completionRate: percent(group.completionRate), avgWatchSec: double(group.avgWatchTime),
                source: "ocr", screenshotId: group.sourceScreenshotIds.first,
                fieldConfidence: 0.85, isCurrent: true
            )
            let incomingValues = MetricValues(incoming)
            if !incomingValues.isEmpty {
                let base = current.map(MetricValues.init) ?? MetricValues()
                filledGap += incomingValues.filledGaps(over: base)
                let mergedSnap = MetricMerger.mergedSnapshot(workId: id, existing: current, incoming: incoming)
                try snapRepo.insert(mergedSnap)
            }
            if existing == nil { created += 1 } else { mergedCount += 1 }
            if !workIds.contains(id) { workIds.append(id) }
            for sid in group.sourceScreenshotIds {
                var list = contributions[sid] ?? []
                if !list.contains(id) {
                    list.append(id)
                    contributions[sid] = list
                }
            }
        }

        guard !workIds.isEmpty else {
            throw ServiceError.noData("没有可合并保存的作品数据")
        }
        for sid in screenshotIds {
            let ids = contributions[sid] ?? []
            let linked: String? = ids.count == 1 ? ids.first : nil
            try screenshotRepo.updateReview(id: sid, status: "confirmed", linkedWorkId: linked)
        }

        var message = "已合并 \(screenshotIds.count) 张截图："
        if created > 0 && mergedCount > 0 {
            message += "新增 \(created) 条、合并到已有 \(mergedCount) 条作品"
        } else if created > 0 {
            message += "新增 \(created) 条作品"
        } else {
            message += "合并到已有 \(mergedCount) 条作品"
        }
        if filledGap > 0 { message += "，补齐 \(filledGap) 项空缺指标" }

        return BatchImportResult(message: message, workIds: workIds, created: created,
                                 merged: mergedCount, filledGapCount: filledGap)
    }
}
