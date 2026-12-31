import Foundation

enum ScreenshotImporter {
    struct ImportResult {
        let message: String
        let workId: String?
    }

    /// 把确认后的截图字段落库（作品 / 快照 / 评论 / 粉丝数）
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
        func topicList() -> [String] {
            guard let t = nonEmpty("topics") else { return [] }
            let parts = t.split(whereSeparator: { " #、,，\n".contains($0) })
            return parts.map(String.init).filter { !$0.isEmpty }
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
            let existing = try workRepo.fetchByDedupe(key)
            let id = existing?.id ?? ID.new()
            var work = existing ?? Work(
                id: id, platformWorkId: nil, title: title, dedupeKey: key,
                publishTime: publishTime, durationSec: duration, topics: topicList(),
                scene: nil, emotion: nil, openingStyle: nil, coverText: nil, scriptId: nil,
                source: "ocr", createdAt: Date(), updatedAt: Date(), deletedAt: nil
            )
            work.title = title
            work.publishTime = publishTime ?? work.publishTime
            work.durationSec = duration ?? work.durationSec
            let topics = topicList()
            if !topics.isEmpty { work.topics = topics }
            work.source = "ocr"
            work.updatedAt = Date()
            try workRepo.save(work)

            let snap = MetricSnapshot(
                id: ID.new(), workId: id, capturedAt: Date(),
                plays: intValue("plays"), likes: intValue("likes"), comments: intValue("comments"),
                shares: intValue("shares"), collects: intValue("collects"),
                followersGained: intValue("followers_gained"), followersLost: intValue("followers_lost"),
                completionRate: percentValue("completion_rate"), avgWatchSec: doubleValue("avg_watch_time"),
                source: "ocr", screenshotId: screenshot.id, fieldConfidence: 0.8, isCurrent: true
            )
            let hasMetric = snap.plays != nil || snap.likes != nil || snap.comments != nil ||
                snap.shares != nil || snap.collects != nil || snap.followersGained != nil ||
                snap.completionRate != nil
            if hasMetric {
                try snapRepo.insert(snap)
            }
            workId = id
            message = existing == nil ? "已新增作品并保存指标" : "已合并到已有作品并记录新快照"

        case "profile":
            if let followers = intValue("followers") {
                try StatsService(db: db).setAccountFollowers(followers)
                message = "已保存账号粉丝数：\(followers)"
            } else {
                message = "已保存账号主页识别结果（未识别到粉丝数）"
            }

        case "work_list":
            var created = 0
            for i in 1...60 {
                guard let title = nonEmpty("work_title_\(i)") else { continue }
                let publishTime = OCRService.parseDate(raw("work_publish_time_\(i)"))
                let key = Dedupe.workKey(title: title, publishTime: publishTime, duration: nil, platformId: nil)
                if let existing = try workRepo.fetchByDedupe(key) {
                    let plays = intValue("work_plays_\(i)")
                    let likes = intValue("work_likes_\(i)")
                    if plays != nil || likes != nil {
                        try? snapRepo.insert(MetricSnapshot(
                            id: ID.new(), workId: existing.id, capturedAt: Date(),
                            plays: plays, likes: likes, comments: nil, shares: nil, collects: nil,
                            followersGained: nil, followersLost: nil, completionRate: nil, avgWatchSec: nil,
                            source: "ocr", screenshotId: screenshot.id, fieldConfidence: 0.75, isCurrent: true
                        ))
                    }
                    continue
                }
                let id = ID.new()
                let work = Work(
                    id: id, platformWorkId: nil, title: title, dedupeKey: key,
                    publishTime: publishTime, durationSec: nil, topics: [],
                    scene: nil, emotion: nil, openingStyle: nil, coverText: nil, scriptId: nil,
                    source: "ocr", createdAt: Date(), updatedAt: Date(), deletedAt: nil
                )
                try workRepo.save(work)
                let plays = intValue("work_plays_\(i)")
                let likes = intValue("work_likes_\(i)")
                if plays != nil || likes != nil {
                    try? snapRepo.insert(MetricSnapshot(
                        id: ID.new(), workId: id, capturedAt: Date(),
                        plays: plays, likes: likes, comments: nil, shares: nil, collects: nil,
                        followersGained: nil, followersLost: nil, completionRate: nil, avgWatchSec: nil,
                        source: "ocr", screenshotId: screenshot.id, fieldConfidence: 0.75, isCurrent: true
                    ))
                }
                created += 1
            }
            message = created > 0 ? "已从作品列表识别并新增 \(created) 条作品" : "作品列表未识别到新的可用作品"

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

        default:
            message = "已保存该截图的识别结果（不生成作品数据）"
        }

        try screenshotRepo.updateReview(id: screenshot.id, status: "confirmed", linkedWorkId: workId)
        return ImportResult(message: message, workId: workId)
    }
}
