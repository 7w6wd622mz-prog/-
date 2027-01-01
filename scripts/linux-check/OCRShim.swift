import Foundation

/// Linux 逻辑检查用的 OCRService 替身：字段字典与解析核心已迁移到共用的 ScreenshotParser.swift / ScreenshotSchema，
/// 这里只保留 iOS 侧 OCRService 的静态接口转发，保证业务代码在 Linux 下也能类型检查与运行。
enum OCRService {

    static let fieldCatalog = ScreenshotSchema.fieldCatalog

    static func fieldLabel(_ key: String) -> String { ScreenshotSchema.fieldLabel(key) }

    static func requiredKeys(for screenType: String) -> [String] { ScreenshotSchema.requiredKeys(for: screenType) }

    static let screenTypeLabels = ScreenshotSchema.screenTypeLabels

    static func screenTypeLabel(_ type: String?) -> String { ScreenshotSchema.screenTypeLabel(type) }

    static func sha256Hex(_ data: Data) -> String {
        return data.map { String(format: "%02x", $0) }.joined()
    }

    static func parseNumber(_ raw: String?) -> Double? {
        ScreenshotParser.parseNumber(raw)
    }

    static func parseDate(_ raw: String?) -> Date? {
        ScreenshotParser.parseDate(raw)
    }

    static func merge(local: ScreenshotParseResult, ai: ScreenshotParseResult) -> ScreenshotParseResult {
        ScreenshotParser.merge(local: local, ai: ai)
    }
}
