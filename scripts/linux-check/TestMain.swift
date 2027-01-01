import Foundation

@main
struct TestMain {
    static var pass = 0
    static var fail = 0

    static func check(_ cond: Bool, _ name: String, _ detail: String = "") {
        if cond { pass += 1; print("PASS  \(name) \(detail)") }
        else { fail += 1; print("FAIL  \(name) \(detail)") }
    }

    static func makeGrowthDB() throws -> SQLiteDatabase {
        let path = "/tmp/yinyu-linux-check-growth.sqlite"
        try? FileManager.default.removeItem(atPath: path)
        let db = try SQLiteDatabase(path: path)
        try Migrations.migrate(db)
        let workRepo = WorkRepo(db: db)
        let snapRepo = SnapshotRepo(db: db)
        let now = Date()
        let titles = ["姐姐今天只许想我", "睡前耳边哄哄你", "再黏我一分钟好不好", "下班后只想听你声音", "把耳朵借给我一下", "撒娇是蓄谋已久", "只听你一个人的话", "今天也要黏着你", "把晚安说给你听", "一个拥抱够不够"]

        func add(_ i: Int, scene: String, emotion: String, opening: String, hour: Int, duration: Int,
                 title: String, topics: [String], plays: Int, followRate: Double, engage: Double, daysAgo: Int) throws {
            var comps = Calendar.current.dateComponents([.year, .month, .day], from: now)
            comps.hour = hour
            comps.minute = 0
            comps.second = 0
            guard let day = Calendar.current.date(from: comps),
                  let publish = Calendar.current.date(byAdding: .day, value: -daysAgo, to: day) else { return }
            let wid = "gw\(i)"
            let w = Work(id: wid, platformWorkId: nil, title: title, dedupeKey: "gdk\(i)",
                         publishTime: publish, durationSec: duration, topics: topics.map { "#\($0)" },
                         scene: scene, emotion: emotion, openingStyle: opening, coverText: nil, scriptId: nil,
                         source: "manual", createdAt: publish, updatedAt: publish, deletedAt: nil)
            try workRepo.save(w)
            let likes = Int(Double(plays) * engage * 0.8)
            let comments = Int(Double(plays) * engage * 0.1)
            let shares = Int(Double(plays) * engage * 0.05)
            let collects = Int(Double(plays) * engage * 0.25)
            let gained = max(1, Int(Double(plays) * followRate))
            let snap = MetricSnapshot(id: "gs\(i)", workId: wid, capturedAt: now, plays: plays,
                                      likes: likes, comments: comments, shares: shares, collects: collects,
                                      followersGained: gained, followersLost: 1, completionRate: 0.35,
                                      avgWatchSec: 10, source: "manual", screenshotId: nil,
                                      fieldConfidence: 1.0, isCurrent: true)
            try snapRepo.insert(snap)
        }

        for i in 0..<10 {
            try add(i, scene: "粘人小狗", emotion: "撒娇", opening: "耳边低语", hour: 20, duration: 30,
                    title: titles[i], topics: ["撒娇", "声控男友"], plays: 60000 + i * 3000,
                    followRate: 0.010, engage: 0.062, daysAgo: 26 - i * 2)
        }
        for j in 0..<4 {
            try add(10 + j, scene: "年下弟弟", emotion: "温柔", opening: "对话开场", hour: 9, duration: 50,
                    title: "年下弟弟的早安问候\(j)", topics: ["年下弟弟", "早安"], plays: 10000 + j * 500,
                    followRate: 0.0005, engage: 0.03, daysAgo: 24 - j * 4)
        }
        for k in 0..<2 {
            try add(14 + k, scene: "氛围感独白", emotion: "治愈", opening: "场景描写", hour: 21, duration: 45,
                    title: "晚风替我说想你\(k)", topics: ["治愈", "氛围感配音"], plays: 68000 + k * 6000,
                    followRate: 0.012, engage: 0.06, daysAgo: 4 - k)
        }
        return db
    }


    static func makeComparisonDB() throws -> SQLiteDatabase {
        let path = "/tmp/yinyu-linux-check-compare.sqlite"
        try? FileManager.default.removeItem(atPath: path)
        let db = try SQLiteDatabase(path: path)
        try Migrations.migrate(db)
        let workRepo = WorkRepo(db: db)
        let snapRepo = SnapshotRepo(db: db)
        let now = Date()

        func add(_ id: String, title: String, scene: String, emotion: String, opening: String, hour: Int,
                 duration: Int, daysAgo: Int, topics: [String], plays: Int, likes: Int, comments: Int,
                 shares: Int, collects: Int, gained: Int, completion: Double, hoursAgo: Double? = nil) throws {
            let publish: Date?
            if let h = hoursAgo {
                publish = now.addingTimeInterval(-h * 3600)
            } else {
                var comps = Calendar.current.dateComponents([.year, .month, .day], from: now)
                comps.hour = hour
                comps.minute = 0
                comps.second = 0
                let day = Calendar.current.date(from: comps)
                publish = day.flatMap { Calendar.current.date(byAdding: .day, value: -daysAgo, to: $0) }
            }
            let w = Work(id: id, platformWorkId: nil, title: title, dedupeKey: "dk-\(id)",
                         publishTime: publish, durationSec: duration, topics: topics.map { "#\($0)" },
                         scene: scene, emotion: emotion, openingStyle: opening, coverText: nil, scriptId: nil,
                         source: "manual", createdAt: publish ?? now, updatedAt: publish ?? now, deletedAt: nil)
            try workRepo.save(w)
            let s = MetricSnapshot(id: "s-\(id)", workId: id, capturedAt: now, plays: plays, likes: likes,
                                   comments: comments, shares: shares, collects: collects,
                                   followersGained: gained, followersLost: 1, completionRate: completion,
                                   avgWatchSec: 10, source: "manual", screenshotId: nil,
                                   fieldConfidence: 1.0, isCurrent: true)
            try snapRepo.insert(s)
        }

        try add("cmp-high", title: "姐姐今天只许想我｜撒娇名场面", scene: "粘人小狗", emotion: "撒娇", opening: "耳边低语",
                hour: 20, duration: 28, daysAgo: 2, topics: ["撒娇", "声控男友", "粘人小狗", "晚安"],
                plays: 50000, likes: 6000, comments: 800, shares: 1500, collects: 3000, gained: 600, completion: 0.45)
        try add("cmp-low", title: "年下弟弟的早安问候", scene: "年下弟弟", emotion: "温柔", opening: "场景描写",
                hour: 9, duration: 55, daysAgo: 3, topics: ["年下弟弟", "早安"],
                plays: 800, likes: 12, comments: 1, shares: 1, collects: 4, gained: 1, completion: 0.12)
        for (i, p) in [12000, 14000, 15000, 16000].enumerated() {
            try add("cmp-mid-\(i)", title: "午后的耳机约会\(i)", scene: "声控男友", emotion: "心动", opening: "提问式",
                    hour: 21, duration: 40, daysAgo: 6 + i * 2, topics: ["声控男友", "耳机", "心动"],
                    plays: p, likes: p / 20, comments: p / 200, shares: p / 300, collects: p / 40,
                    gained: max(1, p / 150), completion: 0.30)
        }
        // 2 小时前刚发布的高播放作品：发布不足 24 小时，应被排除，不能当作高质量作品
        try add("cmp-fresh", title: "刚发布的新作品", scene: "粘人小狗", emotion: "撒娇", opening: "直给",
                hour: 10, duration: 25, daysAgo: 0, topics: ["撒娇", "新作"],
                plays: 999999, likes: 88888, comments: 7777, shares: 6666, collects: 5555, gained: 9999,
                completion: 0.6, hoursAgo: 2)
        return db
    }

    // MARK: - 截图解析 / 导入测试辅助

    static func blk(_ text: String, _ x: Double, _ y: Double, _ w: Double = 0.2, _ h: Double = 0.018) -> OCRBlock {
        OCRBlock(text: text, x: x, y: y, w: w, h: h)
    }

    static func pv(_ r: ScreenshotParseResult, _ key: String) -> String? {
        r.fields.first(where: { $0.key == key })?.value
    }

    static func pnum(_ r: ScreenshotParseResult, _ key: String) -> Double? {
        pv(r, key).flatMap { ScreenshotParser.parseNumber($0) }
    }

    static func fieldMap(_ r: ScreenshotParseResult) -> [String: String] {
        var m: [String: String] = [:]
        for f in r.fields {
            if let v = f.value, !v.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                m[f.key] = v
            }
        }
        return m
    }

    static func confMap(_ r: ScreenshotParseResult) -> [String: Double] {
        var m: [String: Double] = [:]
        for f in r.fields { m[f.key] = f.confidence }
        return m
    }

    static func sf(_ key: String, _ value: String, _ conf: Double, _ amb: Int = 0) -> ScreenshotField {
        ScreenshotField(id: ID.new(), screenshotId: "s", fieldKey: key, rawValue: value, parsedValue: value,
                        normalizedNum: ScreenshotParser.parseNumber(value), confidence: conf, ambiguity: amb,
                        issueNote: nil, confirmedValue: nil, isConfirmed: false, bboxJson: nil)
    }

    static func screenshotRow(_ db: SQLiteDatabase, type: String, result: ScreenshotParseResult) throws -> ScreenshotRecord {
        let record = ScreenshotRecord(id: ID.new(), fileName: "t.jpg", localPath: "Screenshots/t.jpg", fileSha256: ID.new(),
                                      screenType: type, importedAt: Date(), ocrStatus: "success", ocrText: nil,
                                      parsedJson: nil, parserEngine: "vision+local", parserVer: "1.1.0",
                                      linkedWorkId: nil, reviewStatus: "draft")
        let repo = ScreenshotRepo(db: db)
        try repo.insert(record)
        var fields: [ScreenshotField] = []
        for pf in result.fields {
            fields.append(ScreenshotField(id: ID.new(), screenshotId: record.id, fieldKey: pf.key,
                                          rawValue: pf.raw ?? pf.value, parsedValue: pf.value ?? "",
                                          normalizedNum: ScreenshotParser.parseNumber(pf.value),
                                          confidence: pf.confidence, ambiguity: pf.ambiguity, issueNote: pf.note,
                                          confirmedValue: nil, isConfirmed: false, bboxJson: nil))
        }
        try repo.replaceFields(screenshotId: record.id, fields: fields)
        return record
    }

    static func main() async {
        do {
            let path = "/tmp/yinyu-linux-check.sqlite"
            try? FileManager.default.removeItem(atPath: path)
            let db = try SQLiteDatabase(path: path)
            try Migrations.migrate(db)
            let tables = try db.query("SELECT name FROM sqlite_master WHERE type='table'")
            check(tables.count >= 22, "迁移建表", "tables=\(tables.count)")
            check(db.userVersion == 4, "迁移版本", "version=\(db.userVersion)")

            let workRepo = WorkRepo(db: db)
            let snapRepo = SnapshotRepo(db: db)
            let base = Date(timeIntervalSince1970: 1_700_000_000)
            var workIds: [String] = []
            let playsList = [8000, 12000, 15000, 22000, 26000, 30000, 42000, 55000, 61000, 80000, 95000, 120000]
            for (i, p) in playsList.enumerated() {
                let w = Work(id: "w\(i)", platformWorkId: nil, title: "作品\(i)", dedupeKey: "dk\(i)",
                             publishTime: base.addingTimeInterval(Double(i) * 86400 + 19 * 3600),
                             durationSec: 25, topics: ["#晚安", "#声控"], scene: "声控男友", emotion: "温柔",
                             openingStyle: "耳边低语", coverText: nil, scriptId: nil, source: "manual",
                             createdAt: base, updatedAt: base, deletedAt: nil)
                try workRepo.save(w)
                workIds.append(w.id)
                let s = MetricSnapshot(id: "s\(i)", workId: w.id, capturedAt: base, plays: p,
                                       likes: p / 20, comments: p / 200, shares: p / 400, collects: p / 100,
                                       followersGained: p / 150, followersLost: 1, completionRate: 0.32,
                                       avgWatchSec: 8.0, source: "manual", screenshotId: nil, fieldConfidence: 1.0, isCurrent: true)
                try snapRepo.insert(s)
            }
            let fetched = try workRepo.fetchAll()
            check(fetched.count == 12, "作品写入/读取", "count=\(fetched.count)")

            let stats = StatsService(db: db)
            let avg = stats.averages(try stats.worksWithSnapshots(periodDays: nil))
            check(avg.sampleSize == 12, "账号基准样本数", "n=\(avg.sampleSize)")
            check((avg.plays ?? 0) > 0, "账号基准播放中位数", "plays=\(avg.plays ?? -1)")

            let key1 = Dedupe.workKey(title: " 晚安 ", publishTime: base, duration: 20, platformId: nil)
            let key2 = Dedupe.workKey(title: "晚安", publishTime: base.addingTimeInterval(60), duration: 20, platformId: nil)
            let key3 = Dedupe.workKey(title: "晚安", publishTime: base, duration: 21, platformId: nil)
            check(key1 == key2, "指纹：标题空白/同15分钟窗口一致")
            check(key1 != key3, "指纹：时长变化可区分")
            check(Dedupe.workKey(title: "x", publishTime: nil, duration: nil, platformId: "P123") == "pid:P123", "指纹：平台ID优先")

            let ks = KnowledgeService(db: db)
            let rebuilt = try ks.rebuild()
            check(rebuilt > 0, "知识库重建", "items=\(rebuilt)")
            let active = try KnowledgeService(db: db).allKnowledge().filter { $0.status == "active" }
            check(!active.isEmpty, "存在已验证经验条目", "active=\(active.count)")
            let relevant = try ks.relevantKnowledge(scene: "声控男友", emotion: "温柔", topics: ["晚安"])
            check(!relevant.isEmpty, "创作记忆检索", "hits=\(relevant.count)")
            if let first = active.first {
                print("INFO  示例经验: \(first.statement) n=\(first.sampleSize) conf=\(first.confidence)")
            }

            let ps = PredictionService(db: db)
            let draft = PredictionDraft(title: "新作品", topics: ["#晚安"], publishTime: base, durationSec: 25, scene: "声控男友", emotion: "温柔", scriptId: nil)
            let pred = try await ps.predict(draft: draft)
            check(pred.playsLow != nil && pred.playsHigh != nil, "预测区间生成", "plays=[\(pred.playsLow ?? -1), \(pred.playsHigh ?? -1)] n=\(pred.sampleSize) level=\(pred.confidenceLevel) conf=\(pred.confidence)")
            check((pred.playsLow ?? 0) <= (pred.playsHigh ?? -1), "预测区间下界<=上界")
            check(pred.sampleSize == 12, "预测样本量", "n=\(pred.sampleSize)")

            let actualSnap = MetricSnapshot(id: "sa", workId: "wNew", capturedAt: Date(), plays: 30000,
                                            likes: 1500, comments: 150, shares: 75, collects: 300,
                                            followersGained: 200, followersLost: 1, completionRate: 0.3,
                                            avgWatchSec: 8.0, source: "manual", screenshotId: nil, fieldConfidence: 1.0, isCurrent: true)
            let act = try ps.settle(predictionId: pred.id, workId: "wNew", snapshot: actualSnap)
            check(act.hitInRangeJson.contains("plays"), "预测回填记录", "hit=\(act.hitInRangeJson)")
            let track = try ps.trackRecord()
            check(track.settledCount == 1, "预测战绩统计", "settled=\(track.settledCount) hitRate=\(track.hitRate ?? -1) avgErr=\(track.avgPctError ?? -1) version=\(track.modelVersion)")
            check(!track.byLevel.isEmpty, "分级战绩", "levels=\(track.byLevel.count)")

            // MARK: 文案综合预测（v1.4）
            let highCopy = "姐姐，今天有没有想我呀？睡前把耳朵借给我好不好，我压低声音，只哄你一个人。听完记得在评论区告诉我，你最喜欢哪一句。如果喜欢，记得点个关注，下次更新不迷路。明天继续陪你，晚安。"
            let highDraft = PredictionDraft(title: "睡前只哄你一个人", topics: ["#撒娇", "#晚安"], publishTime: base, durationSec: 30, scene: "声控男友", emotion: "温柔", scriptId: nil, copyText: highCopy)
            let highPred = try await ps.predict(draft: highDraft)
            let highBasis = AnalysisService.parseDict(highPred.basisJson)
            let highCopyBasis = highBasis["copy"] as? [String: Any]
            let highScore = (highCopyBasis?["score"] as? NSNumber)?.intValue ?? -1
            let highFactor = (highCopyBasis?["factor"] as? NSNumber)?.doubleValue ?? -1
            check(highScore >= 70, "文案综合评估高分", "score=\(highScore) factor=\(highFactor)")
            check(highFactor > 1.0 && highFactor <= 1.12, "文案高分上调系数", "factor=\(highFactor)")
            check((highBasis["criteria"] as? String)?.contains("文案综合匹配") == true, "文案综合匹配样本", "criteria=\(highBasis["criteria"] ?? "nil") n=\(highPred.sampleSize)")
            check(highPred.sampleSize >= 3, "文案匹配样本量>=3", "n=\(highPred.sampleSize)")
            let highHits = (highCopyBasis?["hits"] as? [String]) ?? []
            check(highHits.count >= 5, "文案命中项可追溯", "hits=\(highHits.count)")

            let lowCopy = "今天天气不错，我随便说两句，也没什么特别的意思，就这样吧。"
            let lowDraft = PredictionDraft(title: "随便说说", topics: [], publishTime: base, durationSec: 45, scene: "声控男友", emotion: "温柔", scriptId: nil, copyText: lowCopy)
            let lowPred = try await ps.predict(draft: lowDraft)
            let lowBasis = AnalysisService.parseDict(lowPred.basisJson)
            let lowCopyBasis = lowBasis["copy"] as? [String: Any]
            let lowScore = (lowCopyBasis?["score"] as? NSNumber)?.intValue ?? -1
            let lowFactor = (lowCopyBasis?["factor"] as? NSNumber)?.doubleValue ?? -1
            check(lowScore < highScore, "文案综合评估区分优劣", "low=\(lowScore) high=\(highScore)")
            check(lowFactor < highFactor, "文案低分下调系数", "lowFactor=\(lowFactor) highFactor=\(highFactor)")

            let tinyDraft = PredictionDraft(title: "短", topics: [], publishTime: base, durationSec: 30, scene: "声控男友", emotion: "温柔", scriptId: nil, copyText: "想你")
            let tinyPred = try await ps.predict(draft: tinyDraft)
            let tinyBasis = AnalysisService.parseDict(tinyPred.basisJson)
            let tinyCopyBasis = tinyBasis["copy"] as? [String: Any]
            let tinyFactor = (tinyCopyBasis?["factor"] as? NSNumber)?.doubleValue ?? -1
            let tinyApplied = (tinyCopyBasis?["applied"] as? Bool) ?? true
            check(tinyFactor == 1.0 && !tinyApplied, "文案过短不调整区间", "factor=\(tinyFactor) applied=\(tinyApplied)")

            // MARK: 手动回填（预测记录直接填写实际数据，可修改）
            let manual = try ps.settleManual(predictionId: highPred.id, metrics: PredictionMetrics(plays: 41000, likes: 3200, comments: 260, shares: 180, followersGained: 410))
            let manualDict = AnalysisService.parseDict(manual.actualJson)
            check((manualDict["plays"] as? NSNumber)?.intValue == 41000, "手动回填实际播放", "actual=\(manual.actualJson)")
            check((manualDict["likes"] as? NSNumber)?.intValue == 3200, "手动回填实际点赞")
            let highTrack = try ps.trackRecord()
            check(highTrack.settledCount >= 2, "手动回填计入战绩", "settled=\(highTrack.settledCount)")
            let revised = try ps.settleManual(predictionId: highPred.id, metrics: PredictionMetrics(plays: 900000))
            check(revised.biasDirection == "over", "修改回填更新偏差", "bias=\(revised.biasDirection)")
            let actualRows = try PredictionRepo(db: db).fetchAllActuals().filter { $0.predictionId == highPred.id }
            check(actualRows.count == 1, "修改回填不产生重复记录", "rows=\(actualRows.count)")
            let settledStatus = try ps.allPredictions().first(where: { $0.id == highPred.id })?.status ?? ""
            check(settledStatus == "settled", "回填后预测状态=settled", "status=\(settledStatus)")
            var negativeRejected = false
            do {
                _ = try ps.settleManual(predictionId: highPred.id, metrics: PredictionMetrics(plays: -1))
            } catch { negativeRejected = true }
            check(negativeRejected, "回填拒绝负数")
            check(PredictionService.parseCountInput("9,200") == 9200, "回填输入解析：千分位")
            check(PredictionService.parseCountInput("1.2万") == 12000, "回填输入解析：万")
            check(PredictionService.parseCountInput("3千") == 3000, "回填输入解析：千")
            check(PredictionService.parseCountInput("abc") == nil, "回填输入解析：非法输入")

            // MARK: 增长引擎（独立样本库）
            let gdb = try makeGrowthDB()
            let gs = GrowthService(db: gdb)
            let ga = try gs.analyze(periodDays: 30)
            check(ga.sampleSize == 16, "增长分析样本量", "n=\(ga.sampleSize)")
            check(ga.funnel.stages.count == 4, "漏斗四阶段", "stages=\(ga.funnel.stages.count)")
            if let follow = ga.funnel.stages.first(where: { $0.key == "follow" }) {
                check((follow.rate ?? 0) > 0.005, "涨粉率计算", String(format: "rate=%.4f", follow.rate ?? -1) + " status=\(follow.status)")
            } else {
                check(false, "涨粉率计算", "缺少 follow 阶段")
            }
            check(ga.funnel.bottleneckKey == nil && ga.funnel.bottleneckTitle == "转化链路健康", "漏斗瓶颈判断", "bottleneck=\(ga.funnel.bottleneckTitle)")

            if let opp = ga.followGenes.factors.first(where: { $0.dimension == "场景" && $0.value == "氛围感独白" }) {
                check(opp.lift > 1.15 && opp.sampleSize == 2, "爆款基因：高潜场景涨粉率 lift", String(format: "lift=%.2f n=%d", opp.lift, opp.sampleSize))
            } else {
                check(false, "爆款基因：高潜场景涨粉率 lift", "未找到氛围感独白因子")
            }
            if let low = ga.followGenes.factors.first(where: { $0.dimension == "场景" && $0.value == "年下弟弟" }) {
                check(low.lift < 0.2, "爆款基因：低效场景 lift", String(format: "lift=%.2f n=%d", low.lift, low.sampleSize))
            } else {
                check(false, "爆款基因：低效场景 lift", "未找到年下弟弟因子")
            }
            let eveningGene = ga.playGenes.factors.first(where: { $0.dimension == "发布时段" && $0.value == "晚间 17-23" })
            let morningGene = ga.playGenes.factors.first(where: { $0.dimension == "发布时段" && $0.value == "早间 5-11" })
            check((eveningGene?.lift ?? 0) > 1.0 && eveningGene?.sampleSize == 12 && (morningGene?.lift ?? 9) < 0.4,
                  "爆款基因：晚间 vs 早间时段", String(format: "evening=%.2f morning=%.2f", eveningGene?.lift ?? -1, morningGene?.lift ?? -1))

            check(ga.heatmap.cells.count == 28, "热力图 7x4 网格", "cells=\(ga.heatmap.cells.count)")
            let bestSlotText = ga.heatmap.bestSlots.first.map {
                GrowthService.weekdayName($0.weekday) + " " + $0.bucket.rawValue + " n=\($0.count)"
            } ?? "nil"
            check(ga.heatmap.bestSlots.first?.bucket == .evening, "最佳发布时段", "best=\(bestSlotText)")
            check(!ga.heatmap.statements.isEmpty, "热力图结论文本", "lines=\(ga.heatmap.statements.count)")

            check(ga.matrix.cells.count == 3, "选题矩阵分组", "cells=\(ga.matrix.cells.count)")
            let firstCell = ga.matrix.cells.first
            let firstCellText = firstCell?.scene ?? "nil"
            check(firstCell?.scene == "氛围感独白" && firstCell?.tag == "高潜机会",
                  "高潜机会识别", "first=\(firstCellText) tag=\(firstCell?.tag ?? "nil") idx=\(firstCell?.performanceIndex ?? -1)")
            check(!ga.matrix.topics.isEmpty, "话题机会统计", "topics=\(ga.matrix.topics.count)")

            check(ga.plan.actions.count == 7, "本地 7 天行动", "actions=\(ga.plan.actions.count)")
            check(ga.plan.ideas.count >= 3, "本地选题想法", "ideas=\(ga.plan.ideas.count)")
            check(ga.plan.schedule.count == 3, "本地排期", "schedule=\(ga.plan.schedule.count)")
            check(!ga.plan.risks.isEmpty && !ga.plan.diagnosis.isEmpty, "本地方案风险与诊断")
            check(ga.comparison != nil, "周期对比生成", "period=\(ga.comparison?.periodDays ?? -1) current=\(ga.comparison?.current.workCount ?? -1) prev=\(ga.comparison?.previous.workCount ?? -1)")

            // 涨粉目标与进度
            try StatsService(db: gdb).setAccountFollowers(1000)
            try gs.saveGoal(GrowthGoal(targetFollowersGain: 500, deadline: Date().addingTimeInterval(30 * 86400), baseFollowers: 1000, createdAt: Date()))
            try StatsService(db: gdb).setAccountFollowers(1250)
            let gp = try gs.goalProgress()
            check(abs((gp?.progress ?? 0) - 0.5) < 0.001, "目标进度计算", String(format: "progress=%.3f", gp?.progress ?? -1))
            check((gp?.requiredDaily ?? 0) > 0, "目标日均需求", String(format: "req=%.1f actual=%.1f daysLeft=%d", gp?.requiredDaily ?? -1, gp?.actualDaily ?? -1, gp?.daysLeft ?? -1))
            check(gp?.actualDaily != nil, "近 28 天日均涨粉估算", String(format: "actual=%.2f", gp?.actualDaily ?? -1))
            try gs.saveGoal(nil)
            check(try gs.loadGoal() == nil, "清除涨粉目标")

            // 未配置 AI 时不应生成报告
            do {
                _ = try await gs.generateAIReport(analysis: ga, periodDays: 30, ai: AIService(db: gdb, settings: .default))
                check(false, "未配置AI不生成增长报告", "不应成功")
            } catch {
                check(true, "未配置AI不生成增长报告", "\(error.localizedDescription)")
            }
            check(try gs.latestReport() == nil, "未配置AI时无报告落库")

            // 报告持久化与 JSON 往返
            let report = GrowthReport(id: "gr-test", createdAt: Date(), periodDays: 30,
                                      localJson: JSONCoding.encode(ga.plan), aiJson: "{}",
                                      confidence: ga.confidence, sampleSize: ga.sampleSize,
                                      modelVersion: "test-model", aiUsed: true)
            try GrowthRepo(db: gdb).save(report)
            check(try gs.latestReport()?.id == "gr-test", "增长报告读写")
            check(JSONCoding.decode(LocalGrowthPlan.self, from: report.localJson)?.actions.count == 7, "增长方案 JSON 往返")


            // MARK: 五类真实截图解析与导入
            let shotPath = "/tmp/yinyu-linux-check-shot.sqlite"
            try? FileManager.default.removeItem(atPath: shotPath)
            let sdb = try SQLiteDatabase(path: shotPath)
            try Migrations.migrate(sdb)

            // 1) 单作品数据详情（播放量/点赞量/评论量/分享量/收藏量/弹幕量/完播率/2s跳出率）
            let workDetailBlocks: [OCRBlock] = [
                blk("10:03", 0.08, 0.975, 0.1), blk("72", 0.9, 0.975, 0.04),
                blk("作品数据详情", 0.36, 0.93, 0.28),
                blk("别跑姐姐#声控男友#氛围感配音#极品青受...", 0.2, 0.875, 0.76),
                blk("2026-12-30 21:19 发布", 0.2, 0.852, 0.32), blk("部分数据次日更新", 0.55, 0.852, 0.25),
                blk("作品共获得265流量激励", 0.06, 0.82, 0.6),
                blk("切换作品", 0.05, 0.785, 0.15),
                blk("总览", 0.12, 0.75, 0.08), blk("流量分析", 0.45, 0.75, 0.15), blk("观众分析", 0.75, 0.75, 0.15),
                blk("作品状态正常", 0.08, 0.70, 0.25),
                blk("流量", 0.07, 0.655, 0.06), blk("播放量较往期 +1048.81%", 0.5, 0.655, 0.4),
                blk("播放量", 0.08, 0.625, 0.1), blk("点赞量", 0.40, 0.625, 0.1), blk("评论量", 0.72, 0.625, 0.1),
                blk("1.2万", 0.08, 0.60, 0.1), blk("304", 0.40, 0.60, 0.06), blk("60", 0.72, 0.60, 0.05),
                blk("分享量", 0.08, 0.57, 0.1), blk("收藏量", 0.40, 0.57, 0.1), blk("弹幕量", 0.72, 0.57, 0.1),
                blk("183", 0.08, 0.545, 0.06), blk("52", 0.40, 0.545, 0.05), blk("0", 0.72, 0.545, 0.03),
                blk("完播率", 0.08, 0.515, 0.1), blk("2s跳出率", 0.40, 0.515, 0.12),
                blk("9.12%", 0.08, 0.49, 0.08), blk("41.31%", 0.40, 0.49, 0.1),
                blk("新增", 0.08, 0.45, 0.06), blk("累计", 0.18, 0.45, 0.06), blk("每小时", 0.28, 0.45, 0.08), blk("每天", 0.40, 0.45, 0.06),
                blk("2027-01-01 10:00:00", 0.5, 0.41, 0.35),
                blk("播放量", 0.55, 0.39, 0.08), blk("0", 0.75, 0.39, 0.03),
                blk("12-30 21:00", 0.1, 0.1, 0.15)
            ]
            let wd = ScreenshotParser.parse(blocks: workDetailBlocks)
            check(wd.screenType == "work_detail", "截图解析：单作品类型", "type=\(wd.screenType) fields=\(wd.fields.count)")
            check(pv(wd, "title") == "别跑姐姐#声控男友#氛围感配音#极品青受", "截图解析：单作品标题", "title=\(pv(wd, "title") ?? "nil")")
            check(pv(wd, "publish_time") == "2026-12-30 21:19", "截图解析：单作品发布时间", "publish=\(pv(wd, "publish_time") ?? "nil")")
            check(pnum(wd, "plays") == 12000, "截图解析：播放量", "plays=\(pnum(wd, "plays") ?? -1)")
            check(pnum(wd, "likes") == 304 && pnum(wd, "comments") == 60, "截图解析：点赞/评论", "likes=\(pnum(wd, "likes") ?? -1) comments=\(pnum(wd, "comments") ?? -1)")
            check(pnum(wd, "shares") == 183 && pnum(wd, "collects") == 52 && pnum(wd, "danmaku") == 0, "截图解析：分享/收藏/弹幕", "shares=\(pnum(wd, "shares") ?? -1) collects=\(pnum(wd, "collects") ?? -1) danmaku=\(pnum(wd, "danmaku") ?? -1)")
            check(abs((pnum(wd, "completion_rate") ?? 0) - 0.0912) < 0.0001 && abs((pnum(wd, "bounce_rate_2s") ?? 0) - 0.4131) < 0.0001, "截图解析：完播率/2s跳出率", "comp=\(pnum(wd, "completion_rate") ?? -1) bounce=\(pnum(wd, "bounce_rate_2s") ?? -1)")
            check(pnum(wd, "traffic_incentive") == 265 && pv(wd, "play_change") == "+1048.81%", "截图解析：流量激励/较往期", "traffic=\(pnum(wd, "traffic_incentive") ?? -1) change=\(pv(wd, "play_change") ?? "nil")")

            // 2) 作品分析列表（前三个作品）
            let workListBlocks: [OCRBlock] = [
                blk("10:07", 0.08, 0.975, 0.1), blk("72", 0.9, 0.975, 0.04),
                blk("数据中心", 0.38, 0.93, 0.2),
                blk("总览", 0.12, 0.905, 0.08), blk("作品分析", 0.35, 0.905, 0.14), blk("粉丝分析", 0.58, 0.905, 0.14), blk("收入分析", 0.8, 0.905, 0.14),
                blk("投稿", 0.07, 0.875, 0.06), blk("直播", 0.2, 0.875, 0.06), blk("全部作品", 0.52, 0.875, 0.14), blk("近90天", 0.8, 0.875, 0.12),
                blk("新年第一吻#声控男友#配音#声优小剧场#戴上耳机#极品青受音", 0.28, 0.84, 0.68),
                blk("00:23", 0.15, 0.80, 0.08),
                blk("2027-01-01 00:34 发布", 0.28, 0.795, 0.34),
                blk("播放", 0.15, 0.77, 0.06), blk("点赞", 0.38, 0.77, 0.06), blk("评论", 0.6, 0.77, 0.06), blk("分享", 0.8, 0.77, 0.06),
                blk("483", 0.15, 0.745, 0.06), blk("15", 0.38, 0.745, 0.04), blk("2", 0.6, 0.745, 0.03), blk("2", 0.8, 0.745, 0.03),
                blk("作品共获得28流量激励", 0.1, 0.72, 0.5),
                blk("别跑姐姐#声控男友#氛围感配音#极品青受音#戴上耳机#声优小剧场", 0.28, 0.665, 0.68),
                blk("00:31", 0.15, 0.62, 0.08),
                blk("2026-12-30 21:19 发布", 0.28, 0.615, 0.34),
                blk("播放", 0.15, 0.59, 0.06), blk("点赞", 0.38, 0.59, 0.06), blk("评论", 0.6, 0.59, 0.06), blk("分享", 0.8, 0.59, 0.06),
                blk("1.3万", 0.15, 0.565, 0.08), blk("304", 0.38, 0.565, 0.06), blk("60", 0.6, 0.565, 0.05), blk("183", 0.8, 0.565, 0.06),
                blk("作品诊断｜播放量较往期上升 1048.9%", 0.1, 0.54, 0.8),
                blk("我也去#声控男友 #声控小剧场 #声控配音 #戴上耳机", 0.28, 0.48, 0.68),
                blk("00:33", 0.15, 0.435, 0.08),
                blk("2026-12-28 21:47 发布", 0.28, 0.43, 0.34),
                blk("播放", 0.15, 0.405, 0.06), blk("点赞", 0.38, 0.405, 0.06), blk("评论", 0.6, 0.405, 0.06), blk("分享", 0.8, 0.405, 0.06),
                blk("1373", 0.15, 0.38, 0.08), blk("37", 0.38, 0.38, 0.05), blk("4", 0.6, 0.38, 0.03), blk("3", 0.8, 0.38, 0.03),
                blk("作品诊断｜播放量较往期下降 15.2%", 0.1, 0.355, 0.8)
            ]
            let wl = ScreenshotParser.parse(blocks: workListBlocks)
            check(wl.screenType == "work_list", "截图解析：作品分析类型", "type=\(wl.screenType)")
            check(pv(wl, "work_title_1") == "新年第一吻#声控男友#配音#声优小剧场#戴上耳机#极品青受音", "截图解析：作品1标题", "t1=\(pv(wl, "work_title_1") ?? "nil")")
            check(pv(wl, "work_publish_time_1") == "2027-01-01 00:34", "截图解析：作品1发布时间", "p1=\(pv(wl, "work_publish_time_1") ?? "nil")")
            check(pnum(wl, "work_duration_1") == 23 && pnum(wl, "work_duration_2") == 31 && pnum(wl, "work_duration_3") == 33, "截图解析：作品时长", "d=\(pnum(wl, "work_duration_1") ?? -1)/\(pnum(wl, "work_duration_2") ?? -1)/\(pnum(wl, "work_duration_3") ?? -1)")
            check(pnum(wl, "work_plays_1") == 483 && pnum(wl, "work_likes_1") == 15 && pnum(wl, "work_comments_1") == 2 && pnum(wl, "work_shares_1") == 2, "截图解析：作品1指标", "p=\(pnum(wl, "work_plays_1") ?? -1) l=\(pnum(wl, "work_likes_1") ?? -1) c=\(pnum(wl, "work_comments_1") ?? -1) s=\(pnum(wl, "work_shares_1") ?? -1)")
            check(pnum(wl, "work_plays_2") == 13000 && pnum(wl, "work_likes_2") == 304 && pnum(wl, "work_comments_2") == 60 && pnum(wl, "work_shares_2") == 183, "截图解析：作品2指标", "p=\(pnum(wl, "work_plays_2") ?? -1) l=\(pnum(wl, "work_likes_2") ?? -1)")
            check(pnum(wl, "work_plays_3") == 1373 && pnum(wl, "work_likes_3") == 37 && pnum(wl, "work_shares_3") == 3, "截图解析：作品3指标", "p=\(pnum(wl, "work_plays_3") ?? -1) l=\(pnum(wl, "work_likes_3") ?? -1)")
            check((pv(wl, "work_title_3") ?? "").contains("我也去#声控男友") && pnum(wl, "work_traffic_1") == 28, "截图解析：作品3标题/流量激励", "t3=\(pv(wl, "work_title_3") ?? "nil") tr=\(pnum(wl, "work_traffic_1") ?? -1)")

            // 3) 粉丝分析（基础数据 + 关注来源）
            let fanDataBase: [OCRBlock] = [
                blk("10:07", 0.08, 0.975, 0.1), blk("数据中心", 0.38, 0.93, 0.2),
                blk("总览", 0.12, 0.905, 0.08), blk("作品分析", 0.35, 0.905, 0.14), blk("粉丝分析", 0.58, 0.905, 0.14), blk("收入分析", 0.8, 0.905, 0.14),
                blk("粉丝分析", 0.08, 0.88, 0.14), blk("粉丝画像", 0.38, 0.88, 0.14), blk("粉丝兴趣", 0.65, 0.88, 0.14),
                blk("基础数据", 0.06, 0.84, 0.14), blk("每天17-19点更新", 0.68, 0.84, 0.26),
                blk("粉丝指数", 0.08, 0.81, 0.12), blk("30日互动粉丝", 0.38, 0.81, 0.18), blk("30日净增粉丝", 0.70, 0.81, 0.18),
                blk("1.2万", 0.08, 0.785, 0.1), blk("267", 0.38, 0.785, 0.08), blk("6", 0.70, 0.785, 0.04),
                blk("近7日0.03%", 0.08, 0.762, 0.16), blk("近7日-0.74%", 0.38, 0.762, 0.18), blk("7日净增4", 0.70, 0.762, 0.14),
                blk("30日取关粉丝", 0.08, 0.73, 0.18), blk("30日回访粉丝", 0.38, 0.73, 0.18),
                blk("191", 0.08, 0.705, 0.08), blk("169", 0.38, 0.705, 0.08),
                blk("7日取关49", 0.08, 0.682, 0.14), blk("7日回访51", 0.38, 0.682, 0.14),
                blk("关注来源", 0.06, 0.38, 0.12), blk("近7日", 0.06, 0.36, 0.08),
                blk("你的粉丝关注来源通过视频推荐的方式增长显著，通过视频详情页的方式下降明显。", 0.08, 0.33, 0.84),
                blk("渠道来源", 0.06, 0.30, 0.12), blk("来源占比", 0.35, 0.30, 0.12), blk("对比7日", 0.80, 0.30, 0.12),
                blk("视频推荐", 0.06, 0.27, 0.16), blk("76.7%", 0.45, 0.27, 0.1), blk("+228.6%", 0.82, 0.27, 0.12)
            ]
            let fd = ScreenshotParser.parse(blocks: fanDataBase)
            check(fd.screenType == "fan_data", "截图解析：粉丝分析类型", "type=\(fd.screenType)")
            check(pnum(fd, "fan_index") == 12000, "截图解析：粉丝指数（卡片值）", "fanIndex=\(pv(fd, "fan_index") ?? "nil")")
            check(pnum(fd, "fan_active_30d") == 267 && abs((pnum(fd, "fan_active_change_7d") ?? 0) + 0.0074) < 0.0001, "截图解析：30日互动粉丝", "active=\(pv(fd, "fan_active_30d") ?? "nil") chg=\(pv(fd, "fan_active_change_7d") ?? "nil")")
            check(pnum(fd, "fan_net_gain_30d") == 6 && pnum(fd, "fan_net_gain_7d") == 4, "截图解析：净增粉丝", "30=\(pv(fd, "fan_net_gain_30d") ?? "nil") 7=\(pv(fd, "fan_net_gain_7d") ?? "nil")")
            check(pnum(fd, "fan_unfollow_30d") == 191 && pnum(fd, "fan_unfollow_7d") == 49, "截图解析：取关粉丝", "30=\(pv(fd, "fan_unfollow_30d") ?? "nil") 7=\(pv(fd, "fan_unfollow_7d") ?? "nil")")
            check(pnum(fd, "fan_revisit_30d") == 169 && pnum(fd, "fan_revisit_7d") == 51, "截图解析：回访粉丝", "30=\(pv(fd, "fan_revisit_30d") ?? "nil") 7=\(pv(fd, "fan_revisit_7d") ?? "nil")")
            check(abs((pnum(fd, "fan_index_change_7d") ?? 9) - 0.0003) < 0.00001, "截图解析：粉丝指数近7日变化", "chg=\(pv(fd, "fan_index_change_7d") ?? "nil")")
            check(pv(fd, "fan_source_top") == "视频推荐" && abs((pnum(fd, "fan_source_top_share") ?? 0) - 0.767) < 0.0001 && pv(fd, "fan_source_top_change") == "+228.6%", "截图解析：关注来源", "top=\(pv(fd, "fan_source_top") ?? "nil") share=\(pv(fd, "fan_source_top_share") ?? "nil") chg=\(pv(fd, "fan_source_top_change") ?? "nil")")
            check((pv(fd, "fan_source_summary") ?? "").contains("视频详情页"), "截图解析：关注来源结论", "summary=\(pv(fd, "fan_source_summary") ?? "nil")")
            // 带折线 tooltip 的精确粉丝数
            let fanDataTip = fanDataBase + [blk("12-31", 0.55, 0.52, 0.1), blk("粉丝指数", 0.55, 0.495, 0.12), blk("11751", 0.78, 0.495, 0.1)]
            let fdt = ScreenshotParser.parse(blocks: fanDataTip)
            check(pnum(fdt, "fan_index") == 11751, "截图解析：tooltip 精确粉丝数优先", "fanIndex=\(pv(fdt, "fan_index") ?? "nil")")

            // 4) 粉丝画像（性别/年龄/城市；柱状图刻度不可当占比）
            let portraitBlocks: [OCRBlock] = [
                blk("10:07", 0.08, 0.975, 0.1), blk("数据中心", 0.38, 0.93, 0.2),
                blk("总览", 0.12, 0.905, 0.08), blk("作品分析", 0.35, 0.905, 0.14), blk("粉丝分析", 0.58, 0.905, 0.14), blk("收入分析", 0.8, 0.905, 0.14),
                blk("粉丝分析", 0.08, 0.88, 0.14), blk("粉丝画像", 0.38, 0.88, 0.14), blk("粉丝兴趣", 0.65, 0.88, 0.14),
                blk("核心结论", 0.06, 0.86, 0.12), blk("近期<23粉丝群体占比较大", 0.06, 0.83, 0.7),
                blk("性别", 0.06, 0.78, 0.08), blk("每日17点更新", 0.78, 0.78, 0.16), blk("女性粉丝比例高", 0.06, 0.755, 0.22),
                blk("男 27%", 0.06, 0.72, 0.1), blk("女 73%", 0.28, 0.72, 0.1),
                blk("年龄", 0.06, 0.67, 0.08), blk("每日17点更新", 0.78, 0.67, 0.16), blk("<23粉丝人数最多", 0.06, 0.645, 0.24),
                blk("60%", 0.05, 0.58, 0.07), blk("30%", 0.05, 0.55, 0.07), blk("0%", 0.05, 0.52, 0.05),
                blk("<23", 0.22, 0.48, 0.08), blk("24-30", 0.38, 0.48, 0.1), blk("31-40", 0.52, 0.48, 0.1), blk("41-50", 0.66, 0.48, 0.1), blk(">50", 0.8, 0.48, 0.08),
                blk("城市", 0.06, 0.42, 0.08), blk("每日17点更新", 0.78, 0.42, 0.16), blk("广东粉丝人数最多", 0.06, 0.395, 0.24),
                blk("10%", 0.05, 0.34, 0.07), blk("5%", 0.05, 0.31, 0.06), blk("0%", 0.05, 0.28, 0.05),
                blk("广东", 0.12, 0.24, 0.08), blk("山东", 0.24, 0.24, 0.08), blk("江苏", 0.36, 0.24, 0.08), blk("河北", 0.48, 0.24, 0.08),
                blk("河南", 0.6, 0.24, 0.08), blk("浙江", 0.72, 0.24, 0.08), blk("四川", 0.84, 0.24, 0.08)
            ]
            let fp = ScreenshotParser.parse(blocks: portraitBlocks)
            check(fp.screenType == "fan_portrait", "截图解析：粉丝画像类型", "type=\(fp.screenType)")
            check(pv(fp, "fan_portrait_conclusion") == "近期<23粉丝群体占比较大", "截图解析：画像核心结论", "c=\(pv(fp, "fan_portrait_conclusion") ?? "nil")")
            check(abs((pnum(fp, "fan_gender_male") ?? 0) - 0.27) < 0.0001 && abs((pnum(fp, "fan_gender_female") ?? 0) - 0.73) < 0.0001, "截图解析：性别占比", "male=\(pv(fp, "fan_gender_male") ?? "nil") female=\(pv(fp, "fan_gender_female") ?? "nil")")
            check(pv(fp, "fan_age_top") == "<23" && pv(fp, "fan_age_list") == "<23/24-30/31-40/41-50/>50", "截图解析：年龄最多/区间", "top=\(pv(fp, "fan_age_top") ?? "nil") list=\(pv(fp, "fan_age_list") ?? "nil")")
            check(pv(fp, "fan_city_top") == "广东" && pv(fp, "fan_city_list") == "广东/山东/江苏/河北/河南/浙江/四川", "截图解析：城市最多/顺序", "top=\(pv(fp, "fan_city_top") ?? "nil") list=\(pv(fp, "fan_city_list") ?? "nil")")
            check(pv(fp, "fan_age_1") == nil, "截图解析：柱状图刻度不写入占比", "fan_age_1=\(pv(fp, "fan_age_1") ?? "nil")")

            // 5) 粉丝兴趣（兴趣分布 + 常搜词）
            let interestBlocks: [OCRBlock] = [
                blk("10:08", 0.08, 0.975, 0.1), blk("数据中心", 0.38, 0.93, 0.2),
                blk("总览", 0.12, 0.905, 0.08), blk("作品分析", 0.35, 0.905, 0.14), blk("粉丝分析", 0.58, 0.905, 0.14), blk("收入分析", 0.8, 0.905, 0.14),
                blk("粉丝分析", 0.08, 0.88, 0.14), blk("粉丝画像", 0.38, 0.88, 0.14), blk("粉丝兴趣", 0.65, 0.88, 0.14),
                blk("全部粉丝", 0.1, 0.86, 0.12), blk("新增粉丝", 0.42, 0.86, 0.12), blk("流失粉丝", 0.72, 0.86, 0.12),
                blk("核心结论", 0.06, 0.83, 0.12), blk("近期全部粉丝关注随拍最多", 0.06, 0.80, 0.6),
                blk("兴趣分布", 0.06, 0.75, 0.12), blk("每日17点更新", 0.78, 0.75, 0.16), blk("随拍是粉丝最感兴趣的", 0.06, 0.725, 0.4),
                blk("40%", 0.05, 0.68, 0.07), blk("20%", 0.05, 0.63, 0.07), blk("0%", 0.05, 0.58, 0.05),
                blk("随拍", 0.15, 0.54, 0.08), blk("二次元", 0.3, 0.54, 0.1), blk("游戏", 0.45, 0.54, 0.08), blk("剧情", 0.58, 0.54, 0.08),
                blk("明星", 0.7, 0.54, 0.08), blk("时尚", 0.8, 0.54, 0.08), blk("动物", 0.9, 0.54, 0.08),
                blk("全部粉丝常搜的词", 0.06, 0.42, 0.3),
                blk("民国风", 0.06, 0.38, 0.12), blk("查看热词", 0.78, 0.375, 0.16), blk("568", 0.06, 0.355, 0.08),
                blk("少帅", 0.06, 0.32, 0.08), blk("查看热词", 0.78, 0.315, 0.16), blk("478", 0.06, 0.295, 0.08),
                blk("民国爱情", 0.06, 0.26, 0.14), blk("查看热词", 0.78, 0.255, 0.16), blk("329", 0.06, 0.235, 0.08)
            ]
            let fi = ScreenshotParser.parse(blocks: interestBlocks)
            check(fi.screenType == "fan_interest", "截图解析：粉丝兴趣类型", "type=\(fi.screenType)")
            check(pv(fi, "fan_interest_conclusion") == "近期全部粉丝关注随拍最多" && pv(fi, "fan_interest_top") == "随拍", "截图解析：兴趣结论/最多项", "top=\(pv(fi, "fan_interest_top") ?? "nil")")
            check(pv(fi, "fan_interest_list") == "随拍/二次元/游戏/剧情/明星/时尚/动物", "截图解析：兴趣分布顺序", "list=\(pv(fi, "fan_interest_list") ?? "nil")")
            check(pv(fi, "fan_search_1") == "民国风 568" && pv(fi, "fan_search_2") == "少帅 478" && pv(fi, "fan_search_3") == "民国爱情 329", "截图解析：常搜词与热度", "s1=\(pv(fi, "fan_search_1") ?? "nil") s2=\(pv(fi, "fan_search_2") ?? "nil") s3=\(pv(fi, "fan_search_3") ?? "nil")")

            // 6) 确认后落库：作品/快照/粉丝数据
            let wdRec = try screenshotRow(sdb, type: "work_detail", result: wd)
            let wdImp = try ScreenshotImporter.apply(db: sdb, screenshot: wdRec, screenType: "work_detail",
                                                    fields: try ScreenshotRepo(db: sdb).fields(screenshotId: wdRec.id), values: [:])
            check(wdImp.workId != nil, "导入：单作品落库", wdImp.message)
            if let wid = wdImp.workId {
                let all = try WorkRepo(db: sdb).fetchAll()
                let w = all.first(where: { $0.id == wid })
                check(w?.title == "别跑姐姐#声控男友#氛围感配音#极品青受" && w?.topics == ["声控男友", "氛围感配音", "极品青受"], "导入：作品标题与话题", "title=\(w?.title ?? "nil") topics=\(w?.topics ?? [])")
                let snap = try SnapshotRepo(db: sdb).current(workId: wid)
                check(snap?.plays == 12000 && snap?.likes == 304 && snap?.comments == 60 && snap?.shares == 183 && snap?.collects == 52, "导入：单作品指标快照", "plays=\(snap?.plays ?? -1) likes=\(snap?.likes ?? -1)")
                check(abs((snap?.completionRate ?? 0) - 0.0912) < 0.0001, "导入：完播率", "comp=\(snap?.completionRate ?? -1)")
            }
            let wlRec = try screenshotRow(sdb, type: "work_list", result: wl)
            let wlImp = try ScreenshotImporter.apply(db: sdb, screenshot: wlRec, screenType: "work_list",
                                                    fields: try ScreenshotRepo(db: sdb).fields(screenshotId: wlRec.id), values: [:])
            check(wlImp.message.contains("新增 2 条") && wlImp.message.contains("合并 1 条"), "导入：作品分析三条", wlImp.message)
            let allWorks = try WorkRepo(db: sdb).fetchAll()
            check(allWorks.count == 3, "导入：作品总数（含截断标题合并）", "count=\(allWorks.count)")
            if let w2 = allWorks.first(where: { $0.title.hasPrefix("别跑姐姐") && $0.title.contains("声优小剧场") }) {
                let snap2 = try SnapshotRepo(db: sdb).current(workId: w2.id)
                check(w2.durationSec == 31 && snap2?.plays == 13000 && snap2?.likes == 304 && snap2?.comments == 60 && snap2?.shares == 183, "导入：列表作品合并/指标", "dur=\(w2.durationSec ?? -1) plays=\(snap2?.plays ?? -1) likes=\(snap2?.likes ?? -1)")
            } else {
                check(false, "导入：列表作品合并/指标", "未找到别跑姐姐")
            }
            let fdRec = try screenshotRow(sdb, type: "fan_data", result: fdt)
            _ = try ScreenshotImporter.apply(db: sdb, screenshot: fdRec, screenType: "fan_data",
                                            fields: try ScreenshotRepo(db: sdb).fields(screenshotId: fdRec.id), values: [:])
            let fa = FanInsightStore(db: sdb).latestAnalysis()
            check(fa?.fanIndex == 11751 && fa?.active30d == 267 && fa?.netGain30d == 6 && fa?.unfollow30d == 191 && fa?.revisit30d == 169, "导入：粉丝分析落库", "idx=\(fa?.fanIndex ?? -1) active=\(fa?.active30d ?? -1) net=\(fa?.netGain30d ?? -1)")
            check(fa?.sourceTop == "视频推荐" && abs((fa?.sourceTopShare ?? 0) - 0.767) < 0.0001, "导入：关注来源落库", "src=\(fa?.sourceTop ?? "nil") share=\(fa?.sourceTopShare ?? -1)")
            check(try StatsService(db: sdb).accountFollowers() == 11751, "导入：粉丝数写入账号", "followers=\(try StatsService(db: sdb).accountFollowers() ?? -1)")
            let sStats30 = try StatsService(db: sdb).stats(periodDays: 30)
            check(sStats30.netFollowers == 6 && sStats30.netFollowersSource?.contains("粉丝分析截图") == true, "总览：净涨粉取粉丝分析截图近30日净增", "net=\(sStats30.netFollowers) src=\(sStats30.netFollowersSource ?? "nil")")
            let sStats7 = try StatsService(db: sdb).stats(periodDays: 7)
            check(sStats7.netFollowers == 4, "总览：近7天净涨粉取7日净增", "net=\(sStats7.netFollowers) src=\(sStats7.netFollowersSource ?? "nil")")
            check(!sStats30.missingFields.contains("涨粉/脱粉"), "总览：补齐后不再提示涨粉待录入", "missing=\(sStats30.missingFields)")
            try StatsService(db: sdb).setAccountFollowers(nil)
            let sStatsNoSaved = try StatsService(db: sdb).stats(periodDays: 30)
            check(sStatsNoSaved.followers == 11751 && sStatsNoSaved.followersSource == "粉丝分析截图", "总览：粉丝数取粉丝分析截图粉丝指数", "followers=\(sStatsNoSaved.followers ?? -1) src=\(sStatsNoSaved.followersSource ?? "nil")")
            // 没有粉丝分析截图且作品快照没有涨粉字段时，才明确显示待录入
            _ = try? sdb.run("DELETE FROM app_settings WHERE key = 'fan_analysis_json'")
            let sStatsMissing = try StatsService(db: sdb).stats(periodDays: 30)
            check(sStatsMissing.netFollowers == 0 && sStatsMissing.netFollowersSource == nil && sStatsMissing.missingFields.contains("涨粉/脱粉"), "总览：无截图净增时仍如实标注待录入", "net=\(sStatsMissing.netFollowers) src=\(sStatsMissing.netFollowersSource ?? "nil")")
            let fpRec = try screenshotRow(sdb, type: "fan_portrait", result: fp)
            _ = try ScreenshotImporter.apply(db: sdb, screenshot: fpRec, screenType: "fan_portrait",
                                            fields: try ScreenshotRepo(db: sdb).fields(screenshotId: fpRec.id), values: [:])
            let fpi = FanInsightStore(db: sdb).latestPortrait()
            check(abs((fpi?.genderMale ?? 0) - 0.27) < 0.0001 && fpi?.ageTop == "<23" && fpi?.cityTop == "广东" && fpi?.cityList.count == 7, "导入：粉丝画像落库", "male=\(fpi?.genderMale ?? -1) age=\(fpi?.ageTop ?? "nil") city=\(fpi?.cityTop ?? "nil")")
            let fiRec = try screenshotRow(sdb, type: "fan_interest", result: fi)
            _ = try ScreenshotImporter.apply(db: sdb, screenshot: fiRec, screenType: "fan_interest",
                                            fields: try ScreenshotRepo(db: sdb).fields(screenshotId: fiRec.id), values: [:])
            let fii = FanInsightStore(db: sdb).latestInterest()
            check(fii?.top == "随拍" && fii?.list.count == 7 && fii?.searches == ["民国风 568", "少帅 478", "民国爱情 329"], "导入：粉丝兴趣落库", "top=\(fii?.top ?? "nil") searches=\(fii?.searches ?? [])")

            // 6.5) 编辑/更新数据与多图合并：不覆盖已有指标
            let mpath = "/tmp/yinyu-linux-check-merge.sqlite"
            try? FileManager.default.removeItem(atPath: mpath)
            let mdb = try SQLiteDatabase(path: mpath)
            try Migrations.migrate(mdb)
            let mWorkRepo = WorkRepo(db: mdb)
            let mSnapRepo = SnapshotRepo(db: mdb)
            let mergeWork = Work(
                id: "merge-work", platformWorkId: nil, title: "截图识别作品#声控男友", dedupeKey: "merge-dk",
                publishTime: ScreenshotParser.parseDate("2026-12-30 21:19"), durationSec: 31,
                topics: ["声控男友"], scene: nil, emotion: nil, openingStyle: nil, coverText: nil, scriptId: nil,
                source: "ocr", createdAt: Date(), updatedAt: Date(), deletedAt: nil
            )
            try mWorkRepo.save(mergeWork)
            try mSnapRepo.insert(MetricSnapshot(
                id: "merge-snap-1", workId: mergeWork.id, capturedAt: Date(),
                plays: 12000, likes: 304, comments: 60, shares: 183, collects: 52,
                followersGained: nil, followersLost: nil, completionRate: 0.0912, avgWatchSec: nil,
                source: "ocr", screenshotId: "shot-old", fieldConfidence: 0.85, isCurrent: true
            ))
            let baseSnap = try mSnapRepo.current(workId: mergeWork.id)
            let edit1 = MetricMerger.manualSnapshot(workId: mergeWork.id, existing: baseSnap, entered: MetricValues(plays: 13000))
            check(edit1?.plays == 13000 && edit1?.likes == 304 && edit1?.comments == 60 && edit1?.shares == 183 && edit1?.collects == 52 && abs((edit1?.completionRate ?? 0) - 0.0912) < 0.0001, "编辑：只改播放不清空其它指标", "plays=\(edit1?.plays ?? -1) likes=\(edit1?.likes ?? -1) collects=\(edit1?.collects ?? -1)")
            check(edit1?.source == "manual" && edit1?.screenshotId == nil, "编辑：手动快照独立记录", "source=\(edit1?.source ?? "nil") sid=\(edit1?.screenshotId ?? "nil")")
            if let edit1 = edit1 { try mSnapRepo.insert(edit1) }
            let afterEdit = try mSnapRepo.current(workId: mergeWork.id)
            let editSame = MetricMerger.manualSnapshot(workId: mergeWork.id, existing: afterEdit, entered: MetricValues(plays: 13000))
            let historyAfterSame = try mSnapRepo.history(workId: mergeWork.id).count
            check(editSame == nil && historyAfterSame == 2, "编辑：未改动不产生重复快照", "history=\(historyAfterSame)")
            check(MetricMerger.manualSnapshot(workId: mergeWork.id, existing: afterEdit, entered: MetricValues()) == nil, "编辑：全部留空不覆盖已有数据")
            let editZero = MetricMerger.manualSnapshot(workId: mergeWork.id, existing: afterEdit, entered: MetricValues(likes: 0))
            check(editZero?.likes == 0 && editZero?.comments == 60 && editZero?.plays == 13000, "编辑：显式填 0 生效且其它字段保留", "likes=\(editZero?.likes ?? -1) comments=\(editZero?.comments ?? -1)")

            // 单张截图再次导入：只填部分字段时保留旧字段
            let p1 = ScreenshotParseResult(schemaVersion: 1, screenType: "work_detail", fields: [
                ParsedField(key: "title", value: "分屏作品#声控男友", raw: "分屏作品#声控男友", confidence: 0.85, ambiguity: 0, note: nil, bbox: nil),
                ParsedField(key: "publish_time", value: "2026-12-31 20:00", raw: "2026-12-31 20:00", confidence: 0.85, ambiguity: 0, note: nil, bbox: nil),
                ParsedField(key: "plays", value: "12000", raw: "1.2万", confidence: 0.85, ambiguity: 0, note: nil, bbox: nil),
                ParsedField(key: "likes", value: "304", raw: "304", confidence: 0.85, ambiguity: 0, note: nil, bbox: nil)
            ], candidates: nil, warnings: nil)
            let p2 = ScreenshotParseResult(schemaVersion: 1, screenType: "work_detail", fields: [
                ParsedField(key: "title", value: "分屏作品#声控男友", raw: "分屏作品#声控男友", confidence: 0.85, ambiguity: 0, note: nil, bbox: nil),
                ParsedField(key: "publish_time", value: "2026-12-31 20:00", raw: "2026-12-31 20:00", confidence: 0.85, ambiguity: 0, note: nil, bbox: nil),
                ParsedField(key: "collects", value: "52", raw: "52", confidence: 0.85, ambiguity: 0, note: nil, bbox: nil),
                ParsedField(key: "completion_rate", value: "0.0912", raw: "9.12%", confidence: 0.85, ambiguity: 0, note: nil, bbox: nil)
            ], candidates: nil, warnings: nil)
            let pRec1 = try screenshotRow(mdb, type: "work_detail", result: p1)
            let pImp1 = try ScreenshotImporter.apply(db: mdb, screenshot: pRec1, screenType: "work_detail",
                                                    fields: try ScreenshotRepo(db: mdb).fields(screenshotId: pRec1.id), values: [:])
            let pRec2 = try screenshotRow(mdb, type: "work_detail", result: p2)
            let pImp2 = try ScreenshotImporter.apply(db: mdb, screenshot: pRec2, screenType: "work_detail",
                                                    fields: try ScreenshotRepo(db: mdb).fields(screenshotId: pRec2.id), values: [:])
            check(pImp1.workId != nil && pImp1.workId == pImp2.workId, "单张导入：同作品两屏合并到同一作品", "id1=\(pImp1.workId ?? "nil") id2=\(pImp2.workId ?? "nil")")
            if let sid = pImp2.workId {
                let ps = try SnapshotRepo(db: mdb).current(workId: sid)
                check(ps?.plays == 12000 && ps?.likes == 304 && ps?.collects == 52 && abs((ps?.completionRate ?? 0) - 0.0912) < 0.0001, "单张导入：第二张缺播放/点赞时保留旧值", "plays=\(ps?.plays ?? -1) likes=\(ps?.likes ?? -1) collects=\(ps?.collects ?? -1)")
            } else {
                check(false, "单张导入：第二张缺播放/点赞时保留旧值", "无作品 id")
            }

            // 多图合并：单作品详情分两屏
            let detailA = ScreenshotBatchMerger.Input(screenshotId: "shot-a", screenType: "work_detail", values: [
                "title": "别跑姐姐#声控男友#氛围感配音#极品青受", "publish_time": "2026-12-30 21:19", "duration": "31",
                "plays": "12000", "likes": "304", "comments": "60", "shares": "183"
            ])
            let detailB = ScreenshotBatchMerger.Input(screenshotId: "shot-b", screenType: "work_detail", values: [
                "title": "别跑姐姐#声控男友#氛围感配音#极品青受", "publish_time": "2026-12-30 21:19",
                "collects": "52", "completion_rate": "0.0912", "avg_watch_time": "8.5",
                "followers_gained": "45", "followers_lost": "2"
            ])
            let planA = ScreenshotBatchMerger.plan(inputs: [detailA, detailB])
            check(planA.groups.count == 1 && planA.canMerge && planA.mergedScreenshotIds.count == 2, "多图合并：单作品两屏归为一条", "groups=\(planA.groups.count) merged=\(planA.mergedScreenshotIds.count) can=\(planA.canMerge)")
            if let g = planA.groups.first {
                check(g.plays == "12000" && g.likes == "304" && g.collects == "52" && g.completionRate == "0.0912" && g.followersGained == "45" && g.avgWatchTime == "8.5", "多图合并：两屏字段补齐", "plays=\(g.plays) collects=\(g.collects) comp=\(g.completionRate) gained=\(g.followersGained)")
                check(g.sourceScreenshotIds.count == 2 && g.missingMetricLabels.isEmpty, "多图合并：来源与字段齐全", "src=\(g.sourceScreenshotIds) missing=\(g.missingMetricLabels)")
            }
            check(planA.filledGapCount == 5, "多图合并：统计补齐空缺数", "gap=\(planA.filledGapCount)")

            // 多图合并：作品详情 + 作品分析列表（含截断标题前缀匹配、其它作品不误合并）
            let detailC = ScreenshotBatchMerger.Input(screenshotId: "shot-c", screenType: "work_detail", values: [
                "title": "别跑姐姐#声控男友#氛围感配音#极品青受音", "publish_time": "2026-12-30 21:19",
                "plays": "13000", "collects": "52", "completion_rate": "0.1128"
            ])
            let listD = ScreenshotBatchMerger.Input(screenshotId: "shot-d", screenType: "work_list", values: [
                "work_title_1": "新年第一吻#声控男友", "work_publish_time_1": "2027-01-01 00:34", "work_duration_1": "23",
                "work_plays_1": "483", "work_likes_1": "15", "work_comments_1": "2", "work_shares_1": "2",
                "work_title_2": "别跑姐姐#声控男友#氛围感配音#极品青受", "work_publish_time_2": "2026-12-30 21:19", "work_duration_2": "31",
                "work_plays_2": "13000", "work_likes_2": "304", "work_comments_2": "60", "work_shares_2": "183",
                "work_title_3": "我也去#声控男友", "work_publish_time_3": "2026-12-28 21:47",
                "work_plays_3": "1373", "work_likes_3": "37", "work_comments_3": "4", "work_shares_3": "3"
            ])
            let planC = ScreenshotBatchMerger.plan(inputs: [detailC, listD])
            check(planC.groups.count == 3 && planC.mergedScreenshotIds == ["shot-c", "shot-d"], "多图合并：详情+列表按前缀归并", "groups=\(planC.groups.map { $0.title }) merged=\(planC.mergedScreenshotIds)")
            if let g = planC.groups.first(where: { $0.title.hasPrefix("别跑姐姐") }) {
                check(g.likes == "304" && g.comments == "60" && g.shares == "183" && g.collects == "52" && g.completionRate == "0.1128", "多图合并：列表指标补详情空缺", "likes=\(g.likes) collects=\(g.collects) comp=\(g.completionRate)")
                check(g.sourceScreenshotIds.count == 2 && g.sourceTypes.contains("work_detail") && g.sourceTypes.contains("work_list"), "多图合并：跨类型来源", "src=\(g.sourceTypes)")
                check(g.missingMetricLabels == ["平均播放", "涨粉", "脱粉"], "多图合并：仍缺字段提示", "missing=\(g.missingMetricLabels)")
            } else {
                check(false, "多图合并：详情+列表归并", "未找到合并组")
            }
            check(planC.groups.contains(where: { $0.title.contains("新年第一吻") && $0.plays == "483" }), "多图合并：列表其它作品保留独立")
            check(planC.groups.contains(where: { $0.title.contains("我也去") && $0.sourceScreenshotIds == ["shot-d"] }), "多图合并：未出现在详情中的作品为独立组")

            // 多图合并：滚动重叠的列表截图合并同一作品
            let scroll1 = ScreenshotBatchMerger.Input(screenshotId: "scroll-1", screenType: "work_list", values: [
                "work_title_1": "重叠作品#声控男友", "work_publish_time_1": "2026-12-20 10:00", "work_plays_1": "2000",
                "work_title_2": "旧作品", "work_publish_time_2": "2026-12-01 10:00", "work_plays_2": "900"
            ])
            let scroll2 = ScreenshotBatchMerger.Input(screenshotId: "scroll-2", screenType: "work_list", values: [
                "work_title_1": "重叠作品#声控男友", "work_publish_time_1": "2026-12-20 10:00", "work_likes_1": "88", "work_comments_1": "9",
                "work_title_2": "旧作品", "work_publish_time_2": "2026-12-20 10:00", "work_plays_2": "600"
            ])
            let planScroll = ScreenshotBatchMerger.plan(inputs: [scroll1, scroll2])
            check(planScroll.groups.count == 3, "多图合并：同名不同发布时间不合并", "titles=\(planScroll.groups.map { "\($0.title)@\($0.publishTime)" })")
            if let g = planScroll.groups.first(where: { $0.title.hasPrefix("重叠作品") }) {
                check(g.plays == "2000" && g.likes == "88" && g.comments == "9" && g.sourceScreenshotIds.count == 2, "多图合并：滚动重叠作品字段互补", "plays=\(g.plays) likes=\(g.likes) src=\(g.sourceScreenshotIds.count)")
            } else {
                check(false, "多图合并：滚动重叠作品字段互补", "missing")
            }

            // 多图合并落库：直接与已有快照合并，保留其它指标
            let bpath = "/tmp/yinyu-linux-check-batch.sqlite"
            try? FileManager.default.removeItem(atPath: bpath)
            let bdb = try SQLiteDatabase(path: bpath)
            try Migrations.migrate(bdb)
            let b1 = try screenshotRow(bdb, type: "work_detail", result: p1)
            let b2 = try screenshotRow(bdb, type: "work_detail", result: p2)
            let planB = ScreenshotBatchMerger.plan(inputs: [
                ScreenshotBatchMerger.Input(screenshotId: b1.id, screenType: "work_detail", values: detailA.values),
                ScreenshotBatchMerger.Input(screenshotId: b2.id, screenType: "work_detail", values: detailB.values)
            ])
            let batchRes = try ScreenshotImporter.applyMergedWorkGroups(db: bdb, groups: planB.groups, screenshotIds: [b1.id, b2.id])
            check(batchRes.created == 1 && batchRes.workIds.count == 1 && batchRes.message.contains("补齐"), "合并落库：新增 1 条并提示补齐", batchRes.message)
            if let bid = batchRes.workIds.first {
                let bsnap = try SnapshotRepo(db: bdb).current(workId: bid)
                check(bsnap?.plays == 12000 && bsnap?.likes == 304 && bsnap?.collects == 52 && bsnap?.followersGained == 45 && bsnap?.avgWatchSec == 8.5, "合并落库：详情两屏指标齐全", "plays=\(bsnap?.plays ?? -1) collects=\(bsnap?.collects ?? -1) gained=\(bsnap?.followersGained ?? -1)")
                let bwork = try WorkRepo(db: bdb).fetch(id: bid)
                check(bwork?.title == "别跑姐姐#声控男友#氛围感配音#极品青受" && bwork?.durationSec == 31, "合并落库：作品标题与时长", "title=\(bwork?.title ?? "nil") dur=\(bwork?.durationSec ?? -1)")
                let srows = try bdb.query("SELECT id, review_status, linked_work_id FROM screenshots WHERE id IN (?, ?)", [b1.id, b2.id])
                check(srows.count == 2 && srows.allSatisfy { ($0.string("review_status") ?? "") == "confirmed" && $0.string("linked_work_id") == bid }, "合并落库：两张截图标记已确认并关联作品", "rows=\(srows.count)")
                // 再次合并同作品：保留旧数据，只更新新值
                let updateGroup = ScreenshotBatchMerger.WorkGroup(
                    id: "g-update", title: "别跑姐姐#声控男友#氛围感配音#极品青受", publishTime: "2026-12-30 21:19",
                    duration: "31", topics: "声控男友", plays: "15000", likes: "", comments: "", shares: "",
                    collects: "60", completionRate: "", avgWatchTime: "", followersGained: "", followersLost: "",
                    trafficIncentive: "", sourceScreenshotIds: [b1.id], sourceTypes: ["work_detail"]
                )
                let batchRes2 = try ScreenshotImporter.applyMergedWorkGroups(db: bdb, groups: [updateGroup], screenshotIds: [b1.id])
                check(batchRes2.created == 0 && batchRes2.merged == 1, "合并落库：已有作品二次合并", batchRes2.message)
                let bsnap2 = try SnapshotRepo(db: bdb).current(workId: bid)
                check(bsnap2?.plays == 15000 && bsnap2?.collects == 60 && bsnap2?.likes == 304 && bsnap2?.followersGained == 45, "合并落库：二次合并保留未提供的指标", "plays=\(bsnap2?.plays ?? -1) likes=\(bsnap2?.likes ?? -1) gained=\(bsnap2?.followersGained ?? -1)")
                // 合并计划里的详情+列表落库
                guard let gMerge = planC.groups.first(where: { $0.title.hasPrefix("别跑姐姐") }) else { return }
                let batchRes3 = try ScreenshotImporter.applyMergedWorkGroups(db: bdb, groups: planC.groups, screenshotIds: ["shot-c", "shot-d"])
                check(batchRes3.created == 2 && batchRes3.merged == 1, "合并落库：详情+列表新增与合并", batchRes3.message)
                let bsnap3 = try SnapshotRepo(db: bdb).current(workId: bid)
                check(bsnap3?.plays == 13000 && bsnap3?.likes == 304 && bsnap3?.collects == 52 && bsnap3?.followersGained == 45, "合并落库：列表+详情与旧快照合并", "plays=\(bsnap3?.plays ?? -1) likes=\(bsnap3?.likes ?? -1) gained=\(bsnap3?.followersGained ?? -1)")
                _ = gMerge
            } else {
                check(false, "合并落库：作品 id", "missing")
            }


            // MARK: v2.2 单作品三屏解析 / 跨屏合并 / 粉丝多图 / 置信度 / AI 校准

            // A) 单作品数据分屏：平均播放时长、涨粉、脱粉在其它两屏里
            let wdScreen2: [OCRBlock] = [
                blk("平均播放时长", 0.08, 0.60, 0.2), blk("11.4秒", 0.08, 0.575, 0.11),
                blk("涨粉数", 0.40, 0.60, 0.12), blk("503", 0.40, 0.575, 0.07),
                blk("观众分析", 0.42, 0.90, 0.16)
            ]
            let wd2 = ScreenshotParser.parse(blocks: wdScreen2)
            check(wd2.screenType == "work_detail", "三屏解析：无标题分屏仍判定单作品", "type=\(wd2.screenType)")
            check(pv(wd2, "avg_watch_time") == "11.4" && abs((pnum(wd2, "avg_watch_time") ?? -1) - 11.4) < 0.001, "三屏解析：平均播放时长(秒)", "avg=\(pv(wd2, "avg_watch_time") ?? "nil")")
            check(pnum(wd2, "followers_gained") == 503, "三屏解析：涨粉数", "gained=\(pv(wd2, "followers_gained") ?? "nil")")
            let wdScreen3: [OCRBlock] = [
                blk("作品数据详情", 0.36, 0.93, 0.28),
                blk("涨粉率", 0.08, 0.64, 0.1), blk("0.42%", 0.08, 0.615, 0.08),
                blk("脱粉数", 0.40, 0.64, 0.12), blk("1", 0.40, 0.615, 0.03),
                blk("平均播放时长", 0.08, 0.56, 0.2), blk("00:11", 0.08, 0.535, 0.08),
                blk("涨粉数", 0.40, 0.56, 0.12), blk("503", 0.40, 0.535, 0.07)
            ]
            let wd3 = ScreenshotParser.parse(blocks: wdScreen3)
            check(wd3.screenType == "work_detail" && pnum(wd3, "followers_lost") == 1, "三屏解析：脱粉数", "type=\(wd3.screenType) lost=\(pv(wd3, "followers_lost") ?? "nil")")
            check(pnum(wd3, "followers_gained") == 503, "三屏解析：涨粉率不会误当涨粉数", "gained=\(pv(wd3, "followers_gained") ?? "nil")")
            check(pv(wd3, "avg_watch_time") == "11" && abs((pnum(wd3, "avg_watch_time") ?? -1) - 11) < 0.001, "三屏解析：平均播放时长 mm:ss 转秒", "avg=\(pv(wd3, "avg_watch_time") ?? "nil")")
            check(ScreenshotParser.parseDurationSeconds("01:12") == 72 && ScreenshotParser.parseDurationSeconds("11.4s") == 11.4 && ScreenshotParser.parseDurationSeconds("9") == 9, "时长解析：多种写法")

            // B) 三张截图合并为同一条作品（第 2/3 张没有标题，也能归到唯一作品）并补齐 9 项指标
            let t1 = ScreenshotBatchMerger.Input(screenshotId: "t1", screenType: "work_detail",
                                                 values: fieldMap(wd), fieldConfidences: confMap(wd))
            let t2 = ScreenshotBatchMerger.Input(screenshotId: "t2", screenType: "work_detail",
                                                 values: fieldMap(wd2), fieldConfidences: confMap(wd2))
            let t3 = ScreenshotBatchMerger.Input(screenshotId: "t3", screenType: "work_detail",
                                                 values: fieldMap(wd3), fieldConfidences: confMap(wd3))
            let plan3 = ScreenshotBatchMerger.plan(inputs: [t2, t3, t1])
            check(plan3.groups.count == 1 && plan3.canMerge && plan3.mergedScreenshotIds.count == 3, "三图合并：无标题分屏归到同一作品", "groups=\(plan3.groups.count) merged=\(plan3.mergedScreenshotIds.count)")
            if let g = plan3.groups.first {
                check(g.title == "别跑姐姐#声控男友#氛围感配音#极品青受" && g.sourceScreenshotIds.count == 3, "三图合并：标题与三张来源", "title=\(g.title) src=\(g.sourceScreenshotIds)")
                check(g.plays == "12000" && g.followersGained == "503" && g.followersLost == "1" && abs((ScreenshotParser.parseDurationSeconds(g.avgWatchTime) ?? 0) - 11.4) < 0.001, "三图合并：平均播放/涨粉/脱粉补齐", "avg=\(g.avgWatchTime) gained=\(g.followersGained) lost=\(g.followersLost)")
                check(g.missingMetricLabels.isEmpty && g.metricPairs.count == 9, "三图合并：9 项指标齐全", "missing=\(g.missingMetricLabels)")
                check(g.confidence > 0.6 && g.confidence <= 0.99 && g.coverage == 1.0, "三图合并：综合置信度与完整度", "conf=\(g.confidence) cov=\(g.coverage)")
                check((g.fieldConfidences["plays"] ?? 0) > 0.8, "三图合并：保留字段级置信度", "playsConf=\(g.fieldConfidences["plays"] ?? -1)")
            }

            // C) 三图落库：快照 9 项齐全、置信度写入、截图全部确认并关联同一作品
            let tpath = "/tmp/yinyu-linux-check-three.sqlite"
            try? FileManager.default.removeItem(atPath: tpath)
            let tdb = try SQLiteDatabase(path: tpath)
            try Migrations.migrate(tdb)
            let tr1 = try screenshotRow(tdb, type: "work_detail", result: wd)
            let tr2 = try screenshotRow(tdb, type: "work_detail", result: wd2)
            let tr3 = try screenshotRow(tdb, type: "work_detail", result: wd3)
            let planTDb = ScreenshotBatchMerger.plan(inputs: [
                ScreenshotBatchMerger.Input(screenshotId: tr1.id, screenType: "work_detail", values: fieldMap(wd), fieldConfidences: confMap(wd)),
                ScreenshotBatchMerger.Input(screenshotId: tr2.id, screenType: "work_detail", values: fieldMap(wd2), fieldConfidences: confMap(wd2)),
                ScreenshotBatchMerger.Input(screenshotId: tr3.id, screenType: "work_detail", values: fieldMap(wd3), fieldConfidences: confMap(wd3))
            ])
            let resTDb = try ScreenshotImporter.applyMergedPlan(db: tdb, plan: planTDb)
            check(resTDb.created == 1 && resTDb.workIds.count == 1, "三图落库：新增 1 条作品", resTDb.message)
            if let wid = resTDb.workIds.first, let g = planTDb.groups.first {
                let snap = try SnapshotRepo(db: tdb).current(workId: wid)
                check(snap?.plays == 12000 && snap?.likes == 304 && snap?.comments == 60 && snap?.shares == 183 && snap?.collects == 52, "三图落库：流量指标齐全", "plays=\(snap?.plays ?? -1)")
                check(snap?.followersGained == 503 && snap?.followersLost == 1, "三图落库：涨粉/脱粉填入", "gained=\(snap?.followersGained ?? -1) lost=\(snap?.followersLost ?? -1)")
                check(abs((snap?.avgWatchSec ?? 0) - 11.4) < 0.001 && abs((snap?.completionRate ?? 0) - 0.0912) < 0.0001, "三图落库：平均播放/完播率填入", "avg=\(snap?.avgWatchSec ?? -1) comp=\(snap?.completionRate ?? -1)")
                check(abs((snap?.fieldConfidence ?? 0) - g.confidence) < 0.0001 && (snap?.fieldConfidence ?? 0) > 0.6, "三图落库：快照写入综合置信度", "conf=\(snap?.fieldConfidence ?? -1)")
                let shotRows = try tdb.query("SELECT review_status, linked_work_id FROM screenshots WHERE id IN (?, ?, ?)", [tr1.id, tr2.id, tr3.id])
                check(shotRows.count == 3 && shotRows.allSatisfy { ($0.string("review_status") ?? "") == "confirmed" && $0.string("linked_work_id") == wid }, "三图落库：三张截图确认并关联作品", "rows=\(shotRows.count)")
            }

            // D) 多作品时无标题分屏无法唯一判断，不强行合并
            let otherDetail = ScreenshotBatchMerger.Input(screenshotId: "o1", screenType: "work_detail", values: [
                "title": "另一条作品#声控男友", "publish_time": "2026-12-29 20:00", "plays": "8000"
            ])
            let planAmbig = ScreenshotBatchMerger.plan(inputs: [t1, otherDetail, t2])
            check(planAmbig.groups.count == 2 && planAmbig.otherScreenshotIds.contains("t2"), "三图合并：多作品时无标题分屏不误合并", "other=\(planAmbig.otherScreenshotIds)")
            if let g1 = planAmbig.groups.first(where: { $0.title.hasPrefix("别跑") }) {
                check(g1.avgWatchTime.isEmpty && g1.sourceScreenshotIds == ["t1"], "三图合并：多作品时不串数据", "avg=\(g1.avgWatchTime) src=\(g1.sourceScreenshotIds)")
            } else {
                check(false, "三图合并：多作品时不串数据", "missing")
            }

            // E) 单张导入缺标题：按发布时间唯一匹配已有作品；并写入置信度
            let epath = "/tmp/yinyu-linux-check-aptitle.sqlite"
            try? FileManager.default.removeItem(atPath: epath)
            let edb2 = try SQLiteDatabase(path: epath)
            try Migrations.migrate(edb2)
            let e1 = try screenshotRow(edb2, type: "work_detail", result: wd)
            let eImp1 = try ScreenshotImporter.apply(db: edb2, screenshot: e1, screenType: "work_detail",
                                                     fields: try ScreenshotRepo(db: edb2).fields(screenshotId: e1.id), values: [:])
            let e2Result = ScreenshotParseResult(schemaVersion: 1, screenType: "work_detail", fields: [
                ParsedField(key: "publish_time", value: "2026-12-30 21:19", raw: "2026-12-30 21:19 发布", confidence: 0.86, ambiguity: 0, note: nil, bbox: nil),
                ParsedField(key: "avg_watch_time", value: "11.4", raw: "11.4秒", confidence: 0.86, ambiguity: 0, note: nil, bbox: nil),
                ParsedField(key: "followers_gained", value: "503", raw: "503", confidence: 0.86, ambiguity: 0, note: nil, bbox: nil)
            ], candidates: nil, warnings: nil)
            let e2 = try screenshotRow(edb2, type: "work_detail", result: e2Result)
            let eImp2 = try ScreenshotImporter.apply(db: edb2, screenshot: e2, screenType: "work_detail",
                                                     fields: try ScreenshotRepo(db: edb2).fields(screenshotId: e2.id), values: [:])
            check(eImp1.workId != nil && eImp1.workId == eImp2.workId, "分屏单张：无标题屏按发布时间并入已有作品", "id1=\(eImp1.workId ?? "nil") id2=\(eImp2.workId ?? "nil")")
            if let wid = eImp1.workId {
                let esnap = try SnapshotRepo(db: edb2).current(workId: wid)
                check(esnap?.plays == 12000 && esnap?.followersGained == 503 && abs((esnap?.avgWatchSec ?? 0) - 11.4) < 0.001, "分屏单张：保留播放并补齐平均播放/涨粉", "plays=\(esnap?.plays ?? -1) avg=\(esnap?.avgWatchSec ?? -1) gained=\(esnap?.followersGained ?? -1)")
                check((esnap?.fieldConfidence ?? 0) > 0.5 && (esnap?.fieldConfidence ?? 0) < 0.99, "分屏单张：快照有可见置信度", "conf=\(esnap?.fieldConfidence ?? -1)")
            }

            // F) 粉丝多图：粉丝分析基础数据 + 关注来源两屏合并
            let fanScreenB: [OCRBlock] = [
                blk("关注来源", 0.06, 0.50, 0.12),
                blk("你的粉丝关注来源通过视频推荐的方式增长显著，通过视频详情页的方式下降明显。", 0.08, 0.46, 0.84),
                blk("视频推荐", 0.06, 0.40, 0.16), blk("76.7%", 0.45, 0.40, 0.1), blk("+228.6%", 0.82, 0.40, 0.12)
            ]
            let fdB = ScreenshotParser.parse(blocks: fanScreenB)
            check(fdB.screenType == "fan_data" && pv(fdB, "fan_source_top") == "视频推荐" && (pv(fdB, "fan_source_summary") ?? "").contains("视频详情页"), "粉丝分屏：关注来源屏类型与字段", "type=\(fdB.screenType) top=\(pv(fdB, "fan_source_top") ?? "nil")")
            let fanAIn = ScreenshotBatchMerger.Input(screenshotId: "fa", screenType: "fan_data", values: fieldMap(fd), fieldConfidences: confMap(fd))
            let fanBIn = ScreenshotBatchMerger.Input(screenshotId: "fb", screenType: "fan_data", values: fieldMap(fdB), fieldConfidences: confMap(fdB))
            let fanPlan = ScreenshotBatchMerger.plan(inputs: [fanAIn, fanBIn])
            check(fanPlan.canMerge && fanPlan.groups.isEmpty && fanPlan.fanGroups.count == 1, "粉丝多图：两屏粉丝分析合并为一组", "fanGroups=\(fanPlan.fanGroups.count) merged=\(fanPlan.mergedScreenshotIds.count)")
            if let fg = fanPlan.fanGroups.first {
                check(fg.screenType == "fan_data" && fg.values["fan_index"] == "12000" && fg.values["fan_source_top"] == "视频推荐", "粉丝多图：基础数据与关注来源互补", "idx=\(fg.values["fan_index"] ?? "nil") top=\(fg.values["fan_source_top"] ?? "nil")")
                check(fg.sourceScreenshotIds.count == 2 && fg.missingLabels.isEmpty && fg.confidence > 0.7, "粉丝多图：来源/完整度/置信度", "src=\(fg.sourceScreenshotIds.count) missing=\(fg.missingLabels) conf=\(fg.confidence)")
            }
            let fpath = "/tmp/yinyu-linux-check-fanmerge.sqlite"
            try? FileManager.default.removeItem(atPath: fpath)
            let fdb2 = try SQLiteDatabase(path: fpath)
            try Migrations.migrate(fdb2)
            let frA = try screenshotRow(fdb2, type: "fan_data", result: fd)
            let frB = try screenshotRow(fdb2, type: "fan_data", result: fdB)
            let fanPlanDb = ScreenshotBatchMerger.plan(inputs: [
                ScreenshotBatchMerger.Input(screenshotId: frA.id, screenType: "fan_data", values: fieldMap(fd), fieldConfidences: confMap(fd)),
                ScreenshotBatchMerger.Input(screenshotId: frB.id, screenType: "fan_data", values: fieldMap(fdB), fieldConfidences: confMap(fdB))
            ])
            let fanRes = try ScreenshotImporter.applyMergedPlan(db: fdb2, plan: fanPlanDb)
            check(fanRes.message.contains("粉丝分析") && fanRes.message.contains("置信度"), "粉丝多图落库：提示合并与置信度", fanRes.message)
            let mergedAnalysis = FanInsightStore(db: fdb2).latestAnalysis()
            check(mergedAnalysis?.fanIndex == 12000 && mergedAnalysis?.active30d == 267 && mergedAnalysis?.sourceTop == "视频推荐", "粉丝多图落库：两屏字段都在", "idx=\(mergedAnalysis?.fanIndex ?? -1) top=\(mergedAnalysis?.sourceTop ?? "nil")")
            check(mergedAnalysis?.confidence != nil && (mergedAnalysis?.confidence ?? 0) > 0.7 && mergedAnalysis?.sourceScreenshotIds?.count == 2, "粉丝多图落库：保存置信度与来源", "conf=\(mergedAnalysis?.confidence ?? -1) src=\(mergedAnalysis?.sourceScreenshotIds?.count ?? -1)")
            // 单张粉丝分屏再次导入：不覆盖已有其它字段
            let fOnlyB = ScreenshotParseResult(schemaVersion: 1, screenType: "fan_data", fields: [
                ParsedField(key: "fan_source_top", value: "搜索", raw: "搜索", confidence: 0.8, ambiguity: 0, note: nil, bbox: nil),
                ParsedField(key: "fan_source_top_share", value: "0.55", raw: "55%", confidence: 0.8, ambiguity: 0, note: nil, bbox: nil)
            ], candidates: nil, warnings: nil)
            let frB2 = try screenshotRow(fdb2, type: "fan_data", result: fOnlyB)
            _ = try ScreenshotImporter.apply(db: fdb2, screenshot: frB2, screenType: "fan_data",
                                             fields: try ScreenshotRepo(db: fdb2).fields(screenshotId: frB2.id), values: [:])
            let afterPartial = FanInsightStore(db: fdb2).latestAnalysis()
            check(afterPartial?.fanIndex == 12000 && afterPartial?.active30d == 267 && afterPartial?.sourceTop == "搜索" && abs((afterPartial?.sourceTopShare ?? 0) - 0.55) < 0.0001, "粉丝单张：只更新本屏字段不清空既有数据", "idx=\(afterPartial?.fanIndex ?? -1) top=\(afterPartial?.sourceTop ?? "nil")")

            // G) 粉丝画像多图（性别年龄屏 + 只有城市屏）
            let cityScreen: [OCRBlock] = [
                blk("城市", 0.06, 0.50, 0.08), blk("广东粉丝人数最多", 0.06, 0.47, 0.24),
                blk("广东", 0.12, 0.30, 0.08), blk("山东", 0.24, 0.30, 0.08), blk("江苏", 0.36, 0.30, 0.08)
            ]
            let cityR = ScreenshotParser.parse(blocks: cityScreen)
            check(cityR.screenType == "fan_portrait" && pv(cityR, "fan_city_top") == "广东" && pv(cityR, "fan_city_list") == "广东/山东/江苏", "粉丝分屏：只有城市屏仍判定粉丝画像", "type=\(cityR.screenType) top=\(pv(cityR, "fan_city_top") ?? "nil")")
            let portraitPartial = ScreenshotParseResult(schemaVersion: 1, screenType: "fan_portrait",
                                                        fields: fp.fields.filter { !$0.key.hasPrefix("fan_city") },
                                                        candidates: nil, warnings: nil)
            let portraitPlan = ScreenshotBatchMerger.plan(inputs: [
                ScreenshotBatchMerger.Input(screenshotId: "pa", screenType: "fan_portrait", values: fieldMap(portraitPartial), fieldConfidences: confMap(portraitPartial)),
                ScreenshotBatchMerger.Input(screenshotId: "pb", screenType: "fan_portrait", values: fieldMap(cityR), fieldConfidences: confMap(cityR))
            ])
            check(portraitPlan.canMerge && portraitPlan.fanGroups.count == 1 && portraitPlan.fanGroups[0].screenType == "fan_portrait", "粉丝画像多图：两屏合并为一组")
            if let pg = portraitPlan.fanGroups.first {
                check(pg.values["fan_gender_male"] != nil && pg.values["fan_city_list"] == "广东/山东/江苏", "粉丝画像多图：性别与城市互补", "male=\(pg.values["fan_gender_male"] ?? "nil") city=\(pg.values["fan_city_list"] ?? "nil")")
            }
            let ppath = "/tmp/yinyu-linux-check-portraitmerge.sqlite"
            try? FileManager.default.removeItem(atPath: ppath)
            let pdb2 = try SQLiteDatabase(path: ppath)
            try Migrations.migrate(pdb2)
            let prA = try screenshotRow(pdb2, type: "fan_portrait", result: portraitPartial)
            let prB = try screenshotRow(pdb2, type: "fan_portrait", result: cityR)
            let pPlanDb = ScreenshotBatchMerger.plan(inputs: [
                ScreenshotBatchMerger.Input(screenshotId: prA.id, screenType: "fan_portrait", values: fieldMap(portraitPartial), fieldConfidences: confMap(portraitPartial)),
                ScreenshotBatchMerger.Input(screenshotId: prB.id, screenType: "fan_portrait", values: fieldMap(cityR), fieldConfidences: confMap(cityR))
            ])
            _ = try ScreenshotImporter.applyMergedPlan(db: pdb2, plan: pPlanDb)
            let mergedPortrait = FanInsightStore(db: pdb2).latestPortrait()
            check(abs((mergedPortrait?.genderMale ?? 0) - 0.27) < 0.0001 && mergedPortrait?.cityList.count == 3 && (mergedPortrait?.confidence ?? 0) > 0.7, "粉丝画像多图落库：性别与城市都在", "male=\(mergedPortrait?.genderMale ?? -1) city=\(mergedPortrait?.cityList ?? []) conf=\(mergedPortrait?.confidence ?? -1)")

            // H) 粉丝兴趣多图（兴趣分布屏 + 常搜词屏）
            let searchScreen: [OCRBlock] = [
                blk("全部粉丝常搜的词", 0.06, 0.60, 0.3),
                blk("民国风", 0.06, 0.56, 0.12), blk("568", 0.06, 0.53, 0.08),
                blk("少帅", 0.06, 0.50, 0.08), blk("478", 0.06, 0.47, 0.08)
            ]
            let searchR = ScreenshotParser.parse(blocks: searchScreen)
            check(searchR.screenType == "fan_interest" && pv(searchR, "fan_search_1") == "民国风 568", "粉丝分屏：常搜词屏解析", "type=\(searchR.screenType) s1=\(pv(searchR, "fan_search_1") ?? "nil")")
            let interestPlan = ScreenshotBatchMerger.plan(inputs: [
                ScreenshotBatchMerger.Input(screenshotId: "ia", screenType: "fan_interest", values: fieldMap(fi), fieldConfidences: confMap(fi)),
                ScreenshotBatchMerger.Input(screenshotId: "ib", screenType: "fan_interest", values: fieldMap(searchR), fieldConfidences: confMap(searchR))
            ])
            check(interestPlan.canMerge && interestPlan.fanGroups.count == 1 && interestPlan.fanGroups[0].screenType == "fan_interest", "粉丝兴趣多图：两屏合并为一组")
            if let ig = interestPlan.fanGroups.first {
                check(ig.values["fan_interest_top"] == "随拍" && ig.values["fan_search_1"] == "民国风 568", "粉丝兴趣多图：兴趣分布与常搜词互补", "top=\(ig.values["fan_interest_top"] ?? "nil") s1=\(ig.values["fan_search_1"] ?? "nil")")
            }
            let ipath = "/tmp/yinyu-linux-check-interestmerge.sqlite"
            try? FileManager.default.removeItem(atPath: ipath)
            let idb2 = try SQLiteDatabase(path: ipath)
            try Migrations.migrate(idb2)
            let irA = try screenshotRow(idb2, type: "fan_interest", result: fi)
            let irB = try screenshotRow(idb2, type: "fan_interest", result: searchR)
            let iPlanDb = ScreenshotBatchMerger.plan(inputs: [
                ScreenshotBatchMerger.Input(screenshotId: irA.id, screenType: "fan_interest", values: fieldMap(fi), fieldConfidences: confMap(fi)),
                ScreenshotBatchMerger.Input(screenshotId: irB.id, screenType: "fan_interest", values: fieldMap(searchR), fieldConfidences: confMap(searchR))
            ])
            _ = try ScreenshotImporter.applyMergedPlan(db: idb2, plan: iPlanDb)
            let mergedInterest = FanInsightStore(db: idb2).latestInterest()
            check(mergedInterest?.top == "随拍" && mergedInterest?.list.count == 7 && mergedInterest?.searches.contains("民国风 568") == true, "粉丝兴趣多图落库：分布与常搜词都在", "top=\(mergedInterest?.top ?? "nil") searches=\(mergedInterest?.searches ?? [])")

            // I) 置信度计算与等级
            let allReqKeys = ["title", "publish_time", "plays", "likes", "comments", "shares", "collects", "completion_rate", "avg_watch_time", "followers_gained", "followers_lost"]
            let fullFields = allReqKeys.enumerated().map { sf($0.element, $0.element == "title" ? "标题#话题" : ($0.element == "publish_time" ? "2026-12-30 21:19" : "1"), 0.9) }
            let fullConf = ScreenshotCalibration.overall(screenshotFields: fullFields, values: nil, screenType: "work_detail")
            check(abs(fullConf - 0.9) < 0.02, "置信度：字段齐全且高置信时接近字段均值", "conf=\(fullConf)")
            let halfFields = Array(fullFields.prefix(4))
            let halfConf = ScreenshotCalibration.overall(screenshotFields: halfFields, values: nil, screenType: "work_detail")
            check(halfConf < fullConf && halfConf > 0.4, "置信度：缺字段完整度下降拉低综合置信度", "half=\(halfConf)")
            let emptyConf = ScreenshotCalibration.overall(screenshotFields: [], values: nil, screenType: "work_detail")
            check(emptyConf == 0, "置信度：无字段时为 0")
            check(ScreenshotCalibration.level(0.92) == "高" && ScreenshotCalibration.level(0.78) == "中" && ScreenshotCalibration.level(0.5) == "低", "置信度：高/中/低等级")
            var manualFields: [ScreenshotField] = []
            for key in allReqKeys {
                if key == "followers_gained" {
                    manualFields.append(sf(key, "", 0, 2))
                } else {
                    manualFields.append(sf(key, key == "title" ? "标题#话题" : (key == "publish_time" ? "2026-12-30 21:19" : "1"), 0.86))
                }
            }
            let noFillConf = ScreenshotCalibration.overall(screenshotFields: manualFields, values: nil, screenType: "work_detail")
            let manualFilled = ScreenshotCalibration.overall(screenshotFields: manualFields, values: ["followers_gained": "503"], screenType: "work_detail")
            check(manualFilled > noFillConf && manualFilled > 0.8, "置信度：手动补填缺失字段按高置信计入", "noFill=\(noFillConf) filled=\(manualFilled)")

            // J) AI 校准：修正值、补齐缺失、排除未知 key、规范化百分比与时长
            let calJSON = """
            {"screen_type":"work_detail","overall_confidence":0.93,"fields":[{"key":"plays","value":"1.3万","confidence":"0.97","reason":"图中为1.3万"},{"key":"followers_gained","value":"503","confidence":0.95},{"key":"avg_watch_time","value":"00:11","confidence":0.9},{"key":"completion_rate","value":"9.12%","confidence":0.92},{"key":"unknown_key","value":"1"},{"key":"title","value":""},{"bad":true}],"notes":"脱粉数清晰"}
            """
            let calAI = try JSONDecoder().decode(CalibrationAIResult.self, from: Data(calJSON.utf8))
            check(calAI.screenType == "work_detail" && calAI.overallConfidence == 0.93 && calAI.fields.count == 6 && calAI.notes == ["脱粉数清晰"], "AI校准解码：宽松解码与坏条目跳过", "fields=\(calAI.fields.count) overall=\(calAI.overallConfidence ?? -1)")
            let calCurrent = ["title": "别跑姐姐#声控男友", "plays": "12000", "followers_gained": "", "avg_watch_time": "", "completion_rate": "0.0912"]
            let calOut = ScreenshotCalibration.apply(ai: calAI, currentValues: calCurrent, allowedKeys: nil, fallbackScreenType: "work_detail")
            check(calOut.fields["plays"]?.value == "13000" && calOut.fields["plays"]?.changed == true && calOut.fields["plays"]?.previousValue == "12000", "AI校准：修正数值并记录原值", "plays=\(calOut.fields["plays"]?.value ?? "nil")")
            check(calOut.fields["followers_gained"]?.value == "503" && calOut.fields["followers_gained"]?.previousValue == nil && calOut.fields["followers_gained"]?.changed == true, "AI校准：补齐本地缺失字段", "gained=\(calOut.fields["followers_gained"]?.value ?? "nil")")
            let calAvg = calOut.fields["avg_watch_time"]?.value ?? ""
            let calComp = Double(calOut.fields["completion_rate"]?.value ?? "") ?? -1
            check(calAvg == "11" && abs(calComp - 0.0912) < 0.0001, "AI校准：时长与百分比规范化", "avg=\(calAvg) comp=\(calComp)")
            check(calOut.fields["unknown_key"] == nil && calOut.fields["title"] == nil && calOut.fields.count == 4, "AI校准：未知 key/空值被忽略", "fields=\(calOut.fields.count)")
            check(calOut.overallConfidence == 0.93 && calOut.changedKeys == ["plays", "followers_gained", "avg_watch_time"] && calOut.filledCount == 2 && calOut.notes.contains("脱粉数清晰"), "AI校准：整体置信度与更新列表", "changed=\(calOut.changedKeys) filled=\(calOut.filledCount)")
            // 校准结果应用到合并组
            if let g = plan3.groups.first {
                let calibrated = calOut.applied(to: g)
                check(calibrated.plays == "13000" && calibrated.followersGained == "503" && abs((ScreenshotParser.parseDurationSeconds(calibrated.avgWatchTime) ?? 0) - 11) < 0.001, "AI校准：合并组应用修正值", "plays=\(calibrated.plays) gained=\(calibrated.followersGained) avg=\(calibrated.avgWatchTime)")
                check(abs(calibrated.confidence - 0.93) < 0.0001, "AI校准：整体置信度替换组置信度", "conf=\(calibrated.confidence)")
                let appliedPlan = plan3.applying(calibration: calOut, targetId: g.id)
                check(appliedPlan.groups.first?.plays == "13000" && appliedPlan.groups.first?.confidence == 0.93, "AI校准：Plan 应用后用于展示与保存")
            }
            // 提示词只包含 OCR 文字与字段，不含原图
            let promptInput = CalibrationScreenInput(id: "p1", screenType: "work_detail", ocrText: "平均播放时长 11.4秒 涨粉数 503", values: ["avg_watch_time": "11.4"], confidences: ["avg_watch_time": 0.86])
            let promptText = ScreenshotCalibration.buildUserPrompt(screens: [promptInput], currentValues: ["avg_watch_time": "11.4"], confidences: ["avg_watch_time": 0.86], allowedKeys: ScreenshotBatchMerger.workAllowedKeys, targetLabel: "作品《测试》")
            check(promptText.contains("平均播放时长 11.4秒 涨粉数 503") && promptText.contains("avg_watch_time") && promptText.contains("不包含原图"), "AI校准提示词：只含 OCR 文字与字段")
            check(PromptTemplates.screenshotCalibrationSystem.contains("avg_watch_time") && PromptTemplates.screenshotCalibrationSystem.contains("followers_gained") && PromptTemplates.screenshotCalibrationSystem.contains("followers_lost") && PromptTemplates.screenshotCalibrationSystem.contains("overall_confidence"), "AI校准提示词：要求复核三项指标并给出整体置信度")
            // 未配置 AI 时拒绝校准且不产生结果
            do {
                _ = try await ScreenshotCalibrationService.calibrate(ai: AIService(db: tdb, settings: .default), screens: [promptInput], currentValues: ["avg_watch_time": "11.4"], targetLabel: "测试")
                check(false, "AI校准：未配置 AI 时拒绝", "不应成功")
            } catch {
                check(true, "AI校准：未配置 AI 时拒绝", "\(error.localizedDescription)")
            }

            // K) 粉丝洞察非破坏性合并（纯函数）
            let baseA = FanAnalysisInsight(capturedAt: Date(), screenshotId: "s1", fanIndex: 12000, fanIndexChange7d: nil, active30d: 267, activeChange7d: nil, netGain30d: 6, netGain7d: nil, unfollow30d: 191, unfollow7d: nil, revisit30d: 169, revisit7d: nil, sourceTop: nil, sourceTopShare: nil, sourceTopChange: nil, sourceSummary: nil)
            let incA = FanAnalysisInsight(capturedAt: Date(), screenshotId: "s2", fanIndex: nil, fanIndexChange7d: nil, active30d: nil, activeChange7d: nil, netGain30d: nil, netGain7d: nil, unfollow30d: nil, unfollow7d: nil, revisit30d: nil, revisit7d: nil, sourceTop: "视频推荐", sourceTopShare: 0.767, sourceTopChange: "+228.6%", sourceSummary: "结论")
            let mergedA = FanInsightMerger.mergeAnalysis(base: baseA, incoming: incA)
            check(mergedA.fanIndex == 12000 && mergedA.active30d == 267 && mergedA.sourceTop == "视频推荐" && mergedA.netGain30d == 6, "粉丝合并：旧字段保留/新字段补齐", "idx=\(mergedA.fanIndex ?? -1) top=\(mergedA.sourceTop ?? "nil")")
            check(mergedA.sourceScreenshotIds == ["s1", "s2"], "粉丝合并：来源截图去重合并", "ids=\(mergedA.sourceScreenshotIds ?? [])")

            // L) 作品分析里新增字段的 key 字典
            check(OCRService.fieldLabel("avg_watch_time") == "平均播放时长(秒)" && OCRService.fieldLabel("followers_gained") == "涨粉数" && OCRService.fieldLabel("followers_lost") == "脱粉数", "字段字典：三项指标中文标签")
            check(OCRService.requiredKeys(for: "work_detail").contains("avg_watch_time") && OCRService.requiredKeys(for: "work_detail").contains("followers_gained") && OCRService.requiredKeys(for: "work_detail").contains("followers_lost"), "字段字典：单作品初始就要求三项指标")

            // 7) 合并逻辑：本地字段优先，AI 只补缺
            let localOnly = ScreenshotParseResult(schemaVersion: 1, screenType: "work_detail", fields: [ParsedField(key: "plays", value: "12000", raw: "1.2万", confidence: 0.86, ambiguity: 0, note: nil, bbox: nil)], candidates: nil, warnings: nil)
            let aiExtra = ScreenshotParseResult(schemaVersion: 1, screenType: "work_detail", fields: [
                ParsedField(key: "plays", value: "99999", raw: nil, confidence: 0.9, ambiguity: 0, note: nil, bbox: nil),
                ParsedField(key: "likes", value: "304", raw: nil, confidence: 0.9, ambiguity: 0, note: nil, bbox: nil)
            ], candidates: nil, warnings: nil)
            let merged = OCRService.merge(local: localOnly, ai: aiExtra)
            check(pv(merged, "plays") == "12000" && pv(merged, "likes") == "304", "解析合并：本地优先/AI 补缺", "plays=\(pv(merged, "plays") ?? "nil") likes=\(pv(merged, "likes") ?? "nil")")

            // 8) AI 输出解码宽容度：snake_case / 坏字段跳过 / 单字符串 warnings
            let aiJSON = """
            {"screen_type":"work_detail","fields":[{"key":"title","value":"别跑姐姐#声控男友","confidence":0.85,"ambiguity":1},{"broken":true},{"key":"likes","value":304,"confidence":"0.9"},{"key":"plays","value":"1.2万","confidence":0.9,"ambiguity":0}],"candidates":[{"key":"plays","values":["1.2万"]}],"warnings":"ok"}
            """
            let aiDecoded = try JSONDecoder().decode(ScreenshotParseResult.self, from: Data(aiJSON.utf8))
            check(aiDecoded.screenType == "work_detail", "AI解码：screen_type 兼容", "type=\(aiDecoded.screenType)")
            check(aiDecoded.fields.count == 3, "AI解码：坏字段跳过", "fields=\(aiDecoded.fields.map { $0.key })")
            check(aiDecoded.fields.first(where: { $0.key == "likes" })?.value == "304", "AI解码：数字转字符串", "likes=\(aiDecoded.fields.first(where: { $0.key == "likes" })?.value ?? "nil")")
            check(aiDecoded.warnings != nil && aiDecoded.candidates?.count == 1, "AI解码：warnings/candidates 容错", "warnings=\(aiDecoded.warnings ?? [])")

            // 截断修复：模拟 max_tokens 用尽，JSON 停在字段中间
            let truncated = "{\"screen_type\":\"work_detail\",\"fields\":[{\"key\":\"title\",\"value\":\"别跑姐姐\",\"confidence\":0.85,\"ambiguity\":0},{\"key\":\"plays\",\"value\":\"1.2万\",\"confidence\":0.9},{\"key\":\"publis"
            let repaired = AIClientJSON.repairTruncated(truncated)
            check(repaired != nil, "AI解码：截断 JSON 可修复", "repaired=\(repaired ?? "nil")")
            if let rep = repaired, let tr = try? JSONDecoder().decode(ScreenshotParseResult.self, from: Data(rep.utf8)) {
                check(tr.screenType == "work_detail" && tr.fields.contains(where: { $0.key == "title" && $0.value == "别跑姐姐" }), "AI解码：修复后保留完整字段", "fields=\(tr.fields.map { $0.key })")
            } else {
                check(false, "AI解码：修复后可解码", "rep=\(repaired ?? "nil")")
            }

            // 9) OCR 把一行多列合并成一个块时仍按列拆分数值
            let mergedBlocks: [OCRBlock] = [
                blk("作品数据详情", 0.36, 0.93, 0.28),
                blk("别跑姐姐#声控男友#氛围感配音#极品青受...", 0.2, 0.875, 0.76),
                blk("2026-12-30 21:19 发布", 0.2, 0.852, 0.32),
                blk("播放量 点赞量 评论量", 0.08, 0.625, 0.8),
                blk("1.2万 304 60", 0.08, 0.60, 0.8),
                blk("分享量 收藏量 弹幕量", 0.08, 0.57, 0.8),
                blk("183 52 0", 0.08, 0.545, 0.6),
                blk("完播率 2s跳出率", 0.08, 0.515, 0.6),
                blk("9.12 % 41.31 %", 0.08, 0.49, 0.6)
            ]
            let mg = ScreenshotParser.parse(blocks: mergedBlocks)
            check(mg.screenType == "work_detail", "合并行：类型", "type=\(mg.screenType)")
            check(pnum(mg, "plays") == 12000 && pnum(mg, "likes") == 304 && pnum(mg, "comments") == 60, "合并行：第一行三列数值", "plays=\(pnum(mg, "plays") ?? -1) likes=\(pnum(mg, "likes") ?? -1) comments=\(pnum(mg, "comments") ?? -1)")
            check(pnum(mg, "shares") == 183 && pnum(mg, "collects") == 52 && pnum(mg, "danmaku") == 0, "合并行：第二行三列数值", "shares=\(pnum(mg, "shares") ?? -1) collects=\(pnum(mg, "collects") ?? -1) danmaku=\(pnum(mg, "danmaku") ?? -1)")
            check(abs((pnum(mg, "completion_rate") ?? 0) - 0.0912) < 0.0001 && abs((pnum(mg, "bounce_rate_2s") ?? 0) - 0.4131) < 0.0001, "合并行：百分比列", "comp=\(pnum(mg, "completion_rate") ?? -1) bounce=\(pnum(mg, "bounce_rate_2s") ?? -1)")

            // 10) 粉丝分析：合并块的卡片三列、tooltip 分行精确值、结论跨行拼接
            let mergedFanBlocks: [OCRBlock] = [
                blk("基础数据", 0.06, 0.84, 0.14),
                blk("粉丝指数 30日互动粉丝 30日净增粉丝", 0.06, 0.81, 0.86),
                blk("1.2万 267 6", 0.06, 0.785, 0.8),
                blk("近7日0.03% 近7日-0.74% 7日净增4", 0.06, 0.762, 0.9),
                blk("12-31", 0.55, 0.52, 0.1),
                blk("粉丝指数 11751", 0.55, 0.495, 0.3),
                blk("关注来源", 0.06, 0.38, 0.12),
                blk("你的粉丝关注来源通过视频推荐的方式增长显著，通过视", 0.06, 0.335, 0.84),
                blk("频详情页的方式下降明显。", 0.06, 0.31, 0.6),
                blk("视频推荐 76.7% +228.6%", 0.06, 0.27, 0.7)
            ]
            let f2grid = ScreenshotParser.parse(blocks: mergedFanBlocks)
            check(pnum(f2grid, "fan_index") == 11751, "合并行：tooltip 精确粉丝数", "idx=\(pnum(f2grid, "fan_index") ?? -1)")
            check(pnum(f2grid, "fan_active_30d") == 267 && pnum(f2grid, "fan_net_gain_30d") == 6 && pnum(f2grid, "fan_net_gain_7d") == 4, "合并行：粉丝卡片三列", "active=\(pnum(f2grid, "fan_active_30d") ?? -1) net=\(pnum(f2grid, "fan_net_gain_30d") ?? -1) n7=\(pnum(f2grid, "fan_net_gain_7d") ?? -1)")
            check(abs((pnum(f2grid, "fan_active_change_7d") ?? 0) + 0.0074) < 0.0001, "合并行：多列变化小字按列对齐", "change=\(pnum(f2grid, "fan_active_change_7d") ?? -1)")
            check((pv(f2grid, "fan_source_summary") ?? "").contains("视频详情页"), "粉丝分析：结论跨行拼接", "summary=\(pv(f2grid, "fan_source_summary") ?? "nil")")

            // 11) 连字符归一化与单块城市/兴趣拆分
            let portraitDashBlocks: [OCRBlock] = [
                blk("粉丝画像", 0.38, 0.88, 0.14),
                blk("核心结论", 0.06, 0.86, 0.12), blk("近期<23粉丝群体占比较大", 0.06, 0.83, 0.7),
                blk("性别", 0.06, 0.78, 0.08),
                blk("男 27%", 0.06, 0.72, 0.1), blk("女 73%", 0.28, 0.72, 0.1),
                blk("年龄", 0.06, 0.67, 0.08),
                blk("<23粉丝人数最多", 0.06, 0.645, 0.24),
                blk("<23 24–30 31–40 41–50 >50", 0.12, 0.48, 0.8),
                blk("城市", 0.06, 0.42, 0.08),
                blk("广东粉丝人数最多", 0.06, 0.395, 0.24),
                blk("广东 山东 江苏 河北 河南 浙江 四川", 0.12, 0.24, 0.8)
            ]
            let pdDash = ScreenshotParser.parse(blocks: portraitDashBlocks)
            check(pv(pdDash, "fan_age_list") == "<23/24-30/31-40/41-50/>50", "en dash：年龄区间归一化", "ages=\(pv(pdDash, "fan_age_list") ?? "nil")")
            check(pv(pdDash, "fan_city_list") == "广东/山东/江苏/河北/河南/浙江/四川", "单块：城市列表拆分", "cities=\(pv(pdDash, "fan_city_list") ?? "nil")")

            let interestBlocksMerged: [OCRBlock] = [
                blk("粉丝兴趣", 0.65, 0.88, 0.14),
                blk("核心结论", 0.06, 0.83, 0.12), blk("近期全部粉丝关注随拍最多", 0.06, 0.80, 0.6),
                blk("随拍是粉丝最感兴趣的", 0.06, 0.725, 0.4),
                blk("随拍 二次元 游戏 剧情 明星 时尚 动物", 0.12, 0.54, 0.8),
                blk("全部粉丝常搜的词", 0.06, 0.42, 0.3),
                blk("民国风 查看热词", 0.06, 0.38, 0.2), blk("568", 0.06, 0.355, 0.08),
                blk("少帅 查看热词", 0.06, 0.32, 0.2), blk("478", 0.06, 0.295, 0.08)
            ]
            let intr = ScreenshotParser.parse(blocks: interestBlocksMerged)
            check(pv(intr, "fan_interest_list") == "随拍/二次元/游戏/剧情/明星/时尚/动物", "单块：兴趣列表拆分", "list=\(pv(intr, "fan_interest_list") ?? "nil")")
            check(pv(intr, "fan_search_1") == "民国风 568" && pv(intr, "fan_search_2") == "少帅 478", "粉丝兴趣：常搜词解析", "s1=\(pv(intr, "fan_search_1") ?? "nil") s2=\(pv(intr, "fan_search_2") ?? "nil")")

            // MARK: 高低作品对比（独立样本库）
            let cdb = try makeComparisonDB()
            let cs = ComparisonService(db: cdb)
            let cmp = try cs.analyze(periodDays: 30)
            check(cmp.high.workId == "cmp-high", "对比：自动选出高质量作品", "high=\(cmp.high.workId) title=\(cmp.high.title)")
            check(cmp.low.workId == "cmp-low", "对比：自动选出低质量作品", "low=\(cmp.low.workId) title=\(cmp.low.title)")
            check(cmp.poolSize == 6 && cmp.excludedRecentCount == 1, "对比：样本量与排除新作品", "pool=\(cmp.poolSize) excluded=\(cmp.excludedRecentCount)")
            check(cmp.highScore.index > 150 && cmp.lowScore.index < 60, "对比：综合指数", "high=\(String(format: "%.1f", cmp.highScore.index)) low=\(String(format: "%.1f", cmp.lowScore.index))")
            if let pm = cmp.metrics.first(where: { $0.key == "plays" }) {
                check(pm.verdict.contains("62.5"), "对比：播放倍数", "verdict=\(pm.verdict) high=\(pm.highText) low=\(pm.lowText)")
            } else {
                check(false, "对比：播放指标存在", "missing")
            }
            check(cmp.metrics.contains(where: { $0.key == "engage_rate" }) && cmp.metrics.contains(where: { $0.key == "follow_rate" }) && cmp.metrics.contains(where: { $0.key == "completion_rate" }), "对比：互动/涨粉/完播指标行", "metrics=\(cmp.metrics.map { $0.key })")
            if let sceneF = cmp.factors.first(where: { $0.dimension == "场景" }) {
                check(sceneF.different && sceneF.note.contains("粘人小狗") && sceneF.note.contains("年下弟弟"), "对比：场景差异因子", sceneF.note)
                check(sceneF.evidence?.contains("n=") == true, "对比：内容维度带样本量", sceneF.evidence ?? "nil")
            } else {
                check(false, "对比：场景因子存在", "missing")
            }
            check(cmp.factors.first(where: { $0.dimension == "发布时段" })?.different == true, "对比：发布时段差异")
            let cmpCats = cmp.reasons.map { $0.category }
            check(cmp.reasons.count >= 3 && cmpCats.first == "流量", "对比：归因排序（流量居首）", "cats=\(cmpCats)")
            check(cmpCats.contains("互动") && cmpCats.contains("涨粉") && cmpCats.contains("完播"), "对比：互动/涨粉/完播归因", "cats=\(cmpCats)")
            check(cmp.actions.count >= 4, "对比：可执行建议", "actions=\(cmp.actions.count)")
            check(cmp.caveats.contains(where: { $0.contains("排除") || $0.contains("不足 24 小时") }), "对比：样本局限说明", "caveats=\(cmp.caveats.count)")
            check(cmp.headline.contains("综合指数最高") && cmp.headline.contains("播放"), "对比：一句话结论", cmp.headline)
            check(cmp.confidence > 0 && cmp.confidence <= 0.6, "对比：置信度上限", "conf=\(cmp.confidence)")
            let cmpEncoded = JSONCoding.encode(cmp)
            let cmpDecoded = JSONCoding.decode(WorkComparison.self, from: cmpEncoded)
            check(cmpDecoded?.high.workId == "cmp-high" && cmpDecoded?.low.workId == "cmp-low" && cmpDecoded?.metrics.count == cmp.metrics.count, "对比：结果 JSON 往返", "ok=\(cmpDecoded != nil)")
            // AI 结果宽松解码
            let cmpAIJSON = "{\"summary\":\"测试结论\",\"reasons\":[{\"title\":\"播放差距\",\"detail\":\"高作品播放远高于低作品\",\"evidence\":\"50000 vs 800\",\"confidence\":0.6}],\"actions\":[\"复刻结构\"],\"caveats\":[\"仅两条作品\"]}"
            let cmpAI = JSONCoding.decode(ComparisonAIResult.self, from: cmpAIJSON)
            check(cmpAI?.summary == "测试结论" && cmpAI?.reasons?.count == 1 && cmpAI?.actions?.count == 1 && cmpAI?.caveats?.count == 1, "对比：AI 结果宽松解码", "ai=\(cmpAI?.summary ?? "nil")")
            // 未配置 AI 不生成、不落库
            do {
                _ = try await cs.generateAIReport(comparison: cmp, ai: AIService(db: cdb, settings: .default))
                check(false, "对比：未配置AI不生成", "不应成功")
            } catch {
                check(true, "对比：未配置AI不生成", "\(error.localizedDescription)")
            }
            check(try cs.latestReport() == nil, "对比：未配置AI无报告落库")
            // 报告落库与回读
            let cmpReport = ComparisonReport(id: ID.new(), createdAt: Date(), periodDays: 30, poolSize: cmp.poolSize,
                                             highWorkId: cmp.high.workId, lowWorkId: cmp.low.workId,
                                             localJson: cmpEncoded, aiJson: cmpAI.map { JSONCoding.encode($0) },
                                             confidence: cmp.confidence, sampleSize: cmp.sampleSize,
                                             modelVersion: "deepseek-chat", aiUsed: true)
            try ComparisonRepo(db: cdb).save(cmpReport)
            let cmpLatest = try cs.latestReport()
            check(cmpLatest?.highWorkId == "cmp-high" && cmpLatest?.lowWorkId == "cmp-low" && cmpLatest?.aiUsed == true && cmpLatest?.localJson == cmpEncoded, "对比：报告落库与回读", "id=\(cmpLatest?.id ?? "nil")")
            // 空库拒算
            let cmpEmptyPath = "/tmp/yinyu-linux-check-compare-empty.sqlite"
            try? FileManager.default.removeItem(atPath: cmpEmptyPath)
            let cmpEmpty = try SQLiteDatabase(path: cmpEmptyPath)
            try Migrations.migrate(cmpEmpty)
            do {
                _ = try ComparisonService(db: cmpEmpty).analyze(periodDays: 30)
                check(false, "对比：空库拒算", "不应成功")
            } catch {
                check(true, "对比：空库拒算", "\(error.localizedDescription)")
            }

            // MARK: AI 文案库（v2.0）
            let cls = CopyLibraryService(db: db)
            let insight = try cls.buildInsight()
            check(insight.workCount == 12 && insight.topTopics.contains(where: { $0.topic == "晚安" }), "文案库：历史依据读取（作品+话题）", "works=\(insight.workCount) topics=\(insight.topTopics.map { $0.topic })")
            check(insight.promptBlock.contains("作品11") && insight.promptBlock.contains("#晚安") && insight.promptBlock.contains("历史作品"), "文案库：提示词摘要含历史作品与话题", "len=\(insight.promptBlock.count)")
            let aiItems = [
                CopyLibraryAIItem(title: "参考一", body: "正文一", topics: ["撒娇", "#晚安", "撒娇"], direction: "延续爆款", rationale: "引用作品11", scene: "粘人小狗", emotion: "撒娇", durationSec: 300),
                CopyLibraryAIItem(title: "  ", body: "空标题应跳过", topics: nil, direction: nil, rationale: nil, scene: nil, emotion: nil, durationSec: nil),
                CopyLibraryAIItem(title: "参考二", body: "正文二", topics: nil, direction: nil, rationale: nil, scene: nil, emotion: nil, durationSec: nil)
            ]
            let made = CopyLibraryService.makeDrafts(items: aiItems, count: 5, batchId: "batch-test")
            check(made.count == 2, "文案库：跳过空标题条目", "count=\(made.count)")
            check(made.first?.topics == ["#撒娇", "#晚安"] && made.first?.durationSec == 180, "文案库：话题补#去重与时长上限", "topics=\(made.first?.topics ?? []) dur=\(made.first?.durationSec ?? -1)")
            check(made.last?.direction == "参考方向" && made.last?.durationSec == 30, "文案库：缺省方向与时长", "dir=\(made.last?.direction ?? "nil") dur=\(made.last?.durationSec ?? -1)")
            let draftRepo = CopyDraftRepo(db: db)
            for d in made { try draftRepo.save(d) }
            let firstDraftId = made[0].id
            let edited = try cls.updateDraft(id: firstDraftId, title: "  改写后的标题 ", body: " 改写正文 ", topicsText: "妈妈 晚安", direction: "", status: "ready")
            check(edited.title == "改写后的标题" && edited.topics == ["#妈妈", "#晚安"] && edited.status == "ready" && edited.direction == "参考方向", "文案库：自行改写并保存", "title=\(edited.title) topics=\(edited.topics) status=\(edited.status)")
            var emptyRejected = false
            do {
                _ = try cls.updateDraft(id: firstDraftId, title: "  ", body: "正文", topicsText: "", direction: "", status: "draft")
            } catch { emptyRejected = true }
            check(emptyRejected, "文案库：空标题被拒绝")
            check(try cls.allDrafts().count == 2, "文案库：列表读取", "count=\(try cls.allDrafts().count)")
            let converted = try cls.convertToScript(draftId: firstDraftId)
            check(converted.title == "改写后的标题" && converted.source == "copy_library" && converted.topics == ["#妈妈", "#晚安"], "文案库：转为脚本", "title=\(converted.title) source=\(converted.source)")
            check(try cls.allDrafts().first(where: { $0.id == firstDraftId })?.status == "used", "文案库：转脚本后标记已用")
            try cls.setFavorite(id: firstDraftId, value: true)
            check(try cls.allDrafts().first(where: { $0.id == firstDraftId })?.isFavorite == true, "文案库：收藏")
            try cls.delete(id: firstDraftId)
            check(try cls.allDrafts().contains(where: { $0.id == firstDraftId }) == false, "文案库：删除后不再显示")
            let aiLibJSON = "{\"items\":[{\"title\":\"T\",\"content\":\"正文字段\",\"topics\":\"撒娇 晚安\",\"duration_sec\":\"45\"},\"bad\",{\"title\":\"T2\",\"body\":\"B2\"}]}"
            let decodedLib = try JSONDecoder().decode(CopyLibraryAIResult.self, from: Data(aiLibJSON.utf8))
            check(decodedLib.items?.count == 2 && decodedLib.items?.first?.body == "正文字段" && decodedLib.items?.first?.durationSec == 45 && decodedLib.items?.first?.topics?.count == 2, "文案库：AI结果宽松解码", "items=\(decodedLib.items?.count ?? -1) body=\(decodedLib.items?.first?.body ?? "nil")")
            do {
                _ = try await cls.generateDrafts(count: 3, focus: "", extra: "", ai: AIService(db: db, settings: .default))
                check(false, "文案库：未配置AI不生成", "不应成功")
            } catch {
                check(true, "文案库：未配置AI不生成", "\(error.localizedDescription)")
            }
            check(try cls.allDrafts().count == 1, "文案库：未配置AI不落库", "count=\(try cls.allDrafts().count)")
            let emptyCopyDBPath = "/tmp/yinyu-linux-check-copy-empty.sqlite"
            try? FileManager.default.removeItem(atPath: emptyCopyDBPath)
            let emptyCopyDB = try SQLiteDatabase(path: emptyCopyDBPath)
            try Migrations.migrate(emptyCopyDB)
            var noHistoryRejected = false
            do {
                _ = try CopyLibraryService(db: emptyCopyDB).buildInsight()
            } catch { noHistoryRejected = true }
            check(noHistoryRejected, "文案库：无历史作品时拒生成")
            try BackupService(db: db).clearBusinessData()
            check(try CopyDraftRepo(db: db).fetchAll().isEmpty, "文案库：清空业务数据时一并清理")

            // MARK: v2.3 开屏动画与背景音乐同步逻辑（SplashPlan）
            check(SplashPlan.fallbackDuration == 9.45 && abs(SplashPlan.fallbackDuration - 9.45) < 0.0001, "开屏：兜底时长与视频一致", "\(SplashPlan.fallbackDuration)")
            check(SplashPlan.progress(elapsed: 0, duration: 9.45) == 0 && abs(SplashPlan.progress(elapsed: 4.725, duration: 9.45) - 0.5) < 0.0001, "开屏：进度随时间线性映射")
            check(SplashPlan.progress(elapsed: 9.45, duration: 9.45) == 1 && SplashPlan.progress(elapsed: 12, duration: 9.45) == 1 && SplashPlan.progress(elapsed: -1, duration: 9.45) == 0, "开屏：进度钳制在 0...1")
            check(SplashPlan.progress(elapsed: 1, duration: 0) == 1 && SplashPlan.progress(elapsed: 1, duration: .nan) == 1, "开屏：异常时长兜底完成")
            check(SplashPlan.reveal(0.1, start: 0.2, end: 0.4) == 0 && SplashPlan.reveal(0.5, start: 0.2, end: 0.4) == 1 && SplashPlan.reveal(0.3, start: 0.2, end: 0.4) > 0.8, "开屏：区间揭示缓动（easeOutCubic）")
            check(SplashPlan.exitOpacity(0.5) == 1 && SplashPlan.exitOpacity(1.0) == 0 && abs(SplashPlan.exitOpacity(0.97) - 0.5) < 0.0001, "开屏：结尾淡出 0.94→1 到 0", "\(SplashPlan.exitOpacity(0.97))")
            check(SplashPlan.visibleCharacterCount(SplashPlan.welcome, p: 0) == 0 && SplashPlan.visibleCharacterCount(SplashPlan.welcome, p: 1) == SplashPlan.welcome.count && SplashPlan.visibleText(SplashPlan.welcome, p: 1) == SplashPlan.welcome, "开屏：欢迎语打字机首尾", "count=\(SplashPlan.welcome.count)")
            let midTyped = SplashPlan.visibleText(SplashPlan.welcome, p: 0.3)
            check(SplashPlan.welcome.hasPrefix(midTyped) && midTyped.count > 0 && midTyped.count < SplashPlan.welcome.count, "开屏：欢迎语中途部分显示", "mid=\(midTyped)")
            check(SplashPlan.hudReveal(0, p: 0.24) == 0 && SplashPlan.hudReveal(2, p: 0.62) == 1 && SplashPlan.hudReveal(0, p: 0.3) > 0, "开屏：三条 HUD 依次点亮")
            check(SplashPlan.stageText(0.1) == "正在启动核心服务" && SplashPlan.stageText(0.3) == "正在加载截图识别引擎" && SplashPlan.stageText(0.6) == "正在连接 AI 分析链路" && SplashPlan.stageText(0.8) == "正在校准工作台界面" && SplashPlan.stageText(0.97) == "工作台已就绪", "开屏：状态文案随进度切换")
            check(SplashPlan.waveform.count == 90 && (SplashPlan.waveform.max() ?? 0) <= 1.0 && (SplashPlan.waveform.min() ?? 1) >= 0.0, "开屏：真实音频波形 90 段归一化", "n=\(SplashPlan.waveform.count)")
            check(SplashPlan.resample(SplashPlan.waveform, count: 30).count == 30 && SplashPlan.resample(SplashPlan.waveform, count: 0).isEmpty, "开屏：波形重采样边界")
            check(SplashPlan.isBarPlayed(index: 0, count: 90, progress: 0.5) && !SplashPlan.isBarPlayed(index: 80, count: 90, progress: 0.5) && !SplashPlan.isBarPlayed(index: 0, count: 90, progress: 0), "开屏：波形按进度点亮")
            check(SplashPlan.staticPreviewProgress > 0.6 && SplashPlan.staticPreviewProgress < 0.94 && SplashPlan.exitOpacity(SplashPlan.staticPreviewProgress) == 1, "开屏：UI 测试定格进度不触发淡出")
            check(SplashPlan.brand == "音羽陪跑" && SplashPlan.watermark == "本软件由然羽工作室独家授权" && SplashPlan.welcome == "欢迎登录音羽陪跑账号运营分析工作台", "开屏：品牌/水印/欢迎语文案")
            check(SplashPlan.audioURL() == nil, "开屏：Linux 无资源包时安全返回 nil（真机由 Bundle 提供 m4a）")

            // MARK: v2.4 关于卡片 / AI 版权与数据声明 / 隐私介绍（LegalContent）
            check(LegalContent.appName == "音羽陪跑账号分析" && LegalContent.internalUse == "仅供内部使用" && LegalContent.licenseLine == "本软件由然羽工作室独家授权" && LegalContent.rightsLine == "最终解释权归然羽工作室所有", "关于：品牌/内部使用/授权/解释权文案")
            check(LegalContent.versionShort == "v2.4" && LegalContent.versionText == "版本 2.4 (13)", "关于：版本号读取与兜底", "\(LegalContent.versionText)")
            check(LegalContent.aiCopyrightSections.count == 6 && LegalContent.aiCopyrightSections.allSatisfy { !$0.title.isEmpty && !$0.paragraphs.isEmpty }, "AI 声明：六节结构完整且无空段落", "n=\(LegalContent.aiCopyrightSections.count)")
            let aiPlain = LegalContent.plainText(LegalContent.aiCopyrightSections)
            check(aiPlain.contains("著作权") && aiPlain.contains("生成式人工智能") && aiPlain.contains("人工智能生成内容标识") && aiPlain.contains("最终解释权归然羽工作室所有"), "AI 声明：著作权/生成式 AI/标识义务/解释权条款")
            check(aiPlain.contains("不得复制、修改、反编译") && aiPlain.contains("不发送截图原图") && aiPlain.contains("不构成任何收益承诺") && aiPlain.contains("不发送账号密码"), "AI 声明：授权边界/不发送原图/免责声明")
            check(LegalContent.privacySections.count == 8 && LegalContent.privacySections.allSatisfy { !$0.title.isEmpty && !$0.paragraphs.isEmpty }, "隐私介绍：八节结构完整", "n=\(LegalContent.privacySections.count)")
            let privacyPlain = LegalContent.plainText(LegalContent.privacySections)
            check(privacyPlain.contains("Keychain") && privacyPlain.contains("PBKDF2-HMAC-SHA256") && privacyPlain.contains("不发送截图原图") && privacyPlain.contains("不发送账号密码"), "隐私介绍：存储方式与联网发送边界")
            check(privacyPlain.contains("不申请麦克风、相机、定位") && privacyPlain.contains("清空全部业务数据") && privacyPlain.contains("卸载 App") && privacyPlain.contains("Screenshots 目录"), "隐私介绍：权限/清空/卸载与截图副本说明")

            // 空数据库应明确报错而不是编造
            let emptyPath = "/tmp/yinyu-linux-check-empty.sqlite"
            try? FileManager.default.removeItem(atPath: emptyPath)
            let edb = try SQLiteDatabase(path: emptyPath)
            try Migrations.migrate(edb)
            do {
                _ = try GrowthService(db: edb).analyze(periodDays: 30)
                check(false, "空数据增长分析报错", "不应成功")
            } catch {
                check(true, "空数据增长分析报错", "\(error.localizedDescription)")
            }

            // 样本不足时必须拒算
            _ = try? db.run("DELETE FROM metric_snapshots")
            _ = try? db.run("DELETE FROM works")
            do {
                _ = try await ps.predict(draft: draft)
                check(false, "样本不足拒算", "不应成功")
            } catch {
                check(true, "样本不足拒算", "\(error.localizedDescription)")
            }

            print("\nRESULT pass=\(pass) fail=\(fail)")
            exit(fail == 0 ? 0 : 1)
        } catch {
            print("FATAL \(error)")
            exit(2)
        }
    }
}
