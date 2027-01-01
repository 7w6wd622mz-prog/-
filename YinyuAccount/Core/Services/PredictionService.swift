import Foundation

struct PredictionTrack {
    var settledCount: Int
    var hitRate: Double?
    var avgPctError: Double?
    var byLevel: [LevelTrack]
    var modelVersion: String
}

struct LevelTrack: Identifiable {
    var id: String { level }
    let level: String
    let count: Int
    let hitRate: Double
    let avgError: Double
}

struct PredictionService {
    let db: SQLiteDatabase
    private let workRepo: WorkRepo
    private let snapshotRepo: SnapshotRepo
    private let predRepo: PredictionRepo

    init(db: SQLiteDatabase) {
        self.db = db
        self.workRepo = WorkRepo(db: db)
        self.snapshotRepo = SnapshotRepo(db: db)
        self.predRepo = PredictionRepo(db: db)
    }

    // MARK: 预测

    func predict(draft: PredictionDraft) async throws -> PredictionRecord {
        let works = try workRepo.fetchAll()
        let snaps = try snapshotRepo.currentAll()
        let all: [WorkWithSnapshot] = works.map { WorkWithSnapshot(work: $0, snapshot: snaps[$0.id]) }
            .filter { $0.snapshot?.plays != nil }

        // 文案整体评估（未填正文时返回 nil，保持旧逻辑）
        let copyText = (draft.copyText ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let copyReport = CopyFeatureAnalyzer.analyze(
            title: draft.title, copyText: copyText, topics: draft.topics,
            scene: draft.scene, emotion: draft.emotion, durationSec: draft.durationSec
        )

        // 匹配优先级：
        // 1) 填写了正文且文案评估可应用 → 按「正文/标题关键词 + 场景/情绪/话题」综合相关度挑选同类
        // 2) 场景+情绪 → 场景 → 话题 → 全部（与旧版一致）
        var peers: [WorkWithSnapshot] = []
        var criteria = ""
        var copyMatchCount = 0
        if let report = copyReport, report.applied, !copyText.isEmpty {
            let myTopics = Set(draft.topics.map { $0.replacingOccurrences(of: "#", with: "") })
            let sourceText = "\(draft.title) \(copyText) \(draft.topics.joined(separator: " "))"
            var scored: [(item: WorkWithSnapshot, relevance: Double)] = []
            for item in all {
                let sim = CopyFeatureAnalyzer.similarity(text: sourceText, title: item.work.title, topics: item.work.topics)
                let workTopics = Set(item.work.topics.map { $0.replacingOccurrences(of: "#", with: "") })
                let sharedTopic = !myTopics.isEmpty && !workTopics.isEmpty && !myTopics.isDisjoint(with: workTopics)
                var relevance = sim
                if item.work.scene == draft.scene { relevance += 0.10 }
                if item.work.emotion == draft.emotion { relevance += 0.06 }
                if sharedTopic { relevance += 0.06 }
                if relevance >= 0.06 { scored.append((item, relevance)) }
            }
            scored.sort { $0.relevance > $1.relevance }
            let picked = Array(scored.prefix(12)).map { $0.item }
            if picked.count >= 3 {
                peers = picked
                copyMatchCount = picked.count
                criteria = "文案综合匹配（正文/标题关键词重合 + 场景/情绪/话题）"
            }
        }
        if peers.count < 3 {
            let sceneEmotion = all.filter { $0.work.scene == draft.scene && $0.work.emotion == draft.emotion }
            if sceneEmotion.count >= 3 {
                peers = sceneEmotion
                criteria = "场景=\(draft.scene) 且 情绪=\(draft.emotion)"
            } else {
                let sceneOnly = all.filter { $0.work.scene == draft.scene }
                if sceneOnly.count >= 3 {
                    peers = sceneOnly
                    criteria = "场景=\(draft.scene)"
                } else if !draft.topics.isEmpty {
                    let topicClean = Set(draft.topics.map { $0.replacingOccurrences(of: "#", with: "") })
                    let topicMatch = all.filter { item in
                        !Set(item.work.topics.map { $0.replacingOccurrences(of: "#", with: "") }).isDisjoint(with: topicClean)
                    }
                    if topicMatch.count >= 3 {
                        peers = topicMatch
                        criteria = "话题匹配"
                    }
                }
            }
        }
        if peers.count < 3 {
            peers = all
            criteria = "账号全部作品（同类样本不足，退化为全账号基准）"
        }

        let n = peers.count
        guard n >= 3 else {
            throw ServiceError.notEnoughSample("同类有效样本仅 \(n) 条，至少需要 3 条带播放数据的历史作品才能给出预测区间。暂不适合预测，请先补充历史作品数据。")
        }

        let peerSnaps = peers.compactMap { $0.snapshot }

        // 分位置信度
        let level: String
        let baseConfidence: Double
        if n >= 15 { level = "high"; baseConfidence = 0.75 }
        else if n >= 8 { level = "medium"; baseConfidence = 0.6 }
        else { level = "low"; baseConfidence = 0.42 }

        // 修正因子（来自知识库中的时段/时长经验，带置信门槛与上下限）
        let knowledge = try KnowledgeRepo(db: db).fetchActive()
        func factorValue(category: String, itemKey: String) -> (factor: Double, note: String) {
            if let k = knowledge.first(where: { $0.category == category && $0.itemKey == itemKey && $0.effectMetric == "plays" && $0.confidence >= 0.35 }) {
                let f = min(max(k.effectSize, 0.6), 1.6)
                return (f, "\(k.itemKey)：x\(String(format: "%.2f", f))（依据置信度 \(String(format: "%.2f", k.confidence))，样本 \(k.sampleSize) 条）")
            }
            return (1.0, "\(itemKey)：无有效经验条目，按 x1.00")
        }

        let timeBucket = PredictionService.timeBucket(draft.publishTime)
        let durBucket = PredictionService.durationBucket(draft.durationSec)
        let timeFactor = factorValue(category: "publishTime", itemKey: timeBucket)
        let durFactor = factorValue(category: "duration", itemKey: durBucket)
        let copyFactor = copyReport?.factor ?? 1.0
        let totalFactor = min(max(timeFactor.factor * durFactor.factor * copyFactor, 0.5), 1.8)

        // 校准系数（来自历史预测误差反馈）
        let calib = calibrationFactor(level: level)
        let spread = max(1.0, calib)

        func range(_ values: [Double]) -> (low: Int, high: Int, mid: Double)? {
            guard !values.isEmpty else { return nil }
            let p25 = StatsService.percentile(values, 0.25) ?? values[0]
            let p50 = StatsService.median(values) ?? values[0]
            let p75 = StatsService.percentile(values, 0.75) ?? values[0]
            var low = p50 - (p50 - p25) * spread
            var high = p50 + (p75 - p50) * spread
            low = max(0, low * totalFactor)
            high = max(low, high * totalFactor)
            low = low.rounded(.down)
            high = high.rounded(.up)
            return (Int(low), Int(high), p50 * totalFactor)
        }

        let playsRange = range(peerSnaps.compactMap { $0.plays.map(Double.init) })
        let likesRange = range(peerSnaps.compactMap { $0.likes.map(Double.init) })
        let commentsRange = range(peerSnaps.compactMap { $0.comments.map(Double.init) })
        let sharesRange = range(peerSnaps.compactMap { $0.shares.map(Double.init) })
        let followersRange = range(peerSnaps.compactMap { $0.followersGained.map(Double.init) })

        // 离散度 → 置信度折减
        let playsValues = peerSnaps.compactMap { $0.plays.map(Double.init) }
        var spreadPenalty = 1.0
        if let med = StatsService.median(playsValues), med > 0,
           let p25 = StatsService.percentile(playsValues, 0.25),
           let p75 = StatsService.percentile(playsValues, 0.75) {
            let iqrRatio = (p75 - p25) / med
            spreadPenalty = min(max(1 - iqrRatio * 0.4, 0.4), 1.0)
        }
        let confidence = (min(baseConfidence * spreadPenalty, 0.9) * 100).rounded() / 100

        let peerList: [[String: Any]] = peers.prefix(10).map {
            ["title": $0.work.title, "plays": $0.snapshot?.plays ?? 0]
        }
        let factorsDict: [String: Any] = [
            "publish_time": timeFactor.note,
            "duration": durFactor.note,
            "total": totalFactor,
            "copy": copyFactor,
            "copy_score": copyReport?.score ?? 0
        ]
        var basis: [String: Any] = [
            "criteria": criteria,
            "sample_size": n,
            "peers": peerList,
            "factors": factorsDict,
            "calibration_spread": spread,
            "note": "区间为账号同类历史作品中位数与四分位的统计外推，叠加时段/时长/文案结构的弱先验调整，不是实际数据，不承诺流量结果"
        ]
        if copyMatchCount > 0 {
            basis["copy_match_count"] = copyMatchCount
        }
        if let report = copyReport {
            basis["copy"] = PredictionService.copyBasisDict(report)
        }
        if !playsValues.isEmpty {
            let quartiles: [String: Double] = [
                "p25": StatsService.percentile(playsValues, 0.25) ?? 0,
                "p50": StatsService.median(playsValues) ?? 0,
                "p75": StatsService.percentile(playsValues, 0.75) ?? 0
            ]
            basis["quartiles"] = quartiles
        }
        let basisJson = AnalysisService.toJSON(basis)

        let record = PredictionRecord(
            id: ID.new(),
            draftJson: JSONCoding.encode(draft),
            createdAt: Date(),
            horizon: "7d",
            playsLow: playsRange?.low, playsHigh: playsRange?.high,
            likesLow: likesRange?.low, likesHigh: likesRange?.high,
            commentsLow: commentsRange?.low, commentsHigh: commentsRange?.high,
            sharesLow: sharesRange?.low, sharesHigh: sharesRange?.high,
            followersLow: followersRange?.low, followersHigh: followersRange?.high,
            expectedPlays: playsRange?.mid,
            basisJson: basisJson,
            sampleSize: n,
            confidence: confidence,
            confidenceLevel: level,
            modelVersion: modelVersion(),
            status: "pending"
        )
        try predRepo.save(record)
        return record
    }

    static func timeBucket(_ date: Date) -> String {
        let hour = Calendar.current.component(.hour, from: date)
        switch hour {
        case 0..<6: return "凌晨 0-6 点"
        case 6..<12: return "上午 6-12 点"
        case 12..<18: return "下午 12-18 点"
        default: return "晚间 18-24 点"
        }
    }

    static func durationBucket(_ duration: Int) -> String {
        switch duration {
        case ...20: return "短时长（≤20秒）"
        case 21...40: return "中时长（21-40秒）"
        case 41...60: return "较长时长（41-60秒）"
        default: return "长时长（>60秒）"
        }
    }

    static func levelLabel(_ level: String) -> String {
        switch level {
        case "high": return "高"
        case "medium": return "中"
        case "low": return "低"
        default: return "不足"
        }
    }

    /// 回填输入解析：支持 "9200"、"9,200"、"1.2万"、"1.2w"、"3千"、"5k"
    static func parseCountInput(_ text: String) -> Int? {
        var s = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: "，", with: "")
            .replacingOccurrences(of: " ", with: "")
        guard !s.isEmpty else { return nil }
        var multiplier = 1.0
        let lower = s.lowercased()
        if s.hasSuffix("万") || lower.hasSuffix("w") {
            multiplier = 10_000
            s.removeLast()
        } else if s.hasSuffix("千") || lower.hasSuffix("k") {
            multiplier = 1_000
            s.removeLast()
        }
        guard let v = Double(s), v.isFinite, v >= 0 else { return nil }
        let result = (v * multiplier).rounded()
        guard result <= 9_999_999_999 else { return nil }
        return Int(result)
    }

    // MARK: 校准系数与模型版本（app_settings）

    private func settingValue(_ key: String) -> String? {
        (try? db.query("SELECT value FROM app_settings WHERE key = ?", [key]).first?.string("value")) ?? nil
    }

    private func setSetting(_ key: String, _ value: String) {
        _ = try? db.run("INSERT OR REPLACE INTO app_settings (key, value, updated_at) VALUES (?, ?, ?)", [key, value, Date()])
    }

    private func calibrationFactor(level: String) -> Double {
        if let v = settingValue("calib_\(level)"), let d = Double(v) { return d }
        return 1.0
    }

    func modelVersion() -> String {
        settingValue("prediction_model_version") ?? "v1.0"
    }

    // MARK: 回填与误差

    func settle(predictionId: String, workId: String, snapshot: MetricSnapshot) throws -> PredictionActual {
        var actual: [String: Int] = [:]
        if let v = snapshot.plays { actual["plays"] = v }
        if let v = snapshot.likes { actual["likes"] = v }
        if let v = snapshot.comments { actual["comments"] = v }
        if let v = snapshot.shares { actual["shares"] = v }
        if let v = snapshot.followersGained { actual["followers_gained"] = v }
        return try recordSettlement(predictionId: predictionId, workId: workId, actual: actual)
    }

    /// 直接在预测记录里填写实际表现（不依赖作品快照）。重复调用会覆盖同一条预测的回填值。
    func settleManual(predictionId: String, metrics: PredictionMetrics) throws -> PredictionActual {
        var actual: [String: Int] = ["plays": metrics.plays]
        if let v = metrics.likes { actual["likes"] = v }
        if let v = metrics.comments { actual["comments"] = v }
        if let v = metrics.shares { actual["shares"] = v }
        if let v = metrics.followersGained { actual["followers_gained"] = v }
        let existing = try predRepo.actual(predictionId: predictionId)
        return try recordSettlement(predictionId: predictionId, workId: existing?.workId ?? "manual", actual: actual)
    }

    private func recordSettlement(predictionId: String, workId: String, actual: [String: Int]) throws -> PredictionActual {
        guard let pred = try predRepo.fetch(id: predictionId) else {
            throw ServiceError.noData("找不到对应的预测记录")
        }
        guard let playsLow = pred.playsLow, let playsHigh = pred.playsHigh else {
            throw ServiceError.noData("该预测没有有效区间，无法回填评估")
        }
        guard let actualPlaysValue = actual["plays"] else {
            throw ServiceError.invalidInput("请填写实际播放量")
        }
        for (_, value) in actual where value < 0 {
            throw ServiceError.invalidInput("回填数据不能为负数")
        }
        if actualPlaysValue < 0 {
            throw ServiceError.invalidInput("实际播放量不能为负数")
        }

        var actualDouble: [String: Double] = [:]
        for (key, value) in actual { actualDouble[key] = Double(value) }

        var ranges: [String: (Int, Int)] = ["plays": (playsLow, playsHigh)]
        if let l = pred.likesLow, let h = pred.likesHigh { ranges["likes"] = (l, h) }
        if let l = pred.commentsLow, let h = pred.commentsHigh { ranges["comments"] = (l, h) }
        if let l = pred.sharesLow, let h = pred.sharesHigh { ranges["shares"] = (l, h) }
        if let l = pred.followersLow, let h = pred.followersHigh { ranges["followers_gained"] = (l, h) }

        var hit: [String: Bool] = [:]
        var pctError: [String: Double] = [:]
        for (key, value) in actualDouble {
            guard let r = ranges[key] else { continue }
            hit[key] = value >= Double(r.0) && value <= Double(r.1)
            let mid = Double(r.0 + r.1) / 2
            if mid > 0 { pctError[key] = abs(value - mid) / mid }
            else if value > 0 { pctError[key] = 1.0 }
        }

        let bias: String
        if actualPlaysValue > playsHigh { bias = "over" }
        else if actualPlaysValue < playsLow { bias = "under" }
        else { bias = "close" }

        var actualDict: [String: Any] = [:]
        for (key, value) in actual { actualDict[key] = value }

        // 重复回填时沿用同一条记录，避免同一预测出现多条实际结果
        let existing = try predRepo.actual(predictionId: predictionId)
        let actualModel = PredictionActual(
            id: existing?.id ?? ID.new(), predictionId: predictionId, workId: workId, settledAt: Date(),
            actualJson: AnalysisService.toJSON(actualDict),
            hitInRangeJson: AnalysisService.toJSON(hit),
            pctErrorJson: AnalysisService.toJSON(pctError),
            biasDirection: bias
        )
        try predRepo.saveActual(actualModel)
        try predRepo.updateStatus(id: predictionId, status: "settled")
        try calibrate()
        return actualModel
    }

    static func copyBasisDict(_ report: CopyFeatureReport) -> [String: Any] {
        let hits = report.items.filter { $0.hit }.map { "\($0.label)（+\($0.weight)）：\($0.detail)" }
        let missing = report.items.filter { !$0.hit }.map { "\($0.label)：\($0.detail)" }
        return [
            "score": report.score,
            "char_count": report.charCount,
            "sentence_count": report.sentenceCount,
            "avg_sentence_length": report.avgSentenceLength,
            "chars_per_second": report.charsPerSecond ?? 0,
            "factor": report.factor,
            "applied": report.applied,
            "summary": report.summary,
            "hits": hits,
            "missing": missing,
            "suggestions": report.suggestions
        ]
    }

    // MARK: 校验并校准

    func calibrate() throws {
        let predictions = try predRepo.fetchAll()
        let actuals = try predRepo.fetchAllActuals()
        let actualMap = Dictionary(uniqueKeysWithValues: actuals.map { ($0.predictionId, $0) })

        let levels = ["high", "medium", "low"]
        var changed = false
        for level in levels {
            let matched = predictions.filter { $0.confidenceLevel == level && actualMap[$0.id] != nil }
            guard matched.count >= 4 else { continue }
            let hits = matched.filter { p in
                guard let a = actualMap[p.id],
                      let hitDict = try? JSONSerialization.jsonObject(with: Data(a.hitInRangeJson.utf8)) as? [String: Bool] else { return false }
                return hitDict["plays"] ?? false
            }.count
            let hitRate = Double(hits) / Double(matched.count)
            var factor = calibrationFactor(level: level)
            if hitRate < 0.35 {
                factor = min(factor * 1.25, 2.0)
            } else if hitRate > 0.8 {
                factor = max(factor * 0.9, 1.0)
            } else {
                continue
            }
            let rounded = (factor * 100).rounded() / 100
            if abs(rounded - calibrationFactor(level: level)) > 0.001 {
                setSetting("calib_\(level)", String(rounded))
                changed = true
            }
        }
        if changed {
            let current = modelVersion().replacingOccurrences(of: "v", with: "")
            let parts = current.split(separator: ".").compactMap { Int($0) }
            let major = parts.first ?? 1
            let minor = (parts.count > 1 ? parts[1] : 0) + 1
            setSetting("prediction_model_version", "v\(major).\(minor)")
        }
    }

    func trackRecord() throws -> PredictionTrack {
        let predictions = try predRepo.fetchAll()
        let actuals = try predRepo.fetchAllActuals()
        let actualMap = Dictionary(uniqueKeysWithValues: actuals.map { ($0.predictionId, $0) })

        var totalHits = 0
        var totalSettled = 0
        var errorSum = 0.0
        var errorCount = 0
        var levelMap: [String: (count: Int, hits: Int, errSum: Double, errCount: Int)] = [:]

        for p in predictions {
            guard let actual = actualMap[p.id] else { continue }
            guard let hitDict = try? JSONSerialization.jsonObject(with: Data(actual.hitInRangeJson.utf8)) as? [String: Bool] else { continue }
            let hit = hitDict["plays"] ?? false
            totalSettled += 1
            if hit { totalHits += 1 }
            var pct: Double? = nil
            if let errDict = try? JSONSerialization.jsonObject(with: Data(actual.pctErrorJson.utf8)) as? [String: Double] {
                pct = errDict["plays"]
            }
            if let pct = pct {
                errorSum += pct
                errorCount += 1
            }
            var entry = levelMap[p.confidenceLevel] ?? (0, 0, 0, 0)
            entry.count += 1
            if hit { entry.hits += 1 }
            if let pct = pct { entry.errSum += pct; entry.errCount += 1 }
            levelMap[p.confidenceLevel] = entry
        }

        let byLevel = levelMap.map { (key, value) -> LevelTrack in
            LevelTrack(
                level: key, count: value.count,
                hitRate: value.count > 0 ? Double(value.hits) / Double(value.count) : 0,
                avgError: value.errCount > 0 ? value.errSum / Double(value.errCount) : 0
            )
        }.sorted { $0.level < $1.level }

        return PredictionTrack(
            settledCount: totalSettled,
            hitRate: totalSettled > 0 ? Double(totalHits) / Double(totalSettled) : nil,
            avgPctError: errorCount > 0 ? errorSum / Double(errorCount) : nil,
            byLevel: byLevel,
            modelVersion: modelVersion()
        )
    }

    func pendingPredictions() throws -> [PredictionRecord] {
        try predRepo.fetchAll().filter { $0.status == "pending" && $0.playsLow != nil }
    }

    func allPredictions() throws -> [PredictionRecord] {
        try predRepo.fetchAll()
    }

    func actual(for predictionId: String) throws -> PredictionActual? {
        try predRepo.actual(predictionId: predictionId)
    }
}
