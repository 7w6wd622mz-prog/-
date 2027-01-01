import Foundation

// MARK: - 粉丝截图数据（粉丝分析 / 粉丝画像 / 粉丝兴趣），存于 app_settings 的 JSON 键

struct FanAnalysisInsight: Codable, Equatable {
    var capturedAt: Date
    var screenshotId: String?
    var fanIndex: Int?
    var fanIndexChange7d: Double?
    var active30d: Int?
    var activeChange7d: Double?
    var netGain30d: Int?
    var netGain7d: Int?
    var unfollow30d: Int?
    var unfollow7d: Int?
    var revisit30d: Int?
    var revisit7d: Int?
    var sourceTop: String?
    var sourceTopShare: Double?
    var sourceTopChange: String?
    var sourceSummary: String?
    /// 截图识别 / AI 校准后的综合置信度（0~1），旧数据为 nil
    var confidence: Double? = nil
    /// 参与合并的截图 id（多张截图分析同一类粉丝数据时保留来源）
    var sourceScreenshotIds: [String]? = nil
}

struct FanPortraitInsight: Codable, Equatable {
    var capturedAt: Date
    var screenshotId: String?
    var genderMale: Double?
    var genderFemale: Double?
    var ageTop: String?
    var ageList: [String]
    var cityTop: String?
    var cityList: [String]
    var conclusion: String?
    var confidence: Double? = nil
    var sourceScreenshotIds: [String]? = nil
}

struct FanInterestInsight: Codable, Equatable {
    var capturedAt: Date
    var screenshotId: String?
    var top: String?
    var list: [String]
    var searches: [String]
    var conclusion: String?
    var confidence: Double? = nil
    var sourceScreenshotIds: [String]? = nil
}

/// 粉丝数据非破坏性合并：新截图只有部分字段时保留已有值，多张截图互补。
enum FanInsightMerger {

    private static func mergedIds(_ base: [String]?, _ incoming: [String]?, fallbackBase: String?, fallbackIncoming: String?) -> [String]? {
        var out: [String] = []
        for arr in [base ?? [], incoming ?? []] {
            for s in arr where !s.isEmpty && !out.contains(s) { out.append(s) }
        }
        for f in [fallbackBase, fallbackIncoming] {
            if let f = f, !f.isEmpty, !out.contains(f) { out.append(f) }
        }
        return out.isEmpty ? nil : out
    }

    static func mergeAnalysis(base: FanAnalysisInsight?, incoming: FanAnalysisInsight) -> FanAnalysisInsight {
        guard let b = base else { return incoming }
        var out = incoming
        out.fanIndex = incoming.fanIndex ?? b.fanIndex
        out.fanIndexChange7d = incoming.fanIndexChange7d ?? b.fanIndexChange7d
        out.active30d = incoming.active30d ?? b.active30d
        out.activeChange7d = incoming.activeChange7d ?? b.activeChange7d
        out.netGain30d = incoming.netGain30d ?? b.netGain30d
        out.netGain7d = incoming.netGain7d ?? b.netGain7d
        out.unfollow30d = incoming.unfollow30d ?? b.unfollow30d
        out.unfollow7d = incoming.unfollow7d ?? b.unfollow7d
        out.revisit30d = incoming.revisit30d ?? b.revisit30d
        out.revisit7d = incoming.revisit7d ?? b.revisit7d
        out.sourceTop = incoming.sourceTop ?? b.sourceTop
        out.sourceTopShare = incoming.sourceTopShare ?? b.sourceTopShare
        out.sourceTopChange = incoming.sourceTopChange ?? b.sourceTopChange
        out.sourceSummary = incoming.sourceSummary ?? b.sourceSummary
        out.screenshotId = incoming.screenshotId ?? b.screenshotId
        out.confidence = incoming.confidence ?? b.confidence
        out.sourceScreenshotIds = mergedIds(b.sourceScreenshotIds, incoming.sourceScreenshotIds,
                                            fallbackBase: b.screenshotId, fallbackIncoming: incoming.screenshotId)
        return out
    }

    static func mergePortrait(base: FanPortraitInsight?, incoming: FanPortraitInsight) -> FanPortraitInsight {
        guard let b = base else { return incoming }
        var out = incoming
        out.genderMale = incoming.genderMale ?? b.genderMale
        out.genderFemale = incoming.genderFemale ?? b.genderFemale
        out.ageTop = incoming.ageTop ?? b.ageTop
        out.ageList = incoming.ageList.isEmpty ? b.ageList : incoming.ageList
        out.cityTop = incoming.cityTop ?? b.cityTop
        out.cityList = incoming.cityList.isEmpty ? b.cityList : incoming.cityList
        out.conclusion = incoming.conclusion ?? b.conclusion
        out.screenshotId = incoming.screenshotId ?? b.screenshotId
        out.confidence = incoming.confidence ?? b.confidence
        out.sourceScreenshotIds = mergedIds(b.sourceScreenshotIds, incoming.sourceScreenshotIds,
                                            fallbackBase: b.screenshotId, fallbackIncoming: incoming.screenshotId)
        return out
    }

    static func mergeInterest(base: FanInterestInsight?, incoming: FanInterestInsight) -> FanInterestInsight {
        guard let b = base else { return incoming }
        var out = incoming
        out.top = incoming.top ?? b.top
        out.list = incoming.list.isEmpty ? b.list : incoming.list
        out.searches = incoming.searches.isEmpty ? b.searches : incoming.searches
        out.conclusion = incoming.conclusion ?? b.conclusion
        out.screenshotId = incoming.screenshotId ?? b.screenshotId
        out.confidence = incoming.confidence ?? b.confidence
        out.sourceScreenshotIds = mergedIds(b.sourceScreenshotIds, incoming.sourceScreenshotIds,
                                            fallbackBase: b.screenshotId, fallbackIncoming: incoming.screenshotId)
        return out
    }
}

struct FanInsightStore {
    let db: SQLiteDatabase

    static let analysisKey = "fan_analysis_json"
    static let portraitKey = "fan_portrait_json"
    static let interestKey = "fan_interest_json"

    private func saveJSON(_ json: String, key: String) throws {
        try db.run("INSERT OR REPLACE INTO app_settings (key, value, updated_at) VALUES (?, ?, ?)", [key, json, Date()])
    }

    private func loadJSON<T: Decodable>(_ type: T.Type, key: String) -> T? {
        guard let row = try? db.query("SELECT value FROM app_settings WHERE key = ?", [key]).first,
              let text = row.string("value") else { return nil }
        return JSONCoding.decode(type, from: text)
    }

    func saveAnalysis(_ value: FanAnalysisInsight) throws {
        try saveJSON(JSONCoding.encode(value), key: Self.analysisKey)
        db.notifyChanged()
    }

    func latestAnalysis() -> FanAnalysisInsight? {
        loadJSON(FanAnalysisInsight.self, key: Self.analysisKey)
    }

    func savePortrait(_ value: FanPortraitInsight) throws {
        try saveJSON(JSONCoding.encode(value), key: Self.portraitKey)
        db.notifyChanged()
    }

    func latestPortrait() -> FanPortraitInsight? {
        loadJSON(FanPortraitInsight.self, key: Self.portraitKey)
    }

    func saveInterest(_ value: FanInterestInsight) throws {
        try saveJSON(JSONCoding.encode(value), key: Self.interestKey)
        db.notifyChanged()
    }

    func latestInterest() -> FanInterestInsight? {
        loadJSON(FanInterestInsight.self, key: Self.interestKey)
    }
}
