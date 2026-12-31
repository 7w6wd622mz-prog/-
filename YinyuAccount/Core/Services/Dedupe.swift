import Foundation

enum Dedupe {
    /// 作品去重指纹：平台 ID 优先；否则 标题归一化 + 发布时间（15 分钟粒度）+ 时长 的 SHA-256
    static func workKey(title: String, publishTime: Date?, duration: Int?, platformId: String?) -> String {
        if let pid = platformId?.trimmingCharacters(in: .whitespacesAndNewlines), !pid.isEmpty {
            return "pid:\(pid)"
        }
        let t = title
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: " ", with: "")
        let timePart: String
        if let pt = publishTime {
            timePart = "\(Int(pt.timeIntervalSince1970 / 900))"
        } else {
            timePart = "none"
        }
        let raw = "\(t)|\(timePart)|\(duration ?? 0)"
        return "h:" + OCRService.sha256Hex(Data(raw.utf8))
    }
}
