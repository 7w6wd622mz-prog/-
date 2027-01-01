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
    var blocks: [OCRBlock] = []

    init(text: String, lines: [String], blocks: [OCRBlock] = []) {
        self.text = text
        self.lines = lines
        self.blocks = blocks
    }
}

enum OCRService {

    // MARK: 字段字典（iOS 与 Linux 逻辑测试共用 ScreenshotSchema）

    static let fieldCatalog = ScreenshotSchema.fieldCatalog
    static func fieldLabel(_ key: String) -> String { ScreenshotSchema.fieldLabel(key) }
    static func requiredKeys(for screenType: String) -> [String] { ScreenshotSchema.requiredKeys(for: screenType) }
    static let screenTypeLabels = ScreenshotSchema.screenTypeLabels
    static func screenTypeLabel(_ type: String?) -> String { ScreenshotSchema.screenTypeLabel(type) }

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
                let blocks: [OCRBlock] = observations.compactMap { obs in
                    guard let text = obs.topCandidates(1).first?.string else { return nil }
                    let bb = obs.boundingBox
                    return OCRBlock(text: text, x: Double(bb.minX), y: Double(bb.minY),
                                    w: Double(bb.width), h: Double(bb.height))
                }
                let text = lines.joined(separator: "\n")
                continuation.resume(returning: OCRResult(text: text, lines: lines, blocks: blocks))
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

    // MARK: 数值与日期标准化（与本地解析器共用实现）

    static func parseNumber(_ raw: String?) -> Double? {
        ScreenshotParser.parseNumber(raw)
    }

    static func parseDate(_ raw: String?) -> Date? {
        ScreenshotParser.parseDate(raw)
    }

    // MARK: 结构化解析流水线

    /// 合并本地规则解析与 DeepSeek 解析：本地已有有效值的字段优先，AI 只补齐本地缺失的字段
    static func merge(local: ScreenshotParseResult, ai: ScreenshotParseResult) -> ScreenshotParseResult {
        ScreenshotParser.merge(local: local, ai: ai)
    }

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
                parsedJson: nil, parserEngine: "vision", parserVer: "1.1.0",
                linkedWorkId: nil, reviewStatus: "draft"
            )
            try? repo.insert(record)
            throw error
        }
        if ocr.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let record = ScreenshotRecord(
                id: ID.new(), fileName: fileName, localPath: relativePath, fileSha256: sha,
                screenType: nil, importedAt: Date(), ocrStatus: "failed", ocrText: "",
                parsedJson: nil, parserEngine: "vision", parserVer: "1.1.0",
                linkedWorkId: nil, reviewStatus: "draft"
            )
            try? repo.insert(record)
            throw OCRError.emptyText
        }

        // 1) 先在本地按真实截图版式解析（不依赖网络与 AI，未配置 DeepSeek 也能识别）
        var result = ScreenshotParser.parse(blocks: ocr.blocks, lines: ocr.lines)
        var warnings = result.warnings ?? []
        var engine = "vision+local"
        var candidates: [ParsedCandidate] = result.candidates ?? []

        // 2) 配置了 DeepSeek 时再做一次结构化解析并与本地结果合并；发送给接口的只有 OCR 文字，不发送原图
        if ai.settings.isConfigured {
            do {
                let aiResult = try await ai.chatJSON(
                    ScreenshotParseResult.self,
                    purpose: .screenshotParse,
                    system: PromptTemplates.screenshotSystem,
                    user: PromptTemplates.screenshotUser(ocrText: ocr.text)
                )
                result = merge(local: result, ai: aiResult)
                engine = "vision+local+deepseek"
                if let w = aiResult.warnings { warnings.append(contentsOf: w) }
                if let c = aiResult.candidates { candidates = c }
            } catch {
                warnings.append("DeepSeek 辅助解析未成功（已使用本地识别结果；如与截图不符请手动核对）")
            }
        } else {
            warnings.append("未配置 DeepSeek：本次使用本地规则识别（支持作品数据详情、作品分析、粉丝分析、粉丝画像、粉丝兴趣截图）")
        }
        var seenWarnings = Set<String>()
        warnings = warnings.filter { seenWarnings.insert($0).inserted }
        result.warnings = warnings.isEmpty ? nil : warnings

        // 本地与 AI 都没有识别出任何字段时不写入半成品记录，方便用户调整截图后重试
        if result.fields.isEmpty && (result.screenType.isEmpty || result.screenType == "unknown") {
            throw ServiceError.noData("未能从这张截图识别出支持的数据。目前支持：作品数据详情、作品分析、粉丝分析、粉丝画像、粉丝兴趣截图；请确认截图完整清晰后重试，或在「我的 → AI 设置」配置 DeepSeek。")
        }

        let screenType = result.screenType.isEmpty ? "unknown" : result.screenType
        let record = ScreenshotRecord(
            id: ID.new(), fileName: fileName, localPath: relativePath, fileSha256: sha,
            screenType: screenType, importedAt: Date(), ocrStatus: "success", ocrText: ocr.text,
            parsedJson: JSONCoding.encode(result), parserEngine: engine, parserVer: "1.1.0",
            linkedWorkId: nil, reviewStatus: "draft"
        )
        try repo.insert(record)

        var fields: [ScreenshotField] = []
        var seenKeys: Set<String> = []
        for pf in result.fields {
            let key = pf.key
            if seenKeys.contains(key) {
                continue
            }
            seenKeys.insert(key)
            let def = fieldCatalog[key]
            let normalized: String
            if let def = def {
                switch def.kind {
                case .number:
                    if key == "avg_watch_time" {
                        normalized = ScreenshotParser.parseDurationSeconds(pf.value).map { ScreenshotParser.decimalText($0) } ?? (pf.value ?? "")
                    } else {
                        let num = parseNumber(pf.value)
                        normalized = num.map { ScreenshotParser.decimalText($0) } ?? (pf.value ?? "")
                    }
                case .percent:
                    let num = parseNumber(pf.value)
                    if let num = num, num >= -1, num <= 1 {
                        normalized = ScreenshotParser.decimalText(num)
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
                    if key == "avg_watch_time" {
                        normalizedNum = ScreenshotParser.parseDurationSeconds(normalized)
                    } else {
                        normalizedNum = parseNumber(normalized)
                    }
                    if normalizedNum == nil && !normalized.isEmpty {
                        ambiguity = max(ambiguity, 1)
                        note = note ?? "无法识别为数字，请手动核对"
                    }
                case .percent:
                    normalizedNum = parseNumber(normalized)
                    if normalizedNum == nil && !normalized.isEmpty {
                        ambiguity = max(ambiguity, 1)
                        note = note ?? "无法识别为百分比，请手动核对"
                    } else if let n = normalizedNum, n < -1 || n > 1 {
                        ambiguity = max(ambiguity, 1)
                        note = note ?? "百分比超出 -100%~100% 范围，请核对"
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
        if !candidates.isEmpty {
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
            warnings: warnings,
            candidates: candidates,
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
