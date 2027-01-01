import Foundation

/// 仅用于 UI 自动化测试的演示数据种子。
/// 只有显式传入环境变量 YINYU_UI_TEST_SEED=1 才会执行；正常启动永远不会触发。
/// 只清理 source == "uitest_seed" 的测试记录，不触碰用户真实数据。
enum UISeed {
    private struct SeedSpec {
        let scene: String
        let emotion: String
        let opening: String
        let hour: Int
        let minute: Int
        let duration: Int
        let title: String
        let topics: [String]
        let tier: String
        let daysAgo: Int
    }

    static func seedIfNeeded(_ db: SQLiteDatabase) {
        guard ProcessInfo.processInfo.environment["YINYU_UI_TEST_SEED"] == "1" else { return }
        do {
            let existingReal = try WorkRepo(db: db).fetchAll().filter { $0.source != "uitest_seed" }
            guard existingReal.isEmpty else { return }

            try? db.run("DELETE FROM work_metric_snapshots WHERE work_id IN (SELECT id FROM works WHERE source = 'uitest_seed')")
            try? db.run("DELETE FROM works WHERE source = 'uitest_seed'")

            let specs: [SeedSpec] = [
                SeedSpec(scene: "粘人小狗", emotion: "撒娇", opening: "耳边低语", hour: 20, minute: 0, duration: 30, title: "姐姐今天只许想我", topics: ["撒娇", "声控男友"], tier: "high", daysAgo: 1),
                SeedSpec(scene: "粘人小狗", emotion: "撒娇", opening: "耳边低语", hour: 20, minute: 30, duration: 30, title: "睡前耳边哄哄你", topics: ["晚安", "粘人小狗"], tier: "high", daysAgo: 2),
                SeedSpec(scene: "年下弟弟", emotion: "温柔", opening: "对话开场", hour: 9, minute: 0, duration: 50, title: "年下弟弟的早安问候", topics: ["年下弟弟", "早安"], tier: "mid", daysAgo: 3),
                SeedSpec(scene: "氛围感独白", emotion: "治愈", opening: "场景描写", hour: 21, minute: 0, duration: 45, title: "晚风替我说想你", topics: ["治愈", "氛围感配音"], tier: "opp", daysAgo: 4),
                SeedSpec(scene: "粘人小狗", emotion: "撒娇", opening: "耳边低语", hour: 20, minute: 10, duration: 30, title: "再黏我一分钟好不好", topics: ["撒娇", "情侣日常"], tier: "high", daysAgo: 5),
                SeedSpec(scene: "声控男友", emotion: "心动", opening: "悬念", hour: 23, minute: 30, duration: 40, title: "深夜低音只给你听", topics: ["声控男友", "深夜"], tier: "mid", daysAgo: 6),
                SeedSpec(scene: "年下弟弟", emotion: "温柔", opening: "对话开场", hour: 9, minute: 30, duration: 50, title: "弟弟的笨拙告白", topics: ["年下弟弟", "告白"], tier: "low", daysAgo: 7),
                SeedSpec(scene: "粘人小狗", emotion: "撒娇", opening: "耳边低语", hour: 19, minute: 30, duration: 30, title: "下班后只想听你声音", topics: ["粘人小狗", "治愈"], tier: "high", daysAgo: 9),
                SeedSpec(scene: "声控男友", emotion: "心动", opening: "提问式", hour: 13, minute: 0, duration: 60, title: "午后的耳机约会", topics: ["耳机", "声控男友"], tier: "low", daysAgo: 11),
                SeedSpec(scene: "年下弟弟", emotion: "温柔", opening: "对话开场", hour: 9, minute: 0, duration: 50, title: "早安，今天也要想我", topics: ["早安", "年下弟弟"], tier: "mid", daysAgo: 13),
                SeedSpec(scene: "粘人小狗", emotion: "撒娇", opening: "耳边低语", hour: 20, minute: 20, duration: 30, title: "把耳朵借给我一下", topics: ["撒娇", "声控男友"], tier: "high", daysAgo: 15),
                SeedSpec(scene: "氛围感独白", emotion: "治愈", opening: "场景描写", hour: 21, minute: 30, duration: 45, title: "把晚安说得很轻", topics: ["治愈", "晚安"], tier: "opp", daysAgo: 17),
                SeedSpec(scene: "声优小剧场", emotion: "心动", opening: "对话开场", hour: 18, minute: 0, duration: 60, title: "天台上的心动对白", topics: ["声优小剧场", "心动"], tier: "mid", daysAgo: 19),
                SeedSpec(scene: "年下弟弟", emotion: "温柔", opening: "对话开场", hour: 9, minute: 0, duration: 50, title: "弟弟的雨天电话", topics: ["年下弟弟", "雨天"], tier: "low", daysAgo: 21),
                SeedSpec(scene: "粘人小狗", emotion: "撒娇", opening: "耳边低语", hour: 20, minute: 0, duration: 30, title: "撒娇是蓄谋已久", topics: ["撒娇", "情侣日常"], tier: "high", daysAgo: 32),
                SeedSpec(scene: "温柔哄睡", emotion: "治愈", opening: "场景描写", hour: 22, minute: 30, duration: 60, title: "哄睡电台：星星掉进枕头", topics: ["哄睡", "温柔"], tier: "mid", daysAgo: 38),
                SeedSpec(scene: "声控男友", emotion: "心动", opening: "耳边低语", hour: 23, minute: 0, duration: 40, title: "只对你一个人低音", topics: ["声控男友", "低音"], tier: "mid", daysAgo: 45),
                SeedSpec(scene: "情侣日常", emotion: "甜蜜", opening: "对话开场", hour: 12, minute: 0, duration: 45, title: "情侣日常小拌嘴", topics: ["情侣日常", "甜蜜"], tier: "low", daysAgo: 52)
            ]

            // 相对循环：30 天内只用 18 个日期槽，保证「近7天 / 近30天 / 全部」都有数据
            let calendar = Calendar.current
            let generation = Int(Date().timeIntervalSince1970)
            var highCount = 0, oppCount = 0, midCount = 0, lowCount = 0

            for (idx, spec) in specs.enumerated() {
                var comps = calendar.dateComponents([.year, .month, .day], from: Date())
                comps.hour = spec.hour
                comps.minute = spec.minute
                comps.second = 0
                guard let day = calendar.date(from: comps),
                      let publish = calendar.date(byAdding: .day, value: -spec.daysAgo, to: day) else { continue }

                let plays: Int
                let followRate: Double
                let completion: Double
                let engageBase: Double
                switch spec.tier {
                case "high":
                    highCount += 1
                    plays = 54000 + highCount * 5200
                    followRate = 0.0085
                    completion = 0.38
                    engageBase = 0.062
                case "opp":
                    oppCount += 1
                    plays = 64000 + oppCount * 7000
                    followRate = 0.0075
                    completion = 0.35
                    engageBase = 0.060
                case "mid":
                    midCount += 1
                    plays = 24000 + midCount * 2600
                    followRate = 0.0032
                    completion = 0.29
                    engageBase = 0.045
                default:
                    lowCount += 1
                    plays = 9000 + lowCount * 1300
                    followRate = 0.0008
                    completion = 0.21
                    engageBase = 0.030
                }

                let wid = "seed-w-\(generation)-\(idx)"
                let work = Work(
                    id: wid, platformWorkId: nil, title: spec.title,
                    dedupeKey: "seed-\(generation)-\(idx)",
                    publishTime: publish, durationSec: spec.duration,
                    topics: spec.topics.map { "#\($0)" }, scene: spec.scene, emotion: spec.emotion,
                    openingStyle: spec.opening, coverText: nil, scriptId: nil,
                    source: "uitest_seed", createdAt: publish, updatedAt: publish, deletedAt: nil
                )
                try WorkRepo(db: db).save(work)

                let likes = Int(Double(plays) * engageBase * 0.82)
                let comments = Int(Double(plays) * engageBase * 0.11)
                let shares = Int(Double(plays) * engageBase * 0.05)
                let collects = Int(Double(plays) * engageBase * 0.30)
                let gained = max(1, Int(Double(plays) * followRate))
                let lost = spec.tier == "high" ? 1 : (spec.tier == "low" ? 2 : 1)
                let snapshot = MetricSnapshot(
                    id: "seed-snap-\(generation)-\(idx)", workId: wid, capturedAt: Date(),
                    plays: plays, likes: likes, comments: comments, shares: shares, collects: collects,
                    followersGained: gained, followersLost: lost,
                    completionRate: completion, avgWatchSec: Double(spec.duration) * completion,
                    source: "uitest_seed", screenshotId: nil, fieldConfidence: 1.0, isCurrent: true
                )
                try SnapshotRepo(db: db).insert(snapshot)
            }

            try StatsService(db: db).setAccountFollowers(18500)
            // 仅测试环境：演示「粉丝分析 / 粉丝画像 / 粉丝兴趣」截图识别后的落库数据
            let insightStore = FanInsightStore(db: db)
            try? insightStore.saveAnalysis(FanAnalysisInsight(
                capturedAt: Date(), screenshotId: nil, fanIndex: 18500, fanIndexChange7d: 0.0003,
                active30d: 267, activeChange7d: -0.0074, netGain30d: 6, netGain7d: 4,
                unfollow30d: 191, unfollow7d: 49, revisit30d: 169, revisit7d: 51,
                sourceTop: "视频推荐", sourceTopShare: 0.767, sourceTopChange: "+228.6%",
                sourceSummary: "你的粉丝关注来源通过视频推荐的方式增长显著，通过视频详情页的方式下降明显。"))
            try? insightStore.savePortrait(FanPortraitInsight(
                capturedAt: Date(), screenshotId: nil, genderMale: 0.27, genderFemale: 0.73,
                ageTop: "<23", ageList: ["<23", "24-30", "31-40", "41-50", ">50"],
                cityTop: "广东", cityList: ["广东", "山东", "江苏", "河北", "河南", "浙江", "四川"],
                conclusion: "近期<23粉丝群体占比较大"))
            try? insightStore.saveInterest(FanInterestInsight(
                capturedAt: Date(), screenshotId: nil, top: "随拍",
                list: ["随拍", "二次元", "游戏", "剧情", "明星", "时尚", "动物"],
                searches: ["民国风 568", "少帅 478", "民国爱情 329"],
                conclusion: "近期全部粉丝关注随拍最多"))
            _ = try? KnowledgeService(db: db).rebuild()
            db.notifyChanged()
        } catch {
            print("UISeed failed: \(error.localizedDescription)")
        }
    }
}
