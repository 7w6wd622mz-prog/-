import Foundation
import UIKit
@preconcurrency import Vision
import CryptoKit

enum OCRError: LocalizedError {
    case invalidImage
    case emptyText

    var errorDescription: String? {
        switch self {
        case .invalidImage: return "无法解析该图片"
        case .emptyText: return "截图中未识别到任何文字，请确认图片清晰"
        }
    }
}

struct OCRResult {
    let text: String
    let lines: [String]
}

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
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func saveImage(data: Data, sha: String) throws -> String {
        let dir = try AppPaths.screenshotsDir()
        let name = "\(sha).jpg"
        let url = dir.appendingPathComponent(name)
        if !FileManager.default.fileExists(atPath: url.path) {
            try data.write(to: url, options: .atomic)
        }
        return "Screenshots/\(name)"
    }

    static func loadImage(relativePath: String) -> UIImage? {
        let url = AppPaths.documents.appendingPathComponent(relativePath)
        guard let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }

    // MARK: 本地 Vision OCR

    static func recognizeText(from data: Data) async throws -> OCRResult {
        guard let image = UIImage(data: data), let cg = image.cgImage else {
            throw OCRError.invalidImage
        }
        let guardBox = ResumeGuard()
        return try await withCheckedThrowingContinuation { continuation in
            let request = VNRecognizeTextRequest { req, err in
                guard guardBox.claim() else { return }
                if let err = err {
                    continuation.resume(throwing: err)
                    return
                }
                let observations = (req.results as? [VNRecognizedTextObservation]) ?? []
                let lines = observations.compactMap { $0.topCandidates(1).first?.string }
                let text = lines.joined(separator: "\n")
                continuation.resume(returning: OCRResult(text: text, lines: lines))
            }
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["zh-Hans", "en-US"]
            request.usesLanguageCorrection = true

            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    let handler = VNImageRequestHandler(cgImage: cg, options: [:])
                    try handler.perform([request])
                } catch {
                    if guardBox.claim() {
                        continuation.resume(throwing: error)
                    }
                }
            }
        }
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

    // MARK: 结构化解析流水线

    static func processScreenshot(data: Data, fileName: String, db: SQLiteDatabase, ai: AIService) async throws -> ScreenshotParseOutcome {
        let sha = sha256Hex(data)
        let relativePath = try saveImage(data: data, sha: sha)
        let repo = ScreenshotRepo(db: db)

        let ocr: OCRResult
        do {
            ocr = try await recognizeText(from: data)
        } catch {
            let record = ScreenshotRecord(
                id: ID.new(), fileName: fileName, localPath: relativePath, fileSha256: sha,
                screenType: nil, importedAt: Date(), ocrStatus: "failed", ocrText: nil,
                parsedJson: nil, parserEngine: "vision", parserVer: "1.0.0",
                linkedWorkId: nil, reviewStatus: "draft"
            )
            try? repo.insert(record)
            throw error
        }
        if ocr.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let record = ScreenshotRecord(
                id: ID.new(), fileName: fileName, localPath: relativePath, fileSha256: sha,
                screenType: nil, importedAt: Date(), ocrStatus: "failed", ocrText: "",
                parsedJson: nil, parserEngine: "vision", parserVer: "1.0.0",
                linkedWorkId: nil, reviewStatus: "draft"
            )
            try? repo.insert(record)
            throw OCRError.emptyText
        }

        // 发送给 DeepSeek 的只有 OCR 文字，不发送原图
        let result: ScreenshotParseResult
        do {
            result = try await ai.chatJSON(
                ScreenshotParseResult.self,
                purpose: .screenshotParse,
                system: PromptTemplates.screenshotSystem,
                user: PromptTemplates.screenshotUser(ocrText: ocr.text)
            )
        } catch {
            let record = ScreenshotRecord(
                id: ID.new(), fileName: fileName, localPath: relativePath, fileSha256: sha,
                screenType: nil, importedAt: Date(), ocrStatus: "partial", ocrText: ocr.text,
                parsedJson: nil, parserEngine: "vision+deepseek", parserVer: "1.0.0",
                linkedWorkId: nil, reviewStatus: "draft"
            )
            try? repo.insert(record)
            throw error
        }

        let screenType = result.screenType.isEmpty ? "unknown" : result.screenType
        let record = ScreenshotRecord(
            id: ID.new(), fileName: fileName, localPath: relativePath, fileSha256: sha,
            screenType: screenType, importedAt: Date(), ocrStatus: "success", ocrText: ocr.text,
            parsedJson: JSONCoding.encode(result), parserEngine: "vision+deepseek", parserVer: "1.0.0",
            linkedWorkId: nil, reviewStatus: "draft"
        )
        try repo.insert(record)

        var fields: [ScreenshotField] = []
        var seenKeys: Set<String> = []
        for pf in result.fields {
            let key = pf.key
            if seenKeys.contains(key) {
                // 同名字段重复出现 → 标记歧义
                continue
            }
            seenKeys.insert(key)
            let def = fieldCatalog[key]
            let normalized: String
            if let def = def {
                switch def.kind {
                case .number:
                    let num = parseNumber(pf.value)
                    normalized = num.map { String($0) } ?? (pf.value ?? "")
                case .percent:
                    let num = parseNumber(pf.value)
                    if let num = num, num >= 0, num <= 1 {
                        normalized = String(num)
                    } else {
                        normalized = ""
                    }
                case .int:
                    normalized = parseNumber(pf.value).map { String(Int($0)) } ?? (pf.value ?? "")
                case .date:
                    normalized = pf.value ?? ""
                case .text:
                    normalized = pf.value ?? ""
                }
            } else {
                normalized = pf.value ?? ""
            }

            var ambiguity = pf.ambiguity
            var note = pf.note
            var normalizedNum: Double? = nil
            if let def = def {
                switch def.kind {
                case .int:
                    normalizedNum = parseNumber(normalized)
                    if normalizedNum == nil && !normalized.isEmpty {
                        ambiguity = max(ambiguity, 1)
                        note = note ?? "无法识别为数字，请手动核对"
                    }
                case .number:
                    normalizedNum = parseNumber(normalized)
                    if normalizedNum == nil && !normalized.isEmpty {
                        ambiguity = max(ambiguity, 1)
                        note = note ?? "无法识别为数字，请手动核对"
                    }
                case .percent:
                    normalizedNum = parseNumber(normalized)
                    if normalizedNum == nil && !normalized.isEmpty {
                        ambiguity = max(ambiguity, 1)
                        note = note ?? "无法识别为百分比，请手动核对"
                    } else if let n = normalizedNum, n < 0 || n > 1 {
                        ambiguity = max(ambiguity, 1)
                        note = note ?? "百分比超出 0~100% 范围，请核对"
                        normalizedNum = nil
                    }
                default:
                    break
                }
            }
            if pf.confidence < 0.75 && ambiguity == 0 {
                ambiguity = 1
                note = note ?? "文字较模糊，请核对"
            }

            fields.append(ScreenshotField(
                id: ID.new(), screenshotId: record.id, fieldKey: key,
                rawValue: pf.raw ?? pf.value, parsedValue: normalized,
                normalizedNum: normalizedNum,
                confidence: min(max(pf.confidence, 0), 1),
                ambiguity: ambiguity, issueNote: note,
                confirmedValue: nil, isConfirmed: false,
                bboxJson: pf.bbox.map { JSONCoding.encode($0) }
            ))
        }

        // 候选项合并：同 key 列出多个值
        if let candidates = result.candidates {
            for c in candidates where c.values.count > 1 {
                if let idx = fields.firstIndex(where: { $0.fieldKey == c.key }) {
                    fields[idx].ambiguity = 3
                    fields[idx].issueNote = "识别到多个候选值：\(c.values.joined(separator: " / "))，请选择或手动填写"
                }
            }
        }

        // 缺失字段补齐（缺失显示「未识别」，不自动填 0）
        for key in requiredKeys(for: screenType) where !seenKeys.contains(key) {
            fields.append(ScreenshotField(
                id: ID.new(), screenshotId: record.id, fieldKey: key,
                rawValue: nil, parsedValue: "", normalizedNum: nil,
                confidence: 0, ambiguity: 2, issueNote: "未在截图中识别到该字段",
                confirmedValue: nil, isConfirmed: false, bboxJson: nil
            ))
        }

        try repo.replaceFields(screenshotId: record.id, fields: fields)

        return ScreenshotParseOutcome(
            record: record,
            fields: fields,
            warnings: result.warnings ?? [],
            candidates: result.candidates ?? [],
            screenType: screenType
        )
    }
}

final class ResumeGuard: @unchecked Sendable {
    private var done = false
    private let lock = NSLock()
    func claim() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if done { return false }
        done = true
        return true
    }
}
