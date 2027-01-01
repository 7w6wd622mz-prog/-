import Foundation

/// 开屏动画与背景音乐同步的纯逻辑（无 SwiftUI / AVFoundation 依赖，可在 Linux 上做逻辑回归）
enum SplashPlan {
    // MARK: 音视频资源

    /// 打包进 App 的开屏背景音乐（由上传的 9 秒视频提取音轨转码为 m4a）
    static let audioResource = "splash_bgm"
    static let audioExtension = "m4a"
    /// 资源缺失时的兜底时长（与上传视频一致）
    static let fallbackDuration: Double = 9.45
    /// UI 测试与静态预览使用的定格进度（此时所有元素均已出现，且尚未进入结尾淡出）
    static let staticPreviewProgress: Double = 0.62

    // MARK: 文案

    static let brand = "音羽陪跑"
    static let brandLatin = "YINYU ACCOUNT ANALYTICS"
    static let subtitle = "账号运营分析工作台"
    static let welcome = "欢迎登录音羽陪跑账号运营分析工作台"
    static let watermark = "本软件由然羽工作室独家授权"
    static let hudItems: [String] = [
        "VISION OCR · 截图识别引擎",
        "DEEPSEEK · AI 分析链路",
        "LOCAL SQLITE · 本机数据安全"
    ]
    /// 四角 HUD 小字
    static let topTag = "YINYU · WORKBENCH"

    // MARK: 音频波形（真实 RMS 振幅，90 段，0...1 归一化）

    static let waveform: [Double] = [
        0.00, 0.10, 0.31, 0.50, 1.00, 0.92, 0.93, 0.92, 0.93, 0.93,
        0.83, 0.77, 0.70, 0.92, 0.54, 0.78, 0.66, 0.81, 0.69, 0.72,
        0.57, 0.87, 0.62, 0.48, 0.45, 0.41, 0.87, 0.90, 0.68, 0.78,
        0.71, 0.69, 0.60, 0.75, 0.84, 0.68, 0.83, 0.60, 0.72, 0.47,
        0.44, 0.45, 0.57, 0.56, 0.46, 0.68, 0.57, 0.52, 0.62, 0.51,
        0.52, 0.49, 0.45, 0.59, 0.55, 0.53, 0.47, 0.43, 0.60, 0.61,
        0.47, 0.45, 0.46, 0.47, 0.64, 0.57, 0.42, 0.49, 0.48, 0.62,
        0.63, 0.44, 0.41, 0.43, 0.52, 0.60, 0.52, 0.40, 0.38, 0.49,
        0.64, 0.59, 0.53, 0.50, 0.50, 0.37, 0.28, 0.22, 0.13, 0.03
    ]

    /// 是否运行在单元测试宿主 App 中（此时不展示开屏，避免干扰单元测试）
    static var isRunningUnitTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    // MARK: 资源定位

    /// 在 App 包内查找开屏音频（兼容资源位于根目录或子目录两种打包方式）
    static func audioURL(in bundle: Bundle = .main) -> URL? {
        for sub in [nil, "Resources", "Resources/Splash", "Splash"] {
            if let url = bundle.url(forResource: audioResource, withExtension: audioExtension, subdirectory: sub) {
                return url
            }
        }
        if let base = bundle.resourceURL {
            for name in ["\(audioResource).\(audioExtension)", "Resources/\(audioResource).\(audioExtension)"] {
                let url = base.appendingPathComponent(name)
                if FileManager.default.fileExists(atPath: url.path) { return url }
            }
        }
        return nil
    }

    // MARK: 时间轴

    /// 已播放时长 → 0...1 进度
    static func progress(elapsed: Double, duration: Double) -> Double {
        guard duration.isFinite, duration > 0 else { return 1 }
        guard elapsed.isFinite else { return 0 }
        return min(max(elapsed / duration, 0), 1)
    }

    /// 0...1 进度 → 已播放秒数
    static func elapsedSeconds(_ progress: Double, duration: Double) -> Double {
        min(max(progress, 0), 1) * max(duration, 0)
    }

    /// 跳过按钮 / 调试显示的剩余秒数（向上取整）
    static func remainingSeconds(elapsed: Double, duration: Double) -> Int {
        Int(ceil(max(duration - elapsed, 0)))
    }

    /// 在 [start, end] 进度区间内做 easeOutCubic 揭示，区间前为 0，区间后为 1
    static func reveal(_ p: Double, start: Double, end: Double) -> Double {
        guard end > start else { return p >= end ? 1 : 0 }
        let x = min(max((p - start) / (end - start), 0), 1)
        return 1 - pow(1 - x, 3)
    }

    /// 结尾淡出：默认在最后 6% 时长（约 0.55 秒）由 1 淡到 0
    static func exitOpacity(_ p: Double, start: Double = 0.94) -> Double {
        guard p > start else { return 1 }
        let x = min(max((p - start) / max(1 - start, 0.0001), 0), 1)
        return 1 - x
    }

    /// 欢迎语打字机效果：当前应显示的字符数
    static func visibleCharacterCount(_ text: String, p: Double, start: Double = 0.12, end: Double = 0.54) -> Int {
        let total = text.count
        guard total > 0 else { return 0 }
        let r = reveal(p, start: start, end: end)
        if r >= 1 { return total }
        return min(total, max(0, Int((Double(total) * r).rounded(.down))))
    }

    /// 欢迎语当前应显示的文本（不含光标）
    static func visibleText(_ text: String, p: Double, start: Double = 0.12, end: Double = 0.54) -> String {
        let n = visibleCharacterCount(text, p: p, start: start, end: end)
        return String(text.prefix(n))
    }

    /// 三条 HUD 状态依次点亮（进度 0.24 起，每条约 0.12 进度）
    static func hudReveal(_ index: Int, p: Double) -> Double {
        let start = 0.24 + 0.10 * Double(index)
        return reveal(p, start: start, end: start + 0.12)
    }

    /// 底部状态文案随进度切换
    static func stageText(_ p: Double) -> String {
        if p < 0.22 { return "正在启动核心服务" }
        if p < 0.45 { return "正在加载截图识别引擎" }
        if p < 0.72 { return "正在连接 AI 分析链路" }
        if p < 0.93 { return "正在校准工作台界面" }
        return "工作台已就绪"
    }

    /// 时间码格式 mm:ss（用于「已播放 / 总时长」）
    static func timeCode(_ seconds: Double) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        return String(format: "%02d:%02d", total / 60, total % 60)
    }

    // MARK: 波形绘制

    /// 线性重采样波形到指定柱数
    static func resample(_ source: [Double], count: Int) -> [Double] {
        guard count > 0, !source.isEmpty else { return [] }
        if count == source.count { return source }
        if count == 1 { return [source.max() ?? 0] }
        return (0..<count).map { i in
            let pos = Double(i) * Double(source.count - 1) / Double(count - 1)
            let lo = Int(pos.rounded(.down))
            let hi = min(lo + 1, source.count - 1)
            let f = pos - Double(lo)
            return source[lo] * (1 - f) + source[hi] * f
        }
    }

    /// 判断第 index 根波形柱是否已被播放（已播放显示金色，未播放显示银色暗线）
    static func isBarPlayed(index: Int, count: Int, progress: Double) -> Bool {
        guard count > 0 else { return false }
        return Double(index) / Double(count) < progress
    }
}
