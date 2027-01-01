import SwiftUI
import AVFoundation

// MARK: - 开屏背景音乐控制器（与动画共用同一条时间轴）

final class SplashAudioController: ObservableObject {
    /// 动画总时长：与打包的 9 秒视频音轨一致（9.45 秒）
    let duration: Double = SplashPlan.fallbackDuration
    var onFinish: (() -> Void)?

    private var player: AVPlayer?
    private var endObserver: NSObjectProtocol?
    private var startWall: Date?
    private var fallbackWork: DispatchWorkItem?
    private var didFinish = false

    /// 只在真机播放：UI 自动化测试、单元测试宿主与模拟器（CI 无音频设备）都不启动声音，避免阻塞
    private var shouldPlaySound: Bool {
        if Theme.isUITestRun || SplashPlan.isRunningUnitTests { return false }
        #if targetEnvironment(simulator)
        return false
        #else
        return true
        #endif
    }

    /// UI 自动化测试专用：保持开屏不自动结束，直到点击跳过（正式运行不会触发）
    private var holdsForUITest: Bool {
        Theme.isUITestRun && ProcessInfo.processInfo.environment["YINYU_SPLASH_HOLD"] == "1"
    }

    func start() {
        guard startWall == nil else { return }
        startWall = Date()
        if holdsForUITest { return }
        // 兜底：音频不可用 / 被系统打断时也在相同时长结束（真机正常时由音频播放完成通知精确触发）
        let work = DispatchWorkItem { [weak self] in self?.finishOnce() }
        fallbackWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + duration + 0.35, execute: work)
        guard shouldPlaySound, let url = SplashPlan.audioURL() else { return }
        startPlayer(url: url)
    }

    /// AVPlayer 创建与 play() 都是非阻塞的，不会卡住启动主线程
    private func startPlayer(url: URL) {
        let session = AVAudioSession.sharedInstance()
        // ambient：尊重静音开关，且不打断用户正在播放的音乐
        try? session.setCategory(.ambient, options: [.mixWithOthers])
        try? session.setActive(true)
        let item = AVPlayerItem(url: url)
        let p = AVPlayer(playerItem: item)
        p.actionAtItemEnd = .pause
        player = p
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main
        ) { [weak self] _ in
            self?.finishOnce()
        }
        p.play()
        // 以真正开始播放的时刻作为动画零点，让动画与声音同时起步
        startWall = Date()
    }

    /// 已播放时长：优先取音频播放器的真实进度（currentTime），确保动画与声音严格同步
    func elapsed(at date: Date) -> Double {
        if shouldPlaySound, let p = player {
            let t = p.currentTime().seconds
            if t.isFinite, t > 0.0005 {
                return min(max(t, 0), duration)
            }
        }
        guard let s = startWall else { return 0 }
        return min(max(date.timeIntervalSince(s), 0), duration)
    }

    func stop() {
        fallbackWork?.cancel()
        fallbackWork = nil
        if let ob = endObserver {
            NotificationCenter.default.removeObserver(ob)
            endObserver = nil
        }
        if let p = player {
            p.pause()
            p.replaceCurrentItem(with: nil)
            player = nil
        }
        if shouldPlaySound {
            try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
        }
    }

    private func finishOnce() {
        guard !didFinish else { return }
        didFinish = true
        let callback = onFinish
        stop()
        DispatchQueue.main.async { callback?() }
    }
}

// MARK: - 开屏主视图

struct SplashView: View {
    let onFinish: () -> Void

    @StateObject private var audio = SplashAudioController()
    @State private var finished = false
    @Environment(\.scenePhase) private var scenePhase

    private var fullMotion: Bool {
        !Theme.isUITestRun && !Theme.reduceMotion
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                if fullMotion {
                    // 120Hz 逐帧驱动：进度直接取音频播放器的 currentTime
                    TimelineView(.animation(minimumInterval: 1.0 / 120.0)) { timeline in
                        SplashScene(size: geo.size,
                                    elapsed: audio.elapsed(at: timeline.date),
                                    duration: audio.duration,
                                    staticMode: false)
                    }
                } else if !Theme.isUITestRun {
                    // 减弱动态效果：低频刷新进度，不播放位移类动画
                    TimelineView(.periodic(from: .now, by: 0.2)) { timeline in
                        SplashScene(size: geo.size,
                                    elapsed: audio.elapsed(at: timeline.date),
                                    duration: audio.duration,
                                    staticMode: false)
                    }
                } else {
                    // UI 自动化测试：静态定格画面，仍会按音频时长自动结束
                    SplashScene(size: geo.size,
                                elapsed: audio.duration * SplashPlan.staticPreviewProgress,
                                duration: audio.duration,
                                staticMode: true)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .overlay(alignment: .topTrailing) { skipButton }
        }
        .background(Theme.bg.ignoresSafeArea())
        .accessibilityIdentifier("splash_root")
        .onAppear {
            audio.onFinish = { finish() }
            audio.start()
        }
        .onChange(of: scenePhase) { phase in
            // 退到后台时立即停止背景音乐并结束开屏
            if phase == .background { finish() }
        }
    }

    private var skipButton: some View {
        Button {
            finish()
        } label: {
            HStack(spacing: 3) {
                Text("跳过")
                    .font(.system(size: 12, weight: .semibold))
                Image(systemName: "chevron.right")
                    .font(.system(size: 8, weight: .bold))
            }
            .foregroundStyle(Theme.textPrimary.opacity(0.88))
            .padding(.horizontal, 13)
            .padding(.vertical, 8)
            .background(Capsule().fill(Theme.bgSoft.opacity(0.82)))
            .overlay(Capsule().strokeBorder(Theme.gold.opacity(0.38), lineWidth: 0.8))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(PlainButtonStyle())
        .accessibilityIdentifier("splash_skip")
        .padding(.top, 2)
        .padding(.trailing, 14)
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        audio.onFinish = nil
        audio.stop()
        onFinish()
    }
}

// MARK: - 开屏场景（背景 + 前景 HUD）

private struct SplashScene: View {
    let size: CGSize
    let elapsed: Double
    let duration: Double
    let staticMode: Bool

    private var p: Double {
        staticMode ? SplashPlan.staticPreviewProgress : SplashPlan.progress(elapsed: elapsed, duration: duration)
    }

    private var shownElapsed: Double {
        staticMode ? duration * SplashPlan.staticPreviewProgress : elapsed
    }

    private var exitFade: Double {
        staticMode ? 1 : SplashPlan.exitOpacity(p)
    }

    var body: some View {
        ZStack {
            SplashBackdrop(progress: p)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                topBar
                Spacer(minLength: 4)
                hudBlock
                Spacer(minLength: 2)
                titleBlock
                Spacer(minLength: 14)
                welcomeBlock
                Spacer(minLength: 12)
                hudList
                Spacer(minLength: 10)
                audioBlock
                Spacer(minLength: 12)
                watermarkBlock
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 6)
            .opacity(exitFade)
            .scaleEffect(1 + (1 - exitFade) * 0.035)
        }
    }

    // 顶部左侧标签（右上角跳过按钮由 SplashView 叠加，保证点击区域稳定）
    private var topBar: some View {
        HStack(spacing: 7) {
            Circle()
                .fill(Theme.gold)
                .frame(width: 5, height: 5)
                .shadow(color: Theme.gold.opacity(0.8), radius: 4)
            Text(SplashPlan.topTag)
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .tracking(1.6)
                .foregroundStyle(Theme.silverDim)
            Text("v2.3")
                .font(.system(size: 9, weight: .medium, design: .monospaced))
                .foregroundStyle(Theme.textTertiary)
            Spacer(minLength: 0)
        }
        .frame(height: 16)
    }

    // 中央 HUD 圆环 + 「音羽」徽标
    private var hudBlock: some View {
        let ringSize: CGFloat = min(250, max(188, size.height * 0.31))
        let logoSize: CGFloat = ringSize * 0.43
        let appear: Double = staticMode ? 1 : SplashPlan.reveal(p, start: 0.0, end: 0.16)
        return ZStack {
            SplashHudRing(size: ringSize, progress: p)
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [Color(white: 0.15), Color(white: 0.035)],
                                         center: UnitPoint(x: 0.34, y: 0.26),
                                         startRadius: 1, endRadius: logoSize * 0.62))
                Circle()
                    .strokeBorder(
                        LinearGradient(colors: [Theme.goldLight.opacity(0.88), Theme.gold.opacity(0.30), Theme.goldDeep.opacity(0.45)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing),
                        lineWidth: 1.4
                    )
                VStack(spacing: 3) {
                    Text("音羽")
                        .font(.system(size: logoSize * 0.29, weight: .heavy, design: .rounded))
                        .tracking(2)
                        .foregroundStyle(
                            LinearGradient(colors: [Theme.goldLight, Theme.gold, Theme.goldDeep],
                                           startPoint: .topLeading, endPoint: .bottomTrailing)
                        )
                        .shadow(color: Theme.gold.opacity(0.45), radius: 8)
                    Text("YINYU")
                        .font(.system(size: max(7, logoSize * 0.072), weight: .bold, design: .rounded))
                        .tracking(3.2)
                        .foregroundStyle(Theme.silverDim)
                }
            }
            .frame(width: logoSize, height: logoSize)
            .shadow(color: Color.black.opacity(0.6), radius: 18, y: 6)
            .shadow(color: Theme.gold.opacity(0.16), radius: 20)
        }
        .frame(width: ringSize, height: ringSize)
        .opacity(appear)
        .scaleEffect(0.88 + 0.12 * appear)
    }

    // 标题区：音羽陪跑 + 英文标 + 副标题
    private var titleBlock: some View {
        let t: Double = staticMode ? 1 : SplashPlan.reveal(p, start: 0.10, end: 0.34)
        return VStack(spacing: 8) {
            Text(SplashPlan.brand)
                .font(.system(size: 44, weight: .heavy, design: .rounded))
                .tracking(5)
                .foregroundStyle(titleGradient)
                .shadow(color: Theme.gold.opacity(0.32), radius: 16, y: 4)
                .accessibilityIdentifier("splash_brand")
            HStack(spacing: 8) {
                Rectangle()
                    .fill(Theme.gold.opacity(0.55))
                    .frame(width: 20, height: 1)
                Text(SplashPlan.brandLatin)
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .tracking(3.2)
                    .foregroundStyle(Theme.silverDim)
                Rectangle()
                    .fill(Theme.gold.opacity(0.55))
                    .frame(width: 20, height: 1)
            }
            Text(SplashPlan.subtitle)
                .font(.system(size: 14, weight: .medium))
                .tracking(3)
                .foregroundStyle(Theme.textSecondary)
        }
        .opacity(t)
        .scaleEffect(0.9 + 0.1 * t)
        .offset(y: (1 - t) * 10)
    }

    private var titleGradient: LinearGradient {
        let sweep = -0.35 + p * 0.9
        return LinearGradient(
            colors: [Theme.gold, Theme.goldLight, Color(red: 1.0, green: 0.97, blue: 0.89), Theme.goldLight, Theme.goldDeep],
            startPoint: UnitPoint(x: sweep, y: 0),
            endPoint: UnitPoint(x: sweep + 0.55, y: 1)
        )
    }

    // 欢迎语（打字机效果）
    private var welcomeBlock: some View {
        let full = SplashPlan.welcome
        let shown: String = staticMode ? full : SplashPlan.visibleText(full, p: p)
        let complete: Bool = staticMode || SplashPlan.visibleCharacterCount(full, p: p) >= full.count
        let appear: Double = staticMode ? 1 : SplashPlan.reveal(p, start: 0.06, end: 0.18)
        return HStack(spacing: 4) {
            Text(shown)
                .font(.system(size: 16, weight: .semibold))
                .tracking(0.6)
                .foregroundStyle(Theme.goldLight)
                .lineLimit(1)
                .minimumScaleFactor(0.78)
                .accessibilityIdentifier("splash_welcome")
                .accessibilityLabel(full)
            if !complete {
                Text("▍")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Theme.gold.opacity(0.85))
            }
        }
        .frame(minHeight: 24)
        .opacity(appear)
    }

    // 三条 HUD 状态
    private var hudList: some View {
        HStack(spacing: 0) {
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 7) {
                ForEach(Array(SplashPlan.hudItems.enumerated()), id: \.offset) { pair in
                    let r: Double = staticMode ? 1 : SplashPlan.hudReveal(pair.offset, p: p)
                    HStack(spacing: 7) {
                        ZStack {
                            Circle()
                                .fill(Theme.gold.opacity(0.18))
                                .frame(width: 13, height: 13)
                            Image(systemName: "checkmark")
                                .font(.system(size: 7, weight: .heavy))
                                .foregroundStyle(Theme.goldLight)
                        }
                        Text(pair.element)
                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                            .tracking(0.5)
                            .foregroundStyle(Theme.textSecondary)
                    }
                    .opacity(r)
                    .offset(y: (1 - r) * 6)
                }
            }
            Spacer(minLength: 0)
        }
    }

    // 音频波形 + 进度条 + 状态
    private var audioBlock: some View {
        VStack(spacing: 8) {
            SplashWaveform(progress: p)
                .frame(height: 32)
                .frame(maxWidth: 340)
            SplashProgressBar(progress: p)
                .frame(height: 12)
                .frame(maxWidth: 340)
            HStack(spacing: 6) {
                Text(SplashPlan.stageText(p))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.textSecondary)
                Spacer(minLength: 4)
                Text("\(SplashPlan.timeCode(shownElapsed)) / \(SplashPlan.timeCode(duration)) · \(Int((p * 100).rounded()))%")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Theme.goldLight.opacity(0.92))
            }
            .frame(maxWidth: 340)
        }
        .opacity(staticMode ? 1 : SplashPlan.reveal(p, start: 0.04, end: 0.18))
    }

    // 底部居中水印
    private var watermarkBlock: some View {
        HStack(spacing: 8) {
            Rectangle()
                .fill(LinearGradient(colors: [.clear, Theme.gold.opacity(0.35)], startPoint: .leading, endPoint: .trailing))
                .frame(width: 24, height: 1)
            HStack(spacing: 5) {
                Image(systemName: "checkmark.shield.fill")
                    .font(.system(size: 9))
                    .foregroundStyle(Theme.gold.opacity(0.82))
                Text(SplashPlan.watermark)
                    .font(.system(size: 11, weight: .medium))
                    .tracking(1.1)
                    .foregroundStyle(Theme.silverDim.opacity(0.92))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .accessibilityIdentifier("splash_watermark")
            }
            Rectangle()
                .fill(LinearGradient(colors: [Theme.gold.opacity(0.35), .clear], startPoint: .leading, endPoint: .trailing))
                .frame(width: 24, height: 1)
        }
        .opacity(staticMode ? 1 : SplashPlan.reveal(p, start: 0.04, end: 0.18))
    }
}

// MARK: - 背景（网格 / 粒子 / 雷达波 / 扫描线 / 取景角标）

private struct SplashBackdrop: View {
    let progress: Double

    var body: some View {
        ZStack {
            Theme.bgGradient
            RadialGradient(colors: [Theme.gold.opacity(glowOpacity), .clear],
                           center: UnitPoint(x: 0.5, y: 0.34),
                           startRadius: 10, endRadius: 330)
            Canvas(rendersAsynchronously: true) { context, size in
                drawGrid(&context, size: size)
                drawParticles(&context, size: size)
                drawRadar(&context, size: size)
                drawScan(&context, size: size)
                drawCorners(&context, size: size)
            }
            RadialGradient(colors: [Color.clear, Theme.bg.opacity(0.58)],
                           center: UnitPoint(x: 0.5, y: 0.42),
                           startRadius: 140, endRadius: 480)
        }
        .allowsHitTesting(false)
    }

    private var glowOpacity: Double {
        0.11 + 0.05 * sin(progress * .pi * 2)
    }

    private func mod(_ v: Double, _ m: Double) -> Double {
        let r = v.truncatingRemainder(dividingBy: m)
        return r < 0 ? r + m : r
    }

    private func drawGrid(_ context: inout GraphicsContext, size: CGSize) {
        let step: CGFloat = 46
        let drift = CGFloat(mod(progress * 0.55, 1)) * step
        var grid = Path()
        var x: CGFloat = -step + drift
        while x < size.width + step {
            grid.move(to: CGPoint(x: x, y: 0))
            grid.addLine(to: CGPoint(x: x, y: size.height))
            x += step
        }
        var y: CGFloat = -step + drift
        while y < size.height + step {
            grid.move(to: CGPoint(x: 0, y: y))
            grid.addLine(to: CGPoint(x: size.width, y: y))
            y += step
        }
        context.stroke(grid, with: .color(Color.white.opacity(0.035)), lineWidth: 0.7)
    }

    private func drawParticles(_ context: inout GraphicsContext, size: CGSize) {
        let n = 36
        let w = Double(size.width)
        let h = Double(size.height)
        guard w > 0, h > 0 else { return }
        for i in 0..<n {
            let seed = Double(i) * 12.9898
            let bx = (sin(seed) * 0.5 + 0.5) * w
            let by = (cos(seed * 1.7) * 0.5 + 0.5) * h
            let speed = 24 + abs(sin(seed * 2.3)) * 46
            let y = mod(by - progress * speed, h)
            let x = bx + sin(progress * 6.28 + seed) * 6
            let isGold = i % 6 == 4
            let alpha = (isGold ? 0.55 : 0.34) * (0.4 + 0.6 * abs(cos(seed)))
            let r: Double = i % 3 == 0 ? 1.7 : 1.0
            let rect = CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)
            context.fill(Path(ellipseIn: rect), with: .color((isGold ? Theme.gold : Theme.silver).opacity(alpha)))
        }
    }

    private func drawRadar(_ context: inout GraphicsContext, size: CGSize) {
        let c = CGPoint(x: size.width / 2, y: size.height * 0.34)
        for k in 0..<3 {
            let phase = mod(progress * 1.5 + Double(k) / 3, 1)
            let radius: CGFloat = 120 + CGFloat(phase) * 200
            let alpha = (1 - phase) * 0.14
            let rect = CGRect(x: c.x - radius, y: c.y - radius, width: radius * 2, height: radius * 2)
            context.stroke(Path(ellipseIn: rect),
                           with: .color((k == 1 ? Theme.gold : Theme.silver).opacity(alpha)),
                           lineWidth: 0.8)
        }
    }

    private func drawScan(_ context: inout GraphicsContext, size: CGSize) {
        let y = CGFloat(mod(progress * 2.4, 1)) * size.height
        let band = CGRect(x: 0, y: y - 30, width: size.width, height: 30)
        context.fill(Path(band), with: .linearGradient(
            Gradient(colors: [.clear, Theme.gold.opacity(0.05)]),
            startPoint: CGPoint(x: 0, y: band.minY),
            endPoint: CGPoint(x: 0, y: band.maxY)
        ))
        var line = Path()
        line.move(to: CGPoint(x: 0, y: y))
        line.addLine(to: CGPoint(x: size.width, y: y))
        context.stroke(line, with: .color(Theme.gold.opacity(0.15)), lineWidth: 0.8)
    }

    private func drawCorners(_ context: inout GraphicsContext, size: CGSize) {
        let m: CGFloat = 20
        let l: CGFloat = 18
        let corners: [(CGPoint, CGPoint, CGPoint)] = [
            (CGPoint(x: m, y: m + l), CGPoint(x: m, y: m), CGPoint(x: m + l, y: m)),
            (CGPoint(x: size.width - m - l, y: m), CGPoint(x: size.width - m, y: m), CGPoint(x: size.width - m, y: m + l)),
            (CGPoint(x: m, y: size.height - m - l), CGPoint(x: m, y: size.height - m), CGPoint(x: m + l, y: size.height - m)),
            (CGPoint(x: size.width - m - l, y: size.height - m), CGPoint(x: size.width - m, y: size.height - m), CGPoint(x: size.width - m, y: size.height - m - l))
        ]
        var path = Path()
        for (a, b, c) in corners {
            path.move(to: a)
            path.addLine(to: b)
            path.addLine(to: c)
        }
        context.stroke(path, with: .color(Theme.gold.opacity(0.36)),
                       style: StrokeStyle(lineWidth: 1, lineCap: .round, lineJoin: .round))
    }
}

// MARK: - HUD 圆环（刻度 / 进度弧 / 双弧 / 雷达扫掠）

private struct SplashHudRing: View {
    let size: CGFloat
    let progress: Double

    var body: some View {
        Canvas(rendersAsynchronously: true) { context, s in
            draw(&context, size: s)
        }
        .frame(width: size, height: size)
    }

    private func pt(_ angle: Double, _ radius: CGFloat, _ c: CGPoint) -> CGPoint {
        let rad = angle * .pi / 180
        return CGPoint(x: c.x + cos(rad) * radius, y: c.y + sin(rad) * radius)
    }

    private func draw(_ context: inout GraphicsContext, size s: CGSize) {
        guard s.width > 10, s.height > 10 else { return }
        let c = CGPoint(x: s.width / 2, y: s.height / 2)
        let p = min(max(progress, 0), 1)
        let R = min(s.width, s.height) / 2 - 4

        // 底座圆
        context.stroke(Path(ellipseIn: CGRect(x: c.x - R, y: c.y - R, width: R * 2, height: R * 2)),
                       with: .color(Color.white.opacity(0.10)), lineWidth: 1)
        context.stroke(Path(ellipseIn: CGRect(x: c.x - R + 14, y: c.y - R + 14, width: (R - 14) * 2, height: (R - 14) * 2)),
                       with: .color(Color.white.opacity(0.06)), lineWidth: 0.8)

        // 刻度环（缓慢旋转）
        var ticks = Path()
        let tickRot = p * 26 - 90
        for i in 0..<72 {
            let a = tickRot + Double(i) * 5
            let major = i % 6 == 0
            ticks.move(to: pt(a, R - (major ? 8 : 4), c))
            ticks.addLine(to: pt(a, R - 0.5, c))
        }
        context.stroke(ticks, with: .color(Color.white.opacity(0.16)), lineWidth: 0.7)

        var majorTicks = Path()
        for i in stride(from: 0, to: 72, by: 6) {
            let a = tickRot + Double(i) * 5
            majorTicks.move(to: pt(a, R - 9, c))
            majorTicks.addLine(to: pt(a, R - 0.5, c))
        }
        context.stroke(majorTicks, with: .color(Theme.gold.opacity(0.50)), lineWidth: 0.9)

        // 进度弧：与音频进度严格同步
        let pr = R - 15
        if p > 0.001 {
            let a0 = -90.0
            let a1 = -90.0 + 360.0 * p
            var arc = Path()
            arc.addArc(center: c, radius: pr, startAngle: .degrees(a0), endAngle: .degrees(a1), clockwise: false)
            context.stroke(arc, with: .color(Theme.gold.opacity(0.18)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
            context.stroke(arc,
                           with: .linearGradient(Gradient(colors: [Theme.goldDeep, Theme.gold, Theme.goldLight]),
                                                 startPoint: pt(90, pr, c), endPoint: pt(-90, pr, c)),
                           style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
            let head = pt(a1, pr, c)
            context.fill(Path(ellipseIn: CGRect(x: head.x - 7, y: head.y - 7, width: 14, height: 14)),
                         with: .color(Theme.gold.opacity(0.22)))
            context.fill(Path(ellipseIn: CGRect(x: head.x - 2.6, y: head.y - 2.6, width: 5.2, height: 5.2)),
                         with: .color(Theme.goldLight))
        }

        // 双弧：金色主弧 + 银色副弧
        let ar = R - 27
        let base = p * 300 - 90
        var goldArc = Path()
        goldArc.addArc(center: c, radius: ar, startAngle: .degrees(base), endAngle: .degrees(base + 78), clockwise: false)
        context.stroke(goldArc, with: .color(Theme.goldLight.opacity(0.80)), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
        var silverArc = Path()
        silverArc.addArc(center: c, radius: ar + 7, startAngle: .degrees(-base - 30), endAngle: .degrees(-base + 22), clockwise: false)
        context.stroke(silverArc, with: .color(Theme.silver.opacity(0.38)), style: StrokeStyle(lineWidth: 1.3, lineCap: .round))

        // 内圈虚点
        var dots = Path()
        let dotRot = -p * 180
        for i in 0..<36 {
            let a = dotRot + Double(i) * 10
            let d = pt(a, R - 44, c)
            dots.addEllipse(in: CGRect(x: d.x - 1, y: d.y - 1, width: 2, height: 2))
        }
        context.fill(dots, with: .color(Color.white.opacity(0.14)))

        // 雷达扫掠
        let sweep = p * 1080 - 90
        let tip = pt(sweep, R - 30, c)
        var wedge = Path()
        wedge.move(to: c)
        wedge.addLine(to: pt(sweep - 12, R - 30, c))
        wedge.addArc(center: c, radius: R - 30, startAngle: .degrees(sweep - 12), endAngle: .degrees(sweep), clockwise: false)
        wedge.closeSubpath()
        context.fill(wedge, with: .linearGradient(Gradient(colors: [Theme.gold.opacity(0.20), .clear]),
                                                  startPoint: c, endPoint: tip))
        var ray = Path()
        ray.move(to: c)
        ray.addLine(to: tip)
        context.stroke(ray, with: .color(Theme.goldLight.opacity(0.40)), lineWidth: 1)
    }
}

// MARK: - 真实音频波形条（已播放金色 / 未播放银色）

private struct SplashWaveform: View {
    let progress: Double

    var body: some View {
        Canvas(rendersAsynchronously: true) { context, size in
            let values = SplashPlan.waveform
            let count = values.count
            guard count > 0, size.width > 10 else { return }
            let p = min(max(progress, 0), 1)
            let slot = size.width / CGFloat(count)
            let barW = max(1, slot * 0.54)
            let mid = size.height / 2
            for i in 0..<count {
                let v = CGFloat(values[i])
                let h = max(2, 2 + v * (size.height - 4))
                let x = CGFloat(i) * slot + (slot - barW) / 2
                let rect = CGRect(x: x, y: mid - h / 2, width: barW, height: h)
                let path = Path(roundedRect: rect, cornerRadius: barW / 2)
                if SplashPlan.isBarPlayed(index: i, count: count, progress: p) {
                    context.fill(path, with: .color(Theme.gold.opacity(0.50 + 0.45 * Double(values[i]))))
                } else {
                    context.fill(path, with: .color(Color.white.opacity(0.13)))
                }
            }
            let headX = CGFloat(p) * size.width
            var head = Path()
            head.move(to: CGPoint(x: headX, y: 1))
            head.addLine(to: CGPoint(x: headX, y: size.height - 1))
            context.stroke(head, with: .color(Theme.goldLight.opacity(0.55)), style: StrokeStyle(lineWidth: 1, lineCap: .round))
        }
    }
}

// MARK: - 进度条

private struct SplashProgressBar: View {
    let progress: Double

    var body: some View {
        GeometryReader { geo in
            let w = max(geo.size.width, 1)
            let p = min(max(progress, 0), 1)
            let fillW = p * w
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.09))
                    .frame(width: w, height: 3)
                    .position(x: w / 2, y: geo.size.height / 2)
                Capsule()
                    .fill(LinearGradient(colors: [Theme.goldDeep, Theme.gold, Theme.goldLight],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(fillW, p > 0 ? 3 : 0), height: 3)
                    .position(x: max(fillW, p > 0 ? 3 : 0) / 2, y: geo.size.height / 2)
                Circle()
                    .fill(Theme.goldLight)
                    .frame(width: 8, height: 8)
                    .shadow(color: Theme.gold.opacity(0.75), radius: 6)
                    .position(x: min(max(fillW, 4), w - 4), y: geo.size.height / 2)
            }
        }
    }
}
