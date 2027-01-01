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
        XCTAssertGreaterThanOrEqual(tables.count, 22, "迁移应建出 22 张表（含增长报告、高低对比与文案库表）")
        XCTAssertEqual(db.userVersion, 4, "迁移版本应为 v4")
        let growthTable = try db.query("SELECT name FROM sqlite_master WHERE type='table' AND name='growth_reports'")
        XCTAssertFalse(growthTable.isEmpty, "growth_reports 表应存在")
        let compareTable = try db.query("SELECT name FROM sqlite_master WHERE type='table' AND name='work_comparisons'")
        XCTAssertFalse(compareTable.isEmpty, "work_comparisons 表应存在")
        let copyDraftTable = try db.query("SELECT name FROM sqlite_master WHERE type='table' AND name='copy_drafts'")
        XCTAssertFalse(copyDraftTable.isEmpty, "copy_drafts 表应存在")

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

    func testCopyFeaturePredictionAndManualSettlement() async throws {
        // 1. 文案综合评估：高结构文案应得高分并上调区间系数
        let highCopy = "姐姐，今天有没有想我呀？睡前把耳朵借给我好不好，我压低声音，只哄你一个人。听完记得在评论区告诉我，你最喜欢哪一句。如果喜欢，记得点个关注，下次更新不迷路。明天继续陪你，晚安。"
        let high = try XCTUnwrap(CopyFeatureAnalyzer.analyze(
            title: "睡前只哄你一个人", copyText: highCopy, topics: ["#撒娇", "#晚安"],
            scene: "粘人小狗", emotion: "撒娇", durationSec: 30))
        XCTAssertGreaterThanOrEqual(high.score, 70, "完整文案结构分应较高")
        XCTAssertGreaterThan(high.factor, 1.0, "高结构文案应小幅上调区间")
        XCTAssertLessThanOrEqual(high.factor, 1.12, "文案系数应保持保守上限")
        XCTAssertTrue(high.applied)

        let lowCopy = "今天天气不错，我随便说两句，也没什么特别的意思，就这样吧。"
        let low = try XCTUnwrap(CopyFeatureAnalyzer.analyze(
            title: "随便说说", copyText: lowCopy, topics: [],
            scene: "粘人小狗", emotion: "撒娇", durationSec: 45))
        XCTAssertLessThan(low.score, high.score, "低结构文案得分应明显更低")
        XCTAssertLessThan(low.factor, high.factor, "低结构文案应下调或不上调区间")

        let tiny = try XCTUnwrap(CopyFeatureAnalyzer.analyze(
            title: "短", copyText: "想你", topics: [],
            scene: "粘人小狗", emotion: "撒娇", durationSec: 30))
        XCTAssertFalse(tiny.applied, "正文过短不参与区间调整")
        XCTAssertEqual(tiny.factor, 1.0, accuracy: 0.0001)

        // 2. 带文案预测：预测依据应写入文案评估，并按文案+场景/情绪选样本
        let db = try makeDB()
        let workRepo = WorkRepo(db: db)
        let snapRepo = SnapshotRepo(db: db)
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        for i in 0..<4 {
            let w = Work(id: "cw\(i)", platformWorkId: nil, title: "睡前耳边哄哄你\(i)", dedupeKey: "cdk\(i)",
                         publishTime: base.addingTimeInterval(Double(i) * 86400), durationSec: 30,
                         topics: ["#撒娇"], scene: "粘人小狗", emotion: "撒娇",
                         openingStyle: "耳边低语", coverText: nil, scriptId: nil, source: "manual",
                         createdAt: base, updatedAt: base, deletedAt: nil)
            try workRepo.save(w)
            try snapRepo.insert(MetricSnapshot(
                id: "cs\(i)", workId: w.id, capturedAt: base, plays: 40000 + i * 5000,
                likes: 2500 + i * 200, comments: 200 + i * 10, shares: 100 + i * 10, collects: 300,
                followersGained: 400 + i * 20, followersLost: 1, completionRate: 0.35,
                avgWatchSec: 10, source: "manual", screenshotId: nil, fieldConfidence: 1.0, isCurrent: true))
        }
        let ps = PredictionService(db: db)
        let draft = PredictionDraft(
            title: "睡前只哄你一个人", topics: ["#撒娇", "#晚安"], publishTime: base,
            durationSec: 30, scene: "粘人小狗", emotion: "撒娇", scriptId: nil, copyText: highCopy)
        let pred = try await ps.predict(draft: draft)
        XCTAssertEqual(pred.sampleSize, 4)
        let basis = AnalysisService.parseDict(pred.basisJson)
        let copyBasis = basis["copy"] as? [String: Any]
        XCTAssertNotNil(copyBasis, "预测依据应包含文案综合评估")
        let score = (copyBasis?["score"] as? NSNumber)?.intValue ?? 0
        XCTAssertEqual(score, high.score)
        XCTAssertTrue((basis["criteria"] as? String ?? "").contains("文案综合匹配"), "有文案时应按文案综合匹配同类样本")

        // 3. 手动回填（不依赖作品快照），可重复修改且不产生重复记录
        let first = try ps.settleManual(predictionId: pred.id, metrics: PredictionMetrics(plays: 50000, likes: 3000))
        XCTAssertTrue(first.actualJson.contains("50000"))
        XCTAssertTrue(first.actualJson.contains("3000"))
        let revised = try ps.settleManual(predictionId: pred.id, metrics: PredictionMetrics(plays: 9_000_000))
        XCTAssertEqual(revised.biasDirection, "over", "再次回填超出上限应更新偏差方向")
        let actualRows = try PredictionRepo(db: db).fetchAllActuals().filter { $0.predictionId == pred.id }
        XCTAssertEqual(actualRows.count, 1, "重复回填不应产生多条实际记录")
        XCTAssertEqual(try PredictionRepo(db: db).fetch(id: pred.id)?.status, "settled")
        let track = try ps.trackRecord()
        XCTAssertEqual(track.settledCount, 1)

        // 4. 输入解析与负数校验
        XCTAssertEqual(PredictionService.parseCountInput("9,200"), 9200)
        XCTAssertEqual(PredictionService.parseCountInput("1.2万"), 12000)
        XCTAssertEqual(PredictionService.parseCountInput("3千"), 3000)
        XCTAssertNil(PredictionService.parseCountInput("abc"))
        XCTAssertThrowsError(try ps.settleManual(predictionId: pred.id, metrics: PredictionMetrics(plays: -1)))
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

    // MARK: - 真实截图版式解析（单作品 / 作品分析 / 粉丝分析 / 粉丝画像 / 粉丝兴趣）

    private func blk(_ text: String, _ x: Double, _ y: Double, _ w: Double = 0.2) -> OCRBlock {
        OCRBlock(text: text, x: x, y: y, w: w, h: 0.018)
    }

    private func num(_ r: ScreenshotParseResult, _ key: String) -> Double? {
        r.fields.first { $0.key == key }?.value.flatMap { OCRService.parseNumber($0) }
    }

    func testScreenshotParserRealLayouts() {
        // 1) 单作品数据详情
        let wd = ScreenshotParser.parse(blocks: [
            blk("作品数据详情", 0.36, 0.93, 0.28),
            blk("别跑姐姐#声控男友#氛围感配音#极品青受...", 0.2, 0.875, 0.76),
            blk("2026-12-30 21:19 发布", 0.2, 0.852, 0.32),
            blk("作品共获得265流量激励", 0.06, 0.82, 0.6),
            blk("播放量", 0.08, 0.625, 0.1), blk("点赞量", 0.40, 0.625, 0.1), blk("评论量", 0.72, 0.625, 0.1),
            blk("1.2万", 0.08, 0.60, 0.1), blk("304", 0.40, 0.60, 0.06), blk("60", 0.72, 0.60, 0.05),
            blk("收藏量", 0.08, 0.57, 0.1), blk("弹幕量", 0.40, 0.57, 0.1),
            blk("52", 0.08, 0.545, 0.06), blk("0", 0.40, 0.545, 0.04),
            blk("完播率", 0.08, 0.515, 0.1), blk("2s跳出率", 0.40, 0.515, 0.12),
            blk("9.12%", 0.08, 0.49, 0.08), blk("41.31%", 0.40, 0.49, 0.1)
        ])
        XCTAssertEqual(wd.screenType, "work_detail")
        XCTAssertEqual(wd.fields.first { $0.key == "title" }?.value, "别跑姐姐#声控男友#氛围感配音#极品青受")
        XCTAssertEqual(wd.fields.first { $0.key == "publish_time" }?.value, "2026-12-30 21:19")
        XCTAssertEqual(num(wd, "plays") ?? -1, 12000)
        XCTAssertEqual(num(wd, "likes") ?? -1, 304)
        XCTAssertEqual(num(wd, "comments") ?? -1, 60)
        XCTAssertEqual(num(wd, "collects") ?? -1, 52)
        XCTAssertEqual(num(wd, "danmaku") ?? -1, 0)
        XCTAssertEqual(num(wd, "completion_rate") ?? -1, 0.0912, accuracy: 0.0001)
        XCTAssertEqual(num(wd, "bounce_rate_2s") ?? -1, 0.4131, accuracy: 0.0001)
        XCTAssertEqual(num(wd, "traffic_incentive") ?? -1, 265)

        // 2) 作品分析列表（前几个作品，时长与发布日期同一行）
        let wl = ScreenshotParser.parse(blocks: [
            blk("数据中心", 0.38, 0.93, 0.2),
            blk("投稿", 0.07, 0.875, 0.06), blk("全部作品", 0.52, 0.875, 0.14), blk("近90天", 0.8, 0.875, 0.12),
            blk("新年第一吻#声控男友#配音#声优小剧场", 0.28, 0.84, 0.6),
            blk("00:23", 0.15, 0.80, 0.08), blk("2027-01-01 00:34 发布", 0.28, 0.795, 0.34),
            blk("播放", 0.15, 0.77, 0.06), blk("点赞", 0.38, 0.77, 0.06), blk("评论", 0.6, 0.77, 0.06), blk("分享", 0.8, 0.77, 0.06),
            blk("483", 0.15, 0.745, 0.06), blk("15", 0.38, 0.745, 0.04), blk("2", 0.6, 0.745, 0.03), blk("2", 0.8, 0.745, 0.03),
            blk("作品共获得28流量激励", 0.1, 0.72, 0.5),
            blk("我也去#声控男友 #声控小剧场", 0.28, 0.48, 0.6),
            blk("00:33", 0.15, 0.435, 0.08), blk("2026-12-28 21:47 发布", 0.28, 0.43, 0.34)
        ])
        XCTAssertEqual(wl.screenType, "work_list")
        XCTAssertEqual(wl.fields.first { $0.key == "work_title_1" }?.value, "新年第一吻#声控男友#配音#声优小剧场")
        XCTAssertEqual(wl.fields.first { $0.key == "work_publish_time_1" }?.value, "2027-01-01 00:34")
        XCTAssertEqual(num(wl, "work_duration_1") ?? -1, 23)
        XCTAssertEqual(num(wl, "work_plays_1") ?? -1, 483)
        XCTAssertEqual(num(wl, "work_likes_1") ?? -1, 15)
        XCTAssertEqual(num(wl, "work_comments_1") ?? -1, 2)
        XCTAssertEqual(num(wl, "work_shares_1") ?? -1, 2)
        XCTAssertEqual(num(wl, "work_traffic_1") ?? -1, 28)
        XCTAssertEqual(num(wl, "work_duration_2") ?? -1, 33)
        XCTAssertNil(num(wl, "work_plays_2"), "没有指标行的作品不应编造数值")

        // 3) 粉丝分析（基础数据 + 关注来源）
        let fd = ScreenshotParser.parse(blocks: [
            blk("基础数据", 0.06, 0.84, 0.14),
            blk("粉丝指数", 0.08, 0.81, 0.12), blk("30日互动粉丝", 0.38, 0.81, 0.18),
            blk("1.2万", 0.08, 0.785, 0.1), blk("267", 0.38, 0.785, 0.08),
            blk("近7日0.03%", 0.08, 0.762, 0.16), blk("近7日-0.74%", 0.38, 0.762, 0.18),
            blk("30日取关粉丝", 0.08, 0.73, 0.18), blk("191", 0.08, 0.705, 0.08), blk("7日取关49", 0.08, 0.682, 0.14),
            blk("关注来源", 0.06, 0.38, 0.12),
            blk("视频推荐 76.7% +228.6%", 0.06, 0.27, 0.8)
        ])
        XCTAssertEqual(fd.screenType, "fan_data")
        XCTAssertEqual(num(fd, "fan_index") ?? -1, 12000)
        XCTAssertEqual(num(fd, "fan_active_30d") ?? -1, 267)
        XCTAssertEqual(num(fd, "fan_active_change_7d") ?? 1, -0.0074, accuracy: 0.0001)
        XCTAssertEqual(num(fd, "fan_unfollow_30d") ?? -1, 191)
        XCTAssertEqual(num(fd, "fan_unfollow_7d") ?? -1, 49)
        XCTAssertEqual(fd.fields.first { $0.key == "fan_source_top" }?.value, "视频推荐")
        XCTAssertEqual(num(fd, "fan_source_top_share") ?? -1, 0.767, accuracy: 0.0001)
        XCTAssertEqual(fd.fields.first { $0.key == "fan_source_top_change" }?.value, "+228.6%")

        // 4) 粉丝画像（柱状图刻度 60%/30%/0% 不可当占比）
        let fp = ScreenshotParser.parse(blocks: [
            blk("粉丝画像", 0.38, 0.88, 0.14),
            blk("核心结论", 0.06, 0.86, 0.12), blk("近期<23粉丝群体占比较大", 0.06, 0.83, 0.7),
            blk("性别", 0.06, 0.78, 0.08), blk("男 27%", 0.06, 0.72, 0.1), blk("女 73%", 0.28, 0.72, 0.1),
            blk("年龄", 0.06, 0.67, 0.08), blk("<23粉丝人数最多", 0.06, 0.645, 0.24),
            blk("60%", 0.05, 0.58, 0.07), blk("30%", 0.05, 0.55, 0.07), blk("0%", 0.05, 0.52, 0.05),
            blk("<23", 0.22, 0.48, 0.08), blk("24-30", 0.38, 0.48, 0.1), blk("31-40", 0.52, 0.48, 0.1),
            blk("41-50", 0.66, 0.48, 0.1), blk(">50", 0.8, 0.48, 0.08),
            blk("城市", 0.06, 0.42, 0.08), blk("广东粉丝人数最多", 0.06, 0.395, 0.24),
            blk("广东", 0.12, 0.24, 0.08), blk("山东", 0.24, 0.24, 0.08), blk("江苏", 0.36, 0.24, 0.08), blk("河北", 0.48, 0.24, 0.08)
        ])
        XCTAssertEqual(fp.screenType, "fan_portrait")
        XCTAssertEqual(fp.fields.first { $0.key == "fan_portrait_conclusion" }?.value, "近期<23粉丝群体占比较大")
        XCTAssertEqual(fp.fields.first { $0.key == "fan_age_top" }?.value, "<23")
        XCTAssertEqual(fp.fields.first { $0.key == "fan_age_list" }?.value, "<23/24-30/31-40/41-50/>50")
        XCTAssertEqual(fp.fields.first { $0.key == "fan_city_top" }?.value, "广东")
        XCTAssertEqual(fp.fields.first { $0.key == "fan_city_list" }?.value, "广东/山东/江苏/河北")
        XCTAssertEqual(num(fp, "fan_gender_male") ?? -1, 0.27, accuracy: 0.0001)
        XCTAssertEqual(num(fp, "fan_gender_female") ?? -1, 0.73, accuracy: 0.0001)
        XCTAssertNil(fp.fields.first { $0.key == "fan_age_1" }, "柱状图纵轴刻度不应被写入粉丝占比")

        // 5) 粉丝兴趣（兴趣分布 + 常搜词）
        let fi = ScreenshotParser.parse(blocks: [
            blk("核心结论", 0.06, 0.83, 0.12), blk("近期全部粉丝关注随拍最多", 0.06, 0.80, 0.6),
            blk("兴趣分布", 0.06, 0.75, 0.12), blk("随拍是粉丝最感兴趣的", 0.06, 0.725, 0.4),
            blk("随拍", 0.15, 0.54, 0.08), blk("二次元", 0.3, 0.54, 0.1), blk("游戏", 0.45, 0.54, 0.08), blk("剧情", 0.58, 0.54, 0.08),
            blk("全部粉丝常搜的词", 0.06, 0.42, 0.3),
            blk("民国风", 0.06, 0.38, 0.12), blk("查看热词", 0.78, 0.375, 0.16), blk("568", 0.06, 0.355, 0.08),
            blk("少帅", 0.06, 0.32, 0.08), blk("查看热词", 0.78, 0.315, 0.16), blk("478", 0.06, 0.295, 0.08)
        ])
        XCTAssertEqual(fi.screenType, "fan_interest")
        XCTAssertEqual(fi.fields.first { $0.key == "fan_interest_conclusion" }?.value, "近期全部粉丝关注随拍最多")
        XCTAssertEqual(fi.fields.first { $0.key == "fan_interest_top" }?.value, "随拍")
        XCTAssertEqual(fi.fields.first { $0.key == "fan_interest_list" }?.value, "随拍/二次元/游戏/剧情")
        XCTAssertEqual(fi.fields.first { $0.key == "fan_search_1" }?.value, "民国风 568")
        XCTAssertEqual(fi.fields.first { $0.key == "fan_search_2" }?.value, "少帅 478")

        // 6) 本地解析与 AI 合并：本地有效值优先，AI 只补缺
        let local = ScreenshotParseResult(schemaVersion: 1, screenType: "work_detail",
            fields: [ParsedField(key: "plays", value: "12000", raw: "1.2万", confidence: 0.86, ambiguity: 0, note: nil, bbox: nil)],
            candidates: nil, warnings: nil)
        let ai = ScreenshotParseResult(schemaVersion: 1, screenType: "work_detail",
            fields: [ParsedField(key: "plays", value: "99999", raw: nil, confidence: 0.9, ambiguity: 0, note: nil, bbox: nil),
                     ParsedField(key: "likes", value: "304", raw: nil, confidence: 0.9, ambiguity: 0, note: nil, bbox: nil)],
            candidates: nil, warnings: nil)
        let merged = ScreenshotParser.merge(local: local, ai: ai)
        XCTAssertEqual(merged.fields.first { $0.key == "plays" }?.value, "12000")
        XCTAssertEqual(merged.fields.first { $0.key == "likes" }?.value, "304")
    }

    func testScreenshotImportAndFanInsights() throws {
        let db = try makeDB()
        func record(_ type: String, _ result: ScreenshotParseResult) throws -> ScreenshotRecord {
            let rec = ScreenshotRecord(id: ID.new(), fileName: "t.jpg", localPath: "Screenshots/t.jpg", fileSha256: ID.new(),
                                       screenType: type, importedAt: Date(), ocrStatus: "success", ocrText: nil,
                                       parsedJson: nil, parserEngine: "vision+local", parserVer: "1.1.0",
                                       linkedWorkId: nil, reviewStatus: "draft")
            let repo = ScreenshotRepo(db: db)
            try repo.insert(rec)
            let fields = result.fields.map { pf in
                ScreenshotField(id: ID.new(), screenshotId: rec.id, fieldKey: pf.key, rawValue: pf.raw ?? pf.value,
                                parsedValue: pf.value ?? "", normalizedNum: OCRService.parseNumber(pf.value),
                                confidence: pf.confidence, ambiguity: pf.ambiguity, issueNote: pf.note,
                                confirmedValue: nil, isConfirmed: false, bboxJson: nil)
            }
            try repo.replaceFields(screenshotId: rec.id, fields: fields)
            return rec
        }

        let wd = ScreenshotParser.parse(blocks: [
            blk("作品数据详情", 0.36, 0.93, 0.28),
            blk("别跑姐姐#声控男友#氛围感配音#极品青受...", 0.2, 0.875, 0.76),
            blk("2026-12-30 21:19 发布", 0.2, 0.852, 0.32),
            blk("播放量", 0.08, 0.625, 0.1), blk("点赞量", 0.40, 0.625, 0.1), blk("评论量", 0.72, 0.625, 0.1),
            blk("1.2万", 0.08, 0.60, 0.1), blk("304", 0.40, 0.60, 0.06), blk("60", 0.72, 0.60, 0.05),
            blk("收藏量", 0.08, 0.57, 0.1), blk("52", 0.08, 0.545, 0.06),
            blk("完播率", 0.08, 0.515, 0.1), blk("9.12%", 0.08, 0.49, 0.08)
        ])
        XCTAssertEqual(wd.screenType, "work_detail", "导入测试样本应能被识别为单作品数据")
        let wdRec = try record("work_detail", wd)
        let wdFields = try ScreenshotRepo(db: db).fields(screenshotId: wdRec.id)
        let wdRes = try ScreenshotImporter.apply(db: db, screenshot: wdRec, screenType: "work_detail",
                                                 fields: wdFields, values: [:])
        let wid = try XCTUnwrap(wdRes.workId)
        let importedWorks = try WorkRepo(db: db).fetchAll()
        let work = try XCTUnwrap(importedWorks.first { $0.id == wid })
        XCTAssertEqual(work.title, "别跑姐姐#声控男友#氛围感配音#极品青受")
        XCTAssertEqual(work.topics, ["声控男友", "氛围感配音", "极品青受"])
        let currentSnap = try SnapshotRepo(db: db).current(workId: wid)
        let snap = try XCTUnwrap(currentSnap)
        XCTAssertEqual(snap.plays, 12000)
        XCTAssertEqual(snap.likes, 304)
        XCTAssertEqual(snap.collects, 52)
        let completion = try XCTUnwrap(snap.completionRate)
        XCTAssertEqual(completion, 0.0912, accuracy: 0.0001)

        let fdResult = ScreenshotParser.parse(blocks: [
            blk("基础数据", 0.06, 0.84, 0.14),
            blk("粉丝指数", 0.08, 0.81, 0.12), blk("30日互动粉丝", 0.38, 0.81, 0.18),
            blk("1.2万", 0.08, 0.785, 0.1), blk("267", 0.38, 0.785, 0.08),
            blk("近7日-0.74%", 0.38, 0.762, 0.18),
            blk("关注来源", 0.06, 0.38, 0.12),
            blk("视频推荐 76.7% +228.6%", 0.06, 0.27, 0.8)
        ])
        let fdRec = try record("fan_data", fdResult)
        let fdFields = try ScreenshotRepo(db: db).fields(screenshotId: fdRec.id)
        _ = try ScreenshotImporter.apply(db: db, screenshot: fdRec, screenType: "fan_data",
                                         fields: fdFields, values: [:])
        let analysis = try XCTUnwrap(FanInsightStore(db: db).latestAnalysis())
        XCTAssertEqual(analysis.fanIndex, 12000)
        XCTAssertEqual(analysis.active30d, 267)
        let activeChange = try XCTUnwrap(analysis.activeChange7d)
        XCTAssertEqual(activeChange, -0.0074, accuracy: 0.0001)
        XCTAssertEqual(analysis.sourceTop, "视频推荐")
        let sourceShare = try XCTUnwrap(analysis.sourceTopShare)
        XCTAssertEqual(sourceShare, 0.767, accuracy: 0.0001)
        let followers = try StatsService(db: db).accountFollowers()
        XCTAssertEqual(followers, 12000)

        let fpResult = ScreenshotParser.parse(blocks: [
            blk("核心结论", 0.06, 0.86, 0.12), blk("近期<23粉丝群体占比较大", 0.06, 0.83, 0.7),
            blk("男 27%", 0.06, 0.72, 0.1), blk("女 73%", 0.28, 0.72, 0.1),
            blk("<23粉丝人数最多", 0.06, 0.645, 0.24), blk("广东粉丝人数最多", 0.06, 0.395, 0.24),
            blk("广东", 0.12, 0.24, 0.08), blk("山东", 0.24, 0.24, 0.08)
        ])
        let fpRec = try record("fan_portrait", fpResult)
        let fpFields = try ScreenshotRepo(db: db).fields(screenshotId: fpRec.id)
        _ = try ScreenshotImporter.apply(db: db, screenshot: fpRec, screenType: "fan_portrait",
                                         fields: fpFields, values: [:])
        let portrait = try XCTUnwrap(FanInsightStore(db: db).latestPortrait())
        XCTAssertEqual(portrait.genderMale ?? -1, 0.27, accuracy: 0.0001)
        XCTAssertEqual(portrait.ageTop, "<23")
        XCTAssertEqual(portrait.cityTop, "广东")

        let fiResult = ScreenshotParser.parse(blocks: [
            blk("核心结论", 0.06, 0.83, 0.12), blk("近期全部粉丝关注随拍最多", 0.06, 0.80, 0.6),
            blk("随拍", 0.15, 0.54, 0.08), blk("二次元", 0.3, 0.54, 0.1),
            blk("全部粉丝常搜的词", 0.06, 0.42, 0.3),
            blk("民国风", 0.06, 0.38, 0.12), blk("568", 0.06, 0.355, 0.08),
            blk("少帅", 0.06, 0.32, 0.08), blk("478", 0.06, 0.295, 0.08)
        ])
        let fiRec = try record("fan_interest", fiResult)
        let fiFields = try ScreenshotRepo(db: db).fields(screenshotId: fiRec.id)
        _ = try ScreenshotImporter.apply(db: db, screenshot: fiRec, screenType: "fan_interest",
                                         fields: fiFields, values: [:])
        let interest = try XCTUnwrap(FanInsightStore(db: db).latestInterest())
        XCTAssertEqual(interest.top, "随拍")
        XCTAssertEqual(interest.list, ["随拍", "二次元"])
        XCTAssertEqual(interest.searches, ["民国风 568", "少帅 478"])

        // 清空业务数据时粉丝截图数据一并移除
        try BackupService(db: db).clearBusinessData()
        XCTAssertNil(FanInsightStore(db: db).latestAnalysis())
        XCTAssertNil(FanInsightStore(db: db).latestPortrait())
        XCTAssertNil(FanInsightStore(db: db).latestInterest())
    }

    // MARK: - AI 输出解码容错与截断修复

    func testAIDecodingToleranceAndTruncationRepair() throws {
        // AI 按提示词返回 snake_case + 一个坏字段 + warnings 单字符串
        let aiJSON = """
        {"screen_type":"work_detail","fields":[{"key":"title","value":"别跑姐姐#声控男友","confidence":0.85,"ambiguity":1},{"broken":true},{"key":"likes","value":304,"confidence":"0.9"},{"key":"plays","value":"1.2万","confidence":0.9,"ambiguity":0}],"candidates":[{"key":"plays","values":["1.2万"]}],"warnings":"ok"}
        """
        let decoded = try JSONDecoder().decode(ScreenshotParseResult.self, from: Data(aiJSON.utf8))
        XCTAssertEqual(decoded.screenType, "work_detail")
        XCTAssertEqual(decoded.fields.map { $0.key }, ["title", "likes", "plays"])
        XCTAssertEqual(decoded.fields.first { $0.key == "likes" }?.value, "304")
        XCTAssertEqual(decoded.candidates?.count, 1)
        XCTAssertNotNil(decoded.warnings)

        // 被 max_tokens 截断的 JSON 能修复并保留完整字段
        let truncated = "{\"screen_type\":\"work_detail\",\"fields\":[{\"key\":\"title\",\"value\":\"别跑姐姐\",\"confidence\":0.85,\"ambiguity\":0},{\"key\":\"plays\",\"value\":\"1.2万\",\"confidence\":0.9},{\"key\":\"publis"
        let repaired = try XCTUnwrap(AIClientJSON.repairTruncated(truncated), "截断 JSON 应可修复")
        let repairedResult = try JSONDecoder().decode(ScreenshotParseResult.self, from: Data(repaired.utf8))
        XCTAssertEqual(repairedResult.screenType, "work_detail")
        XCTAssertTrue(repairedResult.fields.contains { $0.key == "title" && $0.value == "别跑姐姐" })
        XCTAssertTrue(repairedResult.fields.contains { $0.key == "plays" && $0.value == "1.2万" })
        XCTAssertNil(AIClientJSON.repairTruncated("完全不是 JSON"), "非 JSON 文本不应被伪造成合法结果")
    }

    // MARK: - OCR 合并行的多列数值拆分

    func testMergedRowParsingForWorkDetail() {
        let blocks = [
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
        let r = ScreenshotParser.parse(blocks: blocks)
        XCTAssertEqual(r.screenType, "work_detail")
        XCTAssertEqual(num(r, "plays") ?? -1, 12000)
        XCTAssertEqual(num(r, "likes") ?? -1, 304)
        XCTAssertEqual(num(r, "comments") ?? -1, 60)
        XCTAssertEqual(num(r, "shares") ?? -1, 183)
        XCTAssertEqual(num(r, "collects") ?? -1, 52)
        XCTAssertEqual(num(r, "danmaku") ?? -1, 0)
        XCTAssertEqual(num(r, "completion_rate") ?? -1, 0.0912, accuracy: 0.0001)
        XCTAssertEqual(num(r, "bounce_rate_2s") ?? -1, 0.4131, accuracy: 0.0001)
    }

    // MARK: - 高低作品对比（自动挑选 + 归因 + 落库）

    func testComparisonAnalysisAndPersistence() async throws {
        let db = try makeDB()
        let now = Date()

        func addWork(_ id: String, title: String, scene: String, emotion: String, opening: String, hour: Int,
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
            let work = Work(id: id, platformWorkId: nil, title: title, dedupeKey: "dk-\(id)",
                            publishTime: publish, durationSec: duration, topics: topics.map { "#\($0)" },
                            scene: scene, emotion: emotion, openingStyle: opening, coverText: nil, scriptId: nil,
                            source: "manual", createdAt: publish ?? now, updatedAt: publish ?? now, deletedAt: nil)
            try WorkRepo(db: db).save(work)
            let snap = MetricSnapshot(id: "s-\(id)", workId: id, capturedAt: now, plays: plays, likes: likes,
                                      comments: comments, shares: shares, collects: collects,
                                      followersGained: gained, followersLost: 1, completionRate: completion,
                                      avgWatchSec: 10, source: "manual", screenshotId: nil,
                                      fieldConfidence: 1.0, isCurrent: true)
            try SnapshotRepo(db: db).insert(snap)
        }

        try addWork("cmp-high", title: "姐姐今天只许想我｜撒娇名场面", scene: "粘人小狗", emotion: "撒娇", opening: "耳边低语",
                    hour: 20, duration: 28, daysAgo: 2, topics: ["撒娇", "声控男友", "粘人小狗", "晚安"],
                    plays: 50000, likes: 6000, comments: 800, shares: 1500, collects: 3000, gained: 600, completion: 0.45)
        try addWork("cmp-low", title: "年下弟弟的早安问候", scene: "年下弟弟", emotion: "温柔", opening: "场景描写",
                    hour: 9, duration: 55, daysAgo: 3, topics: ["年下弟弟", "早安"],
                    plays: 800, likes: 12, comments: 1, shares: 1, collects: 4, gained: 1, completion: 0.12)
        for (i, p) in [12000, 14000, 15000, 16000].enumerated() {
            try addWork("cmp-mid-\(i)", title: "午后的耳机约会\(i)", scene: "声控男友", emotion: "心动", opening: "提问式",
                        hour: 21, duration: 40, daysAgo: 6 + i * 2, topics: ["声控男友", "耳机", "心动"],
                        plays: p, likes: p / 20, comments: p / 200, shares: p / 300, collects: p / 40,
                        gained: max(1, p / 150), completion: 0.30)
        }
        // 2 小时前刚发布的高播放作品：发布不足 24 小时，应被排除
        try addWork("cmp-fresh", title: "刚发布的新作品", scene: "粘人小狗", emotion: "撒娇", opening: "直给",
                    hour: 10, duration: 25, daysAgo: 0, topics: ["撒娇", "新作"],
                    plays: 999999, likes: 88888, comments: 7777, shares: 6666, collects: 5555, gained: 9999,
                    completion: 0.6, hoursAgo: 2)

        let service = ComparisonService(db: db)
        let cmp = try service.analyze(periodDays: 30)
        XCTAssertEqual(cmp.high.workId, "cmp-high", "自动选出高质量作品")
        XCTAssertEqual(cmp.low.workId, "cmp-low", "自动选出低质量作品")
        XCTAssertEqual(cmp.poolSize, 6)
        XCTAssertEqual(cmp.excludedRecentCount, 1, "发布不足 24 小时的作品应被排除")
        XCTAssertGreaterThan(cmp.highScore.index, 150)
        XCTAssertLessThan(cmp.lowScore.index, 60)
        let playsMetric = try XCTUnwrap(cmp.metrics.first { $0.key == "plays" })
        XCTAssertTrue(playsMetric.verdict.contains("62.5"), "播放倍数应为 62.5 倍，实际=\(playsMetric.verdict)")
        XCTAssertNotNil(cmp.metrics.first { $0.key == "engage_rate" })
        XCTAssertNotNil(cmp.metrics.first { $0.key == "follow_rate" })
        XCTAssertNotNil(cmp.metrics.first { $0.key == "completion_rate" })
        let sceneFactor = try XCTUnwrap(cmp.factors.first { $0.dimension == "场景" })
        XCTAssertTrue(sceneFactor.different)
        XCTAssertTrue(sceneFactor.note.contains("粘人小狗") && sceneFactor.note.contains("年下弟弟"))
        XCTAssertTrue(sceneFactor.evidence?.contains("n=") == true, "内容维度应带样本量")
        XCTAssertEqual(cmp.factors.first { $0.dimension == "发布时段" }?.different, true)
        let cats = cmp.reasons.map { $0.category }
        XCTAssertGreaterThanOrEqual(cmp.reasons.count, 3)
        XCTAssertEqual(cats.first, "流量", "播放差距最大应排第一，实际=\(cats)")
        XCTAssertTrue(cats.contains("互动") && cats.contains("涨粉") && cats.contains("完播"), "实际=\(cats)")
        XCTAssertGreaterThanOrEqual(cmp.actions.count, 4)
        XCTAssertTrue(cmp.caveats.contains { $0.contains("排除") || $0.contains("不足 24 小时") })
        XCTAssertTrue(cmp.headline.contains("综合指数最高") && cmp.headline.contains("播放"))
        XCTAssertGreaterThan(cmp.confidence, 0)
        XCTAssertLessThanOrEqual(cmp.confidence, 0.6)

        // JSON 往返
        let encoded = JSONCoding.encode(cmp)
        let decoded = try XCTUnwrap(JSONCoding.decode(WorkComparison.self, from: encoded))
        XCTAssertEqual(decoded.high.workId, "cmp-high")
        XCTAssertEqual(decoded.low.workId, "cmp-low")
        XCTAssertEqual(decoded.metrics.count, cmp.metrics.count)

        // AI 未配置：拒生成且不落库
        do {
            _ = try await service.generateAIReport(comparison: cmp, ai: AIService(db: db, settings: .default))
            XCTFail("未配置 AI 不应生成对比报告")
        } catch {
            XCTAssertNotNil(error)
        }
        XCTAssertNil(try service.latestReport(), "未配置 AI 时不应有报告落库")

        // 报告读写
        let aiJSON = "{\"summary\":\"测试结论\",\"reasons\":[{\"title\":\"播放差距\",\"detail\":\"高作品播放远高于低作品\",\"evidence\":\"50000 vs 800\",\"confidence\":0.6}],\"actions\":[\"复刻结构\"],\"caveats\":[\"仅两条作品\"]}"
        let aiResult = try XCTUnwrap(JSONCoding.decode(ComparisonAIResult.self, from: aiJSON))
        XCTAssertEqual(aiResult.summary, "测试结论")
        XCTAssertEqual(aiResult.reasons?.count, 1)
        let report = ComparisonReport(id: ID.new(), createdAt: Date(), periodDays: 30, poolSize: cmp.poolSize,
                                      highWorkId: cmp.high.workId, lowWorkId: cmp.low.workId,
                                      localJson: encoded, aiJson: JSONCoding.encode(aiResult),
                                      confidence: cmp.confidence, sampleSize: cmp.sampleSize,
                                      modelVersion: "deepseek-chat", aiUsed: true)
        try ComparisonRepo(db: db).save(report)
        let latest = try XCTUnwrap(service.latestReport())
        XCTAssertEqual(latest.highWorkId, "cmp-high")
        XCTAssertEqual(latest.lowWorkId, "cmp-low")
        XCTAssertTrue(latest.aiUsed)
        XCTAssertEqual(latest.localJson, encoded)

        // 空库拒算
        let empty = try makeDB()
        do {
            _ = try ComparisonService(db: empty).analyze(periodDays: 30)
            XCTFail("空库不应生成对比")
        } catch {
            XCTAssertNotNil(error)
        }

        // 清空业务数据后对比报告一并移除
        try BackupService(db: db).clearBusinessData()
        XCTAssertNil(try service.latestReport())
    }

    func testFanGainFallbackAndCopyLibrary() async throws {
        // 1. 截图粉丝分析补齐总览：净涨粉（30日/7日净增）与粉丝数（粉丝指数）
        let db = try makeDB()
        let workRepo = WorkRepo(db: db)
        let snapRepo = SnapshotRepo(db: db)
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        for i in 0..<3 {
            let w = Work(id: "fan-\(i)", platformWorkId: nil, title: "姐姐今天只许想我\(i)", dedupeKey: "fan-dk-\(i)",
                         publishTime: base.addingTimeInterval(Double(i) * 86400), durationSec: 30,
                         topics: ["#撒娇", "#晚安"], scene: "粘人小狗", emotion: "撒娇",
                         openingStyle: "耳边低语", coverText: nil, scriptId: nil, source: "manual",
                         createdAt: base, updatedAt: base, deletedAt: nil)
            try workRepo.save(w)
            try snapRepo.insert(MetricSnapshot(
                id: "fan-s\(i)", workId: w.id, capturedAt: base, plays: 50000 + i * 4000,
                likes: 3000, comments: 260, shares: 150, collects: 380,
                followersGained: nil, followersLost: nil, completionRate: 0.35,
                avgWatchSec: 10, source: "manual", screenshotId: nil, fieldConfidence: 1.0, isCurrent: true))
        }
        let store = FanInsightStore(db: db)
        try store.saveAnalysis(FanAnalysisInsight(
            capturedAt: Date(), screenshotId: nil, fanIndex: 11751, fanIndexChange7d: 0.0003,
            active30d: 267, activeChange7d: -0.0074, netGain30d: 6, netGain7d: 4,
            unfollow30d: 191, unfollow7d: 49, revisit30d: 169, revisit7d: 51,
            sourceTop: "视频推荐", sourceTopShare: 0.767, sourceTopChange: "+228.6%", sourceSummary: nil))

        let statsService = StatsService(db: db)
        let s30 = try statsService.stats(periodDays: 30)
        XCTAssertEqual(s30.netFollowers, 6, "近30天净涨粉应取截图里的30日净增")
        XCTAssertTrue(s30.netFollowersSource?.contains("粉丝分析截图") == true)
        XCTAssertEqual(s30.followers, 11751, "未手动保存粉丝数时应取截图里的粉丝指数")
        XCTAssertEqual(s30.followersSource, "粉丝分析截图")
        XCTAssertFalse(s30.missingFields.contains("涨粉/脱粉"), "已有截图净增时不应再提示涨粉待录入")
        let s7 = try statsService.stats(periodDays: 7)
        XCTAssertEqual(s7.netFollowers, 4, "近7天应取截图里的7日净增")

        try statsService.setAccountFollowers(12000)
        XCTAssertEqual(try statsService.stats(periodDays: 30).followers, 12000, "手动保存的粉丝数优先")
        // 无粉丝分析截图时保持待录入
        _ = try? db.run("DELETE FROM app_settings WHERE key = 'fan_analysis_json'")
        let missing = try statsService.stats(periodDays: 30)
        XCTAssertEqual(missing.netFollowers, 0)
        XCTAssertNil(missing.netFollowersSource)
        XCTAssertTrue(missing.missingFields.contains("涨粉/脱粉"))
        try store.saveAnalysis(FanAnalysisInsight(
            capturedAt: Date(), screenshotId: nil, fanIndex: 11751, fanIndexChange7d: 0.0003,
            active30d: 267, activeChange7d: -0.0074, netGain30d: 6, netGain7d: 4,
            unfollow30d: 191, unfollow7d: 49, revisit30d: 169, revisit7d: 51,
            sourceTop: "视频推荐", sourceTopShare: 0.767, sourceTopChange: "+228.6%", sourceSummary: nil))

        // 2. 文案库：历史依据、AI 条目标准化、自行改写、转脚本、收藏、删除
        let service = CopyLibraryService(db: db)
        let insight = try service.buildInsight()
        XCTAssertEqual(insight.workCount, 3)
        XCTAssertTrue(insight.topTopics.contains { $0.topic == "撒娇" })
        XCTAssertTrue(insight.promptBlock.contains("#撒娇") && insight.promptBlock.contains("姐姐今天只许想我"))

        let items = [
            CopyLibraryAIItem(title: "参考一", body: "正文一", topics: ["撒娇", "#晚安", "撒娇"], direction: "延续爆款", rationale: "引用历史", scene: "粘人小狗", emotion: "撒娇", durationSec: 300),
            CopyLibraryAIItem(title: " ", body: "空标题", topics: nil, direction: nil, rationale: nil, scene: nil, emotion: nil, durationSec: nil),
            CopyLibraryAIItem(title: "参考二", body: "正文二", topics: nil, direction: nil, rationale: nil, scene: nil, emotion: nil, durationSec: nil)
        ]
        let made = CopyLibraryService.makeDrafts(items: items, count: 5, batchId: "test-batch")
        XCTAssertEqual(made.count, 2)
        XCTAssertEqual(made.first?.topics, ["#撒娇", "#晚安"])
        XCTAssertEqual(made.first?.durationSec, 180, "时长应限制在上限 180 秒")
        XCTAssertEqual(made.last?.direction, "参考方向")
        XCTAssertEqual(made.last?.durationSec, 30)
        let repo = CopyDraftRepo(db: db)
        for d in made { try repo.save(d) }
        let firstId = made[0].id
        let edited = try service.updateDraft(id: firstId, title: " 改写后的标题 ", body: " 改写正文 ", topicsText: "妈妈 晚安", direction: "", status: "ready")
        XCTAssertEqual(edited.title, "改写后的标题")
        XCTAssertEqual(edited.topics, ["#妈妈", "#晚安"])
        XCTAssertEqual(edited.status, "ready")
        XCTAssertEqual(edited.direction, "参考方向")
        XCTAssertEqual(try service.allDrafts().count, 2)

        do {
            _ = try service.updateDraft(id: firstId, title: " ", body: "正文", topicsText: "", direction: "", status: "draft")
            XCTFail("空标题应被拒绝")
        } catch {
            XCTAssertNotNil(error)
        }
        let script = try service.convertToScript(draftId: firstId)
        XCTAssertEqual(script.title, "改写后的标题")
        XCTAssertEqual(script.source, "copy_library")
        XCTAssertEqual(try service.allDrafts().first { $0.id == firstId }?.status, "used")
        try service.setFavorite(id: firstId, value: true)
        XCTAssertEqual(try service.allDrafts().first { $0.id == firstId }?.isFavorite, true)
        try service.delete(id: firstId)
        XCTAssertFalse(try service.allDrafts().contains { $0.id == firstId })

        // 3. 未配置 AI 不生成、不落库；无历史作品拒生成
        do {
            _ = try await service.generateDrafts(count: 3, focus: "", extra: "", ai: AIService(db: db, settings: .default))
            XCTFail("未配置 AI 不应生成参考文案")
        } catch {
            XCTAssertNotNil(error)
        }
        XCTAssertEqual(try service.allDrafts().count, 1, "未配置 AI 不应新增文案")
        let empty = try makeDB()
        do {
            _ = try CopyLibraryService(db: empty).buildInsight()
            XCTFail("无历史作品应提示先导入作品")
        } catch {
            XCTAssertNotNil(error)
        }
    }

    func testWorkEditPreservesSnapshotAndMultiScreenshotBatchMerge() throws {
        // 1. 保存作品信息不能级联删除快照（此前 INSERT OR REPLACE + ON DELETE CASCADE 会把截图数据清空）
        let db = try makeDB()
        let workRepo = WorkRepo(db: db)
        let snapRepo = SnapshotRepo(db: db)
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        let work = Work(id: "edit-w1", platformWorkId: nil, title: "截图识别作品#声控男友", dedupeKey: "edit-dk-1",
                        publishTime: base, durationSec: 31, topics: ["声控男友"], scene: nil, emotion: nil,
                        openingStyle: nil, coverText: nil, scriptId: nil, source: "ocr",
                        createdAt: base, updatedAt: base, deletedAt: nil)
        try workRepo.save(work)
        try snapRepo.insert(MetricSnapshot(
            id: "edit-s1", workId: work.id, capturedAt: base, plays: 12000, likes: 304, comments: 60,
            shares: 183, collects: 52, followersGained: 45, followersLost: 2,
            completionRate: 0.0912, avgWatchSec: 8.5, source: "ocr", screenshotId: "shot-1",
            fieldConfidence: 0.85, isCurrent: true))

        var editedWork = try XCTUnwrap(try workRepo.fetch(id: work.id))
        editedWork.coverText = "新封面"
        editedWork.title = "截图识别作品#声控男友（已编辑）"
        editedWork.updatedAt = Date()
        try workRepo.save(editedWork)
        let preserved = try XCTUnwrap(try snapRepo.current(workId: work.id))
        XCTAssertEqual(preserved.plays, 12000, "保存作品信息后原有截图快照应保留")
        XCTAssertEqual(preserved.collects, 52)
        XCTAssertEqual(try snapRepo.history(workId: work.id).count, 1, "保存作品不应丢失历史快照")

        // 2. 更新数据：只改播放，其它字段保留；未改动不产生重复快照；清空输入不清空数据
        let edit = MetricMerger.manualSnapshot(workId: work.id, existing: preserved, entered: MetricValues(plays: 13000))
        let editedSnap = try XCTUnwrap(edit)
        XCTAssertEqual(editedSnap.plays, 13000)
        XCTAssertEqual(editedSnap.likes, 304)
        XCTAssertEqual(editedSnap.collects, 52)
        XCTAssertEqual(editedSnap.followersGained, 45)
        XCTAssertEqual(try XCTUnwrap(editedSnap.completionRate), 0.0912, accuracy: 0.0001)
        XCTAssertEqual(editedSnap.source, "manual")
        XCTAssertNil(editedSnap.screenshotId, "手动更新应作为独立快照记录")
        try snapRepo.insert(editedSnap)
        let afterEdit = try XCTUnwrap(try snapRepo.current(workId: work.id))
        XCTAssertNil(MetricMerger.manualSnapshot(workId: work.id, existing: afterEdit, entered: MetricValues(plays: 13000)), "未改动不应生成重复快照")
        XCTAssertNil(MetricMerger.manualSnapshot(workId: work.id, existing: afterEdit, entered: MetricValues()), "全部留空不应覆盖已有数据")
        XCTAssertEqual(try snapRepo.history(workId: work.id).count, 2)

        // 3. 同一作品分两张截图导入：第二张缺播放/点赞时保留第一张的字段
        func makeRecord(_ result: ScreenshotParseResult, db: SQLiteDatabase) throws -> ScreenshotRecord {
            let rec = ScreenshotRecord(id: ID.new(), fileName: "t.jpg", localPath: "Screenshots/t.jpg", fileSha256: ID.new(),
                                       screenType: result.screenType, importedAt: Date(), ocrStatus: "success", ocrText: nil,
                                       parsedJson: nil, parserEngine: "vision+local", parserVer: "1.1.0",
                                       linkedWorkId: nil, reviewStatus: "draft")
            try ScreenshotRepo(db: db).insert(rec)
            let fields = result.fields.map { pf in
                ScreenshotField(id: ID.new(), screenshotId: rec.id, fieldKey: pf.key, rawValue: pf.raw ?? pf.value,
                                parsedValue: pf.value ?? "", normalizedNum: OCRService.parseNumber(pf.value),
                                confidence: pf.confidence, ambiguity: pf.ambiguity, issueNote: pf.note,
                                confirmedValue: nil, isConfirmed: false, bboxJson: nil)
            }
            try ScreenshotRepo(db: db).replaceFields(screenshotId: rec.id, fields: fields)
            return rec
        }
        let first = ScreenshotParseResult(schemaVersion: 1, screenType: "work_detail", fields: [
            ParsedField(key: "title", value: "分屏作品#声控男友", raw: "分屏作品#声控男友", confidence: 0.85, ambiguity: 0),
            ParsedField(key: "publish_time", value: "2026-12-31 20:00", raw: "2026-12-31 20:00", confidence: 0.85, ambiguity: 0),
            ParsedField(key: "plays", value: "12000", raw: "1.2万", confidence: 0.85, ambiguity: 0),
            ParsedField(key: "likes", value: "304", raw: "304", confidence: 0.85, ambiguity: 0)
        ], candidates: nil, warnings: nil)
        let second = ScreenshotParseResult(schemaVersion: 1, screenType: "work_detail", fields: [
            ParsedField(key: "title", value: "分屏作品#声控男友", raw: "分屏作品#声控男友", confidence: 0.85, ambiguity: 0),
            ParsedField(key: "publish_time", value: "2026-12-31 20:00", raw: "2026-12-31 20:00", confidence: 0.85, ambiguity: 0),
            ParsedField(key: "collects", value: "52", raw: "52", confidence: 0.85, ambiguity: 0),
            ParsedField(key: "completion_rate", value: "0.0912", raw: "9.12%", confidence: 0.85, ambiguity: 0)
        ], candidates: nil, warnings: nil)
        let rec1 = try makeRecord(first, db: db)
        let imp1 = try ScreenshotImporter.apply(db: db, screenshot: rec1, screenType: "work_detail",
                                                fields: try ScreenshotRepo(db: db).fields(screenshotId: rec1.id), values: [:])
        let rec2 = try makeRecord(second, db: db)
        let imp2 = try ScreenshotImporter.apply(db: db, screenshot: rec2, screenType: "work_detail",
                                                fields: try ScreenshotRepo(db: db).fields(screenshotId: rec2.id), values: [:])
        let wid = try XCTUnwrap(imp1.workId)
        XCTAssertEqual(imp2.workId, wid, "同作品两屏应合并到同一作品")
        let union = try XCTUnwrap(try snapRepo.current(workId: wid))
        XCTAssertEqual(union.plays, 12000, "第二张截图未识别的播放应保留原值")
        XCTAssertEqual(union.likes, 304)
        XCTAssertEqual(union.collects, 52)
        XCTAssertEqual(try XCTUnwrap(union.completionRate), 0.0912, accuracy: 0.0001)

        // 4. 多图合并：作品详情 + 作品分析列表（截断标题前缀匹配、其它作品不误合并）
        let detailInput = ScreenshotBatchMerger.Input(screenshotId: "shot-detail", screenType: "work_detail", values: [
            "title": "别跑姐姐#声控男友#氛围感配音#极品青受音", "publish_time": "2026-12-30 21:19",
            "plays": "13000", "collects": "52", "completion_rate": "0.1128"
        ])
        let listInput = ScreenshotBatchMerger.Input(screenshotId: "shot-list", screenType: "work_list", values: [
            "work_title_1": "新年第一吻#声控男友", "work_publish_time_1": "2027-01-01 00:34",
            "work_plays_1": "483", "work_likes_1": "15", "work_comments_1": "2", "work_shares_1": "2",
            "work_title_2": "别跑姐姐#声控男友#氛围感配音#极品青受", "work_publish_time_2": "2026-12-30 21:19",
            "work_plays_2": "13000", "work_likes_2": "304", "work_comments_2": "60", "work_shares_2": "183",
            "work_title_3": "我也去#声控男友", "work_publish_time_3": "2026-12-28 21:47",
            "work_plays_3": "1373", "work_likes_3": "37"
        ])
        let plan = ScreenshotBatchMerger.plan(inputs: [detailInput, listInput])
        XCTAssertTrue(plan.canMerge)
        XCTAssertEqual(plan.groups.count, 3, "详情与列表中同一作品应合并，其余作品独立成组")
        XCTAssertEqual(plan.mergedScreenshotIds.count, 2)
        let mergedGroup = try XCTUnwrap(plan.groups.first { $0.title.hasPrefix("别跑姐姐") })
        XCTAssertEqual(mergedGroup.likes, "304")
        XCTAssertEqual(mergedGroup.comments, "60")
        XCTAssertEqual(mergedGroup.shares, "183")
        XCTAssertEqual(mergedGroup.collects, "52")
        XCTAssertEqual(mergedGroup.completionRate, "0.1128")
        XCTAssertEqual(mergedGroup.sourceScreenshotIds.count, 2)
        XCTAssertTrue(mergedGroup.sourceTypes.contains("work_detail") && mergedGroup.sourceTypes.contains("work_list"))

        // 5. 合并落库：与已有快照非破坏性合并，截图标记已确认
        let bdb = try makeDB()
        let bRec1 = try makeRecord(first, db: bdb)
        let bRec2 = try makeRecord(second, db: bdb)
        let planB = ScreenshotBatchMerger.plan(inputs: [
            ScreenshotBatchMerger.Input(screenshotId: bRec1.id, screenType: "work_detail", values: [
                "title": "别跑姐姐#声控男友#氛围感配音#极品青受", "publish_time": "2026-12-30 21:19", "duration": "31",
                "plays": "12000", "likes": "304", "comments": "60", "shares": "183"
            ]),
            ScreenshotBatchMerger.Input(screenshotId: bRec2.id, screenType: "work_detail", values: [
                "title": "别跑姐姐#声控男友#氛围感配音#极品青受", "publish_time": "2026-12-30 21:19",
                "collects": "52", "completion_rate": "0.0912", "avg_watch_time": "8.5",
                "followers_gained": "45", "followers_lost": "2"
            ])
        ])
        let batch = try ScreenshotImporter.applyMergedWorkGroups(db: bdb, groups: planB.groups, screenshotIds: [bRec1.id, bRec2.id])
        XCTAssertEqual(batch.created, 1)
        let batchWorkId = try XCTUnwrap(batch.workIds.first)
        let batchSnap = try XCTUnwrap(try SnapshotRepo(db: bdb).current(workId: batchWorkId))
        XCTAssertEqual(batchSnap.plays, 12000)
        XCTAssertEqual(batchSnap.likes, 304)
        XCTAssertEqual(batchSnap.collects, 52)
        XCTAssertEqual(batchSnap.followersGained, 45)
        XCTAssertEqual(try XCTUnwrap(batchSnap.avgWatchSec), 8.5, accuracy: 0.0001)
        let shots = try bdb.query("SELECT review_status, linked_work_id FROM screenshots WHERE id IN (?, ?)", [bRec1.id, bRec2.id])
        XCTAssertEqual(shots.count, 2)
        XCTAssertTrue(shots.allSatisfy { ($0.string("review_status") ?? "") == "confirmed" && $0.string("linked_work_id") == batchWorkId })

        let updateGroup = ScreenshotBatchMerger.WorkGroup(
            id: "g-update", title: "别跑姐姐#声控男友#氛围感配音#极品青受", publishTime: "2026-12-30 21:19",
            duration: "31", topics: "声控男友", plays: "15000", likes: "", comments: "", shares: "",
            collects: "60", completionRate: "", avgWatchTime: "", followersGained: "", followersLost: "",
            trafficIncentive: "", sourceScreenshotIds: [bRec1.id], sourceTypes: ["work_detail"]
        )
        let batch2 = try ScreenshotImporter.applyMergedWorkGroups(db: bdb, groups: [updateGroup], screenshotIds: [bRec1.id])
        XCTAssertEqual(batch2.created, 0)
        XCTAssertEqual(batch2.merged, 1)
        let updatedSnap = try XCTUnwrap(try SnapshotRepo(db: bdb).current(workId: batchWorkId))
        XCTAssertEqual(updatedSnap.plays, 15000)
        XCTAssertEqual(updatedSnap.collects, 60)
        XCTAssertEqual(updatedSnap.likes, 304, "二次合并应保留未提供的点赞")
        XCTAssertEqual(updatedSnap.followersGained, 45, "二次合并应保留未提供的涨粉")
    }

    // MARK: v2.2 三屏单作品 / 粉丝多图 / 置信度 / AI 校准

    private func blk(_ text: String, _ x: Double, _ y: Double, _ w: Double = 0.2, _ h: Double = 0.018) -> OCRBlock {
        OCRBlock(text: text, x: x, y: y, w: w, h: h)
    }

    private func parse(_ blocks: [OCRBlock]) -> ScreenshotParseResult {
        ScreenshotParser.parse(blocks: blocks)
    }

    private func fieldMap(_ r: ScreenshotParseResult) -> [String: String] {
        var m: [String: String] = [:]
        for f in r.fields {
            if let v = f.value, !v.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { m[f.key] = v }
        }
        return m
    }

    private func confMap(_ r: ScreenshotParseResult) -> [String: Double] {
        var m: [String: Double] = [:]
        for f in r.fields { m[f.key] = f.confidence }
        return m
    }

    private func makeRecord(_ result: ScreenshotParseResult, db: SQLiteDatabase) throws -> ScreenshotRecord {
        let rec = ScreenshotRecord(id: ID.new(), fileName: "t.jpg", localPath: "Screenshots/t.jpg", fileSha256: ID.new(),
                                   screenType: result.screenType, importedAt: Date(), ocrStatus: "success", ocrText: nil,
                                   parsedJson: nil, parserEngine: "vision+local", parserVer: "1.1.0",
                                   linkedWorkId: nil, reviewStatus: "draft")
        try ScreenshotRepo(db: db).insert(rec)
        let fields = result.fields.map { pf in
            ScreenshotField(id: ID.new(), screenshotId: rec.id, fieldKey: pf.key, rawValue: pf.raw ?? pf.value,
                            parsedValue: pf.value ?? "", normalizedNum: OCRService.parseNumber(pf.value),
                            confidence: pf.confidence, ambiguity: pf.ambiguity, issueNote: pf.note,
                            confirmedValue: nil, isConfirmed: false, bboxJson: nil)
        }
        try ScreenshotRepo(db: db).replaceFields(screenshotId: rec.id, fields: fields)
        return rec
    }

    func testThreeScreenWorkDetailFanMergeConfidenceAndCalibration() async throws {
        // 1. 三张单作品分屏：第一张是标题与流量，第二张是平均播放时长与涨粉，第三张是脱粉
        let screen1 = parse([
            blk("作品数据详情", 0.36, 0.93, 0.28),
            blk("别跑姐姐#声控男友#氛围感配音", 0.2, 0.875, 0.7),
            blk("2026-12-30 21:19 发布", 0.2, 0.852, 0.32),
            blk("播放量", 0.08, 0.625, 0.1), blk("点赞量", 0.40, 0.625, 0.1), blk("评论量", 0.72, 0.625, 0.1),
            blk("1.2万", 0.08, 0.60, 0.1), blk("304", 0.40, 0.60, 0.06), blk("60", 0.72, 0.60, 0.05),
            blk("分享量", 0.08, 0.57, 0.1), blk("收藏量", 0.40, 0.57, 0.1),
            blk("183", 0.08, 0.545, 0.06), blk("52", 0.40, 0.545, 0.05),
            blk("完播率", 0.08, 0.515, 0.1), blk("9.12%", 0.08, 0.49, 0.08)
        ])
        XCTAssertEqual(screen1.screenType, "work_detail")
        XCTAssertEqual(screen1.fields.first { $0.key == "plays" }?.value, "12000")

        let screen2 = parse([
            blk("平均播放时长", 0.08, 0.60, 0.2), blk("11.4秒", 0.08, 0.575, 0.11),
            blk("涨粉数", 0.40, 0.60, 0.12), blk("503", 0.40, 0.575, 0.07),
            blk("观众分析", 0.42, 0.90, 0.16)
        ])
        XCTAssertEqual(screen2.screenType, "work_detail", "滚动分屏没有标题也应判为单作品")
        XCTAssertEqual(screen2.fields.first { $0.key == "avg_watch_time" }?.value, "11.4")
        XCTAssertEqual(screen2.fields.first { $0.key == "followers_gained" }?.value, "503")

        let screen3 = parse([
            blk("作品数据详情", 0.36, 0.93, 0.28),
            blk("涨粉率", 0.08, 0.64, 0.1), blk("0.42%", 0.08, 0.615, 0.08),
            blk("脱粉数", 0.40, 0.64, 0.12), blk("1", 0.40, 0.615, 0.03),
            blk("平均播放时长", 0.08, 0.56, 0.2), blk("00:11", 0.08, 0.535, 0.08),
            blk("涨粉数", 0.40, 0.56, 0.12), blk("503", 0.40, 0.535, 0.07)
        ])
        XCTAssertEqual(screen3.screenType, "work_detail")
        XCTAssertEqual(screen3.fields.first { $0.key == "followers_lost" }?.value, "1")
        XCTAssertEqual(screen3.fields.first { $0.key == "followers_gained" }?.value, "503", "涨粉率不应被当成涨粉数")
        XCTAssertEqual(screen3.fields.first { $0.key == "avg_watch_time" }?.value, "11", "00:11 应转为 11 秒")

        var plan = ScreenshotBatchMerger.plan(inputs: [
            ScreenshotBatchMerger.Input(screenshotId: "a", screenType: "work_detail", values: fieldMap(screen1), fieldConfidences: confMap(screen1)),
            ScreenshotBatchMerger.Input(screenshotId: "b", screenType: "work_detail", values: fieldMap(screen2), fieldConfidences: confMap(screen2)),
            ScreenshotBatchMerger.Input(screenshotId: "c", screenType: "work_detail", values: fieldMap(screen3), fieldConfidences: confMap(screen3))
        ])
        XCTAssertEqual(plan.groups.count, 1, "三张分屏（后两张无标题）应归为同一条作品")
        XCTAssertTrue(plan.canMerge)
        let merged = try XCTUnwrap(plan.groups.first)
        XCTAssertEqual(merged.followersGained, "503")
        XCTAssertEqual(merged.followersLost, "1")
        XCTAssertEqual(try XCTUnwrap(OCRService.parseNumber(merged.avgWatchTime)), 11.4, accuracy: 0.001)
        XCTAssertEqual(merged.missingMetricLabels, [])
        XCTAssertGreaterThan(merged.confidence, 0.6)
        XCTAssertEqual(merged.sourceScreenshotIds.count, 3)

        // 2. 合并落库：9 项指标与综合置信度写入快照，三张截图全部确认
        let db = try makeDB()
        let r1 = try makeRecord(screen1, db: db)
        let r2 = try makeRecord(screen2, db: db)
        let r3 = try makeRecord(screen3, db: db)
        let dbPlan = ScreenshotBatchMerger.plan(inputs: [
            ScreenshotBatchMerger.Input(screenshotId: r1.id, screenType: "work_detail", values: fieldMap(screen1), fieldConfidences: confMap(screen1)),
            ScreenshotBatchMerger.Input(screenshotId: r2.id, screenType: "work_detail", values: fieldMap(screen2), fieldConfidences: confMap(screen2)),
            ScreenshotBatchMerger.Input(screenshotId: r3.id, screenType: "work_detail", values: fieldMap(screen3), fieldConfidences: confMap(screen3))
        ])
        let res = try ScreenshotImporter.applyMergedPlan(db: db, plan: dbPlan)
        let wid = try XCTUnwrap(res.workIds.first)
        let snap = try XCTUnwrap(try SnapshotRepo(db: db).current(workId: wid))
        XCTAssertEqual(snap.plays, 12000)
        XCTAssertEqual(snap.followersGained, 503)
        XCTAssertEqual(snap.followersLost, 1)
        XCTAssertEqual(try XCTUnwrap(snap.avgWatchSec), 11.4, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(snap.completionRate), 0.0912, accuracy: 0.0001)
        XCTAssertEqual(snap.fieldConfidence, dbPlan.groups[0].confidence, accuracy: 0.0001)
        let rows = try db.query("SELECT review_status, linked_work_id FROM screenshots WHERE id IN (?, ?, ?)", [r1.id, r2.id, r3.id])
        XCTAssertEqual(rows.count, 3)
        XCTAssertTrue(rows.allSatisfy { ($0.string("review_status") ?? "") == "confirmed" && $0.string("linked_work_id") == wid })

        // 3. 粉丝分析两屏合并（基础数据 + 关注来源），并与单张导入非破坏合并
        let fanA = parse([
            blk("基础数据", 0.06, 0.84, 0.14),
            blk("粉丝指数", 0.08, 0.81, 0.12), blk("30日互动粉丝", 0.38, 0.81, 0.18), blk("30日净增粉丝", 0.70, 0.81, 0.18),
            blk("1.2万", 0.08, 0.785, 0.1), blk("267", 0.38, 0.785, 0.08), blk("6", 0.70, 0.785, 0.04),
            blk("近7日0.03%", 0.08, 0.762, 0.16), blk("近7日-0.74%", 0.38, 0.762, 0.18), blk("7日净增4", 0.70, 0.762, 0.14),
            blk("30日取关粉丝", 0.08, 0.73, 0.18), blk("30日回访粉丝", 0.38, 0.73, 0.18),
            blk("191", 0.08, 0.705, 0.08), blk("169", 0.38, 0.705, 0.08),
            blk("7日取关49", 0.08, 0.682, 0.14), blk("7日回访51", 0.38, 0.682, 0.14)
        ])
        let fanB = parse([
            blk("关注来源", 0.06, 0.50, 0.12),
            blk("你的粉丝关注来源通过视频推荐的方式增长显著，通过视频详情页的方式下降明显。", 0.08, 0.46, 0.84),
            blk("视频推荐", 0.06, 0.40, 0.16), blk("76.7%", 0.45, 0.40, 0.1), blk("+228.6%", 0.82, 0.40, 0.12)
        ])
        XCTAssertEqual(fanA.screenType, "fan_data")
        XCTAssertEqual(fanB.screenType, "fan_data")
        let fdb = try makeDB()
        let fa = try makeRecord(fanA, db: fdb)
        let fb = try makeRecord(fanB, db: fdb)
        let fanPlan = ScreenshotBatchMerger.plan(inputs: [
            ScreenshotBatchMerger.Input(screenshotId: fa.id, screenType: "fan_data", values: fieldMap(fanA), fieldConfidences: confMap(fanA)),
            ScreenshotBatchMerger.Input(screenshotId: fb.id, screenType: "fan_data", values: fieldMap(fanB), fieldConfidences: confMap(fanB))
        ])
        XCTAssertTrue(fanPlan.canMerge)
        XCTAssertEqual(fanPlan.fanGroups.count, 1)
        XCTAssertEqual(fanPlan.fanGroups[0].sourceScreenshotIds.count, 2)
        _ = try ScreenshotImporter.applyMergedPlan(db: fdb, plan: fanPlan)
        let mergedFan = try XCTUnwrap(FanInsightStore(db: fdb).latestAnalysis())
        XCTAssertEqual(mergedFan.fanIndex, 12000)
        XCTAssertEqual(mergedFan.active30d, 267)
        XCTAssertEqual(mergedFan.sourceTop, "视频推荐")
        XCTAssertEqual(mergedFan.sourceScreenshotIds?.count, 2)
        XCTAssertGreaterThan(mergedFan.confidence ?? 0, 0.7)

        // 单张粉丝分屏再次导入：不清空已有字段
        let partial = ScreenshotParseResult(schemaVersion: 1, screenType: "fan_data", fields: [
            ParsedField(key: "fan_source_top", value: "搜索", raw: "搜索", confidence: 0.8, ambiguity: 0),
            ParsedField(key: "fan_source_top_share", value: "0.55", raw: "55%", confidence: 0.8, ambiguity: 0)
        ], candidates: nil, warnings: nil)
        let fpRec = try makeRecord(partial, db: fdb)
        _ = try ScreenshotImporter.apply(db: fdb, screenshot: fpRec, screenType: "fan_data",
                                         fields: try ScreenshotRepo(db: fdb).fields(screenshotId: fpRec.id), values: [:])
        let afterPartial = try XCTUnwrap(FanInsightStore(db: fdb).latestAnalysis())
        XCTAssertEqual(afterPartial.fanIndex, 12000, "单张粉丝分屏不应清空已有粉丝指数")
        XCTAssertEqual(afterPartial.active30d, 267)
        XCTAssertEqual(afterPartial.sourceTop, "搜索")
        XCTAssertEqual(try XCTUnwrap(afterPartial.sourceTopShare), 0.55, accuracy: 0.0001)

        // 4. 置信度计算与 AI 校准
        let fields = [
            ScreenshotField(id: "1", screenshotId: "s", fieldKey: "title", rawValue: "标题#话题", parsedValue: "标题#话题", normalizedNum: nil, confidence: 0.9, ambiguity: 0, issueNote: nil, confirmedValue: nil, isConfirmed: false, bboxJson: nil),
            ScreenshotField(id: "2", screenshotId: "s", fieldKey: "plays", rawValue: "12000", parsedValue: "12000", normalizedNum: 12000, confidence: 0.9, ambiguity: 0, issueNote: nil, confirmedValue: nil, isConfirmed: false, bboxJson: nil)
        ]
        let conf = ScreenshotCalibration.overall(screenshotFields: fields, values: nil, screenType: "work_detail")
        XCTAssertGreaterThan(conf, 0.3)
        XCTAssertLessThan(conf, 0.9, "字段覆盖度低时综合置信度应下降")
        XCTAssertEqual(ScreenshotCalibration.level(0.9), "高")
        XCTAssertEqual(ScreenshotCalibration.level(0.75), "中")
        XCTAssertEqual(ScreenshotCalibration.level(0.5), "低")

        let json = """
        {"screen_type":"work_detail","overall_confidence":0.94,"fields":[{"key":"plays","value":"1.3万","confidence":0.97,"reason":"图中为1.3万"},{"key":"followers_gained","value":"503","confidence":0.95},{"key":"avg_watch_time","value":"00:11","confidence":0.9},{"key":"bogus_key","value":"1"},{"bad":true}],"notes":["复核完成"]}
        """
        let ai = try JSONDecoder().decode(CalibrationAIResult.self, from: Data(json.utf8))
        let outcome = ScreenshotCalibration.apply(ai: ai, currentValues: ["plays": "12000", "followers_gained": ""],
                                                  allowedKeys: nil, fallbackScreenType: "work_detail")
        XCTAssertEqual(outcome.fields["plays"]?.value, "13000")
        XCTAssertEqual(outcome.fields["plays"]?.changed, true)
        XCTAssertEqual(outcome.fields["followers_gained"]?.value, "503")
        XCTAssertEqual(outcome.fields["avg_watch_time"]?.value, "11")
        XCTAssertNil(outcome.fields["bogus_key"])
        XCTAssertEqual(outcome.overallConfidence, 0.94)
        XCTAssertEqual(outcome.changedKeys, ["plays", "followers_gained", "avg_watch_time"])
        let calibratedGroup = outcome.applied(to: merged)
        XCTAssertEqual(calibratedGroup.plays, "13000")
        XCTAssertEqual(calibratedGroup.confidence, 0.94, accuracy: 0.0001)
        plan = plan.applying(calibration: outcome, targetId: merged.id)
        XCTAssertEqual(plan.groups.first?.plays, "13000")

        do {
            _ = try await ScreenshotCalibrationService.calibrate(ai: AIService(db: db, settings: .default),
                                                                 screens: [CalibrationScreenInput(id: "s", screenType: "work_detail", ocrText: "播放量 1.2万", values: ["plays": "12000"])],
                                                                 currentValues: ["plays": "12000"], targetLabel: "测试")
            XCTFail("未配置 AI 时应拒绝校准")
        } catch {
            XCTAssertTrue(true)
        }
    }

    // MARK: v2.3 开屏界面与背景音乐同步

    func testSplashPlanSyncAndAudioAsset() throws {
        XCTAssertEqual(SplashPlan.fallbackDuration, 9.45, accuracy: 0.0001)
        XCTAssertEqual(SplashPlan.progress(elapsed: 0, duration: 9.45), 0, accuracy: 0.0001)
        XCTAssertEqual(SplashPlan.progress(elapsed: 4.725, duration: 9.45), 0.5, accuracy: 0.0001)
        XCTAssertEqual(SplashPlan.progress(elapsed: 12, duration: 9.45), 1, accuracy: 0.0001)
        XCTAssertEqual(SplashPlan.progress(elapsed: 1, duration: 0), 1, accuracy: 0.0001)
        XCTAssertEqual(SplashPlan.exitOpacity(0.5), 1)
        XCTAssertEqual(SplashPlan.exitOpacity(1.0), 0)
        XCTAssertEqual(SplashPlan.visibleText(SplashPlan.welcome, p: 1), "欢迎登录音羽陪跑账号运营分析工作台")
        XCTAssertGreaterThan(SplashPlan.visibleCharacterCount(SplashPlan.welcome, p: 0.3), 0)
        XCTAssertEqual(SplashPlan.hudReveal(2, p: 0.62), 1)
        XCTAssertEqual(SplashPlan.stageText(0.97), "工作台已就绪")
        XCTAssertEqual(SplashPlan.waveform.count, 90)
        XCTAssertEqual(SplashPlan.brand, "音羽陪跑")
        XCTAssertEqual(SplashPlan.watermark, "本软件由然羽工作室独家授权")

        // 开屏背景音乐必须已打包进 App（m4a 容器，约 190 KB），时长与上传视频一致（9.45 秒）
        let url = try XCTUnwrap(SplashPlan.audioURL(), "开屏背景音乐 splash_bgm.m4a 未打包进 App")
        XCTAssertEqual(url.pathExtension.lowercased(), "m4a")
        let data = try Data(contentsOf: url)
        XCTAssertGreaterThan(data.count, 100_000, "开屏音乐文件过小，可能不是有效音频")
        let ftyp = String(data: data.subdata(in: 4..<8), encoding: .ascii)
        XCTAssertEqual(ftyp, "ftyp", "开屏音乐不是合法的 m4a 容器")
        XCTAssertEqual(SplashPlan.fallbackDuration, 9.45, accuracy: 0.001)
    }

    /// 开屏控制器：不播放声音时也应在音频时长（9.45 秒）后自动结束（+0.35 秒兜底余量）
    func testSplashControllerAutoFinish() {
        let exp = expectation(description: "splash auto finish")
        let controller = SplashAudioController()
        controller.onFinish = { exp.fulfill() }
        let started = Date()
        controller.start()
        wait(for: [exp], timeout: 13)
        let elapsed = Date().timeIntervalSince(started)
        XCTAssertGreaterThan(elapsed, 9.0, "开屏结束过早：\(elapsed)")
        XCTAssertLessThan(elapsed, 12.0, "开屏结束过晚：\(elapsed)")
        // 重复 start 不应重置计时或重复触发
        controller.start()
        controller.stop()
    }

    /// 开屏控制器：stop()（点击跳过）后不再触发结束回调
    func testSplashControllerStopCancelsFinish() {
        let controller = SplashAudioController()
        let exp = expectation(description: "should not finish")
        exp.isInverted = true
        controller.onFinish = { exp.fulfill() }
        controller.start()
        controller.stop()
        wait(for: [exp], timeout: 1.0)
    }

    // MARK: v2.4 关于卡片 / AI 版权与数据声明 / 隐私介绍

    func testLegalContentStatements() {
        XCTAssertEqual(LegalContent.appName, "音羽陪跑账号分析")
        XCTAssertEqual(LegalContent.internalUse, "仅供内部使用")
        XCTAssertEqual(LegalContent.licenseLine, "本软件由然羽工作室独家授权")
        XCTAssertEqual(LegalContent.rightsLine, "最终解释权归然羽工作室所有")
        XCTAssertEqual(LegalContent.versionShort, "v2.4")
        XCTAssertTrue(LegalContent.versionText.contains("2.4"), "关于页版本号应读取 App 版本，实际：\(LegalContent.versionText)")
        XCTAssertTrue(LegalContent.versionText.contains("13"), "关于页 build 号应为 13，实际：\(LegalContent.versionText)")

        XCTAssertEqual(LegalContent.aiCopyrightSections.count, 6)
        XCTAssertEqual(LegalContent.privacySections.count, 8)
        XCTAssertTrue(LegalContent.aiCopyrightSections.allSatisfy { !$0.title.isEmpty && !$0.paragraphs.isEmpty })
        XCTAssertTrue(LegalContent.privacySections.allSatisfy { !$0.title.isEmpty && !$0.paragraphs.isEmpty })

        let ai = LegalContent.plainText(LegalContent.aiCopyrightSections)
        for key in ["著作权", "反编译", "生成式人工智能", "人工智能生成内容标识", "不发送截图原图", "不发送账号密码", "不构成任何收益承诺", "最终解释权归然羽工作室所有"] {
            XCTAssertTrue(ai.contains(key), "AI 版权与数据声明缺少关键条款：\(key)")
        }
        let privacy = LegalContent.plainText(LegalContent.privacySections)
        for key in ["PBKDF2-HMAC-SHA256", "Keychain", "不发送截图原图", "不申请麦克风、相机、定位", "清空全部业务数据", "卸载 App", "Screenshots 目录"] {
            XCTAssertTrue(privacy.contains(key), "隐私介绍缺少关键说明：\(key)")
        }
    }
}
