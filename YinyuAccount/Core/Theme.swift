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

    // MARK: 色板（曜石黑 · 香槟金：黑与银白为主，金色只做点睛）

    static let bg = Color(red: 0.020, green: 0.020, blue: 0.022)          // #050506
    static let bgDeep = Color(red: 0.006, green: 0.006, blue: 0.007)      // #020202
    static let bgSoft = Color(red: 0.070, green: 0.070, blue: 0.074)      // #121213

    // 香槟金（低饱和，只用于关键强调 / 细边 / 选中态）
    static let gold = Color(red: 0.82, green: 0.69, blue: 0.44)           // #D1B070
    static let goldLight = Color(red: 0.94, green: 0.86, blue: 0.68)      // #F0DBAD
    static let goldDeep = Color(red: 0.58, green: 0.45, blue: 0.25)       // #947340

    // 冷银白（第二辅助色：大面积层次、次级强调、图表主色）
    static let silver = Color(red: 0.82, green: 0.84, blue: 0.87)         // #D1D6DE
    static let silverDim = Color(red: 0.55, green: 0.57, blue: 0.60)      // #8C9199

    // 卡片：中性炭黑 + 细白边
    static let card = Color(red: 0.078, green: 0.078, blue: 0.082).opacity(0.90)
    static let cardStroke = Color.white.opacity(0.08)

    // 兼容旧调用名：主强调色统一指向香槟金（页面不再出现紫色）
    static let purple = gold
    static let purpleLight = goldLight
    static let purpleDim = goldDeep

    // 旧辅助色名保留，但色值改为银白 / 暖灰，避免大面积金色
    static let pink = silver                                              // 银白 #D1D6DE
    static let peach = Color(red: 0.62, green: 0.61, blue: 0.59)          // 暖灰
    static let sky = Color(red: 0.72, green: 0.75, blue: 0.80)            // 银灰
    static let mint = Color(red: 0.47, green: 0.86, blue: 0.70)           // 状态绿

    static let textPrimary = Color(red: 0.95, green: 0.95, blue: 0.94)    // 暖白
    static let textSecondary = Color(red: 0.70, green: 0.70, blue: 0.71)
    static let textTertiary = Color(red: 0.46, green: 0.46, blue: 0.47)

    static let green = Color(red: 0.34, green: 0.86, blue: 0.68)
    static let amber = Color(red: 0.97, green: 0.73, blue: 0.38)
    static let red = Color(red: 0.96, green: 0.44, blue: 0.50)
    static let blue = Color(red: 0.66, green: 0.74, blue: 0.86)

    // MARK: 渐变

    static let bgGradient = LinearGradient(
        colors: [
            Color(red: 0.016, green: 0.016, blue: 0.018),
            Color(red: 0.036, green: 0.035, blue: 0.034),
            Color(red: 0.024, green: 0.024, blue: 0.026),
            Color(red: 0.006, green: 0.006, blue: 0.007)
        ],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )

    /// 高光金：仅用于进度条、评分环、极少数强调高光
    static let goldGradient = LinearGradient(
        colors: [Color(red: 0.90, green: 0.79, blue: 0.56), Color(red: 0.62, green: 0.49, blue: 0.27)],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )

    /// 暗金渐变：选中态 / 大面积填充（金色收在暗部，只留识别度）
    static let purpleGradient = LinearGradient(
        colors: [Color(red: 0.27, green: 0.225, blue: 0.15), Color(red: 0.105, green: 0.095, blue: 0.078)],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )

    static let sunsetGradient = LinearGradient(
        colors: [Color(red: 0.90, green: 0.79, blue: 0.57), Color(red: 0.68, green: 0.54, blue: 0.31)],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )

    static let candyGradient = LinearGradient(
        colors: [Color(red: 0.86, green: 0.87, blue: 0.88), Color(red: 0.68, green: 0.56, blue: 0.34)],
        startPoint: .leading, endPoint: .trailing
    )

    static let mintGradient = LinearGradient(
        colors: [mint, Color(red: 0.72, green: 0.82, blue: 0.77)],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )

    static let glassStroke = LinearGradient(
        colors: [Color.white.opacity(0.20), Color.white.opacity(0.07), gold.opacity(0.10)],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )
}

// MARK: - 背景（黑曜石底色 + 冷银微光 + 少量星屑）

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
            LinearGradient(colors: [Color.clear, Color.black.opacity(0.30)], startPoint: .center, endPoint: .bottom)
                .ignoresSafeArea()
                .allowsHitTesting(false)
        }
    }
}

/// 静态微光：以冷银白为主，只保留极淡的暖金点缀
struct StaticAurora: View {
    var body: some View {
        ZStack {
            RadialGradient(colors: [Color.white.opacity(0.060), .clear], center: UnitPoint(x: 0.82, y: 0.05), startRadius: 10, endRadius: 360)
            RadialGradient(colors: [Theme.silver.opacity(0.050), .clear], center: UnitPoint(x: 0.08, y: 0.30), startRadius: 10, endRadius: 320)
            RadialGradient(colors: [Theme.gold.opacity(0.050), .clear], center: UnitPoint(x: 0.88, y: 0.74), startRadius: 10, endRadius: 280)
            RadialGradient(colors: [Color.white.opacity(0.026), .clear], center: UnitPoint(x: 0.18, y: 0.94), startRadius: 10, endRadius: 320)
        }
    }
}

/// 缓慢漂移的极光：冷银白雾 + 一缕暗金。
/// 用径向渐变 + 位移动画替代 Canvas 逐帧重绘与 blur 滤镜，由渲染服务器按屏幕原生刷新率（ProMotion 120Hz）合成。
struct AuroraField: View {
    @State private var drift = false

    var body: some View {
        GeometryReader { geo in
            ZStack {
                blob(Color.white.opacity(0.11), size: 300)
                    .position(x: geo.size.width * 0.82, y: geo.size.height * 0.07)
                    .offset(x: drift ? 18 : -18, y: drift ? -14 : 16)
                blob(Theme.silver.opacity(0.08), size: 280)
                    .position(x: geo.size.width * 0.10, y: geo.size.height * 0.28)
                    .offset(x: drift ? -16 : 14, y: drift ? 16 : -12)
                blob(Theme.gold.opacity(0.085), size: 280)
                    .position(x: geo.size.width * 0.87, y: geo.size.height * 0.72)
                    .offset(x: drift ? -18 : 16, y: drift ? -18 : 14)
                blob(Theme.silver.opacity(0.07), size: 300)
                    .position(x: geo.size.width * 0.14, y: geo.size.height * 0.93)
                    .offset(x: drift ? 16 : -14, y: drift ? -14 : 14)
                blob(Theme.goldDeep.opacity(0.07), size: 230)
                    .position(x: geo.size.width * 0.50, y: geo.size.height * 0.48)
                    .offset(x: drift ? 12 : -12, y: drift ? -10 : 10)
            }
            .animation(
                Theme.motionEnabled ? .easeInOut(duration: 16).repeatForever(autoreverses: true) : nil,
                value: drift
            )
            .onAppear {
                if Theme.motionEnabled { drift = true }
            }
        }
        .ignoresSafeArea()
    }

    private func blob(_ color: Color, size: CGFloat) -> some View {
        RadialGradient(colors: [color, color.opacity(0)], center: .center, startRadius: 0, endRadius: size * 0.5)
            .frame(width: size, height: size)
            .drawingGroup()
    }
}

/// 星屑：以银白微尘为主、偶尔一颗淡金四角星（无音符）
struct ParticleField: View {
    var count: Int = 14
    var animate: Bool = true

    var body: some View {
        Group {
            if animate && Theme.motionEnabled {
                TimelineView(.animation(minimumInterval: 1.0 / 120.0)) { timeline in
                    Canvas(rendersAsynchronously: true) { context, size in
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
        let span = size.height + 70
        for i in 0..<count {
            let seed = Double(i) * 12.9898
            let x0 = (sin(seed) * 0.5 + 0.5) * size.width
            let y0 = (cos(seed * 1.7) * 0.5 + 0.5) * size.height
            let speed = 0.15 + abs(sin(seed * 2.3)) * 0.35
            let drift = sin(t * speed * 0.7 + seed) * 16
            let rise = (t * (3 + speed * 7)).truncatingRemainder(dividingBy: span)
            let y = (y0 - rise + span * 2).truncatingRemainder(dividingBy: span) - 35
            // 每 5 颗里只留 1 颗淡金，其余为银白 / 冷灰
            let isGold = i % 5 == 4
            let color = isGold ? Theme.gold : (i % 2 == 0 ? Color.white : Theme.sky)
            let alpha: Double = (isGold ? 0.14 : 0.08) + abs(cos(t * 0.5 + seed)) * (isGold ? 0.14 : 0.11)
            if i % 3 == 0 {
                // 四角星芒（更小、更克制）
                let r = 1.6 + abs(sin(seed * 2.1)) * 1.6
                let c = CGPoint(x: x0 + drift, y: y)
                var path = Path()
                path.move(to: CGPoint(x: c.x, y: c.y - r))
                path.addQuadCurve(to: CGPoint(x: c.x + r, y: c.y), control: CGPoint(x: c.x + r * 0.2, y: c.y - r * 0.2))
                path.addQuadCurve(to: CGPoint(x: c.x, y: c.y + r), control: CGPoint(x: c.x + r * 0.2, y: c.y + r * 0.2))
                path.addQuadCurve(to: CGPoint(x: c.x - r, y: c.y), control: CGPoint(x: c.x - r * 0.2, y: c.y + r * 0.2))
                path.addQuadCurve(to: CGPoint(x: c.x, y: c.y - r), control: CGPoint(x: c.x - r * 0.2, y: c.y - r * 0.2))
                context.fill(path, with: .color(color.opacity(min(1, alpha + 0.04))))
            } else {
                let radius = 0.7 + abs(sin(seed * 3.1)) * 1.0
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
                        .fill(Theme.card)
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Color.white.opacity(0.06), Color.clear, Color.black.opacity(0.12)],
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
                    .fill(Color.white.opacity(0.22))
                    .frame(width: 40, height: 1.2)
                    .padding(.leading, 24)
                    .padding(.top, 1)
                    .allowsHitTesting(false)
            }
            .shadow(color: Color.black.opacity(0.42), radius: 10, x: 0, y: 5)
    }
}

struct IconBadge: View {
    let systemName: String
    /// 兼容旧调用方传入的强调渐变；v1.4 统一为黑金徽章（深色玻璃底 + 金线 + 金图标），避免整块亮金
    var gradient: LinearGradient = Theme.purpleGradient
    var size: CGFloat = 34

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: size * 0.44, weight: .semibold))
            .foregroundStyle(Theme.goldLight)
            .frame(width: size, height: size)
            .background(
                RoundedRectangle(cornerRadius: size * 0.32, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 0.135, green: 0.125, blue: 0.105), Color(red: 0.068, green: 0.068, blue: 0.072)],
                            startPoint: .topLeading, endPoint: .bottomTrailing
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.32, style: .continuous)
                    .strokeBorder(Theme.gold.opacity(0.38), lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.32), radius: 4, x: 0, y: 2)
    }
}

struct GlowOrb: View {
    var color: Color = Theme.purple
    var size: CGFloat = 140
    var opacity: Double = 0.34

    var body: some View {
        Circle()
            .fill(
                RadialGradient(
                    colors: [color.opacity(opacity), color.opacity(opacity * 0.45), color.opacity(0)],
                    center: .center,
                    startRadius: 0,
                    endRadius: size * 0.5
                )
            )
            .frame(width: size, height: size)
            .allowsHitTesting(false)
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
            .foregroundStyle(disabled ? Theme.textTertiary : Theme.goldLight)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: disabled
                                    ? [Color(white: 0.11), Color(white: 0.075)]
                                    : [Color(red: 0.17, green: 0.145, blue: 0.10), Color(red: 0.075, green: 0.07, blue: 0.062)],
                                startPoint: .top, endPoint: .bottom
                            )
                        )
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Theme.gold.opacity(disabled ? 0 : (configuration.isPressed ? 0.18 : 0.07)))
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: disabled
                                ? [Color.white.opacity(0.10), Color.white.opacity(0.05)]
                                : [Theme.goldLight.opacity(0.62), Theme.gold.opacity(0.24)],
                            startPoint: .top, endPoint: .bottom
                        ),
                        lineWidth: 1
                    )
            )
            .overlay(
                GeometryReader { geo in
                    if Theme.motionEnabled && !disabled {
                        LinearGradient(colors: [Color.clear, Color.white.opacity(0.16), Color.clear], startPoint: .top, endPoint: .bottom)
                            .frame(width: 42, height: geo.size.height * 2.4)
                            .rotationEffect(.degrees(22))
                            .offset(x: sweep ? geo.size.width + 60 : -80, y: -geo.size.height * 0.7)
                            .blendMode(.plusLighter)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .allowsHitTesting(false)
            )
            .shadow(color: Theme.gold.opacity(disabled ? 0 : 0.16), radius: 10, x: 0, y: 4)
            .shadow(color: Color.black.opacity(0.38), radius: 10, x: 0, y: 5)
            .scaleEffect(configuration.isPressed ? 0.975 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
            .onAppear {
                guard Theme.motionEnabled, !disabled else { return }
                withAnimation(.linear(duration: 4.2).repeatForever(autoreverses: false).delay(0.8)) {
                    sweep = true
                }
            }
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold, design: .rounded))
            .foregroundStyle(configuration.isPressed ? Theme.goldLight : Theme.textPrimary)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(configuration.isPressed ? 0.15 : 0.08),
                                Color.white.opacity(configuration.isPressed ? 0.10 : 0.04)
                            ],
                            startPoint: .topLeading, endPoint: .bottomTrailing
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(Theme.glassStroke, lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.30), radius: 6, x: 0, y: 3)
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
                    .frame(width: 3, height: 16)
                    .shadow(color: Theme.gold.opacity(0.28), radius: 2)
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
            .foregroundStyle(selected ? Theme.goldLight : Theme.textSecondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                Capsule()
                    .fill(selected ? AnyShapeStyle(Theme.purpleGradient) : AnyShapeStyle(Color.white.opacity(0.045)))
            )
            .overlay(
                Capsule().strokeBorder(
                    selected ? AnyShapeStyle(Theme.gold.opacity(0.42)) : AnyShapeStyle(Color.white.opacity(0.08)),
                    lineWidth: 1
                )
            )
    }
}

struct StatTile: View {
    let title: String
    let value: String
    var hint: String? = nil
    var icon: String? = nil
    var accent: Color = Theme.gold

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                if let icon = icon {
                    Image(systemName: icon)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(accent)
                        .frame(width: 22, height: 22)
                        .background(accent.opacity(0.14), in: Circle())
                        .overlay(Circle().stroke(accent.opacity(0.34), lineWidth: 1))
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
                    .fill(LinearGradient(colors: [accent.opacity(0.09), Color.clear], startPoint: .topLeading, endPoint: .bottomTrailing))
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(LinearGradient(colors: [Color.white.opacity(0.055), Color.clear], startPoint: .top, endPoint: .center))
            }
        )
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.glassStroke, lineWidth: 1))
        .shadow(color: Color.black.opacity(0.32), radius: 10, x: 0, y: 5)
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
                    PulseRings(color: Theme.gold.opacity(0.8))
                        .frame(width: 74, height: 74)
                }
                Circle()
                    .fill(Color(white: 0.085))
                    .frame(width: 66, height: 66)
                    .overlay(Circle().fill(Theme.purpleGradient).opacity(0.6))
                    .overlay(Circle().stroke(Theme.gold.opacity(0.42), lineWidth: 1))
                    .shadow(color: Color.black.opacity(0.4), radius: 10, x: 0, y: 5)
                    .shadow(color: Theme.gold.opacity(0.10), radius: 10)
                Image(systemName: icon)
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(Theme.goldLight)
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
    var gradient: LinearGradient = Theme.goldGradient
    var track: Color = Color.white.opacity(0.07)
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
                            .fill(Color.white.opacity(0.28))
                            .frame(height: max(1, height * 0.26))
                            .padding(.horizontal, height * 0.6)
                            .padding(.top, height * 0.16)
                    }
                    .shadow(color: Theme.gold.opacity(0.28), radius: 5, x: 0, y: 2)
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
    var color: Color = Theme.goldLight
    @State private var animate = false

    var body: some View {
        ZStack {
            ForEach(0..<2, id: \.self) { i in
                Circle()
                    .stroke(color.opacity(0.34), lineWidth: 1.1)
                    .scaleEffect(animate ? 1.55 : 0.78)
                    .opacity(animate ? 0 : 0.6)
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
                        .foregroundStyle(selection == idx ? Theme.textPrimary : Theme.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(
                            ZStack {
                                if selection == idx {
                                    Capsule()
                                        .fill(accent)
                                        .overlay(Capsule().strokeBorder(Theme.gold.opacity(0.42), lineWidth: 1))
                                        .shadow(color: Color.black.opacity(0.35), radius: 5, x: 0, y: 2)
                                        .matchedGeometryEffect(id: "glassSeg", in: ns)
                                }
                            }
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(Capsule().fill(Color.black.opacity(0.42)))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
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
                .stroke(Color.white.opacity(0.06), lineWidth: 13)
            Circle()
                .stroke(
                    LinearGradient(colors: [Color.white.opacity(0.14), Theme.gold.opacity(0.18), Color.white.opacity(0.04)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 1
                )
                .padding(-9)
            Circle()
                .trim(from: 0, to: max(0.001, animated / 100))
                .stroke(
                    AngularGradient(
                        colors: [color, Theme.goldLight, color, Theme.silver.opacity(0.75), color],
                        center: .center, angle: .degrees(spin)
                    ),
                    style: StrokeStyle(lineWidth: 13, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .shadow(color: color.opacity(0.32), radius: 7)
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
    var fieldId: String? = nil

    @ViewBuilder private var fieldContent: some View {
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

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.caption).foregroundStyle(Theme.textSecondary)
            if let fieldId = fieldId {
                fieldContent.accessibilityIdentifier(fieldId)
            } else {
                fieldContent
            }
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
