import XCTest
@testable import YinyuAccount

final class CoreLogicTests: XCTestCase {

    private func makeDB() throws -> SQLiteDatabase {
        let path = NSTemporaryDirectory() + "yinyu-test-\(UUID().uuidString).sqlite"
        let db = try SQLiteDatabase(path: path)
        try Migrations.migrate(db)
        return db
    }

    func testMigrationsAndAuth() throws {
        let db = try makeDB()
        let tables = try db.query("SELECT name FROM sqlite_master WHERE type='table'")
        XCTAssertGreaterThanOrEqual(tables.count, 20, "迁移应建出 20 张表（含增长报告表）")
        XCTAssertEqual(db.userVersion, 2, "迁移版本应为 v2")
        let growthTable = try db.query("SELECT name FROM sqlite_master WHERE type='table' AND name='growth_reports'")
        XCTAssertFalse(growthTable.isEmpty, "growth_reports 表应存在")

        try AuthService.seedDefaultUserIfNeeded(db)
        let auth = AuthService(db: db)
        XCTAssertTrue(auth.login(username: AuthService.defaultUsername, password: "1219962997"), "默认账号应能登录")
        XCTAssertFalse(auth.login(username: AuthService.defaultUsername, password: "wrong-pass"), "错误密码应被拒绝")
        auth.logout()
        XCTAssertFalse(AuthService.hasValidSession())
    }

    func testPredictionAndSettlement() async throws {
        let db = try makeDB()
        let workRepo = WorkRepo(db: db)
        let snapRepo = SnapshotRepo(db: db)
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        let playsList = [8000, 12000, 15000, 22000, 26000, 30000, 42000, 55000, 61000, 80000, 95000, 120000]
        for (i, p) in playsList.enumerated() {
            let w = Work(id: "w\(i)", platformWorkId: nil, title: "作品\(i)", dedupeKey: "dk\(i)",
                         publishTime: base.addingTimeInterval(Double(i) * 86400 + 19 * 3600),
                         durationSec: 25, topics: ["#晚安"], scene: "声控男友", emotion: "温柔",
                         openingStyle: "耳边低语", coverText: nil, scriptId: nil, source: "manual",
                         createdAt: base, updatedAt: base, deletedAt: nil)
            try workRepo.save(w)
            try snapRepo.insert(MetricSnapshot(id: "s\(i)", workId: w.id, capturedAt: base, plays: p,
                                               likes: p / 20, comments: p / 200, shares: p / 400, collects: p / 100,
                                               followersGained: p / 150, followersLost: 1, completionRate: 0.32,
                                               avgWatchSec: 8.0, source: "manual", screenshotId: nil,
                                               fieldConfidence: 1.0, isCurrent: true))
        }

        let ks = KnowledgeService(db: db)
        let count = try ks.rebuild()
        XCTAssertGreaterThan(count, 0, "知识库应生成经验条目")
        let relevant = try ks.relevantKnowledge(scene: "声控男友", emotion: "温柔", topics: ["晚安"])
        XCTAssertFalse(relevant.isEmpty, "应能检索到账号记忆")

        let ps = PredictionService(db: db)
        let draft = PredictionDraft(title: "新作品", topics: ["#晚安"], publishTime: base, durationSec: 25,
                                    scene: "声控男友", emotion: "温柔", scriptId: nil)
        let pred = try await ps.predict(draft: draft)
        XCTAssertEqual(pred.sampleSize, 12)
        let low = try XCTUnwrap(pred.playsLow)
        let high = try XCTUnwrap(pred.playsHigh)
        XCTAssertLessThanOrEqual(low, high)

        let actual = MetricSnapshot(id: "sa", workId: "wNew", capturedAt: Date(), plays: 30000,
                                    likes: 1500, comments: 150, shares: 75, collects: 300,
                                    followersGained: 200, followersLost: 1, completionRate: 0.3,
                                    avgWatchSec: 8.0, source: "manual", screenshotId: nil,
                                    fieldConfidence: 1.0, isCurrent: true)
        let settled = try ps.settle(predictionId: pred.id, workId: "wNew", snapshot: actual)
        XCTAssertTrue(settled.hitInRangeJson.contains("plays"))
        let track = try ps.trackRecord()
        XCTAssertEqual(track.settledCount, 1)
        XCTAssertFalse(track.byLevel.isEmpty)
    }

    func testGrowthAnalysisGoalAndPersistence() async throws {
        let db = try makeDB()
        let workRepo = WorkRepo(db: db)
        let snapRepo = SnapshotRepo(db: db)
        let now = Date()
        let titles = ["姐姐今天只许想我", "睡前耳边哄哄你", "再黏我一分钟好不好", "下班后只想听你声音", "把耳朵借给我一下",
                      "撒娇是蓄谋已久", "只听你一个人的话", "今天也要黏着你", "把晚安说给你听", "一个拥抱够不够"]

        func add(_ i: Int, scene: String, emotion: String, opening: String, hour: Int, duration: Int,
                 title: String, topics: [String], plays: Int, followRate: Double, engage: Double, daysAgo: Int) throws {
            var comps = Calendar.current.dateComponents([.year, .month, .day], from: now)
            comps.hour = hour
            comps.minute = 0
            comps.second = 0
            let day = try XCTUnwrap(Calendar.current.date(from: comps))
            let publish = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: -daysAgo, to: day))
            let wid = "gw\(i)"
            try workRepo.save(Work(id: wid, platformWorkId: nil, title: title, dedupeKey: "gdk\(i)",
                                   publishTime: publish, durationSec: duration, topics: topics.map { "#\($0)" },
                                   scene: scene, emotion: emotion, openingStyle: opening, coverText: nil,
                                   scriptId: nil, source: "manual", createdAt: publish, updatedAt: publish, deletedAt: nil))
            let likes = Int(Double(plays) * engage * 0.8)
            let comments = Int(Double(plays) * engage * 0.1)
            let shares = Int(Double(plays) * engage * 0.05)
            let collects = Int(Double(plays) * engage * 0.25)
            let gained = max(1, Int(Double(plays) * followRate))
            try snapRepo.insert(MetricSnapshot(id: "gs\(i)", workId: wid, capturedAt: now, plays: plays,
                                               likes: likes, comments: comments, shares: shares, collects: collects,
                                               followersGained: gained, followersLost: 1, completionRate: 0.35,
                                               avgWatchSec: 10, source: "manual", screenshotId: nil,
                                               fieldConfidence: 1.0, isCurrent: true))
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

        let service = GrowthService(db: db)
        let analysis = try service.analyze(periodDays: 30)
        XCTAssertEqual(analysis.sampleSize, 16)
        XCTAssertEqual(analysis.funnel.stages.count, 4)
        let follow = try XCTUnwrap(analysis.funnel.stages.first(where: { $0.key == "follow" }))
        let followRate = try XCTUnwrap(follow.rate)
        XCTAssertGreaterThan(followRate, 0.005)
        XCTAssertNil(analysis.funnel.bottleneckKey, "高互动高涨粉样本应判定为转化链路健康")
        XCTAssertNotNil(analysis.comparison)

        // 爆款基因
        let oppGene = try XCTUnwrap(analysis.followGenes.factors.first(where: { $0.dimension == "场景" && $0.value == "氛围感独白" }))
        XCTAssertGreaterThan(oppGene.lift, 1.15)
        XCTAssertEqual(oppGene.sampleSize, 2)
        let lowGene = try XCTUnwrap(analysis.followGenes.factors.first(where: { $0.dimension == "场景" && $0.value == "年下弟弟" }))
        XCTAssertLessThan(lowGene.lift, 0.2)

        // 热力图
        XCTAssertEqual(analysis.heatmap.cells.count, 28)
        let bestSlot = try XCTUnwrap(analysis.heatmap.bestSlots.first)
        XCTAssertEqual(bestSlot.bucket, .evening)
        XCTAssertFalse(analysis.heatmap.statements.isEmpty)

        // 选题矩阵
        XCTAssertEqual(analysis.matrix.cells.count, 3)
        let firstCell = try XCTUnwrap(analysis.matrix.cells.first)
        XCTAssertEqual(firstCell.scene, "氛围感独白")
        XCTAssertEqual(firstCell.tag, "高潜机会")
        XCTAssertGreaterThan(firstCell.performanceIndex, 105)

        // 本地增长方案
        XCTAssertEqual(analysis.plan.actions.count, 7)
        XCTAssertGreaterThanOrEqual(analysis.plan.ideas.count, 3)
        XCTAssertEqual(analysis.plan.schedule.count, 3)
        XCTAssertFalse(analysis.plan.risks.isEmpty)

        // 涨粉目标
        try StatsService(db: db).setAccountFollowers(1000)
        try service.saveGoal(GrowthGoal(targetFollowersGain: 500, deadline: now.addingTimeInterval(30 * 86400),
                                        baseFollowers: 1000, createdAt: now))
        try StatsService(db: db).setAccountFollowers(1250)
        let progress = try XCTUnwrap(try service.goalProgress())
        let progressValue = try XCTUnwrap(progress.progress)
        XCTAssertEqual(progressValue, 0.5, accuracy: 0.001)
        XCTAssertNotNil(progress.actualDaily)
        try service.saveGoal(nil)
        XCTAssertNil(try service.loadGoal())

        // 未配置 AI 时应明确抛错，不落库
        do {
            _ = try await service.generateAIReport(analysis: analysis, periodDays: 30,
                                                   ai: AIService(db: db, settings: .default))
            XCTFail("未配置 AI 不应生成增长报告")
        } catch {
            XCTAssertNil(try service.latestReport())
        }

        // 报告持久化
        let report = GrowthReport(id: "gr-test", createdAt: now, periodDays: 30,
                                  localJson: JSONCoding.encode(analysis.plan), aiJson: "{}",
                                  confidence: analysis.confidence, sampleSize: analysis.sampleSize,
                                  modelVersion: "test-model", aiUsed: true)
        try GrowthRepo(db: db).save(report)
        XCTAssertEqual(try service.latestReport()?.id, "gr-test")
        XCTAssertEqual(JSONCoding.decode(LocalGrowthPlan.self, from: report.localJson)?.actions.count, 7)

        // 空数据应报错而不是编造
        let emptyDB = try makeDB()
        XCTAssertThrowsError(try GrowthService(db: emptyDB).analyze(periodDays: 30))
    }
}
