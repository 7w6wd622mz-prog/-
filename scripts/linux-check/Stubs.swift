import Foundation
enum KeychainStore {
    static func save(key: String, value: String) {}
    static func read(key: String) -> String? { nil }
    static func delete(key: String) {}
}

func formatNumber(_ value: Int?) -> String {
    guard let value = value else { return "待录入" }
    if value >= 100_000_000 { return String(format: "%.2f亿", Double(value) / 100_000_000) }
    if value >= 10_000 { return String(format: "%.1f万", Double(value) / 10_000) }
    return "\(value)"
}
func formatPercent(_ value: Double?) -> String {
    guard let value = value else { return "待录入" }
    return String(format: "%.1f%%", value * 100)
}
func formatDate(_ date: Date?, format: String = "yyyy-MM-dd HH:mm") -> String {
    guard let date = date else { return "待录入" }
    let f = DateFormatter()
    f.locale = Locale(identifier: "zh_CN")
    f.dateFormat = format
    return f.string(from: date)
}

enum AppPaths {
    static var documents: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    static func databaseURL() throws -> URL {
        try ensureDir(documents.appendingPathComponent("Database", isDirectory: true))
        return documents.appendingPathComponent("Database/yinyu.sqlite")
    }

    static func screenshotsDir() throws -> URL {
        try ensureDir(documents.appendingPathComponent("Screenshots", isDirectory: true))
    }

    static func backupsDir() throws -> URL {
        try ensureDir(documents.appendingPathComponent("Backups", isDirectory: true))
    }

    @discardableResult
    static func ensureDir(_ url: URL) throws -> URL {
        if !FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        }
        return url
    }
}

