import Foundation
enum FieldKind {
    case number
    case percent
    case text
    case date
    case int
}

struct FieldDef {
    let key: String
    let label: String
    let kind: FieldKind
}

struct ScreenshotParseOutcome {
    let record: ScreenshotRecord
    let fields: [ScreenshotField]
    let warnings: [String]
    let candidates: [ParsedCandidate]
    let screenType: String
}

enum OCRService {

    // MARK: 字段字典

    static let fieldCatalog: [String: FieldDef] = {
        let defs: [FieldDef] = [
            FieldDef(key: "account_name", label: "账号名称", kind: .text),
            FieldDef(key: "followers", label: "粉丝数", kind: .int),
            FieldDef(key: "total_likes", label: "获赞总数", kind: .int),
            FieldDef(key: "works_count", label: "作品数", kind: .int),
            FieldDef(key: "following", label: "关注数", kind: .int),
            FieldDef(key: "bio", label: "简介", kind: .text),
            FieldDef(key: "title", label: "作品标题", kind: .text),
            FieldDef(key: "topics", label: "话题", kind: .text),
            FieldDef(key: "publish_time", label: "发布时间", kind: .date),
            FieldDef(key: "duration", label: "作品时长(秒)", kind: .int),
            FieldDef(key: "plays", label: "播放量", kind: .int),
            FieldDef(key: "likes", label: "点赞数", kind: .int),
            FieldDef(key: "comments", label: "评论数", kind: .int),
            FieldDef(key: "shares", label: "分享数", kind: .int),
            FieldDef(key: "collects", label: "收藏数", kind: .int),
            FieldDef(key: "completion_rate", label: "完播率", kind: .percent),
            FieldDef(key: "avg_watch_time", label: "平均播放时长(秒)", kind: .number),
            FieldDef(key: "followers_gained", label: "涨粉数", kind: .int),
            FieldDef(key: "followers_lost", label: "脱粉数", kind: .int),
            FieldDef(key: "fan_gender_male", label: "男性粉丝占比", kind: .percent),
            FieldDef(key: "fan_gender_female", label: "女性粉丝占比", kind: .percent),
            FieldDef(key: "fan_age_1", label: "18-23岁占比", kind: .percent),
            FieldDef(key: "fan_age_2", label: "24-30岁占比", kind: .percent),
            FieldDef(key: "fan_age_3", label: "31-40岁占比", kind: .percent),
            FieldDef(key: "fan_age_4", label: "40岁以上占比", kind: .percent),
            FieldDef(key: "fan_region", label: "粉丝地域", kind: .text),
            FieldDef(key: "fan_interests", label: "粉丝兴趣", kind: .text)
        ]
        var map: [String: FieldDef] = [:]
        for d in defs { map[d.key] = d }
        return map
    }()

    static func fieldLabel(_ key: String) -> String {
        if let def = fieldCatalog[key] { return def.label }
        if key.hasPrefix("comment_") { return "评论 \(key.replacingOccurrences(of: "comment_", with: ""))" }
        if key.hasPrefix("work_title_") { return "作品 \(key.replacingOccurrences(of: "work_title_", with: "")) 标题" }
        if key.hasPrefix("work_plays_") { return "作品 \(key.replacingOccurrences(of: "work_plays_", with: "")) 播放" }
        if key.hasPrefix("work_likes_") { return "作品 \(key.replacingOccurrences(of: "work_likes_", with: "")) 点赞" }
        if key.hasPrefix("work_publish_time_") { return "作品 \(key.replacingOccurrences(of: "work_publish_time_", with: "")) 发布时间" }
        return key
    }

    static func requiredKeys(for screenType: String) -> [String] {
        switch screenType {
        case "work_detail":
            return ["title", "publish_time", "plays", "likes", "comments", "shares", "collects", "completion_rate", "followers_gained", "followers_lost"]
        case "profile":
            return ["account_name", "followers", "total_likes", "works_count"]
        case "fan_data":
            return ["fan_gender_male", "fan_gender_female"]
        default:
            return []
        }
    }

    struct ScreenTypeOption: Identifiable {
        let id: String
        let label: String
    }

    static let screenTypeLabels: [ScreenTypeOption] = [
        ScreenTypeOption(id: "work_detail", label: "单作品数据"),
        ScreenTypeOption(id: "profile", label: "账号主页"),
        ScreenTypeOption(id: "work_list", label: "作品列表"),
        ScreenTypeOption(id: "fan_data", label: "粉丝数据"),
        ScreenTypeOption(id: "comment", label: "评论区"),
        ScreenTypeOption(id: "fan_portrait", label: "粉丝画像")
    ]

    static func screenTypeLabel(_ type: String?) -> String {
        guard let type = type else { return "未识别类型" }
        return screenTypeLabels.first { $0.id == type }?.label ?? type
    }

    // MARK: 文件与哈希

    static func sha256Hex(_ data: Data) -> String {
        return data.map { String(format: "%02x", $0) }.joined()
    }
    // MARK: 数值与日期标准化

    static func parseNumber(_ raw: String?) -> Double? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        var s = raw.replacingOccurrences(of: ",", with: "").replacingOccurrences(of: "，", with: "")
        s = s.replacingOccurrences(of: "播放", with: "")
        s = s.replacingOccurrences(of: "次", with: "")
        s = s.replacingOccurrences(of: "个", with: "")
        s = s.replacingOccurrences(of: "人", with: "")
        s = s.trimmingCharacters(in: .whitespaces)
        var multiplier = 1.0
        if s.hasSuffix("%") || s.hasSuffix("％") {
            s.removeLast()
            let cleaned = s.filter { "0123456789.-".contains($0) }
            if let v = Double(cleaned) { return v / 100 }
            return nil
        }
        if s.hasSuffix("万") || s.hasSuffix("w") || s.hasSuffix("W") {
            multiplier = 10000
            s.removeLast()
        } else if s.hasSuffix("亿") {
            multiplier = 100_000_000
            s.removeLast()
        } else if s.hasSuffix("k") || s.hasSuffix("K") {
            multiplier = 1000
            s.removeLast()
        }
        let cleaned = s.filter { "0123456789.-".contains($0) }
        guard let v = Double(cleaned) else { return nil }
        return v * multiplier
    }

    static func parseDate(_ raw: String?) -> Date? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        let formats = ["yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd HH:mm", "yyyy-MM-dd", "yyyy/MM/dd HH:mm", "MM-dd HH:mm", "M月d日"]
        for f in formats {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "zh_CN")
            formatter.timeZone = TimeZone(identifier: "Asia/Shanghai")
            formatter.dateFormat = f
            if let d = formatter.date(from: raw) {
                if f == "MM-dd HH:mm" || f == "M月d日" {
                    // 缺年份，默认今年
                    let year = Calendar.current.component(.year, from: Date())
                    var comps = Calendar.current.dateComponents([.month, .day, .hour, .minute], from: d)
                    comps.year = year
                    if let fixed = Calendar.current.date(from: comps) { return fixed }
                }
                return d
            }
        }
        return nil
    }
}
