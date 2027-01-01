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
}

struct FanInterestInsight: Codable, Equatable {
    var capturedAt: Date
    var screenshotId: String?
    var top: String?
    var list: [String]
    var searches: [String]
    var conclusion: String?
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
