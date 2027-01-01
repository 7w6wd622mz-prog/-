import Foundation

// MARK: - OCR 文本块（Vision 归一化坐标，origin 左下）

struct OCRBlock: Equatable, Codable {
    var text: String
    var x: Double
    var y: Double
    var w: Double
    var h: Double

    var centerX: Double { x + w / 2 }
    var centerY: Double { y + h / 2 }
    var rightX: Double { x + w }
}

// MARK: - 字段定义与截图结构（iOS 与 Linux 逻辑测试共用，纯 Foundation）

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

struct ScreenTypeOption: Identifiable {
    let id: String
    let label: String
}

struct ScreenshotParseOutcome {
    let record: ScreenshotRecord
    let fields: [ScreenshotField]
    let warnings: [String]
    let candidates: [ParsedCandidate]
    let screenType: String
}

enum ScreenshotSchema {

    static let fieldCatalog: [String: FieldDef] = {
        let defs: [FieldDef] = [
            // 账号主页
            FieldDef(key: "account_name", label: "账号名称", kind: .text),
            FieldDef(key: "followers", label: "粉丝数", kind: .int),
            FieldDef(key: "total_likes", label: "获赞总数", kind: .int),
            FieldDef(key: "works_count", label: "作品数", kind: .int),
            FieldDef(key: "following", label: "关注数", kind: .int),
            FieldDef(key: "bio", label: "简介", kind: .text),
            // 作品
            FieldDef(key: "title", label: "作品标题", kind: .text),
            FieldDef(key: "topics", label: "话题", kind: .text),
            FieldDef(key: "publish_time", label: "发布时间", kind: .date),
            FieldDef(key: "duration", label: "作品时长(秒)", kind: .int),
            FieldDef(key: "plays", label: "播放量", kind: .int),
            FieldDef(key: "likes", label: "点赞数", kind: .int),
            FieldDef(key: "comments", label: "评论数", kind: .int),
            FieldDef(key: "shares", label: "分享数", kind: .int),
            FieldDef(key: "collects", label: "收藏数", kind: .int),
            FieldDef(key: "danmaku", label: "弹幕量", kind: .int),
            FieldDef(key: "completion_rate", label: "完播率", kind: .percent),
            FieldDef(key: "bounce_rate_2s", label: "2s 跳出率", kind: .percent),
            FieldDef(key: "avg_watch_time", label: "平均播放时长(秒)", kind: .number),
            FieldDef(key: "followers_gained", label: "涨粉数", kind: .int),
            FieldDef(key: "followers_lost", label: "脱粉数", kind: .int),
            FieldDef(key: "traffic_incentive", label: "流量激励", kind: .int),
            FieldDef(key: "play_change", label: "播放量较往期", kind: .text),
            // 粉丝分析（基础数据 + 关注来源）
            FieldDef(key: "fan_index", label: "粉丝指数（粉丝数）", kind: .int),
            FieldDef(key: "fan_index_change_7d", label: "粉丝指数近7日变化", kind: .percent),
            FieldDef(key: "fan_active_30d", label: "30日互动粉丝", kind: .int),
            FieldDef(key: "fan_active_change_7d", label: "互动粉丝近7日变化", kind: .percent),
            FieldDef(key: "fan_net_gain_30d", label: "30日净增粉丝", kind: .int),
            FieldDef(key: "fan_net_gain_7d", label: "7日净增粉丝", kind: .int),
            FieldDef(key: "fan_unfollow_30d", label: "30日取关粉丝", kind: .int),
            FieldDef(key: "fan_unfollow_7d", label: "7日取关粉丝", kind: .int),
            FieldDef(key: "fan_revisit_30d", label: "30日回访粉丝", kind: .int),
            FieldDef(key: "fan_revisit_7d", label: "7日回访粉丝", kind: .int),
            FieldDef(key: "fan_source_top", label: "关注来源首位渠道", kind: .text),
            FieldDef(key: "fan_source_top_share", label: "首位来源占比", kind: .percent),
            FieldDef(key: "fan_source_top_change", label: "首位来源较7日变化", kind: .text),
            FieldDef(key: "fan_source_summary", label: "关注来源结论", kind: .text),
            // 粉丝画像
            FieldDef(key: "fan_portrait_conclusion", label: "核心结论", kind: .text),
            FieldDef(key: "fan_gender_male", label: "男性粉丝占比", kind: .percent),
            FieldDef(key: "fan_gender_female", label: "女性粉丝占比", kind: .percent),
            FieldDef(key: "fan_age_top", label: "人数最多年龄段", kind: .text),
            FieldDef(key: "fan_age_list", label: "年龄区间顺序", kind: .text),
            FieldDef(key: "fan_age_1", label: "<23岁占比", kind: .percent),
            FieldDef(key: "fan_age_2", label: "24-30岁占比", kind: .percent),
            FieldDef(key: "fan_age_3", label: "31-40岁占比", kind: .percent),
            FieldDef(key: "fan_age_4", label: "41-50岁占比", kind: .percent),
            FieldDef(key: "fan_age_5", label: ">50岁占比", kind: .percent),
            FieldDef(key: "fan_city_top", label: "人数最多城市", kind: .text),
            FieldDef(key: "fan_city_list", label: "城市顺序", kind: .text),
            FieldDef(key: "fan_region", label: "粉丝地域", kind: .text),
            // 粉丝兴趣
            FieldDef(key: "fan_interest_conclusion", label: "核心结论", kind: .text),
            FieldDef(key: "fan_interest_top", label: "最感兴趣内容", kind: .text),
            FieldDef(key: "fan_interest_list", label: "兴趣分布顺序", kind: .text),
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
        if key.hasPrefix("work_comments_") { return "作品 \(key.replacingOccurrences(of: "work_comments_", with: "")) 评论" }
        if key.hasPrefix("work_shares_") { return "作品 \(key.replacingOccurrences(of: "work_shares_", with: "")) 分享" }
        if key.hasPrefix("work_publish_time_") { return "作品 \(key.replacingOccurrences(of: "work_publish_time_", with: "")) 发布时间" }
        if key.hasPrefix("work_duration_") { return "作品 \(key.replacingOccurrences(of: "work_duration_", with: "")) 时长(秒)" }
        if key.hasPrefix("work_traffic_") { return "作品 \(key.replacingOccurrences(of: "work_traffic_", with: "")) 流量激励" }
        if key.hasPrefix("fan_search_") { return "粉丝常搜词 \(key.replacingOccurrences(of: "fan_search_", with: ""))" }
        return key
    }

    static func requiredKeys(for screenType: String) -> [String] {
        switch screenType {
        case "work_detail":
            return ["title", "publish_time", "plays", "likes", "comments", "shares", "collects", "completion_rate",
                    "avg_watch_time", "followers_gained", "followers_lost"]
        case "profile":
            return ["account_name", "followers", "total_likes", "works_count"]
        case "fan_data":
            return ["fan_index", "fan_active_30d", "fan_net_gain_30d", "fan_unfollow_30d", "fan_revisit_30d"]
        case "fan_portrait":
            return ["fan_gender_male", "fan_gender_female", "fan_age_top", "fan_city_top"]
        case "fan_interest":
            return ["fan_interest_top", "fan_interest_list"]
        default:
            return []
        }
    }

    static let screenTypeLabels: [ScreenTypeOption] = [
        ScreenTypeOption(id: "work_detail", label: "单作品数据"),
        ScreenTypeOption(id: "work_list", label: "作品分析（列表）"),
        ScreenTypeOption(id: "profile", label: "账号主页"),
        ScreenTypeOption(id: "fan_data", label: "粉丝分析"),
        ScreenTypeOption(id: "fan_portrait", label: "粉丝画像"),
        ScreenTypeOption(id: "fan_interest", label: "粉丝兴趣"),
        ScreenTypeOption(id: "comment", label: "评论区")
    ]

    static func screenTypeLabel(_ type: String?) -> String {
        guard let type = type else { return "未识别类型" }
        return screenTypeLabels.first { $0.id == type }?.label ?? type
    }
}

// MARK: - 本地规则解析器（不依赖 UIKit / Vision / DeepSeek）

enum ScreenshotParser {

    struct VisualLine {
        let blocks: [OCRBlock]
        let text: String
        let compact: String
        let centerY: Double
    }

    struct LabelSpec {
        let key: String
        let aliases: [String]
        let kind: FieldKind
        /// 行内出现这些词时不把该行当作此字段的标签（例如「涨粉率」不是「涨粉数」）
        var avoid: [String] = []
    }

    struct FoundLabel {
        let key: String
        let label: String
        let lineIndex: Int
        let x: Double
    }

    // MARK: 文本工具

    static func halfWidth(_ s: String) -> String {
        var out = String.UnicodeScalarView()
        for u in s.unicodeScalars {
            switch u.value {
            case 0xFF01...0xFF5E:
                if let mapped = Unicode.Scalar(u.value - 0xFEE0) { out.append(mapped) }
            case 0x3000:
                out.append(" ")
            case 0x00A0:
                out.append(" ")
            // 视觉 OCR 常把连字符识别成短横/长横/减号，统一成 ASCII 连字符
            case 0x2010...0x2015, 0x2212:
                out.append("-")
            default:
                out.append(u)
            }
        }
        return String(out)
    }

    static func compact(_ s: String) -> String {
        let half = halfWidth(s)
        return String(half.filter { !$0.isWhitespace })
    }

    /// 保留数值之间的空格（用于区分同一行多个数字），但去掉数字与单位后缀（万/亿/%/w/k）之间的空格
    static func tokenSource(_ s: String) -> String {
        var t = halfWidth(s)
        if let re = try? NSRegularExpression(pattern: "(\\d)\\s+([万亿%])") {
            t = re.stringByReplacingMatches(in: t, range: NSRange(location: 0, length: (t as NSString).length), withTemplate: "$1$2")
        }
        return t
    }

    static func isChineseChar(_ c: Character) -> Bool {
        guard let scalar = c.unicodeScalars.first, c.unicodeScalars.count == 1 else { return false }
        return (0x4E00...0x9FFF).contains(scalar.value)
    }

    static func containsChinese(_ s: String) -> Bool {
        s.contains(where: { isChineseChar($0) })
    }

    static func pct(_ v: Double) -> String {
        String(format: "%.4f", v)
    }

    /// 数值转紧凑字符串：去掉浮点噪声与多余的 .0（11.0 → "11"，0.0912 保持 "0.0912"）
    static func decimalText(_ v: Double) -> String {
        let r = (v * 10000).rounded() / 10000
        if r == r.rounded() { return String(Int(r)) }
        var s = String(format: "%.4f", locale: Locale(identifier: "en_US_POSIX"), r)
        while s.hasSuffix("0") { s.removeLast() }
        if s.hasSuffix(".") { s.removeLast() }
        return s
    }

    /// 数值标准化：1.2万 → 12000；9.12% → 0.0912；-0.74% → -0.0074
    static func parseNumber(_ raw: String?) -> Double? {
        guard let raw = raw, !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        var s = halfWidth(raw)
        s = s.replacingOccurrences(of: ",", with: "")
        s = s.replacingOccurrences(of: " ", with: "")
        for word in ["播放", "粉丝", "热度", "次", "个", "人"] {
            s = s.replacingOccurrences(of: word, with: "")
        }
        guard !s.isEmpty else { return nil }
        var percent = false
        if s.hasSuffix("%") {
            percent = true
            s.removeLast()
        }
        var multiplier = 1.0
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
        let cleaned = s.filter { "0123456789.+-".contains($0) }
        guard let v = Double(cleaned), v.isFinite else { return nil }
        let value = v * multiplier
        return percent ? value / 100 : value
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

    /// 抽取字符串中的数值 token（支持正负号、小数、%、万/亿/w/k）
    static func numberTokens(in text: String) -> [String] {
        let chars = Array(halfWidth(text))
        var out: [String] = []
        var i = 0
        while i < chars.count {
            let c = chars[i]
            let isDigit = c.isNumber && c.isASCII
            let isSign = (c == "+" || c == "-")
            let prevIsDigit = i > 0 && chars[i - 1].isNumber && chars[i - 1].isASCII
            if isDigit || (isSign && !prevIsDigit && i + 1 < chars.count && chars[i + 1].isNumber && chars[i + 1].isASCII) {
                var j = i
                if isSign { j += 1 }
                while j < chars.count && chars[j].isNumber && chars[j].isASCII { j += 1 }
                if j < chars.count && chars[j] == "." && j + 1 < chars.count && chars[j + 1].isNumber && chars[j + 1].isASCII {
                    j += 1
                    while j < chars.count && chars[j].isNumber && chars[j].isASCII { j += 1 }
                }
                if j < chars.count && chars[j] == "%" { j += 1 }
                else if j < chars.count && ["万", "亿", "w", "W", "k", "K"].contains(String(chars[j])) { j += 1 }
                out.append(String(chars[i..<j]))
                i = j
            } else {
                i += 1
            }
        }
        return out
    }

    /// 文本本身是否就是一个数值（例如 "1.2万"、"9.12%"、"483"）
    static func isPureValue(_ compactText: String) -> Bool {
        guard !compactText.isEmpty else { return false }
        return numberTokens(in: compactText).first == compactText
    }

    /// 整行除了数值与少量符号外没有别的文字（用于识别「标签行下一行是数值行」）
    static func isPureValueLine(_ line: VisualLine) -> Bool {
        let c = line.compact
        guard !c.isEmpty else { return false }
        let tokens = numberTokens(in: c)
        guard !tokens.isEmpty else { return false }
        var rest = c
        for t in tokens {
            if let r = rest.range(of: t) { rest.removeSubrange(r) }
        }
        let allowed: Set<Character> = ["+", "-", "%", "|", "/", ":", ">", "<", "·", "•", "…"]
        for ch in rest {
            if ch.isWhitespace || ch.isNumber { continue }
            if allowed.contains(ch) { continue }
            return false
        }
        return true
    }

    static func regexGroups(_ pattern: String, in text: String) -> [String]? {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return nil }
        let ns = text as NSString
        guard let m = re.firstMatch(in: text, options: [], range: NSRange(location: 0, length: ns.length)) else { return nil }
        var out: [String] = []
        for i in 0..<m.numberOfRanges {
            let r = m.range(at: i)
            out.append(r.location == NSNotFound ? "" : ns.substring(with: r))
        }
        return out
    }

    static func regexAll(_ pattern: String, in text: String) -> [String] {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = text as NSString
        let matches = re.matches(in: text, options: [], range: NSRange(location: 0, length: ns.length))
        return matches.map { m in
            let r = m.numberOfRanges > 1 ? m.range(at: 1) : m.range(at: 0)
            return r.location == NSNotFound ? "" : ns.substring(with: r)
        }.filter { !$0.isEmpty }
    }

    // MARK: 视觉行聚类

    static func normalizedBlocks(blocks: [OCRBlock], lines: [String]) -> [OCRBlock] {
        var out = blocks.filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        if out.isEmpty {
            let src = lines.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            var generated: [OCRBlock] = []
            for (i, line) in src.enumerated() {
                let y = 1.0 - Double(i) * 0.03
                generated.append(OCRBlock(text: line, x: 0.04, y: y - 0.012, w: 0.92, h: 0.02))
            }
            out = generated
        }
        return out
    }

    static func buildLines(_ blocks: [OCRBlock]) -> [VisualLine] {
        let sorted = blocks.sorted { $0.centerY > $1.centerY }
        var groups: [[OCRBlock]] = []
        for b in sorted {
            if var last = groups.last, let ref = last.first {
                if abs(ref.centerY - b.centerY) <= 0.014 {
                    last.append(b)
                    groups[groups.count - 1] = last
                    continue
                }
            }
            groups.append([b])
        }
        return groups.map { group in
            let ordered = mergeSuffixBlocks(group.sorted { $0.x < $1.x })
            let text = ordered.map { $0.text.trimmingCharacters(in: .whitespacesAndNewlines) }.joined(separator: " ")
            let cy = ordered.map { $0.centerY }.reduce(0, +) / Double(max(1, ordered.count))
            return VisualLine(blocks: ordered, text: text, compact: compact(text), centerY: cy)
        }
    }

    /// 把紧随数字后的「万 / 亿 / %」等单独块合并到数字块上
    static func mergeSuffixBlocks(_ blocks: [OCRBlock]) -> [OCRBlock] {
        var out: [OCRBlock] = []
        for b in blocks {
            let c = compact(b.text)
            let isSuffix = ["万", "亿", "%", "w", "W", "k", "K"].contains(c)
            if isSuffix, var prev = out.last, isPureValue(compact(prev.text)), b.x - prev.rightX <= 0.09 {
                let minX = min(prev.x, b.x)
                let maxX = max(prev.rightX, b.rightX)
                let minY = min(prev.y, b.y)
                let maxY = max(prev.y + prev.h, b.y + b.h)
                prev.text = compact(prev.text) + c
                prev.x = minX
                prev.y = minY
                prev.w = maxX - minX
                prev.h = maxY - minY
                out[out.count - 1] = prev
            } else {
                out.append(b)
            }
        }
        return out
    }

    // MARK: 类型判定

    static func detectScreenType(_ lines: [VisualLine]) -> String {
        let all = lines.map { $0.compact }.joined(separator: "|")
        // 单作品数据详情（含滚动到第二/三屏后没有标题栏的情况：只要出现完播率/平均播放时长/涨粉脱粉等指标）
        if all.contains("作品数据详情") || all.contains("作品状态正常") || all.contains("切换作品") { return "work_detail" }
        if all.contains("观众分析") && (all.contains("作品") || all.contains("播放") || all.contains("涨粉")) { return "work_detail" }
        if (all.contains("完播率") || all.contains("平均播放时长") || all.contains("2s跳出率") || all.contains("2S跳出率"))
            && (all.contains("播放量") || all.contains("平均播放") || all.contains("涨粉") || all.contains("脱粉") || all.contains("点赞量") || all.contains("作品"))
            && !all.contains("粉丝指数") && !all.contains("30日互动粉丝") && !all.contains("兴趣分布") && !all.contains("常搜的词") {
            return "work_detail"
        }
        if all.contains("兴趣分布") || all.contains("常搜的词") || all.contains("最感兴趣")
            || (all.contains("全部粉丝") && all.contains("随拍")) {
            return "fan_interest"
        }
        if (all.contains("性别") || (all.contains("男") && all.contains("女") && all.contains("%")) || all.contains("粉丝画像"))
            && (all.contains("年龄") || all.contains("城市") || all.contains("人数最多"))
            && (all.contains("粉丝") || all.contains("核心结论") || all.contains("画像")) {
            return "fan_portrait"
        }
        // 粉丝画像滚动后的单块（只有城市或年龄）
        if (all.contains("粉丝人数最多") || (all.contains("城市") && all.contains("人数最多")))
            && (all.contains("粉丝") || all.contains("城市")) && !all.contains("粉丝指数") && !all.contains("兴趣分布") {
            return "fan_portrait"
        }
        if all.contains("基础数据") || all.contains("粉丝指数") || all.contains("30日互动粉丝") || all.contains("30日净增粉丝")
            || all.contains("30日取关粉丝") || all.contains("关注来源") {
            return "fan_data"
        }
        if all.contains("作品诊断") || (all.contains("投稿") && (all.contains("全部作品") || all.contains("近90天"))) {
            return "work_list"
        }
        if all.contains("留下你的精彩评论") || all.contains("评论区") {
            return "comment"
        }
        if all.contains("获赞") && (all.contains("关注") || all.contains("粉丝")) && all.contains("作品") {
            return "profile"
        }
        // 兜底：出现多条「YYYY-MM-DD HH:mm 发布」的日期行，按作品列表处理
        let dateRows = lines.filter { $0.compact.contains("发布") && extractDateTime($0.compact) != nil }.count
        if dateRows >= 2 { return "work_list" }
        return "unknown"
    }

    // MARK: 入口

    static func parse(blocks: [OCRBlock], lines: [String] = []) -> ScreenshotParseResult {
        let prepared = normalizedBlocks(blocks: blocks, lines: lines)
        let vlines = buildLines(prepared)
        let type = detectScreenType(vlines)
        var fields: [ParsedField] = []
        var warnings: [String] = []
        switch type {
        case "work_detail":
            fields = parseWorkDetail(vlines)
        case "work_list":
            fields = parseWorkList(vlines)
        case "fan_data":
            fields = parseFanData(vlines)
        case "fan_portrait":
            fields = parseFanPortrait(vlines, warnings: &warnings)
        case "fan_interest":
            fields = parseFanInterest(vlines, warnings: &warnings)
        default:
            break
        }
        return ScreenshotParseResult(
            schemaVersion: 1,
            screenType: type,
            fields: fields,
            candidates: nil,
            warnings: warnings.isEmpty ? nil : warnings
        )
    }

    /// 合并本地规则解析与 AI 解析：本地已有有效值的字段优先，AI 只补本地缺失的字段与类型
    static func merge(local: ScreenshotParseResult, ai: ScreenshotParseResult) -> ScreenshotParseResult {
        var out = local
        if (out.screenType.isEmpty || out.screenType == "unknown") && !ai.screenType.isEmpty && ai.screenType != "unknown" {
            out.screenType = ai.screenType
        }
        var existingKeys = Set(out.fields.map { $0.key })
        for f in ai.fields {
            guard !f.key.isEmpty else { continue }
            let aiValue = (f.value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !aiValue.isEmpty else { continue }
            if existingKeys.contains(f.key) {
                if let idx = out.fields.firstIndex(where: { $0.key == f.key }) {
                    let localValue = (out.fields[idx].value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    if localValue.isEmpty { out.fields[idx] = f }
                }
            } else {
                out.fields.append(f)
                existingKeys.insert(f.key)
            }
        }
        return out
    }

    static func field(_ key: String, value: String, raw: String? = nil, confidence: Double = 0.84) -> ParsedField {
        ParsedField(key: key, value: value, raw: raw ?? value, confidence: confidence, ambiguity: 0, note: nil, bbox: nil)
    }

    // MARK: 日期 / 时长 / 话题

    static func extractDateTime(_ compactText: String) -> String? {
        guard let g = regexGroups("(\\d{4})[-/.](\\d{1,2})[-/.](\\d{1,2})[^\\d]{0,3}(\\d{1,2}):(\\d{2})", in: compactText), g.count >= 6 else {
            return nil
        }
        let y = Int(g[1]) ?? 0, mo = Int(g[2]) ?? 0, d = Int(g[3]) ?? 0, h = Int(g[4]) ?? 0, mi = Int(g[5]) ?? 0
        guard y >= 2000, (1...12).contains(mo), (1...31).contains(d), (0...23).contains(h), (0...59).contains(mi) else { return nil }
        return String(format: "%04d-%02d-%02d %02d:%02d", y, mo, d, h, mi)
    }

    static func isDateLike(_ compactText: String) -> Bool {
        if regexGroups("^\\d{4}[-/.]\\d{1,2}[-/.]\\d{1,2}", in: compactText) != nil { return true }
        if hasMonthDayPrefix(compactText) { return true }
        return false
    }

    static func hasMonthDayPrefix(_ s: String) -> Bool {
        let arr = Array(s)
        var i = 0
        while i < arr.count && i < 2 && arr[i].isNumber && arr[i].isASCII { i += 1 }
        return i >= 1 && i < arr.count && arr[i] == "-" && i + 1 < arr.count && arr[i + 1].isNumber && arr[i + 1].isASCII
    }

    static func durationSeconds(_ compactText: String) -> Int? {
        guard let g = regexGroups("^(\\d{1,2}):(\\d{2})$", in: compactText), g.count >= 3 else { return nil }
        let m = Int(g[1]) ?? 0, s = Int(g[2]) ?? 0
        guard m <= 30, s <= 59 else { return nil }
        return m * 60 + s
    }

    /// 解析「平均播放时长」这类时长值：支持 11.4、11.4秒、11.4s、00:11、01:12、1:02:03
    static func parseDurationSeconds(_ raw: String?) -> Double? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        let s = halfWidth(raw).replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "秒", with: "")
            .replacingOccurrences(of: "s", with: "")
            .replacingOccurrences(of: "S", with: "")
        guard !s.isEmpty else { return nil }
        let parts = s.split(separator: ":").map(String.init)
        if parts.count == 2, let m = Double(parts[0]), let sec = Double(parts[1]), m >= 0, sec >= 0, sec < 60 {
            return m * 60 + sec
        }
        if parts.count == 3, let h = Double(parts[0]), let m = Double(parts[1]), let sec = Double(parts[2]),
           h >= 0, m >= 0, m < 60, sec >= 0, sec < 60 {
            return h * 3600 + m * 60 + sec
        }
        if let v = Double(s), v.isFinite, v >= 0 { return v }
        if let v = parseNumber(raw), v.isFinite, v >= 0 { return v }
        return nil
    }

    /// 从「时长 + 发布日期」合并的文本中取时长（先移除日期时间部分）
    static func durationOnDateLine(_ compactText: String) -> Int? {
        if let direct = durationSeconds(compactText) { return direct }
        guard let g = regexGroups("(\\d{4}[-/.]\\d{1,2}[-/.]\\d{1,2}[^\\d]{0,3}\\d{1,2}:\\d{2})", in: compactText) else { return nil }
        var rest = compactText
        if let r = rest.range(of: g[1]) { rest.removeSubrange(r) }
        rest = rest.replacingOccurrences(of: "发布", with: "")
        return durationSeconds(rest)
    }

    static func trimTrailingEllipsis(_ s: String) -> String {
        var t = s
        while t.hasSuffix(".") || t.hasSuffix("…") { t.removeLast() }
        return t
    }

    static func extractTopics(_ title: String) -> [String] {
        var topics: [String] = []
        var current: String? = nil
        let stopChars: Set<Character> = [" ", "\n", "\t", "，", "。", "!", "！", ",", ".", "、", "|", "？", "?"]
        for ch in title {
            if ch == "#" || ch == "＃" {
                if let c = current {
                    let cleaned = cleanTopic(c)
                    if !cleaned.isEmpty { topics.append(cleaned) }
                }
                current = ""
            } else if stopChars.contains(ch) {
                if let c = current {
                    let cleaned = cleanTopic(c)
                    if !cleaned.isEmpty { topics.append(cleaned) }
                }
                current = nil
            } else if current != nil {
                current?.append(ch)
            }
        }
        if let c = current {
            let cleaned = cleanTopic(c)
            if !cleaned.isEmpty { topics.append(cleaned) }
        }
        return topics
    }

    static func cleanTopic(_ s: String) -> String {
        var t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        while let last = t.last, [".", "…", "，", "。", "!", "！", ",", "、"].contains(last) { t.removeLast() }
        while let first = t.first, ["#", "＃", " "].contains(first) { t.removeFirst() }
        return t
    }

    // MARK: 标签定位与网格取值

    static func locateLabel(_ aliases: [String], in lines: [VisualLine], range: Range<Int>? = nil, exclude: ((VisualLine) -> Bool)? = nil) -> FoundLabel? {
        let rr = range ?? 0..<lines.count
        for li in rr {
            guard li < lines.count else { continue }
            let line = lines[li]
            if let ex = exclude, ex(line) { continue }
            for alias in aliases {
                let nc = compact(alias)
                guard !nc.isEmpty, line.compact.contains(nc) else { continue }
                let x = estimatedLabelX(line: line, label: nc)
                return FoundLabel(key: alias, label: alias, lineIndex: li, x: x)
            }
        }
        return nil
    }

    /// 估算标签在行内的左边界 x（兼容 OCR 把同一行多列合并成一个 block 的情况）
    static func estimatedLabelX(line: VisualLine, label: String) -> Double {
        var full = ""
        var starts: [Int] = []
        for b in line.blocks {
            starts.append(full.count)
            full += compact(b.text)
        }
        guard let r = full.range(of: label) else {
            let first = line.blocks.first?.x ?? 0.1
            return first
        }
        let pos = full.distance(from: full.startIndex, to: r.lowerBound)
        var idx = 0
        for (i, s) in starts.enumerated() where s <= pos { idx = i }
        let b = line.blocks[idx]
        let len = max(1, compact(b.text).count)
        let offset = Double(pos - starts[idx]) / Double(len)
        return b.x + min(max(offset, 0), 1) * b.w
    }

    /// 读取字符串开头（跳过前置图标/标点）的数值 token；要求数值后不紧跟字母/数字/中文，避免把「2s跳出率」「30日净增」误当值
    static func leadingValueToken(in text: String) -> String? {
        let s = String(halfWidth(text).drop(while: { !($0.isNumber && $0.isASCII) && $0 != "+" && $0 != "-" }))
        guard !s.isEmpty, let tok = numberTokens(in: s).first, s.hasPrefix(tok) else { return nil }
        let rest = s.dropFirst(tok.count)
        if let next = rest.first, next.isLetter || next.isNumber { return nil }
        return tok
    }

    /// 块内是否只包含一个数值（「1.2万」「9.12 %」算一个；「183 52 0」不算）
    static func isSingleValueBlock(_ b: OCRBlock) -> Bool {
        let c = compact(b.text)
        guard isPureValue(c) else { return false }
        let toks = numberTokens(in: tokenSource(b.text)).filter { isPureValue($0) }
        return toks.count == 1
    }

    struct GridValue {
        let raw: String
        let value: Double?
    }

    static func readGridValue(_ f: FoundLabel, in lines: [VisualLine]) -> GridValue? {
        guard f.lineIndex < lines.count else { return nil }
        let line = lines[f.lineIndex]
        let labelC = compact(f.label)
        // 1) 标签后同一行文本里直接带数值（如「播放量1.2万」），必须是紧跟标签的独立数值
        if let r = line.compact.range(of: labelC) {
            let after = String(line.compact[r.upperBound...])
            if let tok = leadingValueToken(in: after) {
                return GridValue(raw: tok, value: parseNumber(tok))
            }
        }
        // 2) 同一行右侧的纯数值块（必须是「单个数值」块：像「304 60」这样的多值合并块不能当作一个数）
        let rightBlocks = line.blocks.filter { b in
            isSingleValueBlock(b) && b.x > f.x + 0.02
        }
        if let b = rightBlocks.min(by: { abs($0.x - f.x) < abs($1.x - f.x) }),
           let tok = numberTokens(in: tokenSource(b.text)).first {
            return GridValue(raw: tok, value: parseNumber(tok))
        }
        // 3) 后续 1~2 行：左边界对齐的纯数值块；或整行只有一个数值
        for step in 1...2 {
            let li = f.lineIndex + step
            guard li < lines.count else { break }
            let next = lines[li]
            let pureBlocks = next.blocks.filter { isSingleValueBlock($0) }
            if let b = pureBlocks.min(by: { abs($0.x - f.x) < abs($1.x - f.x) }),
               abs(b.x - f.x) <= 0.17,
               let tok = numberTokens(in: tokenSource(b.text)).first {
                return GridValue(raw: tok, value: parseNumber(tok))
            }
            if isPureValueLine(next) {
                let toks = numberTokens(in: tokenSource(next.text)).filter { isPureValue($0) }
                if toks.count == 1, let tok = toks.first {
                    return GridValue(raw: tok, value: parseNumber(tok))
                }
            }
        }
        return nil
    }

    static func parseGrid(_ specs: [LabelSpec], in lines: [VisualLine], range: Range<Int>? = nil,
                          exclude: ((VisualLine) -> Bool)? = nil, confidence: Double = 0.84) -> [ParsedField] {
        let rr = range ?? 0..<lines.count
        var found: [(spec: LabelSpec, f: FoundLabel)] = []
        for spec in specs {
            let specExclude: ((VisualLine) -> Bool)? = {
                if let ex = exclude, ex($0) { return true }
                if spec.avoid.isEmpty { return false }
                let c = $0.compact
                return spec.avoid.contains { c.contains($0) }
            }
            if let f = locateLabel(spec.aliases, in: lines, range: rr, exclude: specExclude) {
                found.append((spec, f))
            }
        }
        guard !found.isEmpty else { return [] }
        var bySpec: [String: ParsedField] = [:]
        let grouped = Dictionary(grouping: found) { $0.f.lineIndex }
        for (lineIdx, group) in grouped {
            let sorted = group.sorted { $0.f.x < $1.f.x }
            var seqTokens: [String]? = nil
            if lineIdx + 1 < lines.count {
                let next = lines[lineIdx + 1]
                if isPureValueLine(next) {
                    // 用保留空格的原始文本取数值：OCR 把「1.2万 304 60」合并成一块时，
                    // 直接 compact 会把「304 60」粘成 30460
                    seqTokens = numberTokens(in: tokenSource(next.text)).filter { isPureValue($0) }
                }
            }
            for (idx, item) in sorted.enumerated() {
                var result = readGridValue(item.f, in: lines)
                if result == nil, let toks = seqTokens, toks.count == sorted.count {
                    let tok = toks[idx]
                    result = GridValue(raw: tok, value: parseNumber(tok))
                }
                guard let r = result, let v = r.value else { continue }
                let valueText: String
                switch item.spec.kind {
                case .int: valueText = String(Int(v.rounded()))
                case .percent, .number: valueText = decimalText(v)
                case .text, .date: valueText = r.raw
                }
                bySpec[item.spec.key] = field(item.spec.key, value: valueText, raw: r.raw, confidence: confidence)
            }
        }
        // 保持传入顺序
        return specs.compactMap { bySpec[$0.key] }
    }

    // MARK: 单作品数据详情

    static func leadingDurationToken(in text: String) -> String? {
        let t = compact(text)
        guard !t.isEmpty else { return nil }
        if let g = regexGroups("^(\\d{1,3}:\\d{2}(?::\\d{2})?)", in: t), g.count > 1 { return g[1] }
        if let g = regexGroups("^(\\d+(?:\\.\\d+)?)(?:秒|s|S)", in: t), g.count > 1 { return g[1] }
        return leadingValueToken(in: t)
    }

    /// 平均播放时长单独解析：兼容 11.4 / 11.4秒 / 11.4s / 00:11 / 01:12
    static func parseAvgWatchTime(in lines: [VisualLine], exclude: @escaping (VisualLine) -> Bool) -> ParsedField? {
        let aliases = ["平均播放时长", "平均观看时长", "人均播放时长", "平均播放"]
        guard let f = locateLabel(aliases, in: lines, exclude: exclude) else { return nil }
        func make(_ raw: String) -> ParsedField? {
            guard let sec = parseDurationSeconds(raw) else { return nil }
            return field("avg_watch_time", value: decimalText(sec), raw: raw, confidence: 0.86)
        }
        let line = lines[f.lineIndex]
        let labelC = compact(f.label)
        if let r = line.compact.range(of: labelC) {
            let after = String(line.compact[r.upperBound...])
            if let raw = leadingDurationToken(in: after), let fld = make(raw) { return fld }
        }
        for b in line.blocks.sorted(by: { $0.x < $1.x }) where b.x > f.x + 0.02 {
            if let raw = leadingDurationToken(in: b.text), let fld = make(raw) { return fld }
        }
        for step in 1...2 {
            let li = f.lineIndex + step
            guard li < lines.count else { break }
            let next = lines[li]
            let candidates = next.blocks.sorted { $0.x < $1.x }
            if let b = candidates.min(by: { abs($0.x - f.x) < abs($1.x - f.x) }), abs(b.x - f.x) <= 0.17,
               let raw = leadingDurationToken(in: b.text), let fld = make(raw) {
                return fld
            }
            if let raw = leadingDurationToken(in: next.compact), let fld = make(raw) { return fld }
            if next.compact.contains("涨粉") || next.compact.contains("脱粉") || next.compact.contains("完播")
                || next.compact.contains("播放量") || next.compact.contains("互动") {
                break
            }
        }
        return nil
    }

    static func parseWorkDetail(_ lines: [VisualLine]) -> [ParsedField] {
        var out: [ParsedField] = []
        // 标题：含 # 且不是发布/流量激励/诊断等
        if let tl = lines.first(where: { line in
            let c = line.compact
            return c.contains("#") && !c.contains("发布") && !c.contains("流量激励") && !c.contains("诊断") && !c.contains("较往期")
        }) {
            let title = trimTrailingEllipsis(tl.compact)
            if title.count >= 2 {
                out.append(field("title", value: title, raw: tl.text, confidence: 0.86))
                let topics = extractTopics(title)
                if !topics.isEmpty {
                    out.append(field("topics", value: topics.joined(separator: " "), raw: topics.joined(separator: "#"), confidence: 0.82))
                }
            }
        }
        // 发布时间
        for line in lines {
            if line.compact.contains("发布"), let d = extractDateTime(line.compact) {
                out.append(field("publish_time", value: d, raw: line.text, confidence: 0.86))
                break
            }
        }
        let all = lines.map { $0.compact }.joined(separator: "|")
        // 流量激励
        if let g = regexGroups("共获得(\\d+)流量激励", in: all), g.count > 1, let n = Int(g[1]) {
            out.append(field("traffic_incentive", value: String(n), raw: g[0], confidence: 0.84))
        }
        // 播放量较往期
        if let g = regexGroups("播放量较往期([+-]?\\d+(?:\\.\\d+)?%)", in: all), g.count > 1 {
            out.append(field("play_change", value: g[1], raw: g[0], confidence: 0.82))
        }
        // 指标网格（含涨粉/脱粉与平均播放时长，三张单作品截图里分布在不同屏）
        let specs: [LabelSpec] = [
            LabelSpec(key: "plays", aliases: ["播放量"], kind: .int),
            LabelSpec(key: "likes", aliases: ["点赞量"], kind: .int),
            LabelSpec(key: "comments", aliases: ["评论量"], kind: .int),
            LabelSpec(key: "shares", aliases: ["分享量"], kind: .int),
            LabelSpec(key: "collects", aliases: ["收藏量"], kind: .int),
            LabelSpec(key: "danmaku", aliases: ["弹幕量"], kind: .int),
            LabelSpec(key: "completion_rate", aliases: ["完播率"], kind: .percent),
            LabelSpec(key: "bounce_rate_2s", aliases: ["2s跳出率", "2S跳出率", "跳出率"], kind: .percent),
            LabelSpec(key: "followers_gained", aliases: ["涨粉量", "涨粉数", "涨粉人数", "新增粉丝", "涨粉"], kind: .int,
                      avoid: ["涨粉率", "粉丝率", "脱粉率"]),
            LabelSpec(key: "followers_lost", aliases: ["脱粉量", "脱粉数", "取关人数", "取关量", "掉粉数", "掉粉量", "脱粉", "掉粉"], kind: .int,
                      avoid: ["脱粉率", "掉粉率", "取关率"])
        ]
        let exclude: (VisualLine) -> Bool = { line in
            let c = line.compact
            if c.contains("较往期") || c.contains("作品诊断") { return true }
            if hasMonthDayPrefix(c) { return true }
            if c.contains("#") { return true }
            return false
        }
        let gridExclude: (VisualLine) -> Bool = { line in
            if exclude(line) { return true }
            let c = line.compact
            // 平均播放时长那一行不参与「播放量」等网格匹配；但同一行还带有其它指标标签（OCR 合并列）时不能整行排除
            let hasAvg = c.contains("平均播放") || c.contains("平均观看") || c.contains("人均播放")
            let hasOther = c.contains("涨粉") || c.contains("脱粉") || c.contains("点赞量") || c.contains("评论量")
                || c.contains("分享量") || c.contains("收藏量") || c.contains("弹幕量") || c.contains("完播率")
                || c.contains("跳出率")
            if hasAvg && !hasOther { return true }
            return false
        }
        out.append(contentsOf: parseGrid(specs, in: lines, exclude: gridExclude, confidence: 0.86))
        if let avg = parseAvgWatchTime(in: lines, exclude: exclude), !out.contains(where: { $0.key == "avg_watch_time" }) {
            out.append(avg)
        }
        return out
    }

    // MARK: 作品分析列表（数据中心 · 作品分析）

    static func parseWorkList(_ lines: [VisualLine]) -> [ParsedField] {
        var anchors: [(idx: Int, date: String)] = []
        for (i, line) in lines.enumerated() {
            if line.compact.contains("发布"), let d = extractDateTime(line.compact) {
                anchors.append((i, d))
            }
        }
        anchors = Array(anchors.prefix(10))
        guard !anchors.isEmpty else { return [] }
        var out: [ParsedField] = []
        let uiWords = ["数据中心", "总览", "作品分析", "粉丝分析", "收入分析", "投稿", "直播", "全部作品", "近90天",
                       "作品诊断", "作品共获得", "较往期", "观看", "点赞", "评论", "分享", "播放"]
        for (n, a) in anchors.enumerated() {
            let prevAnchor = n == 0 ? -1 : anchors[n - 1].idx
            let nextAnchor = n + 1 < anchors.count ? anchors[n + 1].idx : lines.count
            // 标题与时长
            var titleParts: [String] = []
            var durationSec: Int? = nil
            for i in (prevAnchor + 1)..<a.idx {
                if lines[i].centerY > 0.94 { continue }   // 跳过状态栏时间（如 10:07）
                let c = lines[i].compact
                if let sec = durationSeconds(c) { durationSec = sec; continue }
                if c.contains("作品共获得") || c.contains("作品诊断") || c.contains("较往期") { continue }
                if uiWords.contains(where: { c.contains($0) }) { continue }
                if isDateLike(c) { continue }
                if c.allSatisfy({ $0.isNumber || $0 == "%" || $0 == "." }) { continue }
                if c.count < 2 { continue }
                if c.contains("#") || containsChinese(c) { titleParts.append(c) }
            }
            // 时长与发布日期在同一行（缩略图右下角）：从日期行剩余文本里取 mm:ss
            if durationSec == nil, let sec = durationOnDateLine(lines[a.idx].compact) { durationSec = sec }
            let title = trimTrailingEllipsis(titleParts.joined())
            if !title.isEmpty {
                out.append(field("work_title_\(n + 1)", value: title, raw: title, confidence: 0.82))
            }
            out.append(field("work_publish_time_\(n + 1)", value: a.date, raw: a.date, confidence: 0.86))
            if let sec = durationSec {
                out.append(field("work_duration_\(n + 1)", value: String(sec), raw: "\(sec)s", confidence: 0.82))
            }
            // 指标
            let specs: [LabelSpec] = [
                LabelSpec(key: "plays", aliases: ["播放"], kind: .int),
                LabelSpec(key: "likes", aliases: ["点赞"], kind: .int),
                LabelSpec(key: "comments", aliases: ["评论"], kind: .int),
                LabelSpec(key: "shares", aliases: ["分享"], kind: .int)
            ]
            let range = (a.idx + 1)..<nextAnchor
            let exclude: (VisualLine) -> Bool = { line in
                let c = line.compact
                if c.contains("作品诊断") || c.contains("较往期") || c.contains("作品共获得") { return true }
                if c.contains("#") { return true }
                return false
            }
            let grid = parseGrid(specs, in: lines, range: range, exclude: exclude, confidence: 0.82)
            for f in grid {
                out.append(field("work_\(f.key)_\(n + 1)", value: f.value ?? "", raw: f.raw, confidence: 0.82))
            }
            // 流量激励（可选）
            for i in (a.idx + 1)..<nextAnchor {
                let c = lines[i].compact
                if c.contains("共获得"), let g = regexGroups("共获得(\\d+)流量激励", in: c), g.count > 1, let t = Int(g[1]) {
                    out.append(field("work_traffic_\(n + 1)", value: String(t), raw: g[0], confidence: 0.8))
                    break
                }
            }
        }
        return out
    }
}

// MARK: - 粉丝分析 / 粉丝画像 / 粉丝兴趣

extension ScreenshotParser {

    static func findLabel(_ aliases: [String], in lines: [VisualLine], exclude: ((VisualLine) -> Bool)? = nil) -> FoundLabel? {
        locateLabel(aliases, in: lines, exclude: exclude)
    }

    /// 在标签所在行及其后 1~2 行里，找前缀后的第一个数值（如「近7日-0.74%」「7日净增4」）
    static func readAfterPrefix(_ prefix: String, in lines: [VisualLine], from lineIdx: Int, span: Int = 2, columnX: Double? = nil) -> String? {
        let p = compact(prefix)
        let end = min(lines.count - 1, lineIdx + span)
        guard lineIdx <= end, lineIdx >= 0 else { return nil }
        for i in lineIdx...end {
            let line = lines[i]
            // 在同一块的文本里可能多次出现该前缀（OCR 把多列小字合并成一块），
            // 按块内字符比例估算每次出现的 x，选与标签列最接近的那次，避免读成相邻列
            let candidates = line.blocks.filter { compact($0.text).contains(p) }
            if !candidates.isEmpty {
                var best: (x: Double, after: String)? = nil
                for b in candidates {
                    let bt = compact(b.text)
                    var start = bt.startIndex
                    while let r = bt.range(of: p, range: start..<bt.endIndex) {
                        let pos = bt.distance(from: bt.startIndex, to: r.lowerBound)
                        let len = max(1, bt.count)
                        let estX = b.x + (Double(pos) / Double(len)) * b.w
                        let after = String(bt[r.upperBound...])
                        if let cx = columnX {
                            if best == nil || abs(estX - cx) < abs(best!.x - cx) {
                                best = (estX, after)
                            }
                        } else if best == nil {
                            best = (estX, after)
                        }
                        start = r.upperBound
                    }
                }
                if let hit = best, let tok = valueAfterPrefix(hit.after) {
                    return tok
                }
            }
            let c = line.compact
            if let r = c.range(of: p), let tok = valueAfterPrefix(String(c[r.upperBound...])) {
                return tok
            }
        }
        return nil
    }

    static func valueAfterPrefix(_ raw: String) -> String? {
        var body = raw
        // 若前缀后粘连了下一个「N日取关/回访/净增/互动」小字，截断到该前缀之前
        if let g = regexGroups("(\\d{1,2}日(?:取关|回访|净增|互动))", in: body), g.count > 1,
           let r = body.range(of: g[1]) {
            body = String(body[..<r.lowerBound])
        }
        return numberTokens(in: body).first
    }

    static func parseFanData(_ lines: [VisualLine]) -> [ParsedField] {
        var out: [ParsedField] = []
        let exclude: (VisualLine) -> Bool = { line in
            // 折线图 tooltip 行以「MM-DD」开头，如「12-31 粉丝指数 11751」，不当作卡片标签
            hasMonthDayPrefix(line.compact)
        }
        let specs: [LabelSpec] = [
            LabelSpec(key: "fan_index", aliases: ["粉丝指数"], kind: .int),
            LabelSpec(key: "fan_active_30d", aliases: ["30日互动粉丝"], kind: .int),
            LabelSpec(key: "fan_net_gain_30d", aliases: ["30日净增粉丝"], kind: .int),
            LabelSpec(key: "fan_unfollow_30d", aliases: ["30日取关粉丝"], kind: .int),
            LabelSpec(key: "fan_revisit_30d", aliases: ["30日回访粉丝"], kind: .int)
        ]
        out.append(contentsOf: parseGrid(specs, in: lines, exclude: exclude, confidence: 0.86))

        // 折线图 tooltip 里若有更精确的粉丝数（如 12-31 / 粉丝指数 11751），优先使用
        var preciseIndex: Int? = nil
        for (i, line) in lines.enumerated() where hasMonthDayPrefix(line.compact) {
            let c = line.compact
            if c.contains("粉丝指数"), let r = c.range(of: "粉丝指数") {
                let after = String(c[r.upperBound...])
                if let tok = numberTokens(in: after).first, let n = Int(tok), n >= 100 {
                    preciseIndex = n
                    break
                }
            }
            // tooltip 的日期与「粉丝指数 11751」常常分处相邻 1~3 行
            let end = min(i + 3, lines.count - 1)
            if end > i {
                for j in (i + 1)...end {
                    let nc = lines[j].compact
                    if nc.contains("粉丝指数"), let r = nc.range(of: "粉丝指数") {
                        let after = String(nc[r.upperBound...])
                        if let tok = numberTokens(in: after).first, let n = Int(tok), n >= 100 {
                            preciseIndex = n
                            break
                        }
                    }
                }
            }
            if preciseIndex != nil { break }
        }
        if let precise = preciseIndex {
            out.removeAll { $0.key == "fan_index" }
            out.insert(field("fan_index", value: String(precise), raw: String(precise), confidence: 0.88), at: 0)
        }

        if let f = findLabel(["粉丝指数"], in: lines, exclude: exclude),
           let raw = readAfterPrefix("近7日", in: lines, from: f.lineIndex, span: 2, columnX: f.x),
           let v = parseNumber(raw) {
            out.append(field("fan_index_change_7d", value: String(v), raw: raw, confidence: 0.82))
        }
        if let f = findLabel(["30日互动粉丝"], in: lines, exclude: exclude),
           let raw = readAfterPrefix("近7日", in: lines, from: f.lineIndex, span: 2, columnX: f.x),
           let v = parseNumber(raw) {
            out.append(field("fan_active_change_7d", value: String(v), raw: raw, confidence: 0.82))
        }
        if let f = findLabel(["30日净增粉丝"], in: lines, exclude: exclude),
           let raw = readAfterPrefix("7日净增", in: lines, from: f.lineIndex, span: 2, columnX: f.x),
           let v = parseNumber(raw) {
            out.append(field("fan_net_gain_7d", value: String(Int(v.rounded())), raw: raw, confidence: 0.82))
        }
        if let f = findLabel(["30日取关粉丝"], in: lines, exclude: exclude),
           let raw = readAfterPrefix("7日取关", in: lines, from: f.lineIndex, span: 2, columnX: f.x),
           let v = parseNumber(raw) {
            out.append(field("fan_unfollow_7d", value: String(Int(v.rounded())), raw: raw, confidence: 0.82))
        }
        if let f = findLabel(["30日回访粉丝"], in: lines, exclude: exclude),
           let raw = readAfterPrefix("7日回访", in: lines, from: f.lineIndex, span: 2, columnX: f.x),
           let v = parseNumber(raw) {
            out.append(field("fan_revisit_7d", value: String(Int(v.rounded())), raw: raw, confidence: 0.82))
        }

        // 关注来源
        var summary: String? = nil
        var sourceLine: VisualLine? = nil
        for (i, line) in lines.enumerated() {
            let c = line.compact
            if summary == nil && c.contains("关注来源通过") && c.count > 12 {
                // 结论气泡常折成两行：未以句号结束时拼接相邻正文行
                var text = line.text.trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.hasSuffix("。") {
                    let end = min(i + 2, lines.count - 1)
                    if end > i {
                        for j in (i + 1)...end {
                            let nextLine = lines[j]
                            let nc = nextLine.compact
                            if nc.contains("渠道来源") || nc.contains("来源占比") || nc.contains("对比") || nc.contains("视频推荐") { break }
                            guard containsChinese(nc) else { break }
                            text += nextLine.text.trimmingCharacters(in: .whitespacesAndNewlines)
                            if text.hasSuffix("。") { break }
                        }
                    }
                }
                summary = text
            }
            if sourceLine == nil && c.contains("视频推荐") && c.contains("%") {
                sourceLine = line
            }
        }
        if let line = sourceLine {
            let tokens = numberTokens(in: line.compact)
            var namePart = line.compact
            for t in tokens { namePart = namePart.replacingOccurrences(of: t, with: "") }
            let name = String(namePart.filter { isChineseChar($0) })
            if !name.isEmpty {
                out.append(field("fan_source_top", value: name, raw: name, confidence: 0.84))
            }
            if tokens.count >= 1, let share = parseNumber(tokens[0]) {
                out.append(field("fan_source_top_share", value: String(share), raw: tokens[0], confidence: 0.84))
            }
            if tokens.count >= 2 {
                out.append(field("fan_source_top_change", value: tokens[1], raw: tokens[1], confidence: 0.82))
            }
        }
        if let s = summary?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty {
            out.append(field("fan_source_summary", value: s, raw: s, confidence: 0.8))
        }
        return out
    }

    static func parseFanPortrait(_ lines: [VisualLine], warnings: inout [String]) -> [ParsedField] {
        var out: [ParsedField] = []
        let all = lines.map { $0.compact }.joined(separator: "|")

        // 核心结论
        var conclusion: String? = nil
        for (i, line) in lines.enumerated() {
            let c = line.compact
            if c.contains("核心结论") {
                if let r = c.range(of: "核心结论") {
                    let after = String(c[r.upperBound...])
                    if after.count >= 4 { conclusion = after; break }
                }
                if i + 1 < lines.count {
                    let next = lines[i + 1].compact
                    if next.count >= 4 && !next.contains("性别") && !next.contains("年龄") && !next.contains("城市") {
                        conclusion = next
                        break
                    }
                }
            }
        }
        if let c = conclusion {
            out.append(field("fan_portrait_conclusion", value: c, raw: c, confidence: 0.82))
        }

        // 性别（截图直接标注百分比）
        if let g = regexGroups("男(\\d+(?:\\.\\d+)?)%", in: all), g.count > 1, let v = parseNumber(g[1] + "%") {
            out.append(field("fan_gender_male", value: String(v), raw: g[0], confidence: 0.86))
        }
        if let g = regexGroups("女(\\d+(?:\\.\\d+)?)%", in: all), g.count > 1, let v = parseNumber(g[1] + "%") {
            out.append(field("fan_gender_female", value: String(v), raw: g[0], confidence: 0.86))
        }

        // 年龄最多
        var ageTop: String? = nil
        if let g = regexGroups("([<>]?\\d{1,2}(?:-\\d{1,2})?)粉丝人数最多", in: all), g.count > 1 {
            ageTop = g[1]
        } else if let c = conclusion, let g = regexGroups("([<>]?\\d{1,2})粉丝", in: c), g.count > 1 {
            ageTop = g[1]
        }
        if let a = ageTop {
            out.append(field("fan_age_top", value: a, raw: a, confidence: 0.84))
        }

        // 年龄区间顺序（按 OCR 块 x 坐标，非占比）
        let agePattern = "(<\\d{1,2}|>\\d{1,2}|\\d{1,2}-\\d{1,2})"
        for line in lines {
            let c = line.compact
            if c.contains("<23") && (c.contains("24-30") || c.contains(">50")) && !c.contains("最多") && !c.contains("群体") {
                var parts: [String] = []
                if line.blocks.count >= 2 {
                    for b in line.blocks.sorted(by: { $0.x < $1.x }) {
                        let bc = compact(b.text)
                        let whole = regexGroups("^" + agePattern + "$", in: bc) != nil
                        if whole { parts.append(bc) } else { parts.append(contentsOf: regexAll(agePattern, in: bc)) }
                    }
                } else {
                    parts = regexAll(agePattern, in: c)
                }
                if parts.count >= 2 {
                    out.append(field("fan_age_list", value: parts.joined(separator: "/"), raw: parts.joined(separator: " "), confidence: 0.8))
                    break
                }
            }
        }

        // 城市最多
        if let g = regexGroups("([\\u4e00-\\u9fa5]{2,4})粉丝人数最多", in: all), g.count > 1 {
            out.append(field("fan_city_top", value: g[1], raw: g[0], confidence: 0.84))
        }

        // 城市标签顺序（按 OCR 块 x 坐标，非占比）
        for line in lines {
            let c = line.compact
            if c.contains("广东") && !c.contains("最多") && (line.blocks.count >= 2 || c.contains("山东") || c.contains("江苏")) {
                let parts = cityLabels(in: line)
                if parts.count >= 2 {
                    out.append(field("fan_city_list", value: parts.joined(separator: "/"), raw: parts.joined(separator: " "), confidence: 0.8))
                    break
                }
            }
        }

        warnings.append("柱状图未标注具体百分比：年龄/城市的各分段占比没有填写，只记录最多项与标签顺序")
        return out
    }

    static func parseFanInterest(_ lines: [VisualLine], warnings: inout [String]) -> [ParsedField] {
        var out: [ParsedField] = []
        let all = lines.map { $0.compact }.joined(separator: "|")

        // 核心结论
        var conclusion: String? = nil
        for (i, line) in lines.enumerated() {
            let c = line.compact
            if c.contains("核心结论") {
                if let r = c.range(of: "核心结论") {
                    let after = String(c[r.upperBound...])
                    if after.count >= 4 { conclusion = after; break }
                }
                if i + 1 < lines.count {
                    let next = lines[i + 1].compact
                    if next.count >= 4 && !next.contains("兴趣分布") && !next.contains("新增粉丝") && !next.contains("流失粉丝") && next != "全部粉丝" {
                        conclusion = next
                        break
                    }
                }
            }
        }
        if let c = conclusion {
            out.append(field("fan_interest_conclusion", value: c, raw: c, confidence: 0.82))
        }

        // 最感兴趣
        var top: String? = nil
        if let g = regexGroups("([\\u4e00-\\u9fa5]{2,6})是粉丝最感兴趣的", in: all), g.count > 1 {
            top = g[1]
        }
        if top == nil, let c = conclusion, let g = regexGroups("关注([\\u4e00-\\u9fa5]{2,6})最多", in: c), g.count > 1 {
            top = g[1]
        }
        if let t = top {
            out.append(field("fan_interest_top", value: t, raw: t, confidence: 0.84))
        }

        // 兴趣标签顺序（按 x，非占比）
        for line in lines {
            let c = line.compact
            if c.contains("随拍") && (c.contains("二次元") || c.contains("游戏") || c.contains("剧情")) && !c.contains("最感兴趣") && !c.contains("关注") {
                let parts = interestLabels(in: line)
                if parts.count >= 2 {
                    out.append(field("fan_interest_list", value: parts.joined(separator: "/"), raw: parts.joined(separator: " "), confidence: 0.8))
                    break
                }
            }
        }

        // 常搜词（词 + 热度）
        var titleIdx: Int? = nil
        for (i, line) in lines.enumerated() where line.compact.contains("常搜的词") {
            titleIdx = i
            break
        }
        if let start = titleIdx {
            var pending: String? = nil
            var pendingLine = -100
            var count = 0
            var i = start + 1
            while i < lines.count && count < 6 {
                var c = lines[i].compact
                c = c.replacingOccurrences(of: "查看热词", with: "")
                let nums = numberTokens(in: c).filter { tok in
                    !tok.contains("%") && !tok.contains("万") && !tok.contains("亿") && Int(tok) != nil
                }
                let chinese = String(c.filter { isChineseChar($0) })
                if !nums.isEmpty {
                    if let p = pending, i - pendingLine <= 2 {
                        let value = "\(p) \(nums[0])"
                        out.append(field("fan_search_\(count + 1)", value: value, raw: value, confidence: 0.82))
                        count += 1
                        pending = nil
                        i += 1
                        continue
                    }
                    if chinese.count >= 2 && chinese.count <= 8 && !searchBlacklist(chinese) {
                        let value = "\(chinese) \(nums[0])"
                        out.append(field("fan_search_\(count + 1)", value: value, raw: value, confidence: 0.8))
                        count += 1
                        i += 1
                        continue
                    }
                } else if chinese.count >= 2 && chinese.count <= 8 && !searchBlacklist(chinese) {
                    pending = chinese
                    pendingLine = i
                }
                i += 1
            }
        }

        warnings.append("兴趣分布柱状图未标注具体百分比：只记录最感兴趣项与标签顺序，常搜词保留原文与热度")
        return out
    }

    static func searchBlacklist(_ s: String) -> Bool {
        let words = ["全部粉丝", "常搜的词", "兴趣分布", "新增粉丝", "流失粉丝", "查看热词", "最感兴趣", "核心结论", "创作灵感", "随拍是", "粉丝"]
        return words.contains { s.contains($0) }
    }

    static func tagsInRow(_ line: VisualLine) -> [String] {
        if line.blocks.count >= 2 {
            let parts = line.blocks.sorted { $0.x < $1.x }.map { compact($0.text) }.filter { !$0.isEmpty }
            if parts.count >= 2 { return parts }
        }
        let split = line.text.split(whereSeparator: { $0 == " " || $0 == "\t" }).map { compact(String($0)) }.filter { !$0.isEmpty }
        return split
    }

    /// 兴趣横轴标签：优先按 OCR 块/空格切分，块内粘连时按兴趣词表顺序拆分
    static func interestLabels(in line: VisualLine) -> [String] {
        let rawParts: [String]
        if line.blocks.count >= 2 {
            rawParts = line.blocks.sorted { $0.x < $1.x }.map { compact($0.text) }.filter { !$0.isEmpty }
        } else {
            rawParts = line.text.split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "　" }).map { compact(String($0)) }.filter { !$0.isEmpty }
        }
        let vocab = ["随拍", "二次元", "游戏", "剧情", "明星", "时尚", "动物", "音乐", "舞蹈", "美食", "旅行", "影视", "综艺", "搞笑",
                     "情感", "萌宠", "颜值", "生活", "知识", "体育", "汽车", "科技", "亲子", "健康", "三农", "财经", "房产",
                     "家居", "美妆", "穿搭", "健身", "摄影", "绘画", "手工", "配音", "声优", "广播剧", "国风", "动漫", "小说", "电影"]
        var parts: [String] = []
        for part in rawParts where !part.isEmpty {
            if part.count <= 4 { parts.append(part) } else { parts.append(contentsOf: scanWords(part, vocab: vocab)) }
        }
        if parts.count >= 2 && parts.count <= 8 { return parts }
        let scanned = scanWords(line.compact, vocab: vocab)
        return scanned.count >= 2 ? scanned : parts
    }

    static func scanWords(_ text: String, vocab: [String]) -> [String] {
        var rest = text
        var found: [String] = []
        while true {
            var best: (String, Range<String.Index>)? = nil
            for w in vocab {
                if let r = rest.range(of: w) {
                    if best == nil || r.lowerBound < best!.1.lowerBound { best = (w, r) }
                }
            }
            guard let hit = best else { break }
            found.append(hit.0)
            rest.removeSubrange(hit.1)
        }
        return found
    }

    static func cityLabels(in line: VisualLine) -> [String] {
        var parts: [String] = []
        if line.blocks.count >= 2 {
            for b in line.blocks.sorted(by: { $0.x < $1.x }) {
                let c = compact(b.text)
                if c.count >= 2 && c.count <= 4 && containsChinese(c) { parts.append(c) }
            }
        }
        if parts.count < 2 {
            let split = line.text.split(whereSeparator: { $0 == " " || $0 == "\t" }).map { compact(String($0)) }
                .filter { $0.count >= 2 && $0.count <= 4 && containsChinese($0) }
            if split.count >= 2 { parts = split }
        }
        if parts.count < 2 {
            // 单块粘连时按省级行政区名称扫描拆分
            let provinces = ["北京", "天津", "上海", "重庆", "河北", "山西", "辽宁", "吉林", "黑龙江", "江苏", "浙江",
                             "安徽", "福建", "江西", "山东", "河南", "湖北", "湖南", "广东", "海南", "四川", "贵州",
                             "云南", "陕西", "甘肃", "青海", "台湾", "内蒙古", "广西", "西藏", "宁夏", "新疆", "香港", "澳门"]
            var rest = line.compact
            var found: [String] = []
            while true {
                var best: (String, Range<String.Index>)? = nil
                for p in provinces {
                    if let r = rest.range(of: p) {
                        if best == nil || r.lowerBound < best!.1.lowerBound { best = (p, r) }
                    }
                }
                guard let hit = best else { break }
                found.append(hit.0)
                rest.removeSubrange(hit.1)
            }
            if found.count >= 2 { parts = found }
        }
        return parts
    }
}
