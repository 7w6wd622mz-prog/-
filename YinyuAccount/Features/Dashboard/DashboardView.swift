import SwiftUI
import Charts

struct DashboardView: View {
    @EnvironmentObject private var app: AppState
    @State private var periodDays: Int = 30     // 0 = 全部
    @State private var stats: AccountStats?
    @State private var trend: [TrendPoint] = []
    @State private var followersInput: String = ""
    @State private var showFollowersAlert = false
    @State private var loadError: String?
    @State private var quickTip: String?
    @State private var bottleneckTitle: String?

    private var periodOptions: [(label: String, value: Int)] {
        [("近7天", 7), ("近30天", 30), ("近90天", 90), ("全部", 0)]
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                periodPicker
                    .appear()
                if let loadError = loadError {
                    GlassCard {
                        HStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.red)
                            Text(loadError).font(.caption).foregroundStyle(Theme.textSecondary)
                        }
                    }
                }
                if let stats = stats {
                    if stats.workCount == 0 {
                        emptyCard
                            .appear(delay: 0.05)
                    } else {
                        heroCard(stats)
                            .appear(delay: 0.04)
                        statsGrid(stats)
                            .appear(delay: 0.08)
                        trendCard
                            .appear(delay: 0.12)
                        if !stats.missingFields.isEmpty {
                            missingCard(stats)
                                .appear(delay: 0.16)
                        }
                    }
                    growthEntryCard
                        .appear(delay: 0.2)
                } else {
                    LoadBanner(text: "正在读取本地数据…")
                }
                aiNoticeCard
                    .appear(delay: 0.24)
            }
            .padding(16)
            .padding(.bottom, 28)
        }
        .screenBackground()
        .navigationTitle("运营总览")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                NavigationLink {
                    GrowthView()
                } label: {
                    Image(systemName: "bolt.fill")
                }
                NavigationLink {
                    PredictionView()
                } label: {
                    Image(systemName: "chart.line.uptrend.xyaxis")
                }
            }
        }
        .task(id: app.dataVersion) { load() }
        .onChange(of: periodDays) { _ in load() }
        .alert("录入当前粉丝数", isPresented: $showFollowersAlert) {
            TextField("粉丝数", text: $followersInput).keyboardType(.numberPad)
            Button("保存") {
                let v = Int(followersInput.trimmingCharacters(in: .whitespaces))
                try? StatsService(db: app.db).setAccountFollowers(v)
                app.showToast(v != nil ? "粉丝数已保存" : "已清除粉丝数")
                load()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("粉丝数只保存在本机，可从账号主页截图导入或手动填写")
        }
    }

    // MARK: - 周期选择

    private var periodPicker: some View {
        HStack(spacing: 8) {
            ForEach(periodOptions.indices, id: \.self) { idx in
                let option = periodOptions[idx]
                let selected = periodDays == option.value
                Button {
                    withAnimation(Theme.motionEnabled ? .spring(response: 0.35, dampingFraction: 0.82) : nil) {
                        periodDays = option.value
                    }
                } label: {
                    Text(option.label)
                        .font(.system(size: 12, weight: selected ? .semibold : .regular, design: .rounded))
                        .foregroundStyle(selected ? .white : Theme.textSecondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(
                            Capsule()
                                .fill(selected ? AnyShapeStyle(Theme.purpleGradient) : AnyShapeStyle(Theme.purple.opacity(0.14)))
                        )
                        .overlay(Capsule().strokeBorder(selected ? AnyShapeStyle(Theme.glassStroke) : AnyShapeStyle(Theme.cardStroke), lineWidth: 1))
                        .shadow(color: Theme.gold.opacity(selected ? 0.14 : 0), radius: 7, x: 0, y: 3)
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
    }

    // MARK: - 品牌主视觉卡

    private func heroCard(_ stats: AccountStats) -> some View {
        GlassCard(padding: 18, glow: Theme.pink) {
            ZStack(alignment: .topTrailing) {
                GlowOrb(color: Theme.pink, size: 150, opacity: 0.26)
                    .offset(x: 52, y: -66)
                    .allowsHitTesting(false)
                GlowOrb(color: Theme.sky, size: 110, opacity: 0.16)
                    .offset(x: 118, y: 76)
                    .allowsHitTesting(false)
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .center, spacing: 10) {
                        ZStack {
                            Circle()
                                .fill(Color(white: 0.07))
                                .frame(width: 44, height: 44)
                                .overlay(Circle().fill(Theme.purpleGradient).opacity(0.85))
                                .overlay(Circle().stroke(Theme.gold.opacity(0.42), lineWidth: 1))
                                .shadow(color: Color.black.opacity(0.4), radius: 8, x: 0, y: 4)
                            EqualizerBars(color: Theme.goldLight, barCount: 4, maxHeight: 19)
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            Text(AuthService.defaultUsername)
                                .font(.system(size: 17, weight: .bold, design: .rounded))
                                .foregroundStyle(Theme.textPrimary)
                            HStack(spacing: 5) {
                                PulseDot(color: Theme.green, size: 5)
                                Text("\(periodLabel) · 本地数据已同步")
                                    .font(.caption2)
                                    .foregroundStyle(Theme.textSecondary)
                            }
                        }
                        Spacer(minLength: 0)
                        Text(greeting())
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .foregroundStyle(Theme.pink)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(Theme.pink.opacity(0.14)))
                            .overlay(Capsule().stroke(Theme.pink.opacity(0.3), lineWidth: 1))
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(stats.followers == nil ? "净涨粉" : "当前粉丝数")
                            .font(.caption2)
                            .foregroundStyle(Theme.textSecondary)
                        if let followers = stats.followers {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                RollingNumber(value: Double(followers), decimals: 0, size: 34, weight: .bold, color: Theme.textPrimary, compact: true)
                                Text("净涨粉 \(stats.netFollowers > 0 ? "+" : "")\(stats.netFollowers)")
                                    .font(.system(size: 12, weight: .bold, design: .rounded))
                                    .foregroundStyle(stats.netFollowers >= 0 ? Theme.green : Theme.amber)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Capsule().fill((stats.netFollowers >= 0 ? Theme.green : Theme.amber).opacity(0.14)))
                            }
                        } else if stats.netFollowers != 0 || stats.netFollowersSource != nil {
                            RollingNumber(value: Double(stats.netFollowers), prefix: stats.netFollowers > 0 ? "+" : "", decimals: 0, size: 34, weight: .bold, color: Theme.textPrimary)
                        } else {
                            Text("待录入")
                                .font(.system(size: 30, weight: .bold, design: .rounded))
                                .foregroundStyle(Theme.textTertiary)
                        }
                        if let source = stats.netFollowersSource {
                            Text("净涨粉来源：\(source)")
                                .font(.system(size: 10))
                                .foregroundStyle(Theme.textTertiary)
                        } else if stats.followers == nil {
                            Text("导入粉丝分析截图后自动补齐")
                                .font(.system(size: 10))
                                .foregroundStyle(Theme.textTertiary)
                        }
                    }

                    HStack(spacing: 8) {
                        heroBadge(icon: "square.stack.3d.up.fill", text: "\(stats.workCount) 条作品", color: Theme.purpleLight)
                        heroBadge(icon: "flame.fill", text: "总播放 \(formatNumber(stats.totalPlays))", color: Theme.pink)
                        heroBadge(icon: "heart.fill", text: "互动率 \(formatPercent(stats.avgEngageRate))", color: Theme.gold)
                    }

                    if let tip = quickTip, !tip.isEmpty {
                        HStack(alignment: .top, spacing: 9) {
                            IconBadge(
                                systemName: bottleneckTitle == nil ? "checkmark.seal.fill" : "bolt.fill",
                                gradient: bottleneckTitle == nil ? Theme.mintGradient : Theme.candyGradient,
                                size: 26
                            )
                            VStack(alignment: .leading, spacing: 2) {
                                Text(bottleneckTitle == nil ? "今日增长提示" : "当前最大瓶颈：\(bottleneckTitle ?? "")")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Theme.textPrimary)
                                Text(tip)
                                    .font(.caption2)
                                    .foregroundStyle(Theme.textSecondary)
                                    .lineLimit(3)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Theme.bgDeep.opacity(0.38)))
                        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(Theme.cardStroke, lineWidth: 1))
                    }
                }
            }
        }
    }

    private func heroBadge(icon: String, text: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 9, weight: .semibold)).foregroundStyle(color)
            Text(text)
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .frame(maxWidth: .infinity, alignment: .center)
        .background(Capsule().fill(Theme.bgDeep.opacity(0.4)))
        .overlay(Capsule().stroke(Theme.cardStroke, lineWidth: 1))
    }

    private func greeting() -> String {
        let hour = Calendar.current.component(.hour, from: Date())
        if hour < 5 { return "深夜好" }
        if hour < 11 { return "早上好" }
        if hour < 14 { return "中午好" }
        if hour < 18 { return "下午好" }
        return "晚上好"
    }

    // MARK: - 空状态

    private var emptyCard: some View {
        GlassCard(padding: 24, glow: Theme.pink) {
            VStack(spacing: 16) {
                ZStack {
                    if Theme.motionEnabled {
                        PulseRings(color: Theme.pink)
                            .frame(width: 88, height: 88)
                    }
                    Circle()
                        .fill(Color(white: 0.07))
                        .frame(width: 78, height: 78)
                        .overlay(Circle().fill(Theme.purpleGradient).opacity(0.85))
                        .overlay(Circle().stroke(Theme.gold.opacity(0.4), lineWidth: 1))
                        .shadow(color: Color.black.opacity(0.45), radius: 14, x: 0, y: 7)
                        .shadow(color: Theme.gold.opacity(0.10), radius: 14)
                    EqualizerBars(color: Theme.goldLight, barCount: 5, maxHeight: 30)
                }
                Text("还没有作品数据")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                Text("导入抖音截图或手动录入后，这里会展示真实的播放、互动与涨粉统计。没有录入的数据会显示「待录入」，不会编造。")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    app.selectedTab = 1
                } label: {
                    Text("去导入作品截图")
                }
                .buttonStyle(PrimaryButtonStyle())
            }
        }
    }

    // MARK: - 指标网格

    private func tileData(_ stats: AccountStats) -> [(title: String, value: String, hint: String?, icon: String, accent: Color)] {
        let followersValue: String = stats.followers.map { formatNumber($0) } ?? "待录入"
        let followersHint: String?
        if stats.followers == nil {
            followersHint = "点击下方录入"
        } else if stats.followersSource == "粉丝分析截图" {
            followersHint = "来自粉丝分析截图"
        } else {
            followersHint = nil
        }
        let hasNet: Bool = stats.netFollowers != 0 || stats.netFollowersSource != nil
        let netValue: String
        if !hasNet {
            netValue = "待录入"
        } else if stats.netFollowers > 0 {
            netValue = "+\(stats.netFollowers)"
        } else {
            netValue = "\(stats.netFollowers)"
        }
        return [
            ("作品总数", "\(stats.workCount)", periodLabel, "square.stack.3d.up.fill", Theme.purpleLight),
            ("总播放", formatNumber(stats.totalPlays), nil, "play.circle.fill", Theme.sky),
            ("总点赞", formatNumber(stats.totalLikes), nil, "heart.fill", Theme.pink),
            ("总评论", formatNumber(stats.totalComments), nil, "bubble.left.and.bubble.right.fill", Theme.mint),
            ("总分享", formatNumber(stats.totalShares), nil, "arrowshape.turn.up.right.fill", Theme.gold),
            ("总收藏", formatNumber(stats.totalCollects), nil, "star.fill", Theme.amber),
            ("粉丝数", followersValue, followersHint, "person.2.fill", Theme.purpleLight),
            ("净涨粉", netValue, stats.netFollowersSource, "person.badge.plus", Theme.green),
            ("平均完播率", formatPercent(stats.avgCompletionRate), nil, "timer", Theme.gold),
            ("平均互动率", formatPercent(stats.avgEngageRate), nil, "waveform", Theme.pink)
        ]
    }

    private func statsGrid(_ stats: AccountStats) -> some View {
        let tiles = tileData(stats)
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            ForEach(tiles.indices, id: \.self) { idx in
                let tile = tiles[idx]
                StatTile(title: tile.title, value: tile.value, hint: tile.hint, icon: tile.icon, accent: tile.accent)
            }
        }
    }

    private var periodLabel: String {
        periodOptions.first { $0.value == periodDays }?.label ?? "全部"
    }

    // MARK: - 播放趋势

    private var trendCard: some View {
        GlassCard(glow: Theme.sky) {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(title: "播放趋势", subtitle: "按作品发布日期聚合（\(periodLabel)）")
                if trend.isEmpty {
                    Text("所选时间范围内没有带发布时间的作品，暂时无法绘制趋势。")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 24)
                } else {
                    let avg = trend.map { Double($0.plays) }.reduce(0, +) / Double(max(1, trend.count))
                    Chart {
                        ForEach(trend) { point in
                            AreaMark(
                                x: .value("日期", point.date),
                                y: .value("播放", point.plays)
                            )
                            .interpolationMethod(.catmullRom)
                            .foregroundStyle(
                                LinearGradient(
                                    colors: [Theme.pink.opacity(0.42), Theme.purple.opacity(0.22), Theme.sky.opacity(0.02)],
                                    startPoint: .top, endPoint: .bottom
                                )
                            )
                        }
                        ForEach(trend) { point in
                            LineMark(
                                x: .value("日期", point.date),
                                y: .value("播放", point.plays)
                            )
                            .interpolationMethod(.catmullRom)
                            .foregroundStyle(
                                LinearGradient(colors: [Theme.pink, Theme.purpleLight, Theme.sky], startPoint: .leading, endPoint: .trailing)
                            )
                            .lineStyle(StrokeStyle(lineWidth: 2.6, lineCap: .round))
                        }
                        RuleMark(y: .value("均值", avg))
                            .foregroundStyle(Theme.textTertiary.opacity(0.55))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                            .annotation(position: .top, alignment: .leading) {
                                Text("均值 \(formatNumber(Int(avg)))")
                                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                                    .foregroundStyle(Theme.textTertiary)
                            }
                        ForEach(trend) { point in
                            PointMark(x: .value("日期", point.date), y: .value("播放", point.plays))
                                .symbolSize(26)
                                .foregroundStyle(Theme.pink)
                        }
                    }
                    .chartXAxis {
                        AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                            AxisGridLine().foregroundStyle(Theme.cardStroke)
                            AxisValueLabel().foregroundStyle(Theme.textTertiary)
                        }
                    }
                    .chartYAxis {
                        AxisMarks { _ in
                            AxisGridLine().foregroundStyle(Theme.cardStroke)
                            AxisValueLabel().foregroundStyle(Theme.textTertiary)
                        }
                    }
                    .frame(height: 190)
                }
            }
        }
    }

    // MARK: - 增长引擎入口

    private var growthEntryCard: some View {
        NavigationLink {
            GrowthView()
        } label: {
            ZStack(alignment: .topTrailing) {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.105, green: 0.098, blue: 0.086),
                                Color(red: 0.185, green: 0.160, blue: 0.110),
                                Color(red: 0.050, green: 0.050, blue: 0.055)
                            ],
                            startPoint: .topLeading, endPoint: .bottomTrailing
                        )
                    )
                GlowOrb(color: Theme.pink, size: 130, opacity: 0.30)
                    .offset(x: 46, y: -48)
                GlowOrb(color: Theme.sky, size: 90, opacity: 0.22)
                    .offset(x: -240, y: 80)
                VStack(alignment: .leading, spacing: 11) {
                    HStack(spacing: 10) {
                        IconBadge(systemName: "bolt.fill", gradient: Theme.goldGradient, size: 36)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("增长引擎")
                                .font(.system(size: 18, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                            Text("涨粉漏斗 · 爆款基因 · 选题矩阵 · AI 深度策略")
                                .font(.caption2)
                                .foregroundStyle(Color.white.opacity(0.8))
                        }
                        Spacer(minLength: 4)
                        Image(systemName: "arrow.right.circle.fill")
                            .font(.system(size: 24))
                            .foregroundStyle(Color.white.opacity(0.92))
                    }
                    HStack(spacing: 6) {
                        entryTag("漏斗诊断")
                        entryTag("爆款拆解")
                        entryTag("机会矩阵")
                        entryTag("7天方案")
                    }
                }
                .padding(16)
            }
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(
                        LinearGradient(colors: [Theme.goldLight.opacity(0.42), Theme.gold.opacity(0.16), Color.white.opacity(0.06)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing),
                        lineWidth: 1
                    )
            )
            .shadow(color: Color.black.opacity(0.45), radius: 16, x: 0, y: 10)
            .shadow(color: Theme.gold.opacity(0.10), radius: 14, x: 0, y: 6)
        }
        .buttonStyle(PressableCardStyle())
        .accessibilityIdentifier("growth_entry")
    }

    private func entryTag(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold, design: .rounded))
            .foregroundStyle(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule().fill(Color.white.opacity(0.16)))
            .overlay(Capsule().stroke(Color.white.opacity(0.22), lineWidth: 1))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
    }

    // MARK: - 缺失提醒与说明

    private func missingCard(_ stats: AccountStats) -> some View {
        GlassCard(glow: Theme.amber) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.circle.fill").foregroundStyle(Theme.amber)
                    Text("以下数据尚未录入：\(stats.missingFields.joined(separator: "、"))")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
                HStack(spacing: 10) {
                    Button {
                        app.selectedTab = 1
                    } label: {
                        Text("导入截图")
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    Button {
                        followersInput = stats.followers.map { String($0) } ?? ""
                        showFollowersAlert = true
                    } label: {
                        Text(stats.followers == nil ? "录入粉丝数" : "修改粉丝数")
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }
            }
        }
    }

    private var aiNoticeCard: some View {
        GlassCard {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "info.circle.fill")
                    .foregroundStyle(Theme.purpleLight)
                VStack(alignment: .leading, spacing: 4) {
                    Text("数据说明")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Text("总览所有数字都来自本机已录入的作品快照与统计，未录入的指标显示「待录入」。预测、增长引擎与 AI 点评在对应页面单独展示并标注依据。")
                        .font(.caption2)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    // MARK: - 数据加载

    private func load() {
        let service = StatsService(db: app.db)
        do {
            let period: Int? = periodDays == 0 ? nil : periodDays
            stats = try service.stats(periodDays: period)
            let trendDays = periodDays == 0 ? 3650 : periodDays
            trend = try service.trend(periodDays: trendDays)
            if let items = try? service.worksWithSnapshots(periodDays: period), !items.isEmpty {
                let funnel = GrowthService.buildFunnel(items)
                quickTip = funnel.bottleneckAdvice
                bottleneckTitle = funnel.bottleneckKey == nil ? nil : funnel.bottleneckTitle
            } else {
                quickTip = nil
                bottleneckTitle = nil
            }
            loadError = nil
        } catch {
            loadError = error.localizedDescription
        }
    }
}
