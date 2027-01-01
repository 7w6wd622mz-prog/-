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
            try? db.run("DELETE FROM prediction_actuals WHERE prediction_id LIKE 'seed-pred-%'")
            try? db.run("DELETE FROM predictions WHERE id LIKE 'seed-pred-%'")
            try? db.run("DELETE FROM copy_drafts WHERE batch_id = 'uitest_seed'")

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

            // 仅测试环境：演示「粉丝分析 / 粉丝画像 / 粉丝兴趣」截图识别后的落库数据；
            // 不预置 account_followers，让总览的粉丝数与净涨粉走「粉丝分析截图」补齐路径（粉丝指数 18500 / 30日净增 6）

            let insightStore = FanInsightStore(db: db)
            var seedAnalysis = FanAnalysisInsight(
                capturedAt: Date(), screenshotId: nil, fanIndex: 18500, fanIndexChange7d: 0.0003,
                active30d: 267, activeChange7d: -0.0074, netGain30d: 6, netGain7d: 4,
                unfollow30d: 191, unfollow7d: 49, revisit30d: 169, revisit7d: 51,
                sourceTop: "视频推荐", sourceTopShare: 0.767, sourceTopChange: "+228.6%",
                sourceSummary: "你的粉丝关注来源通过视频推荐的方式增长显著，通过视频详情页的方式下降明显。")
            seedAnalysis.confidence = 0.92
            seedAnalysis.sourceScreenshotIds = ["seed-fan-data"]
            try? insightStore.saveAnalysis(seedAnalysis)
            var seedPortrait = FanPortraitInsight(
                capturedAt: Date(), screenshotId: nil, genderMale: 0.27, genderFemale: 0.73,
                ageTop: "<23", ageList: ["<23", "24-30", "31-40", "41-50", ">50"],
                cityTop: "广东", cityList: ["广东", "山东", "江苏", "河北", "河南", "浙江", "四川"],
                conclusion: "近期<23粉丝群体占比较大")
            seedPortrait.confidence = 0.90
            seedPortrait.sourceScreenshotIds = ["seed-fan-portrait"]
            try? insightStore.savePortrait(seedPortrait)
            var seedInterest = FanInterestInsight(
                capturedAt: Date(), screenshotId: nil, top: "随拍",
                list: ["随拍", "二次元", "游戏", "剧情", "明星", "时尚", "动物"],
                searches: ["民国风 568", "少帅 478", "民国爱情 329"],
                conclusion: "近期全部粉丝关注随拍最多")
            seedInterest.confidence = 0.88
            seedInterest.sourceScreenshotIds = ["seed-fan-interest"]
            try? insightStore.saveInterest(seedInterest)
            _ = try? KnowledgeService(db: db).rebuild()
            seedPredictions(db: db, generation: generation)
            seedCopyDrafts(db: db, generation: generation)
            db.notifyChanged()
        } catch {
            print("UISeed failed: \(error.localizedDescription)")
        }
    }

    /// 仅 UI 测试环境：写入两条演示预测（一条已回填、一条待回填），用于验证回填入口与文案预测展示
    private static func seedPredictions(db: SQLiteDatabase, generation: Int) {
        let repo = PredictionRepo(db: db)
        let now = Date()

        // 旧的一条：已回填示例
        let oldDraft = PredictionDraft(
            title: "深夜低音只给你听", topics: ["#声控男友", "#深夜"],
            publishTime: now.addingTimeInterval(-3 * 86400), durationSec: 40,
            scene: "声控男友", emotion: "心动", scriptId: nil,
            copyText: "这么晚了还没睡吗？把耳机戴上，今晚只把低音留给你一个人。听完记得告诉我，你最喜欢哪一句。"
        )
        let oldReport = CopyFeatureAnalyzer.analyze(
            title: oldDraft.title, copyText: oldDraft.copyText, topics: oldDraft.topics,
            scene: oldDraft.scene, emotion: oldDraft.emotion, durationSec: oldDraft.durationSec
        )
        var oldBasis: [String: Any] = [
            "criteria": "场景=声控男友 且 情绪=心动",
            "sample_size": 6,
            "peers": [["title": "深夜低音只给你听", "plays": 48000]],
            "factors": ["total": 1.0, "copy": oldReport?.factor ?? 1.0, "copy_score": oldReport?.score ?? 0,
                        "publish_time": "晚间 18-24 点：按 x1.00", "duration": "中时长（21-40秒）：按 x1.00"],
            "calibration_spread": 1.0,
            "note": "区间为账号同类历史作品中位数与四分位的统计外推，叠加时段/时长/文案结构的弱先验调整，不是实际数据，不承诺流量结果"
        ]
        if let report = oldReport { oldBasis["copy"] = PredictionService.copyBasisDict(report) }
        let oldPred = PredictionRecord(
            id: "seed-pred-old-\(generation)", draftJson: JSONCoding.encode(oldDraft),
            createdAt: now.addingTimeInterval(-3 * 86400), horizon: "7d",
            playsLow: 24000, playsHigh: 58000, likesLow: 1600, likesHigh: 4200,
            commentsLow: 120, commentsHigh: 380, sharesLow: 60, sharesHigh: 220,
            followersLow: 160, followersHigh: 520, expectedPlays: 41000,
            basisJson: AnalysisService.toJSON(oldBasis), sampleSize: 6, confidence: 0.35,
            confidenceLevel: "low", modelVersion: "v1.0", status: "settled"
        )
        try? repo.save(oldPred)
        let oldActual = PredictionActual(
            id: "seed-act-old-\(generation)", predictionId: oldPred.id, workId: "manual",
            settledAt: now.addingTimeInterval(-2 * 86400),
            actualJson: AnalysisService.toJSON(["plays": 46300, "likes": 3100, "comments": 240, "shares": 150, "followers_gained": 390]),
            hitInRangeJson: AnalysisService.toJSON(["plays": true, "likes": true, "comments": true, "shares": true, "followers_gained": true]),
            pctErrorJson: AnalysisService.toJSON(["plays": 0.21, "likes": 0.15, "comments": 0.14, "shares": 0.11, "followers_gained": 0.14]),
            biasDirection: "close"
        )
        try? repo.saveActual(oldActual)

        // 最新的一条：待回填（含完整文案，预测依据里带文案综合评估）
        let title = "睡前只哄你一个人"
        let copy = "姐姐，今天有没有想我呀？睡前把耳朵借给我好不好，我压低声音，只哄你一个人。听完记得在评论区告诉我，你最喜欢哪一句。如果喜欢，记得点个关注，下次更新不迷路。明天继续陪你，晚安。"
        let draft = PredictionDraft(
            title: title, topics: ["#撒娇", "#晚安"], publishTime: now, durationSec: 30,
            scene: "粘人小狗", emotion: "撒娇", scriptId: nil, copyText: copy
        )
        guard let report = CopyFeatureAnalyzer.analyze(
            title: title, copyText: copy, topics: draft.topics,
            scene: draft.scene, emotion: draft.emotion, durationSec: draft.durationSec
        ) else { return }
        let basis: [String: Any] = [
            "criteria": "文案综合匹配（正文/标题关键词重合 + 场景/情绪/话题）",
            "sample_size": 12,
            "peers": [["title": "姐姐今天只许想我", "plays": 59200], ["title": "睡前耳边哄哄你", "plays": 64400]],
            "factors": ["total": report.factor, "copy": report.factor, "copy_score": report.score,
                        "publish_time": "晚间 18-24 点：按 x1.00", "duration": "中时长（21-40秒）：按 x1.00"],
            "calibration_spread": 1.0,
            "copy_match_count": 12,
            "copy": PredictionService.copyBasisDict(report),
            "note": "区间为账号同类历史作品中位数与四分位的统计外推，叠加时段/时长/文案结构的弱先验调整，不是实际数据，不承诺流量结果"
        ]
        let prediction = PredictionRecord(
            id: "seed-pred-\(generation)", draftJson: JSONCoding.encode(draft),
            createdAt: now.addingTimeInterval(60), horizon: "7d",
            playsLow: 30000, playsHigh: 76000, likesLow: 1800, likesHigh: 4700,
            commentsLow: 180, commentsHigh: 520, sharesLow: 90, sharesHigh: 300,
            followersLow: 250, followersHigh: 640, expectedPlays: 50600,
            basisJson: AnalysisService.toJSON(basis), sampleSize: 12, confidence: 0.52,
            confidenceLevel: "medium", modelVersion: "v1.0", status: "pending"
        )
        try? repo.save(prediction)
    }

    /// 仅 UI 测试环境：写入 3 条 AI 参考文案草稿，用于验证文案库列表、改写与状态保存
    private static func seedCopyDrafts(db: SQLiteDatabase, generation: Int) {
        let repo = CopyDraftRepo(db: db)
        let now = Date()
        let specs: [(String, String, [String], String, String, String, String, Int)] = [
            ("下班地铁的低音语音",
             "下班了吗？把耳机戴上，别急着回消息。今天辛苦了，先听我说一句：你已经做得很好了。窗外的灯一闪一闪，我就在你耳边，陪你坐完这一站。评论区告诉我，你今天最想听哪一句？",
             ["#声控男友", "#下班陪伴", "#低音"], "延续爆款 · 声控男友", "历史话题 #声控男友 平均播放最高；沿用低声陪伴结构 + 评论区互动结尾", "声控男友", "温柔", 30),
            ("周末赖床哄睡版",
             "姐姐，还赖在床上吗？窗帘没拉开之前，都不用起来。把被子拉好，我数三下，你就把眼睛闭上……一、二、三。睡不着就回来听我说晚安，关注我，每个周末都哄你。",
             ["#撒娇", "#哄睡", "#周末"], "延续爆款 · 撒娇", "历史高播放作品《睡前耳边哄哄你》同场景同情绪；结尾加了关注引导", "粘人小狗", "撒娇", 40),
            ("早安，只对你撒娇",
             "早安呀。今天也要先想我一下再起床，好不好？刷牙的时候听我一句，早饭要好好吃。要是今天累了，晚上回来我再哄你。记得点个关注，别让我找不到你。",
             ["#年下弟弟", "#早安", "#撒娇"], "拓展新场景 · 年下弟弟", "历史话题 #早安 使用次数较多但平均播放一般，用来测试新方向；沿用称呼开头 + 日常陪伴", "年下弟弟", "温柔", 30)
        ]
        for (i, spec) in specs.enumerated() {
            let draft = CopyDraft(
                id: "seed-copy-\(generation)-\(i)", title: spec.0, body: spec.1, topics: spec.2,
                direction: spec.3, rationale: spec.4, scene: spec.5, emotion: spec.6, durationSec: spec.7,
                status: "draft", source: "ai", isFavorite: false, batchId: "uitest_seed",
                createdAt: now.addingTimeInterval(-Double(i) * 60), updatedAt: now.addingTimeInterval(-Double(i) * 60),
                deletedAt: nil
            )
            try? repo.save(draft)
        }
    }
}
