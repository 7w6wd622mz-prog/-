import Foundation

@main
struct TestMain {
    static var pass = 0
    static var fail = 0

    static func check(_ cond: Bool, _ name: String, _ detail: String = "") {
        if cond { pass += 1; print("PASS  \(name) \(detail)") }
        else { fail += 1; print("FAIL  \(name) \(detail)") }
    }

    static func main() async {
        do {
            let path = "/tmp/yinyu-linux-check.sqlite"
            try? FileManager.default.removeItem(atPath: path)
            let db = try SQLiteDatabase(path: path)
            try Migrations.migrate(db)
            let tables = try db.query("SELECT name FROM sqlite_master WHERE type='table'")
            check(tables.count >= 19, "迁移建表", "tables=\(tables.count)")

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
