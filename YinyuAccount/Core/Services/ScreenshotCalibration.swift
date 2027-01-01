import Foundation

// MARK: - 截图分析置信度与 AI 校准（纯 Foundation，可在 Linux 逻辑测试中直接验证）

struct CalibrationScreenInput {
    let id: String
    let screenType: String
    let ocrText: String
    let values: [String: String]
    let confidences: [String: Double]

    init(id: String, screenType: String, ocrText: String, values: [String: String],
         confidences: [String: Double] = [:]) {
        self.id = id
        self.screenType = screenType
        self.ocrText = ocrText
        self.values = values
        self.confidences = confidences
    }
}

private struct CalibrationSkipValue: Decodable {
    init(from decoder: Decoder) throws {}
}

struct CalibrationAIItem: Decodable {
    var key: String
    var value: String?
    var confidence: Double?
    var reason: String?

    enum CodingKeys: String, CodingKey {
        case key, value, confidence, reason, note
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        key = c.flexString(.key)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        value = c.flexString(.value)
        confidence = c.flexDouble(.confidence)
        reason = c.flexString(.reason) ?? c.flexString(.note)
    }
}

/// AI 校准输出：宽松解码，兼容 snake_case、fields 数组里的坏条目、以及同值不同键名
struct CalibrationAIResult: Decodable {
    var screenType: String?
    var overallConfidence: Double?
    var fields: [CalibrationAIItem]
    var notes: [String]

    enum CodingKeys: String, CodingKey {
        case screenType, screen_type
        case overallConfidence, overall_confidence, overall, confidence
        case fields, notes, warnings
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        screenType = c.flexString(.screenType) ?? c.flexString(.screen_type)
        overallConfidence = c.flexDouble(.overallConfidence) ?? c.flexDouble(.overall_confidence)
            ?? c.flexDouble(.overall) ?? c.flexDouble(.confidence)
        notes = c.flexStringArray(.notes) ?? c.flexStringArray(.warnings) ?? []
        var list: [CalibrationAIItem] = []
        if var arr = try? c.nestedUnkeyedContainer(forKey: .fields) {
            while !arr.isAtEnd {
                if let item = try? arr.decode(CalibrationAIItem.self) {
                    if !item.key.isEmpty { list.append(item) }
                } else {
                    _ = try? arr.decode(CalibrationSkipValue.self)
                    if arr.isAtEnd { break }
                }
            }
        } else if let dict = try? c.decode([String: String].self, forKey: .fields) {
            for (k, v) in dict.sorted(by: { $0.key < $1.key }) {
                list.append(CalibrationAIItem(key: k, value: v))
            }
        }
        fields = list
    }
}

extension CalibrationAIItem {
    init(key: String, value: String?, confidence: Double? = nil, reason: String? = nil) {
        self.key = key
        self.value = value
        self.confidence = confidence
        self.reason = reason
    }
}

struct CalibratedField: Equatable {
    let key: String
    let value: String
    let confidence: Double
    let previousValue: String?
    let changed: Bool
    let reason: String?
}

struct CalibrationOutcome {
    let screenType: String?
    let fields: [String: CalibratedField]
    let overallConfidence: Double
    let notes: [String]
    let changedKeys: [String]

    var changedCount: Int { changedKeys.count }
    var filledCount: Int { fields.values.filter { $0.previousValue == nil }.count }
}

enum ScreenshotCalibration {

    static let dynamicPrefixes: [String] = [
        "comment_", "work_title_", "work_publish_time_", "work_duration_", "work_plays_",
        "work_likes_", "work_comments_", "work_shares_", "work_collects_", "work_completion_rate_",
        "work_avg_watch_time_", "work_followers_gained_", "work_followers_lost_", "work_traffic_",
        "fan_search_"
    ]

    static func round2(_ v: Double) -> Double { (v * 100).rounded() / 100 }
    static func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double { min(max(v, lo), hi) }

    /// 数值转字符串：最多保留 4 位小数并去掉尾零（0.0912 保持 "0.0912"，11.0 输出 "11"）
    static func decimalString(_ v: Double) -> String {
        let rounded = (v * 10000).rounded() / 10000
        if rounded == rounded.rounded() { return String(Int(rounded)) }
        var s = String(format: "%.4f", locale: Locale(identifier: "en_US_POSIX"), rounded)
        while s.hasSuffix("0") { s.removeLast() }
        if s.hasSuffix(".") { s.removeLast() }
        return s
    }

    static func percentText(_ c: Double) -> String { String(format: "%.0f%%", c * 100) }

    static func level(_ c: Double) -> String {
        if c >= 0.85 { return "高" }
        if c >= 0.70 { return "中" }
        return "低"
    }

    static func isAllowedKey(_ key: String, allowed: Set<String>?) -> Bool {
        if let allowed = allowed { return allowed.contains(key) }
        if ScreenshotSchema.fieldCatalog[key] != nil { return true }
        for p in dynamicPrefixes where key.hasPrefix(p) {
            let suffix = key.dropFirst(p.count)
            if !suffix.isEmpty && suffix.allSatisfy({ $0.isNumber }) { return true }
        }
        return false
    }

    /// 把 AI 返回值规范化为本地存储格式（整数 / 小数 / 百分比 / 时长）
    static func normalizeValue(key: String, raw: String?) -> String? {
        guard let rawTrim = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !rawTrim.isEmpty else { return nil }
        if let def = ScreenshotSchema.fieldCatalog[key] {
            switch def.kind {
            case .int:
                if let n = ScreenshotParser.parseNumber(rawTrim) { return String(Int(n.rounded())) }
                return rawTrim
            case .number:
                if key == "avg_watch_time" {
                    if let d = ScreenshotParser.parseDurationSeconds(rawTrim) { return decimalString(d) }
                    return rawTrim
                }
                if let n = ScreenshotParser.parseNumber(rawTrim) { return decimalString(n) }
                return rawTrim
            case .percent:
                guard var n = ScreenshotParser.parseNumber(rawTrim) else { return rawTrim }
                if n > 1 && n <= 100 { n = n / 100 }
                return decimalString(n)
            case .date, .text:
                return rawTrim
            }
        }
        if key.hasPrefix("work_duration_") || key.hasPrefix("work_plays_") || key.hasPrefix("work_likes_")
            || key.hasPrefix("work_comments_") || key.hasPrefix("work_shares_")
            || key.hasPrefix("work_followers_gained_") || key.hasPrefix("work_followers_lost_") {
            if let n = ScreenshotParser.parseNumber(rawTrim) { return String(Int(n.rounded())) }
        }
        return rawTrim
    }

    // MARK: 单张 / 合并组的整体置信度

    /// 按字段置信度均值 × 完整度系数计算综合置信度；用户手动补填的字段按高置信度计
    static func overall(screenshotFields: [ScreenshotField], values: [String: String]?,
                        screenType: String) -> Double {
        var total = 0.0
        var count = 0
        var present = Set<String>()
        for f in screenshotFields {
            let override = (values?[f.fieldKey] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let stored = (f.confirmedValue ?? f.parsedValue ?? f.rawValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let effective = override.isEmpty ? stored : override
            guard !effective.isEmpty else { continue }
            present.insert(f.fieldKey)
            var conf = f.confidence
            if !override.isEmpty && override != stored { conf = 0.95 }   // 手动修改/补填视为高置信
            if f.ambiguity == 2 && !override.isEmpty { conf = 0.95 }
            total += clamp(conf, 0, 1)
            count += 1
        }
        guard count > 0 else { return 0 }
        let required = ScreenshotSchema.requiredKeys(for: screenType)
        let coverage: Double
        if required.isEmpty {
            coverage = 1
        } else {
            let ok = required.filter { present.contains($0) }.count
            coverage = Double(ok) / Double(required.count)
        }
        let avg = total / Double(count)
        return round2(clamp(avg * (0.75 + 0.25 * coverage), 0, 0.99))
    }

    static func overall(parsedFields: [ParsedField], screenType: String) -> Double {
        var total = 0.0
        var count = 0
        var present = Set<String>()
        for f in parsedFields {
            let v = (f.value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !v.isEmpty, f.ambiguity != 2 else { continue }
            present.insert(f.key)
            total += clamp(f.confidence, 0, 1)
            count += 1
        }
        guard count > 0 else { return 0 }
        let required = ScreenshotSchema.requiredKeys(for: screenType)
        let coverage: Double
        if required.isEmpty {
            coverage = 1
        } else {
            let ok = required.filter { present.contains($0) }.count
            coverage = Double(ok) / Double(required.count)
        }
        return round2(clamp((total / Double(count)) * (0.75 + 0.25 * coverage), 0, 0.99))
    }

    // MARK: 提示词

    static func buildUserPrompt(screens: [CalibrationScreenInput], currentValues: [String: String],
                                confidences: [String: Double], allowedKeys: Set<String>?, targetLabel: String) -> String {
        var lines: [String] = []
        lines.append("校准对象：\(targetLabel)")
        lines.append("说明：以下只包含 OCR 文字与本地已解析字段，不包含原图；请只依据 OCR 文字校准，不要猜测未出现的数值。")
        for (i, s) in screens.enumerated() {
            lines.append("\n【第 \(i + 1) 张截图 OCR 文字】类型：\(ScreenshotSchema.screenTypeLabel(s.screenType))（\(s.screenType)）")
            lines.append(s.ocrText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "（无 OCR 文字）" : s.ocrText)
        }
        let keys = (allowedKeys.map { Array($0).sorted() } ?? Array(Set(currentValues.keys).union(ScreenshotSchema.fieldCatalog.keys)).sorted())
        let usableKeys = keys.filter { !$0.isEmpty }
        lines.append("\n【可用字段 key】\(usableKeys.joined(separator: ", "))")
        lines.append("\n【本地已解析字段（key = 值；置信度）】")
        if currentValues.isEmpty {
            lines.append("（无）")
        } else {
            for key in usableKeys where currentValues[key] != nil {
                let v = currentValues[key] ?? ""
                if v.isEmpty { continue }
                let c = confidences[key] ?? 0.84
                lines.append("- \(key)（\(ScreenshotSchema.fieldLabel(key))） = \(v)（置信度 \(percentText(c))）")
            }
        }
        return lines.joined(separator: "\n")
    }

    // MARK: 应用 AI 校准结果

    static func apply(ai: CalibrationAIResult, currentValues: [String: String],
                      allowedKeys: Set<String>? = nil, fallbackScreenType: String? = nil) -> CalibrationOutcome {
        var out: [String: CalibratedField] = [:]
        var order: [String] = []
        for item in ai.fields {
            let key = item.key.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !key.isEmpty, isAllowedKey(key, allowed: allowedKeys) else { continue }
            guard let norm = normalizeValue(key: key, raw: item.value), !norm.isEmpty else { continue }
            let prev = (currentValues[key] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let conf = round2(clamp(item.confidence ?? 0.85, 0.05, 0.99))
            let reasonTrim = item.reason?.trimmingCharacters(in: .whitespacesAndNewlines)
            let reason = (reasonTrim?.isEmpty ?? true) ? nil : reasonTrim
            let cf = CalibratedField(key: key, value: norm, confidence: conf,
                                     previousValue: prev.isEmpty ? nil : prev,
                                     changed: prev != norm, reason: reason)
            out[key] = cf
            if !order.contains(key) { order.append(key) }
        }
        let changedKeys = order.filter { out[$0]?.changed == true }

        let overall: Double
        if let o = ai.overallConfidence {
            overall = round2(clamp(o > 1 ? o / 100 : o, 0.05, 0.99))
        } else if out.isEmpty {
            overall = 0
        } else {
            let avg = out.values.reduce(0.0) { $0 + $1.confidence } / Double(out.count)
            var merged = currentValues
            for (k, v) in out { merged[k] = v.value }
            let type = ai.screenType ?? fallbackScreenType ?? ""
            let required = ScreenshotSchema.requiredKeys(for: type)
            let coverage: Double
            if required.isEmpty {
                coverage = 1
            } else {
                let ok = required.filter { !(merged[$0] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count
                coverage = Double(ok) / Double(required.count)
            }
            overall = round2(clamp(avg * (0.75 + 0.25 * coverage), 0, 0.99))
        }

        var notes = ai.notes
        if let st = ai.screenType?.trimmingCharacters(in: .whitespacesAndNewlines), !st.isEmpty {
            notes.append("AI 判定类型：\(ScreenshotSchema.screenTypeLabel(st))")
        }
        return CalibrationOutcome(screenType: ai.screenType, fields: out, overallConfidence: overall,
                                  notes: notes, changedKeys: changedKeys)
    }
}

enum ScreenshotCalibrationService {

    /// 调用 DeepSeek 对已解析字段做二次校准：只发送 OCR 文字与字段值，不发送原图
    static func calibrate(ai: AIService, screens: [CalibrationScreenInput], currentValues: [String: String],
                          confidences: [String: Double] = [:], allowedKeys: Set<String>? = nil,
                          targetLabel: String) async throws -> CalibrationOutcome {
        guard ai.settings.isConfigured else { throw AIError.notConfigured }
        let user = ScreenshotCalibration.buildUserPrompt(screens: screens, currentValues: currentValues,
                                                         confidences: confidences, allowedKeys: allowedKeys,
                                                         targetLabel: targetLabel)
        let aiResult = try await ai.chatJSON(
            CalibrationAIResult.self,
            purpose: .screenshotCalibrate,
            system: PromptTemplates.screenshotCalibrationSystem,
            user: user
        )
        return ScreenshotCalibration.apply(ai: aiResult, currentValues: currentValues,
                                           allowedKeys: allowedKeys,
                                           fallbackScreenType: screens.first?.screenType)
    }
}

// MARK: - 校准结果应用到合并组

extension CalibrationOutcome {

    func applied(to group: ScreenshotBatchMerger.WorkGroup) -> ScreenshotBatchMerger.WorkGroup {
        var values = group.valueDictionary
        var confs = group.fieldConfidences
        for (key, cf) in fields {
            values[key] = cf.value
            confs[key] = cf.confidence
        }
        var g = group
        g.title = values["title"] ?? group.title
        g.publishTime = values["publish_time"] ?? ""
        g.duration = values["duration"] ?? ""
        g.topics = values["topics"] ?? ""
        g.plays = values["plays"] ?? ""
        g.likes = values["likes"] ?? ""
        g.comments = values["comments"] ?? ""
        g.shares = values["shares"] ?? ""
        g.collects = values["collects"] ?? ""
        g.completionRate = values["completion_rate"] ?? ""
        g.avgWatchTime = values["avg_watch_time"] ?? ""
        g.followersGained = values["followers_gained"] ?? ""
        g.followersLost = values["followers_lost"] ?? ""
        g.trafficIncentive = values["traffic_incentive"] ?? ""
        let calc = ScreenshotBatchMerger.workConfidence(values: values, confidences: confs)
        g.coverage = calc.coverage
        g.confidence = overallConfidence > 0 ? overallConfidence : calc.confidence
        g.fieldConfidences = confs
        return g
    }

    func applied(to group: ScreenshotBatchMerger.FanGroup) -> ScreenshotBatchMerger.FanGroup {
        var g = group
        for (key, cf) in fields {
            g.values[key] = cf.value
            g.fieldConfidences[key] = cf.confidence
        }
        let keys = ScreenshotBatchMerger.fanKeys(for: group.screenType)
        let calc = ScreenshotBatchMerger.confidenceFor(
            values: g.values, confidences: g.fieldConfidences,
            requiredKeys: ScreenshotSchema.requiredKeys(for: group.screenType),
            allKeys: keys + g.values.keys.filter { !keys.contains($0) }
        )
        g.coverage = calc.coverage
        g.confidence = overallConfidence > 0 ? overallConfidence : calc.confidence
        return g
    }
}

extension ScreenshotBatchMerger.Plan {
    func applying(calibration: CalibrationOutcome, targetId: String) -> ScreenshotBatchMerger.Plan {
        let newGroups = groups.map { $0.id == targetId ? calibration.applied(to: $0) : $0 }
        let newFan = fanGroups.map { $0.id == targetId ? calibration.applied(to: $0) : $0 }
        return ScreenshotBatchMerger.Plan(groups: newGroups, mergedScreenshotIds: mergedScreenshotIds,
                                          otherScreenshotIds: otherScreenshotIds,
                                          filledGapCount: filledGapCount, fanGroups: newFan)
    }
}

extension ScreenshotParseOutcome {
    var overallConfidence: Double {
        ScreenshotCalibration.overall(screenshotFields: fields, values: nil, screenType: screenType)
    }
}
