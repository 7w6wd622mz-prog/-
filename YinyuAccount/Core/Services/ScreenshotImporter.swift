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

    /// 缺标题的分屏截图：按发布时间（15 分钟窗口）尝试匹配唯一已有作品，匹配不到或有多条时不猜
    static func findUniqueByPublishTime(workRepo: WorkRepo, publishTime: Date) throws -> Work? {
        let window = Int(publishTime.timeIntervalSince1970 / 900)
        let matches = try workRepo.fetchAll().filter { w in
            guard let wp = w.publishTime else { return false }
            return Int(wp.timeIntervalSince1970 / 900) == window
        }
        return matches.count == 1 ? matches[0] : nil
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
        let overallConfidence = ScreenshotCalibration.overall(screenshotFields: updatedFields, values: values, screenType: screenType)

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
            let publishTime = OCRService.parseDate(raw("publish_time"))
            let duration = intValue("duration")
            var existing: Work? = nil
            let titleValue: String
            if let t = nonEmpty("title") {
                titleValue = t
                existing = try findExisting(workRepo: workRepo, title: t, publishTime: publishTime, duration: duration)
            } else if let pt = publishTime, let matched = try findUniqueByPublishTime(workRepo: workRepo, publishTime: pt) {
                // 滚动分屏可能没有标题：按发布时间唯一匹配到已有作品后合并
                titleValue = matched.title
                existing = matched
            } else {
                throw ServiceError.noData("请先填写作品标题再保存")
            }
            let title = titleValue
            let key = Dedupe.workKey(title: title, publishTime: publishTime, duration: duration, platformId: nil)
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
                source: "ocr", screenshotId: screenshot.id,
                fieldConfidence: overallConfidence > 0 ? overallConfidence : 0.85, isCurrent: true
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
                        source: "ocr", screenshotId: screenshot.id, fieldConfidence: overallConfidence > 0 ? overallConfidence : 0.8, isCurrent: true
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
                    source: "ocr", screenshotId: screenshot.id, fieldConfidence: overallConfidence > 0 ? overallConfidence : 0.8, isCurrent: true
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
            var insight = FanAnalysisInsight(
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
            let hasAny = insight.fanIndex != nil || insight.fanIndexChange7d != nil || insight.active30d != nil
                || insight.activeChange7d != nil || insight.netGain30d != nil || insight.netGain7d != nil
                || insight.unfollow30d != nil || insight.unfollow7d != nil || insight.revisit30d != nil
                || insight.revisit7d != nil || insight.sourceTop != nil || insight.sourceTopShare != nil
                || insight.sourceTopChange != nil || insight.sourceSummary != nil
            guard hasAny else { throw ServiceError.noData("没有识别到可保存的粉丝分析数据") }
            insight.confidence = overallConfidence > 0 ? overallConfidence : nil
            insight.sourceScreenshotIds = [screenshot.id]
            let store = FanInsightStore(db: db)
            let merged = FanInsightMerger.mergeAnalysis(base: store.latestAnalysis(), incoming: insight)
            try store.saveAnalysis(merged)
            if let idx = merged.fanIndex {
                try StatsService(db: db).setAccountFollowers(idx)
                message = "已保存粉丝分析：粉丝指数 \(idx)，30日互动 \(merged.active30d ?? 0)、净增 \(merged.netGain30d ?? 0)"
            } else {
                message = "已保存粉丝分析数据"
            }
            if overallConfidence > 0 { message += "（识别置信度 \(ScreenshotCalibration.percentText(overallConfidence))）" }

        case "fan_portrait":
            var insight = FanPortraitInsight(
                capturedAt: Date(), screenshotId: screenshot.id,
                genderMale: percentValue("fan_gender_male"),
                genderFemale: percentValue("fan_gender_female"),
                ageTop: nonEmpty("fan_age_top"),
                ageList: listValue("fan_age_list"),
                cityTop: nonEmpty("fan_city_top"),
                cityList: listValue("fan_city_list"),
                conclusion: nonEmpty("fan_portrait_conclusion")
            )
            let hasAny = insight.genderMale != nil || insight.genderFemale != nil || insight.ageTop != nil
                || !insight.ageList.isEmpty || insight.cityTop != nil || !insight.cityList.isEmpty || insight.conclusion != nil
            guard hasAny else { throw ServiceError.noData("没有识别到可保存的粉丝画像数据") }
            insight.confidence = overallConfidence > 0 ? overallConfidence : nil
            insight.sourceScreenshotIds = [screenshot.id]
            let store = FanInsightStore(db: db)
            try store.savePortrait(FanInsightMerger.mergePortrait(base: store.latestPortrait(), incoming: insight))
            message = "已保存粉丝画像：性别占比、最多年龄段与城市"
            if overallConfidence > 0 { message += "（识别置信度 \(ScreenshotCalibration.percentText(overallConfidence))）" }

        case "fan_interest":
            var searches: [String] = []
            for i in 1...8 {
                if let v = nonEmpty("fan_search_\(i)") { searches.append(v) }
            }
            var insight = FanInterestInsight(
                capturedAt: Date(), screenshotId: screenshot.id,
                top: nonEmpty("fan_interest_top"),
                list: listValue("fan_interest_list"),
                searches: searches,
                conclusion: nonEmpty("fan_interest_conclusion")
            )
            let hasAny = insight.top != nil || !insight.list.isEmpty || !insight.searches.isEmpty || insight.conclusion != nil
            guard hasAny else { throw ServiceError.noData("没有识别到可保存的粉丝兴趣数据") }
            insight.confidence = overallConfidence > 0 ? overallConfidence : nil
            insight.sourceScreenshotIds = [screenshot.id]
            let store = FanInsightStore(db: db)
            try store.saveInterest(FanInsightMerger.mergeInterest(base: store.latestInterest(), incoming: insight))
            message = "已保存粉丝兴趣：最感兴趣内容、兴趣分布与常搜词"
            if overallConfidence > 0 { message += "（识别置信度 \(ScreenshotCalibration.percentText(overallConfidence))）" }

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
                fieldConfidence: group.confidence > 0 ? group.confidence : 0.85, isCurrent: true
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

    // MARK: 粉丝类多张截图合并落库（含作品 + 粉丝混合批次）

    struct FanImportSummary {
        let screenType: String
        let label: String
        let confidence: Double
        let addedGapCount: Int
        let sourceCount: Int
    }

    /// 把一组粉丝截图字段与已有粉丝数据非破坏性合并后落库
    @discardableResult
    static func applyFanGroup(db: SQLiteDatabase, group: ScreenshotBatchMerger.FanGroup) throws -> FanImportSummary {
        func raw(_ key: String) -> String? {
            let v = (group.values[key] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return v.isEmpty ? nil : v
        }
        func intValue(_ key: String) -> Int? {
            raw(key).flatMap { ScreenshotParser.parseNumber($0) }.map { Int($0.rounded()) }
        }
        func doubleValue(_ key: String) -> Double? {
            raw(key).flatMap { ScreenshotParser.parseNumber($0) }
        }
        func percentValue(_ key: String) -> Double? {
            guard let v = doubleValue(key) else { return nil }
            return v > 1 ? v / 100 : v
        }
        func listValue(_ key: String) -> [String] {
            guard let t = raw(key) else { return [] }
            return t.split(whereSeparator: { "/、,，|".contains($0) })
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
        }
        let store = FanInsightStore(db: db)
        let conf: Double? = group.confidence > 0 ? group.confidence : nil
        var gap = 0

        switch group.screenType {
        case "fan_data":
            let base = store.latestAnalysis()
            var incoming = FanAnalysisInsight(
                capturedAt: Date(), screenshotId: group.sourceScreenshotIds.first,
                fanIndex: intValue("fan_index"), fanIndexChange7d: percentValue("fan_index_change_7d"),
                active30d: intValue("fan_active_30d"), activeChange7d: percentValue("fan_active_change_7d"),
                netGain30d: intValue("fan_net_gain_30d"), netGain7d: intValue("fan_net_gain_7d"),
                unfollow30d: intValue("fan_unfollow_30d"), unfollow7d: intValue("fan_unfollow_7d"),
                revisit30d: intValue("fan_revisit_30d"), revisit7d: intValue("fan_revisit_7d"),
                sourceTop: raw("fan_source_top"), sourceTopShare: percentValue("fan_source_top_share"),
                sourceTopChange: raw("fan_source_top_change"), sourceSummary: raw("fan_source_summary")
            )
            let hasAny = incoming.fanIndex != nil || incoming.active30d != nil || incoming.netGain30d != nil
                || incoming.unfollow30d != nil || incoming.revisit30d != nil || incoming.sourceTop != nil
                || incoming.sourceSummary != nil || incoming.netGain7d != nil || incoming.unfollow7d != nil
                || incoming.revisit7d != nil || incoming.fanIndexChange7d != nil || incoming.activeChange7d != nil
            guard hasAny else { throw ServiceError.noData("没有识别到可保存的粉丝分析数据") }
            if let b = base {
                if incoming.fanIndex != nil && b.fanIndex == nil { gap += 1 }
                if incoming.active30d != nil && b.active30d == nil { gap += 1 }
                if incoming.netGain30d != nil && b.netGain30d == nil { gap += 1 }
                if incoming.unfollow30d != nil && b.unfollow30d == nil { gap += 1 }
                if incoming.revisit30d != nil && b.revisit30d == nil { gap += 1 }
                if incoming.sourceTop != nil && b.sourceTop == nil { gap += 1 }
            }
            incoming.confidence = conf
            incoming.sourceScreenshotIds = group.sourceScreenshotIds
            let merged = FanInsightMerger.mergeAnalysis(base: base, incoming: incoming)
            try store.saveAnalysis(merged)
            if let idx = merged.fanIndex { try StatsService(db: db).setAccountFollowers(idx) }

        case "fan_portrait":
            let base = store.latestPortrait()
            var incoming = FanPortraitInsight(
                capturedAt: Date(), screenshotId: group.sourceScreenshotIds.first,
                genderMale: percentValue("fan_gender_male"), genderFemale: percentValue("fan_gender_female"),
                ageTop: raw("fan_age_top"), ageList: listValue("fan_age_list"),
                cityTop: raw("fan_city_top"), cityList: listValue("fan_city_list"),
                conclusion: raw("fan_portrait_conclusion")
            )
            let hasAny = incoming.genderMale != nil || incoming.genderFemale != nil || incoming.ageTop != nil
                || !incoming.ageList.isEmpty || incoming.cityTop != nil || !incoming.cityList.isEmpty
                || incoming.conclusion != nil
            guard hasAny else { throw ServiceError.noData("没有识别到可保存的粉丝画像数据") }
            if let b = base {
                if incoming.genderMale != nil && b.genderMale == nil { gap += 1 }
                if incoming.ageTop != nil && b.ageTop == nil { gap += 1 }
                if incoming.cityTop != nil && b.cityTop == nil { gap += 1 }
                if !incoming.cityList.isEmpty && b.cityList.isEmpty { gap += 1 }
            }
            incoming.confidence = conf
            incoming.sourceScreenshotIds = group.sourceScreenshotIds
            try store.savePortrait(FanInsightMerger.mergePortrait(base: base, incoming: incoming))

        case "fan_interest":
            let base = store.latestInterest()
            var searches: [String] = []
            for i in 1...8 {
                if let v = raw("fan_search_\(i)") { searches.append(v) }
            }
            var incoming = FanInterestInsight(
                capturedAt: Date(), screenshotId: group.sourceScreenshotIds.first,
                top: raw("fan_interest_top"), list: listValue("fan_interest_list"),
                searches: searches, conclusion: raw("fan_interest_conclusion")
            )
            let hasAny = incoming.top != nil || !incoming.list.isEmpty || !incoming.searches.isEmpty || incoming.conclusion != nil
            guard hasAny else { throw ServiceError.noData("没有识别到可保存的粉丝兴趣数据") }
            if let b = base {
                if incoming.top != nil && b.top == nil { gap += 1 }
                if !incoming.list.isEmpty && b.list.isEmpty { gap += 1 }
                if !incoming.searches.isEmpty && b.searches.isEmpty { gap += 1 }
            }
            incoming.confidence = conf
            incoming.sourceScreenshotIds = group.sourceScreenshotIds
            try store.saveInterest(FanInsightMerger.mergeInterest(base: base, incoming: incoming))

        default:
            throw ServiceError.noData("不支持的粉丝截图类型")
        }
        return FanImportSummary(screenType: group.screenType, label: group.kindLabel,
                                confidence: group.confidence, addedGapCount: gap,
                                sourceCount: group.sourceScreenshotIds.count)
    }

    /// 一次合并保存整个 Plan（作品组 + 粉丝组），所有参与合并的截图标记为已确认
    static func applyMergedPlan(db: SQLiteDatabase, plan: ScreenshotBatchMerger.Plan) throws -> BatchImportResult {
        guard !plan.groups.isEmpty || !plan.fanGroups.isEmpty else {
            throw ServiceError.noData("没有可合并保存的数据")
        }
        let screenshotRepo = ScreenshotRepo(db: db)
        var workIds: [String] = []
        var created = 0
        var merged = 0
        var filledGap = 0
        var parts: [String] = []

        if !plan.groups.isEmpty {
            var workSids: [String] = []
            for g in plan.groups {
                for sid in g.sourceScreenshotIds where !workSids.contains(sid) { workSids.append(sid) }
            }
            let res = try applyMergedWorkGroups(db: db, groups: plan.groups, screenshotIds: workSids)
            workIds = res.workIds
            created = res.created
            merged = res.merged
            // 作品部分消息去掉前缀「已合并 N 张截图：」
            let prefix = "已合并 \(workSids.count) 张截图："
            parts.append(res.message.hasPrefix(prefix) ? String(res.message.dropFirst(prefix.count)) : res.message)
            filledGap = res.filledGapCount
        }

        var fanSummaries: [FanImportSummary] = []
        for fg in plan.fanGroups {
            let summary = try applyFanGroup(db: db, group: fg)
            fanSummaries.append(summary)
        }
        for fg in plan.fanGroups {
            for sid in fg.sourceScreenshotIds {
                try screenshotRepo.updateReview(id: sid, status: "confirmed", linkedWorkId: nil)
            }
        }
        if !fanSummaries.isEmpty {
            let desc = fanSummaries.map { s in
                var t = "\(s.label)（\(s.sourceCount) 张截图，置信度 \(ScreenshotCalibration.percentText(s.confidence))）"
                if s.addedGapCount > 0 { t += "补齐 \(s.addedGapCount) 项" }
                return t
            }.joined(separator: "、")
            parts.append(desc)
            filledGap += fanSummaries.reduce(0) { $0 + $1.addedGapCount }
        }

        let totalScreens = plan.mergedScreenshotIds.count
        var message = "已合并 \(totalScreens) 张截图："
        message += (parts.isEmpty ? "已保存" : parts.joined(separator: "；"))
        if filledGap > 0 && !message.contains("补齐") {
            message += "，补齐 \(filledGap) 项空缺"
        }
        return BatchImportResult(message: message, workIds: workIds, created: created,
                                 merged: merged, filledGapCount: filledGap)
    }

}
