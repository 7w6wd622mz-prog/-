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

    static func main() async {
        do {
            let path = "/tmp/yinyu-linux-check.sqlite"
            try? FileManager.default.removeItem(atPath: path)
            let db = try SQLiteDatabase(path: path)
            try Migrations.migrate(db)
            let tables = try db.query("SELECT name FROM sqlite_master WHERE type='table'")
            check(tables.count >= 20, "迁移建表", "tables=\(tables.count)")
            check(db.userVersion == 2, "迁移版本", "version=\(db.userVersion)")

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
