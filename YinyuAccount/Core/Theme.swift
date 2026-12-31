import SwiftUI
import UIKit

enum Theme {
    /// UI 自动化测试时关闭持续重绘/循环动画，避免 XCTest 等待界面空闲超时
    static var isUITestRun: Bool {
        ProcessInfo.processInfo.environment["YINYU_DISABLE_PARTICLES"] == "1"
    }

    static var reduceMotion: Bool {
        UIAccessibility.isReduceMotionEnabled
    }

    /// 持续性动效总开关：UI 测试与系统「减弱动态效果」下自动关闭
    static var motionEnabled: Bool {
        !isUITestRun && !reduceMotion
    }

    // MARK: 色板

    static let bg = Color(red: 0.039, green: 0.027, blue: 0.071)          // #0A0712
    static let bgDeep = Color(red: 0.024, green: 0.016, blue: 0.047)      // #06040C
    static let bgSoft = Color(red: 0.082, green: 0.059, blue: 0.137)      // #150F23
    static let card = Color(red: 0.106, green: 0.082, blue: 0.173).opacity(0.74)
    static let cardStroke = Color(red: 0.49, green: 0.36, blue: 0.78).opacity(0.28)

    static let purple = Color(red: 0.545, green: 0.361, blue: 0.965)      // #8B5CF6
    static let purpleLight = Color(red: 0.753, green: 0.518, blue: 0.988) // #C084FC
    static let purpleDim = Color(red: 0.36, green: 0.24, blue: 0.62)

    // 可爱的补充色：樱花粉 / 蜜桃 / 晴空蓝 / 薄荷 / 奶金
    static let pink = Color(red: 1.0, green: 0.56, blue: 0.78)            // #FF8FC7
    static let peach = Color(red: 1.0, green: 0.72, blue: 0.60)           // #FFB899
    static let sky = Color(red: 0.46, green: 0.82, blue: 1.0)             // #75D1FF
    static let mint = Color(red: 0.47, green: 0.94, blue: 0.82)           // #78F0D1
    static let gold = Color(red: 1.0, green: 0.85, blue: 0.52)            // #FFD985

    static let textPrimary = Color(red: 0.94, green: 0.92, blue: 0.99)
    static let textSecondary = Color(red: 0.67, green: 0.63, blue: 0.79)
    static let textTertiary = Color(red: 0.47, green: 0.44, blue: 0.59)

    static let green = Color(red: 0.34, green: 0.86, blue: 0.68)
    static let amber = Color(red: 0.98, green: 0.74, blue: 0.36)
    static let red = Color(red: 0.97, green: 0.44, blue: 0.52)
    static let blue = Color(red: 0.46, green: 0.68, blue: 1.0)

    // MARK: 渐变

    static let bgGradient = LinearGradient(
        colors: [
            Color(red: 0.024, green: 0.016, blue: 0.047),
            Color(red: 0.086, green: 0.047, blue: 0.169),
            Color(red: 0.047, green: 0.059, blue: 0.137),
            Color(red: 0.024, green: 0.016, blue: 0.047)
        ],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )

    static let purpleGradient = LinearGradient(
        colors: [Color(red: 0.62, green: 0.38, blue: 1.0), purpleLight],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )

    static let sunsetGradient = LinearGradient(
        colors: [pink, purple, sky],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )

    static let candyGradient = LinearGradient(
        colors: [peach, pink, purpleLight],
        startPoint: .leading, endPoint: .trailing
    )

    static let mintGradient = LinearGradient(
        colors: [mint, sky],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )

    static let goldGradient = LinearGradient(
        colors: [gold, peach],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )

    static let glassStroke = LinearGradient(
        colors: [Color.white.opacity(0.34), purpleLight.opacity(0.20), Color.white.opacity(0.04)],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )
}

// MARK: - 背景（极光 + 星屑 + 音符粒子）

struct AppBackground: View {
    var particles: Bool = true

    var body: some View {
        ZStack {
            Theme.bgGradient.ignoresSafeArea()
            if Theme.motionEnabled {
                AuroraField()
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            } else {
                StaticAurora()
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }
            if particles {
                ParticleField(animate: Theme.motionEnabled)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }
            LinearGradient(colors: [Color.clear, Color.black.opacity(0.28)], startPoint: .center, endPoint: .bottom)
                .ignoresSafeArea()
                .allowsHitTesting(false)
        }
    }
}

/// 静态极光：低动效/UI 测试模式下仍有丰富的色彩层次
struct StaticAurora: View {
    var body: some View {
        ZStack {
            RadialGradient(colors: [Theme.purple.opacity(0.36), .clear], center: UnitPoint(x: 0.86, y: 0.06), startRadius: 8, endRadius: 320)
            RadialGradient(colors: [Theme.pink.opacity(0.22), .clear], center: UnitPoint(x: 0.06, y: 0.26), startRadius: 8, endRadius: 290)
            RadialGradient(colors: [Theme.sky.opacity(0.18), .clear], center: UnitPoint(x: 0.82, y: 0.70), startRadius: 8, endRadius: 330)
            RadialGradient(colors: [Theme.purpleLight.opacity(0.18), .clear], center: UnitPoint(x: 0.12, y: 0.94), startRadius: 8, endRadius: 300)
            RadialGradient(colors: [Theme.gold.opacity(0.08), .clear], center: UnitPoint(x: 0.5, y: 0.45), startRadius: 8, endRadius: 240)
        }
    }
}

/// 缓慢漂移的极光光斑
struct AuroraField: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            Canvas { context, size in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let blobs: [(Color, CGFloat, CGFloat, CGFloat, Double)] = [
                    (Theme.purple, 0.86, 0.08, 250, 0.22),
                    (Theme.pink, 0.08, 0.26, 230, 0.18),
                    (Theme.sky, 0.82, 0.70, 250, 0.16),
                    (Theme.purpleLight, 0.12, 0.94, 250, 0.20),
                    (Theme.gold, 0.48, 0.48, 190, 0.12)
                ]
                context.addFilter(.blur(radius: 55))
                for (i, b) in blobs.enumerated() {
                    let phase = Double(i) * 1.7
                    let cx = size.width * b.1 + CGFloat(sin(t * b.4 + phase)) * 62
                    let cy = size.height * b.2 + CGFloat(cos(t * b.4 * 0.8 + phase * 1.3)) * 78
                    let radius = b.3
                    let rect = CGRect(x: cx - radius, y: cy - radius, width: radius * 2, height: radius * 2)
                    context.fill(
                        Path(ellipseIn: rect),
                        with: .radialGradient(
                            Gradient(colors: [b.0.opacity(0.42), b.0.opacity(0.0)]),
                            center: CGPoint(x: cx, y: cy), startRadius: 0, endRadius: radius
                        )
                    )
                }
            }
        }
    }
}

struct ParticleField: View {
    var count: Int = 34
    var animate: Bool = true

    var body: some View {
        Group {
            if animate && Theme.motionEnabled {
                TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { timeline in
                    Canvas { context, size in
                        draw(context: &context, size: size, t: timeline.date.timeIntervalSinceReferenceDate)
                    }
                }
            } else {
                Canvas { context, size in
                    draw(context: &context, size: size, t: 0)
                }
            }
        }
    }

    private func draw(context: inout GraphicsContext, size: CGSize, t: Double) {
        let palette: [Color] = [Theme.purpleLight, Theme.pink, Theme.sky, Theme.gold, Theme.mint]
        let span = size.height + 70
        for i in 0..<count {
            let seed = Double(i) * 12.9898
            let x0 = (sin(seed) * 0.5 + 0.5) * size.width
            let y0 = (cos(seed * 1.7) * 0.5 + 0.5) * size.height
            let speed = 0.15 + abs(sin(seed * 2.3)) * 0.35
            let drift = sin(t * speed + seed) * 22
            let rise = (t * (6 + speed * 14)).truncatingRemainder(dividingBy: span)
            let y = (y0 - rise + span * 2).truncatingRemainder(dividingBy: span) - 35
            let color = palette[i % palette.count]
            let alpha = 0.14 + abs(cos(t * 0.6 + seed)) * 0.34
            let kind = i % 5
            if kind == 0 {
                // 漂浮的小音符，呼应「音羽」的声音主题
                let glyph = i % 2 == 0 ? "♪" : "♫"
                let fontSize = CGFloat(10 + abs(sin(seed * 3.1)) * 6)
                var resolved = context.resolve(
                    Text(glyph).font(.system(size: fontSize, weight: .semibold, design: .rounded))
                )
                resolved.shading = .color(color.opacity(alpha + 0.08))
                context.draw(resolved, at: CGPoint(x: x0 + drift, y: y), anchor: .center)
            } else if kind == 1 {
                // 四角星芒
                let r = 2.2 + abs(sin(seed * 2.1)) * 2.8
                let c = CGPoint(x: x0 + drift, y: y)
                var path = Path()
                path.move(to: CGPoint(x: c.x, y: c.y - r))
                path.addQuadCurve(to: CGPoint(x: c.x + r, y: c.y), control: CGPoint(x: c.x + r * 0.2, y: c.y - r * 0.2))
                path.addQuadCurve(to: CGPoint(x: c.x, y: c.y + r), control: CGPoint(x: c.x + r * 0.2, y: c.y + r * 0.2))
                path.addQuadCurve(to: CGPoint(x: c.x - r, y: c.y), control: CGPoint(x: c.x - r * 0.2, y: c.y + r * 0.2))
                path.addQuadCurve(to: CGPoint(x: c.x, y: c.y - r), control: CGPoint(x: c.x - r * 0.2, y: c.y - r * 0.2))
                context.fill(path, with: .color(color.opacity(min(1, alpha + 0.1))))
            } else {
                let radius = 1.2 + abs(sin(seed * 3.1)) * 2.0
                let rect = CGRect(x: x0 + drift, y: y, width: radius * 2, height: radius * 2)
                context.fill(Path(ellipseIn: rect), with: .color(color.opacity(alpha)))
            }
        }
    }
}

// MARK: - 液态玻璃卡片

struct GlassCard<Content: View>: View {
    var padding: CGFloat = 16
    var glow: Color = Theme.purple
    var cornerRadius: CGFloat = 20
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(.ultraThinMaterial)
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(Theme.card)
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Color.white.opacity(0.10), Color.clear, Theme.purple.opacity(0.08)],
                                startPoint: .topLeading, endPoint: .bottomTrailing
                            )
                        )
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Theme.glassStroke, lineWidth: 1)
            )
            .overlay(alignment: .topLeading) {
                Capsule()
                    .fill(Color.white.opacity(0.32))
                    .frame(width: 46, height: 1.6)
                    .blur(radius: 0.5)
                    .padding(.leading, 24)
                    .padding(.top, 1)
                    .allowsHitTesting(false)
            }
            .shadow(color: glow.opacity(0.16), radius: 18, x: 0, y: 10)
            .shadow(color: Color.black.opacity(0.28), radius: 10, x: 0, y: 4)
    }
}

struct IconBadge: View {
    let systemName: String
    var gradient: LinearGradient = Theme.purpleGradient
    var size: CGFloat = 34

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: size * 0.44, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(
                RoundedRectangle(cornerRadius: size * 0.32, style: .continuous)
                    .fill(gradient)
            )
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.32, style: .continuous)
                    .stroke(Color.white.opacity(0.28), lineWidth: 1)
            )
            .shadow(color: Theme.purple.opacity(0.35), radius: 8, x: 0, y: 4)
    }
}

struct GlowOrb: View {
    var color: Color = Theme.purple
    var size: CGFloat = 140
    var opacity: Double = 0.34

    var body: some View {
        Circle()
            .fill(color.opacity(opacity))
            .frame(width: size, height: size)
            .blur(radius: size * 0.36)
    }
}

// MARK: - 按压缩放反馈

struct PressableCardStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.975 : 1)
            .opacity(configuration.isPressed ? 0.92 : 1)
            .animation(Theme.motionEnabled ? .spring(response: 0.25, dampingFraction: 0.72) : nil, value: configuration.isPressed)
    }
}

// MARK: - 按钮

struct PrimaryButtonStyle: ButtonStyle {
    var disabled: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        PrimaryButtonBody(configuration: configuration, disabled: disabled)
    }
}

private struct PrimaryButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let disabled: Bool
    @State private var sweep = false

    var body: some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold, design: .rounded))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(disabled ? AnyShapeStyle(Theme.purpleDim.opacity(0.5)) : AnyShapeStyle(Theme.purpleGradient))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(
                        LinearGradient(colors: [Color.white.opacity(0.42), Color.white.opacity(0.05)], startPoint: .top, endPoint: .bottom),
                        lineWidth: 1
                    )
            )
            .overlay(
                GeometryReader { geo in
                    if Theme.motionEnabled && !disabled {
                        LinearGradient(colors: [Color.clear, Color.white.opacity(0.32), Color.clear], startPoint: .top, endPoint: .bottom)
                            .frame(width: 46, height: geo.size.height * 2.4)
                            .rotationEffect(.degrees(22))
                            .offset(x: sweep ? geo.size.width + 60 : -80, y: -geo.size.height * 0.7)
                            .blendMode(.plusLighter)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .allowsHitTesting(false)
            )
            .shadow(color: Theme.purple.opacity(disabled ? 0 : 0.5), radius: 16, x: 0, y: 8)
            .shadow(color: Theme.pink.opacity(disabled ? 0 : 0.18), radius: 8, x: 0, y: 2)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
            .onAppear {
                guard Theme.motionEnabled, !disabled else { return }
                withAnimation(.linear(duration: 2.8).repeatForever(autoreverses: false).delay(0.6)) {
                    sweep = true
                }
            }
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold, design: .rounded))
            .foregroundStyle(Theme.textPrimary)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Theme.purple.opacity(configuration.isPressed ? 0.4 : 0.24), Theme.pink.opacity(configuration.isPressed ? 0.22 : 0.12)],
                            startPoint: .topLeading, endPoint: .bottomTrailing
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(Theme.glassStroke, lineWidth: 1)
            )
            .shadow(color: Theme.purple.opacity(0.18), radius: 8, x: 0, y: 4)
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
            HStack(spacing: 8) {
                Capsule()
                    .fill(Theme.sunsetGradient)
                    .frame(width: 4, height: 18)
                    .shadow(color: Theme.pink.opacity(0.5), radius: 4)
                Text(title)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
            }
            if let subtitle = subtitle {
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.leading, 12)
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
                Capsule()
                    .fill(selected ? AnyShapeStyle(Theme.purpleGradient) : AnyShapeStyle(Theme.purple.opacity(0.15)))
            )
            .overlay(Capsule().strokeBorder(selected ? AnyShapeStyle(Theme.glassStroke) : AnyShapeStyle(Theme.cardStroke), lineWidth: 1))
    }
}

struct StatTile: View {
    let title: String
    let value: String
    var hint: String? = nil
    var icon: String? = nil
    var accent: Color = Theme.purpleLight

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                if let icon = icon {
                    Image(systemName: icon)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 22, height: 22)
                        .background(accent.opacity(0.35), in: Circle())
                        .overlay(Circle().stroke(accent.opacity(0.55), lineWidth: 1))
                }
                Text(title)
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                Spacer(minLength: 0)
            }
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
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.card)
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(LinearGradient(colors: [accent.opacity(0.16), Color.clear], startPoint: .topLeading, endPoint: .bottomTrailing))
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(LinearGradient(colors: [Color.white.opacity(0.07), Color.clear], startPoint: .top, endPoint: .center))
            }
        )
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.glassStroke, lineWidth: 1))
        .shadow(color: accent.opacity(0.14), radius: 10, x: 0, y: 5)
    }
}

struct EmptyStateView: View {
    let icon: String
    let title: String
    let message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                if Theme.motionEnabled {
                    PulseRings(color: Theme.purpleLight)
                        .frame(width: 74, height: 74)
                }
                Circle()
                    .fill(Theme.purpleGradient)
                    .frame(width: 66, height: 66)
                    .overlay(Circle().stroke(Color.white.opacity(0.35), lineWidth: 1))
                    .shadow(color: Theme.purple.opacity(0.55), radius: 16, x: 0, y: 6)
                Image(systemName: icon)
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(.white)
            }
            Text(title)
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if let actionTitle = actionTitle, let action = action {
                Button(action: action) {
                    Text(actionTitle)
                }
                .buttonStyle(SecondaryButtonStyle())
                .padding(.top, 2)
            }
        }
        .padding(28)
        .frame(maxWidth: .infinity)
    }
}

struct LoadBanner: View {
    let text: String

    var body: some View {
        HStack(spacing: 10) {
            EqualizerBars(color: Theme.purpleLight, barCount: 4, maxHeight: 18)
            Text(text).font(.subheadline).foregroundStyle(Theme.textSecondary)
            Spacer(minLength: 0)
            ProgressView().tint(Theme.purpleLight)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.glassStroke, lineWidth: 1))
    }
}

// MARK: - 动效组件

/// 可随动画插值的数字文本
struct AnimatedNumber: View, Animatable {
    var value: Double
    var prefix: String = ""
    var suffix: String = ""
    var decimals: Int = 0
    var size: CGFloat = 22
    var weight: Font.Weight = .bold
    var color: Color = Theme.textPrimary
    var compact: Bool = false

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        Text(text)
            .font(.system(size: size, weight: weight, design: .rounded))
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.55)
            .monospacedDigit()
    }

    private var text: String {
        var v = value
        var extra = ""
        if compact && abs(v) >= 100_000_000 {
            v /= 100_000_000
            extra = "亿"
        } else if compact && abs(v) >= 10_000 {
            v /= 10_000
            extra = "万"
        }
        var digits = decimals
        if compact && decimals == 0 {
            // 小数值自动保留有效精度，避免 18,500 被显示成「2万」
            let scaled = abs(v)
            if scaled < 10 { digits = 2 } else if scaled < 100 { digits = 1 }
        }
        var number = String(format: "%.\(digits)f", v)
        if compact && decimals == 0 && number.contains(".") {
            while number.hasSuffix("0") { number.removeLast() }
            if number.hasSuffix(".") { number.removeLast() }
        }
        return prefix + number + extra + suffix
    }
}

/// 首次出现时从 0 滚动到目标值的数字
struct RollingNumber: View {
    let value: Double
    var prefix: String = ""
    var suffix: String = ""
    var decimals: Int = 0
    var size: CGFloat = 24
    var weight: Font.Weight = .bold
    var color: Color = Theme.textPrimary
    var compact: Bool = false
    @State private var shown: Double = 0

    var body: some View {
        AnimatedNumber(value: shown, prefix: prefix, suffix: suffix, decimals: decimals,
                       size: size, weight: weight, color: color, compact: compact)
            .onAppear {
                if Theme.motionEnabled {
                    withAnimation(.easeOut(duration: 0.9)) { shown = value }
                } else {
                    shown = value
                }
            }
            .onChange(of: value) { newValue in
                if Theme.motionEnabled {
                    withAnimation(.easeOut(duration: 0.6)) { shown = newValue }
                } else {
                    shown = newValue
                }
            }
    }
}

/// 带动画的进度条
struct AnimatedProgressBar: View {
    let value: Double          // 0~1
    var height: CGFloat = 8
    var gradient: LinearGradient = Theme.purpleGradient
    var track: Color = Theme.purple.opacity(0.15)
    @State private var shown: Double = 0

    var body: some View {
        GeometryReader { geo in
            let clamped = CGFloat(min(max(shown, 0), 1))
            ZStack(alignment: .leading) {
                Capsule().fill(track)
                Capsule()
                    .fill(gradient)
                    .frame(width: geo.size.width * clamped)
                    .overlay(alignment: .top) {
                        Capsule()
                            .fill(Color.white.opacity(0.35))
                            .frame(height: max(1, height * 0.28))
                            .padding(.horizontal, height * 0.6)
                            .padding(.top, height * 0.16)
                    }
                    .shadow(color: Theme.purple.opacity(0.45), radius: 6, x: 0, y: 2)
                    .opacity(clamped > 0 ? 1 : 0)
            }
        }
        .frame(height: height)
        .animation(Theme.motionEnabled ? .spring(response: 0.8, dampingFraction: 0.82) : nil, value: shown)
        .onAppear {
            shown = value
        }
        .onChange(of: value) { v in shown = v }
    }
}

/// 呼吸脉冲点
struct PulseDot: View {
    var color: Color = Theme.green
    var size: CGFloat = 8
    @State private var animate = false

    var body: some View {
        ZStack {
            Circle()
                .fill(color.opacity(0.35))
                .frame(width: size, height: size)
                .scaleEffect(animate ? 2.1 : 1)
                .opacity(animate ? 0 : 0.8)
                .animation(Theme.motionEnabled ? .easeOut(duration: 1.8).repeatForever(autoreverses: false) : nil, value: animate)
            Circle()
                .fill(color)
                .frame(width: size, height: size)
                .shadow(color: color.opacity(0.8), radius: 4)
        }
        .frame(width: size * 2.2, height: size * 2.2)
        .onAppear {
            if Theme.motionEnabled { animate = true }
        }
    }
}

/// 呼吸光环（空状态 / Logo 装饰）
struct PulseRings: View {
    var color: Color = Theme.purpleLight
    @State private var animate = false

    var body: some View {
        ZStack {
            ForEach(0..<2, id: \.self) { i in
                Circle()
                    .stroke(color.opacity(0.55), lineWidth: 1.2)
                    .scaleEffect(animate ? 1.55 : 0.78)
                    .opacity(animate ? 0 : 0.75)
                    .animation(
                        Theme.motionEnabled ? .easeOut(duration: 2.4).repeatForever(autoreverses: false).delay(Double(i) * 1.2) : nil,
                        value: animate
                    )
            }
        }
        .onAppear {
            if Theme.motionEnabled { animate = true }
        }
    }
}

/// 品牌声音均衡器（「音羽」的声音主题）
struct EqualizerBars: View {
    var color: Color = .white
    var barCount: Int = 5
    var maxHeight: CGFloat = 26
    @State private var animate = false

    var body: some View {
        HStack(alignment: .center, spacing: max(3, maxHeight * 0.14)) {
            ForEach(0..<barCount, id: \.self) { i in
                let base = 0.32 + CGFloat((i * 37) % 52) / 100.0
                let up = min(1.0, base + 0.48)
                Capsule()
                    .fill(LinearGradient(colors: [color, color.opacity(0.62)], startPoint: .top, endPoint: .bottom))
                    .frame(width: max(3, maxHeight * 0.13), height: maxHeight * CGFloat(animate ? up : base))
                    .animation(
                        Theme.motionEnabled ? .easeInOut(duration: 0.52 + Double(i % 3) * 0.16).repeatForever(autoreverses: true).delay(Double(i) * 0.07) : nil,
                        value: animate
                    )
            }
        }
        .frame(height: maxHeight)
        .onAppear {
            if Theme.motionEnabled { animate = true }
        }
    }
}

/// 流光扫过效果（加载中 / 主推卡片）
struct ShimmerModifier: ViewModifier {
    @State private var phase: CGFloat = -1

    func body(content: Content) -> some View {
        content.overlay(
            GeometryReader { geo in
                if Theme.motionEnabled {
                    LinearGradient(colors: [Color.clear, Color.white.opacity(0.18), Color.clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: geo.size.width * 0.55)
                        .offset(x: phase * geo.size.width * 1.6)
                }
            }
            .allowsHitTesting(false)
        )
        .onAppear {
            guard Theme.motionEnabled else { return }
            withAnimation(.linear(duration: 1.9).repeatForever(autoreverses: false)) { phase = 1 }
        }
    }
}

/// 液态玻璃分段控件
struct GlassSegmentedPicker: View {
    let options: [String]
    @Binding var selection: Int
    var accent: LinearGradient = Theme.purpleGradient
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options.indices, id: \.self) { idx in
                Button {
                    withAnimation(Theme.motionEnabled ? .spring(response: 0.35, dampingFraction: 0.82) : nil) {
                        selection = idx
                    }
                } label: {
                    Text(options[idx])
                        .font(.system(size: 13, weight: selection == idx ? .semibold : .regular, design: .rounded))
                        .foregroundStyle(selection == idx ? .white : Theme.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(
                            ZStack {
                                if selection == idx {
                                    Capsule()
                                        .fill(accent)
                                        .shadow(color: Theme.purple.opacity(0.45), radius: 8, x: 0, y: 3)
                                        .matchedGeometryEffect(id: "glassSeg", in: ns)
                                }
                            }
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(Capsule().fill(Theme.bgDeep.opacity(0.55)))
        .overlay(Capsule().strokeBorder(Theme.glassStroke, lineWidth: 1))
    }
}

// MARK: - 入场动效

struct AppearModifier: ViewModifier {
    var delay: Double = 0
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : 16)
            .onAppear {
                if Theme.motionEnabled {
                    withAnimation(.spring(response: 0.55, dampingFraction: 0.86).delay(delay)) { shown = true }
                } else {
                    shown = true
                }
            }
    }
}

extension View {
    func appear(delay: Double = 0) -> some View {
        modifier(AppearModifier(delay: delay))
    }

    func shimmer() -> some View {
        modifier(ShimmerModifier())
    }
}

// MARK: - 评分环（带绘制动画）

struct ScoreRing: View {
    let score: Double          // 0~100
    var size: CGFloat = 150
    var title: String = "综合评分"
    var accent: Color? = nil
    @State private var animated: Double = 0
    @State private var spin: Double = 0

    private var color: Color {
        if let accent = accent { return accent }
        if score >= 80 { return Theme.green }
        if score >= 60 { return Theme.purpleLight }
        return Theme.amber
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(Theme.purple.opacity(0.14), lineWidth: 13)
            Circle()
                .stroke(
                    LinearGradient(colors: [Theme.pink.opacity(0.35), Theme.sky.opacity(0.25), Theme.purple.opacity(0.12)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 1
                )
                .padding(-9)
            Circle()
                .trim(from: 0, to: max(0.001, animated / 100))
                .stroke(
                    AngularGradient(
                        colors: [Theme.pink, Theme.purple, color, Theme.sky, Theme.pink],
                        center: .center, angle: .degrees(spin)
                    ),
                    style: StrokeStyle(lineWidth: 13, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .shadow(color: color.opacity(0.5), radius: 9)
            GeometryReader { geo in
                let w = min(geo.size.width, geo.size.height)
                let r = w / 2
                let angle = Angle.degrees(animated / 100 * 360 - 90)
                Circle()
                    .fill(color)
                    .frame(width: 9, height: 9)
                    .overlay(Circle().stroke(Color.white.opacity(0.85), lineWidth: 1.5))
                    .shadow(color: color, radius: 6)
                    .position(x: w / 2 + cos(angle.radians) * r, y: w / 2 + sin(angle.radians) * r)
                    .opacity(animated > 0.5 ? 1 : 0)
            }
            VStack(spacing: 2) {
                AnimatedNumber(value: animated, decimals: 0, size: size * 0.26, weight: .bold, color: Theme.textPrimary)
                Text(title)
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .frame(width: size, height: size)
        .onAppear {
            if Theme.motionEnabled {
                withAnimation(.easeOut(duration: 1.0)) { animated = score }
                withAnimation(.linear(duration: 10).repeatForever(autoreverses: false)) { spin = 360 }
            } else {
                animated = score
            }
        }
        .onChange(of: score) { newValue in
            if Theme.motionEnabled {
                withAnimation(.easeOut(duration: 0.9)) { animated = newValue }
            } else {
                animated = newValue
            }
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
            .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Theme.bgDeep.opacity(0.6)))
            .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(Theme.glassStroke, lineWidth: 1))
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
