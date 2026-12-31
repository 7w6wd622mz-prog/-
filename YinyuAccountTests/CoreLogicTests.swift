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
        XCTAssertGreaterThanOrEqual(tables.count, 19, "迁移应建出 19 张表")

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
}
