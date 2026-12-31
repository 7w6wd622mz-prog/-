import SwiftUI
import UIKit

enum Theme {
    /// UI 自动化测试时关闭持续重绘的粒子背景，避免 XCTest 等待界面空闲超时
    static var isUITestRun: Bool {
        ProcessInfo.processInfo.environment["YINYU_DISABLE_PARTICLES"] == "1"
    }

    static let bg = Color(red: 0.039, green: 0.027, blue: 0.071)          // #0A0712
    static let bgSoft = Color(red: 0.078, green: 0.059, blue: 0.125)      // #14101F
    static let card = Color(red: 0.106, green: 0.082, blue: 0.165).opacity(0.78)
    static let cardStroke = Color(red: 0.49, green: 0.36, blue: 0.78).opacity(0.28)
    static let purple = Color(red: 0.545, green: 0.361, blue: 0.965)      // #8B5CF6
    static let purpleLight = Color(red: 0.753, green: 0.518, blue: 0.988) // #C084FC
    static let purpleDim = Color(red: 0.36, green: 0.24, blue: 0.62)
    static let textPrimary = Color(red: 0.93, green: 0.91, blue: 0.98)
    static let textSecondary = Color(red: 0.64, green: 0.6, blue: 0.75)
    static let textTertiary = Color(red: 0.45, green: 0.42, blue: 0.56)
    static let green = Color(red: 0.30, green: 0.78, blue: 0.62)
    static let amber = Color(red: 0.96, green: 0.72, blue: 0.34)
    static let red = Color(red: 0.95, green: 0.42, blue: 0.48)
    static let blue = Color(red: 0.42, green: 0.64, blue: 0.98)

    static let bgGradient = LinearGradient(
        colors: [
            Color(red: 0.039, green: 0.027, blue: 0.071),
            Color(red: 0.075, green: 0.043, blue: 0.137),
            Color(red: 0.039, green: 0.027, blue: 0.071)
        ],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )

    static let purpleGradient = LinearGradient(
        colors: [purple, purpleLight],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )
}

// MARK: - 背景

struct AppBackground: View {
    var particles: Bool = true

    var body: some View {
        ZStack {
            Theme.bgGradient.ignoresSafeArea()
            RadialGradient(
                colors: [Theme.purple.opacity(0.22), .clear],
                center: .topTrailing, startRadius: 10, endRadius: 380
            )
            .ignoresSafeArea()
            RadialGradient(
                colors: [Color(red: 0.42, green: 0.18, blue: 0.72).opacity(0.16), .clear],
                center: .bottomLeading, startRadius: 20, endRadius: 360
            )
            .ignoresSafeArea()
            if particles && !Theme.isUITestRun {
                ParticleField()
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }
        }
    }
}

struct ParticleField: View {
    var count: Int = 26

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { timeline in
            Canvas { context, size in
                let t = timeline.date.timeIntervalSinceReferenceDate
                for i in 0..<count {
                    let seed = Double(i) * 12.9898
                    let x0 = (sin(seed) * 0.5 + 0.5) * size.width
                    let y0 = (cos(seed * 1.7) * 0.5 + 0.5) * size.height
                    let speed = 0.15 + abs(sin(seed * 2.3)) * 0.35
                    let drift = sin(t * speed + seed) * 18
                    let rise = (t * (6 + speed * 14)).truncatingRemainder(dividingBy: size.height + 40)
                    let y = (y0 - rise + size.height + 40).truncatingRemainder(dividingBy: size.height + 40)
                    let radius = 1.2 + abs(sin(seed * 3.1)) * 2.4
                    let alpha = 0.12 + abs(cos(t * 0.6 + seed)) * 0.28
                    let rect = CGRect(x: x0 + drift, y: y, width: radius * 2, height: radius * 2)
                    context.fill(
                        Path(ellipseIn: rect),
                        with: .color(Theme.purpleLight.opacity(alpha))
                    )
                }
            }
        }
    }
}

// MARK: - 卡片与按钮

struct GlassCard<Content: View>: View {
    var padding: CGFloat = 16
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(.ultraThinMaterial.opacity(0.85))
                    .background(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .fill(Theme.card)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(Theme.cardStroke, lineWidth: 1)
            )
            .shadow(color: Theme.purple.opacity(0.12), radius: 16, x: 0, y: 8)
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    var disabled: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(disabled ? AnyShapeStyle(Theme.purpleDim.opacity(0.5)) : AnyShapeStyle(Theme.purpleGradient))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Color.white.opacity(0.18), lineWidth: 1)
            )
            .shadow(color: Theme.purple.opacity(disabled ? 0 : 0.45), radius: 14, x: 0, y: 6)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(Theme.textPrimary)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Theme.purple.opacity(configuration.isPressed ? 0.35 : 0.18))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Theme.cardStroke, lineWidth: 1)
            )
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

// MARK: - 通用小组件

struct SectionTitle: View {
    let title: String
    var subtitle: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
            if let subtitle = subtitle {
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct TagChip: View {
    let text: String
    var selected: Bool = false
    var body: some View {
        Text(text)
            .font(.caption.weight(selected ? .semibold : .regular))
            .foregroundStyle(selected ? .white : Theme.textSecondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                Capsule().fill(selected ? Theme.purple : Theme.purple.opacity(0.14))
            )
            .overlay(Capsule().stroke(Theme.cardStroke, lineWidth: 1))
    }
}

struct StatTile: View {
    let title: String
    let value: String
    var hint: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
            Text(value)
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            if let hint = hint {
                Text(hint)
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.textTertiary)
                    .lineLimit(1)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Theme.card)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Theme.cardStroke, lineWidth: 1)
        )
    }
}

struct EmptyStateView: View {
    let icon: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 38))
                .foregroundStyle(Theme.purpleLight.opacity(0.85))
            Text(title)
                .font(.headline)
                .foregroundStyle(Theme.textPrimary)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(32)
        .frame(maxWidth: .infinity)
    }
}

struct LoadBanner: View {
    let text: String
    var body: some View {
        HStack(spacing: 10) {
            ProgressView().tint(Theme.purpleLight)
            Text(text).font(.subheadline).foregroundStyle(Theme.textSecondary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.cardStroke, lineWidth: 1))
    }
}

/// 评分环（带绘制动画）
struct ScoreRing: View {
    let score: Double          // 0~100
    var size: CGFloat = 150
    var title: String = "综合评分"
    @State private var animated: Double = 0

    private var color: Color {
        if score >= 80 { return Theme.green }
        if score >= 60 { return Theme.purpleLight }
        return Theme.amber
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(Theme.purple.opacity(0.16), lineWidth: 12)
            Circle()
                .trim(from: 0, to: animated / 100)
                .stroke(
                    AngularGradient(colors: [Theme.purple, color, Theme.purpleLight], center: .center),
                    style: StrokeStyle(lineWidth: 12, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .shadow(color: Theme.purple.opacity(0.5), radius: 8)
            VStack(spacing: 2) {
                Text(String(format: "%.0f", animated))
                    .font(.system(size: size * 0.26, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                Text(title)
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .frame(width: size, height: size)
        .onAppear {
            withAnimation(.easeOut(duration: 1.0)) { animated = score }
        }
        .onChange(of: score) { newValue in
            withAnimation(.easeOut(duration: 0.9)) { animated = newValue }
        }
    }
}

struct LabeledField: View {
    let label: String
    @Binding var text: String
    var placeholder: String = ""
    var keyboard: UIKeyboardType = .default
    var secure: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.caption).foregroundStyle(Theme.textSecondary)
            Group {
                if secure {
                    SecureField(placeholder, text: $text)
                } else {
                    TextField(placeholder, text: $text)
                }
            }
            .keyboardType(keyboard)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .foregroundStyle(Theme.textPrimary)
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(RoundedRectangle(cornerRadius: 12).fill(Theme.bgSoft.opacity(0.9)))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.cardStroke, lineWidth: 1))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension View {
    func screenBackground() -> some View {
        self.background(AppBackground().ignoresSafeArea())
    }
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
