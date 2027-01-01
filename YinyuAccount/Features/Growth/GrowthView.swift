import SwiftUI
import Charts

struct GrowthView: View {
    @EnvironmentObject private var app: AppState

    @State private var periodDays: Int = 30
    @State private var segment: Int = 0
    @State private var analysis: GrowthAnalysis?
    @State private var progress: GrowthGoalProgress?
    @State private var genesMetric: GrowthMetric = .followRate
    @State private var loadError: String?
    @State private var aiReport: GrowthReport?
    @State private var aiResult: GrowthAIResult?
    @State private var aiWorking = false
    @State private var aiError: String?
    @State private var showGoalSheet = false

    private let segmentTitles = ["涨粉漏斗", "爆款基因", "选题矩阵", "增长策略"]
    private let periodOptions: [(label: String, value: Int)] = [("近7天", 7), ("近30天", 30), ("近90天", 90), ("全部", 0)]

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                goalHero
                comparisonEntryCard
                periodPicker
                GlassSegmentedPicker(options: segmentTitles, selection: $segment)
                if let loadError = loadError {
                    loadErrorCard(loadError)
                }
                if let a = analysis {
                    switch segment {
                    case 0: funnelSection(a)
                    case 1: geneSection(a)
                    case 2: matrixSection(a)
                    default: strategySection(a)
                    }
                } else if loadError == nil {
                    LoadBanner(text: "正在计算增长指标…")
                }
                growthDisclaimer
            }
            .padding(16)
            .padding(.bottom, 36)
        }
        .screenBackground()
        .navigationTitle("增长引擎")
        .navigationBarTitleDisplayMode(.large)
        .task(id: app.dataVersion) { load() }
        .onChange(of: periodDays) { _ in load() }
        .sheet(isPresented: $showGoalSheet) {
            GoalEditorSheet(
                goal: progress?.goal,
                currentFollowers: fetchFollowers(),
                onSave: { newGoal in saveGoal(newGoal) }
            )
        }
    }

    // MARK: - 高低作品对比入口

    private var comparisonEntryCard: some View {
        NavigationLink {
            ComparisonView()
        } label: {
            GlassCard(padding: 16, glow: Theme.gold) {
                HStack(spacing: 12) {
                    IconBadge(systemName: "arrow.left.arrow.right", gradient: Theme.goldGradient, size: 38)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("高低作品对比")
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.textPrimary)
                        Text("自动挑出近期一个高质量作品和一个低质量作品，对比指标与内容差异，找出具体原因")
                            .font(.caption2)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.gold)
                }
            }
        }
        .buttonStyle(PressableCardStyle())
        .accessibilityIdentifier("comparison_entry")
    }

    // MARK: - 顶部目标卡

    @ViewBuilder private var goalHero: some View {
        if let gp = progress {
            GlassCard(padding: 18, glow: Theme.pink) {
                ZStack(alignment: .topTrailing) {
                    GlowOrb(color: Theme.pink, size: 130, opacity: 0.20)
                        .offset(x: 48, y: -54)
                        .allowsHitTesting(false)
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(alignment: .center, spacing: 14) {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(spacing: 8) {
                                    IconBadge(systemName: "target", gradient: Theme.candyGradient, size: 28)
                                    Text("涨粉目标")
                                        .font(.system(size: 16, weight: .bold, design: .rounded))
                                        .foregroundStyle(Theme.textPrimary)
                                }
                                Text(gp.statusText)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Theme.textPrimary)
                                    .fixedSize(horizontal: false, vertical: true)
                                Text(goalSummary(gp))
                                    .font(.caption2)
                                    .foregroundStyle(Theme.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 4)
                            goalRing(gp.progress)
                        }
                        AnimatedProgressBar(value: gp.progress ?? 0, height: 9, gradient: Theme.candyGradient)
                        HStack(spacing: 8) {
                            infoChip("目标 +\(gp.goal.targetFollowersGain)", icon: "flag.fill", color: Theme.pink)
                            if let gained = gp.gainedSinceStart {
                                infoChip("已增 \(gained >= 0 ? "+\(gained)" : "\(gained)")", icon: "arrow.up.right", color: Theme.green)
                            }
                            if let req = gp.requiredDaily {
                                infoChip(String(format: "需 %.0f/天", req), icon: "bolt.fill", color: Theme.gold)
                            }
                            Spacer(minLength: 0)
                            Button {
                                showGoalSheet = true
                            } label: {
                                Text("调整")
                            }
                            .buttonStyle(SecondaryButtonStyle())
                        }
                        if let caveat = gp.caveat {
                            Text(caveat)
                                .font(.caption2)
                                .foregroundStyle(Theme.textTertiary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            .appear()
        } else {
            GlassCard(padding: 18, glow: Theme.pink) {
                HStack(spacing: 12) {
                    IconBadge(systemName: "target", gradient: Theme.candyGradient, size: 38)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("设定涨粉目标")
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.textPrimary)
                        Text("填一个目标新增粉丝数和截止日，系统会按最近节奏估算每日所需涨粉与预计达成时间。")
                            .font(.caption2)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    Button {
                        showGoalSheet = true
                    } label: {
                        Text("设定目标")
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }
            }
            .appear()
        }
    }

    private func goalSummary(_ gp: GrowthGoalProgress) -> String {
        var parts: [String] = []
        parts.append("截止 \(formatDate(gp.goal.deadline, format: "M月d日"))")
        parts.append(gp.daysLeft > 0 ? "剩余 \(gp.daysLeft) 天" : "已到截止日")
        if let actual = gp.actualDaily {
            parts.append(String(format: "近28天约 %.1f 粉/天", actual))
        }
        if let gained = gp.gainedSinceStart, gained > gp.goal.targetFollowersGain {
            parts.append("超出目标 +\(gained - gp.goal.targetFollowersGain)")
        }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder private func goalRing(_ value: Double?) -> some View {
        let clamped = min(max(value ?? 0, 0), 1)
        ZStack {
            Circle().stroke(Theme.pink.opacity(0.16), lineWidth: 7)
            Circle()
                .trim(from: 0, to: max(0.001, CGFloat(clamped)))
                .stroke(
                    AngularGradient(colors: [Theme.pink, Theme.purpleLight, Theme.sky], center: .center),
                    style: StrokeStyle(lineWidth: 7, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .shadow(color: Theme.pink.opacity(0.5), radius: 5)
            if let value = value {
                Text("\(Int(min(max(value, 0), 1) * 100))%")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
            } else {
                Text("—")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.textTertiary)
            }
        }
        .frame(width: 60, height: 60)
        .animation(Theme.motionEnabled ? .easeOut(duration: 0.8) : nil, value: value)
    }

    private var periodPicker: some View {
        HStack(spacing: 8) {
            ForEach(periodOptions.indices, id: \.self) { idx in
                let option = periodOptions[idx]
                let selected = periodDays == option.value
                Button {
                    periodDays = option.value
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
                        .overlay(Capsule().strokeBorder(selected ? AnyShapeStyle(Theme.gold.opacity(0.45)) : AnyShapeStyle(Theme.cardStroke), lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
    }

    private func loadErrorCard(_ text: String) -> some View {
        GlassCard(padding: 18) {
            VStack(spacing: 10) {
                EmptyStateView(
                    icon: "chart.bar.xaxis",
                    title: "所选范围暂无增长分析",
                    message: text,
                    actionTitle: "去导入作品",
                    action: { app.selectedTab = 1 }
                )
            }
        }
        .appear()
    }

    private var growthDisclaimer: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "lock.shield.fill").font(.caption).foregroundStyle(Theme.purpleLight)
            Text("增长引擎只读取本机已录入的作品快照与统计结果，不抓取平台实时数据、不编造热点；所有结论附带样本量与置信度，样本不足时会明确提示。")
                .font(.caption2)
                .foregroundStyle(Theme.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 4)
    }

    // MARK: - 涨粉漏斗

    @ViewBuilder private func funnelSection(_ a: GrowthAnalysis) -> some View {
        if let c = a.comparison {
            comparisonCard(c)
                .appear(delay: 0.04)
        }
        GlassCard(glow: Theme.pink) {
            VStack(alignment: .leading, spacing: 14) {
                SectionTitle(title: "涨粉转化漏斗", subtitle: "从播放到净增粉，每一层的转化率与健康参考")
                ForEach(Array(a.funnel.stages.enumerated()), id: \.element.id) { pair in
                    funnelStageRow(pair.element)
                    if pair.offset < a.funnel.stages.count - 1 {
                        conversionHint(stages: a.funnel.stages, index: pair.offset)
                    }
                }
                HStack(spacing: 8) {
                    infoChip("样本 \(a.funnel.sampleSize) 条", icon: "square.stack.3d.up.fill", color: Theme.purpleLight)
                    infoChip("置信度 \(String(format: "%.2f", a.funnel.confidence))", icon: "checkmark.seal.fill", color: Theme.green)
                }
            }
        }
        .appear(delay: 0.08)

        bottleneckCard(a.funnel)
            .appear(delay: 0.12)

        honestyNote(
            "漏斗数字全部来自本机作品快照的累计值；健康参考区间为常见经验值，样本置信度较低时请勿过度解读。",
            confidence: a.confidence, sample: a.sampleSize
        )
        .appear(delay: 0.16)
    }

    private func comparisonCard(_ c: GrowthComparison) -> some View {
        GlassCard(glow: Theme.sky) {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(title: "周期对比", subtitle: "近 \(c.periodDays) 天 vs 上一个 \(c.periodDays) 天")
                HStack(spacing: 10) {
                    comparisonMetric(
                        title: "播放",
                        value: formatNumber(c.current.totalPlays),
                        delta: GrowthService.deltaText(current: Double(c.current.totalPlays), previous: Double(c.previous.totalPlays)),
                        positive: c.current.totalPlays >= c.previous.totalPlays
                    )
                    comparisonMetric(
                        title: "净涨粉",
                        value: "\(c.current.netFollowers)",
                        delta: GrowthService.deltaText(current: Double(c.current.netFollowers), previous: Double(c.previous.netFollowers)),
                        positive: c.current.netFollowers >= c.previous.netFollowers
                    )
                    comparisonMetric(
                        title: "发布作品",
                        value: "\(c.current.workCount) 条",
                        delta: "上期 \(c.previous.workCount) 条",
                        positive: c.current.workCount >= c.previous.workCount
                    )
                }
                if c.previous.workCount == 0 && c.previous.totalPlays == 0 {
                    Text("上一个周期没有作品数据，环比暂时没有意义；先积累一个完整周期再看。")
                        .font(.caption2)
                        .foregroundStyle(Theme.textTertiary)
                }
            }
        }
    }

    private func comparisonMetric(title: String, value: String, delta: String, positive: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption2).foregroundStyle(Theme.textTertiary)
            Text(value)
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
            HStack(spacing: 3) {
                Image(systemName: positive ? "arrow.up.right" : "arrow.down.right")
                    .font(.system(size: 8, weight: .bold))
                Text(delta).font(.system(size: 10, weight: .semibold, design: .rounded))
            }
            .foregroundStyle(positive ? Theme.green : Theme.amber)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Theme.bgDeep.opacity(0.35)))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(Theme.cardStroke, lineWidth: 1))
    }

    private func funnelStageRow(_ stage: FunnelStage) -> some View {
        let accent = funnelColor(stage.key)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                IconBadge(systemName: funnelIcon(stage.key), gradient: funnelGradient(stage.key), size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(stage.name)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.textPrimary)
                        statusChip(stage.status)
                    }
                    Text(stage.note)
                        .font(.caption2)
                        .foregroundStyle(Theme.textTertiary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 1) {
                    RollingNumber(value: stage.value, decimals: 0, size: 18, weight: .bold, color: Theme.textPrimary, compact: true)
                    if let rate = stage.rate {
                        Text(String(format: "占播放 %.3f%%", rate * 100))
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .foregroundStyle(accent)
                    } else {
                        Text("基准层")
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .foregroundStyle(Theme.textTertiary)
                    }
                }
            }
            if let low = stage.benchmarkLow, let high = stage.benchmarkHigh, let rate = stage.rate {
                AnimatedProgressBar(
                    value: min(1.0, rate / (high * 1.25)),
                    height: 7,
                    gradient: LinearGradient(colors: [accent.opacity(0.7), accent], startPoint: .leading, endPoint: .trailing)
                )
                Text("健康参考 \(String(format: "%.2f%%", low * 100)) ~ \(String(format: "%.1f%%", high * 100))")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.textTertiary)
            }
        }
    }

    @ViewBuilder private func conversionHint(stages: [FunnelStage], index: Int) -> some View {
        let target = stages[index + 1]
        HStack(spacing: 6) {
            Image(systemName: "arrow.down")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(Theme.pink.opacity(0.8))
            if let rate = target.rate {
                Text("\(stages[index].name) → \(target.name)：每 1000 次播放约 \(String(format: "%.1f", rate * 1000)) 次\(target.name)")
                    .font(.caption2)
                    .foregroundStyle(Theme.textTertiary)
            } else {
                Text("\(stages[index].name) → \(target.name)：待录入对应指标")
                    .font(.caption2)
                    .foregroundStyle(Theme.textTertiary)
            }
            Spacer(minLength: 0)
        }
        .padding(.leading, 46)
        .padding(.vertical, -4)
    }

    private func bottleneckCard(_ funnel: GrowthFunnel) -> some View {
        let healthy = funnel.bottleneckKey == nil
        return GlassCard(padding: 16, glow: healthy ? Theme.green : Theme.pink) {
            HStack(alignment: .top, spacing: 12) {
                IconBadge(
                    systemName: healthy ? "checkmark.seal.fill" : "wrench.and.screwdriver.fill",
                    gradient: healthy ? Theme.mintGradient : Theme.candyGradient,
                    size: 38
                )
                VStack(alignment: .leading, spacing: 5) {
                    Text(healthy ? "转化链路健康" : "优先修复：\(funnel.bottleneckTitle)")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                    Text(funnel.bottleneckAdvice)
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    // MARK: - 爆款基因

    @ViewBuilder private func geneSection(_ a: GrowthAnalysis) -> some View {
        let g = a.genes(for: genesMetric)
        HStack(spacing: 8) {
            Text("分析指标")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
            Spacer()
            ForEach(GrowthMetric.allCases, id: \.self) { metric in
                let selected = genesMetric == metric
                Button {
                    withAnimation(Theme.motionEnabled ? .spring(response: 0.35, dampingFraction: 0.82) : nil) {
                        genesMetric = metric
                    }
                } label: {
                    Text(metric.label)
                        .font(.system(size: 12, weight: selected ? .semibold : .regular, design: .rounded))
                        .foregroundStyle(selected ? .white : Theme.textSecondary)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(selected ? AnyShapeStyle(Theme.purpleGradient) : AnyShapeStyle(Color.white.opacity(0.045))))
                        .overlay(Capsule().stroke(selected ? Theme.gold.opacity(0.45) : Color.white.opacity(0.07), lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }

        geneSummaryCard(g)
            .appear(delay: 0.04)

        if g.factors.isEmpty {
            GlassCard {
                EmptyStateView(
                    icon: "waveform.badge.magnifyingglass",
                    title: "还没有足够的\(g.metric.label)数据",
                    message: "需要至少 1 条带该指标的作品才能拆解爆款基因；先导入作品详情截图或手动补录指标。"
                )
            }
            .appear(delay: 0.08)
        } else {
            GlassCard(glow: Theme.sky) {
                VStack(alignment: .leading, spacing: 14) {
                    SectionTitle(title: "爆款基因排行", subtitle: "按\(g.metric.label)中位数相对账号均值的倍数排序（1.00× = 均值）")
                    ForEach(g.factors.prefix(8)) { factor in
                        geneRow(factor)
                    }
                }
            }
            .appear(delay: 0.08)
        }

        heatmapCard(a.heatmap)
            .appear(delay: 0.12)

        honestyNote(
            "基因来自「按特征分组后的中位数对比」，只说明相关性，不等于因果；样本少于 3 条的因子请当作待验证假设。",
            confidence: a.confidence, sample: a.sampleSize
        )
        .appear(delay: 0.16)
    }

    private func geneSummaryCard(_ g: GeneAnalysis) -> some View {
        GlassCard(glow: Theme.gold) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    IconBadge(systemName: "flame.fill", gradient: Theme.goldGradient, size: 34)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(g.metric.label)基因速览")
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.textPrimary)
                        if let overall = g.overallMedian {
                            Text("账号\(g.metric.label)中位数 \(metricText(overall, metric: g.metric)) · 有效样本 \(g.sampleSize) 条")
                                .font(.caption2)
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(String(format: "%.2f", g.confidence))
                            .font(.system(size: 18, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.gold)
                        Text("置信度")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(Theme.textTertiary)
                    }
                }
                if g.highlights.isEmpty && g.lowlights.isEmpty {
                    Text("暂未发现明显高于或低于账号均值的因子。可以换一个指标查看，或继续积累带标注的作品样本。")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    ForEach(g.highlights) { f in
                        summaryRow(icon: "arrow.up.right.circle.fill", color: Theme.green, text: "\(f.dimension)「\(f.value)」 \(String(format: "%.2f×", f.lift)) · n=\(f.sampleSize)")
                    }
                    ForEach(g.lowlights) { f in
                        summaryRow(icon: "arrow.down.right.circle.fill", color: Theme.amber, text: "\(f.dimension)「\(f.value)」 \(String(format: "%.2f×", f.lift)) · n=\(f.sampleSize)")
                    }
                }
            }
        }
    }

    private func summaryRow(icon: String, color: Color, text: String) -> some View {
        HStack(spacing: 7) {
            Image(systemName: icon).font(.caption).foregroundStyle(color)
            Text(text).font(.caption.weight(.medium)).foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
        }
    }

    private func geneRow(_ f: GeneFactor) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(f.dimension)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Theme.pink)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Theme.pink.opacity(0.14)))
                Text(f.value)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                Text(String(format: "%.2f×", f.lift))
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(liftColor(f.lift))
            }
            GeometryReader { geo in
                let w = geo.size.width
                let ratio = CGFloat(min(max(f.lift, 0), 2.0) / 2.0)
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.purple.opacity(0.12))
                    Capsule().fill(liftGradient(f.lift)).frame(width: max(3, w * ratio))
                    Rectangle().fill(Color.white.opacity(0.35)).frame(width: 1, height: 11).offset(x: w * 0.5)
                }
            }
            .frame(height: 7)
            HStack(alignment: .top, spacing: 6) {
                Text(f.statement)
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                confidenceDots(f.confidence)
            }
        }
        .padding(.vertical, 2)
    }

    private func heatmapCard(_ heatmap: PublishHeatmap) -> some View {
        GlassCard(glow: Theme.gold) {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(title: "发布时段热力图", subtitle: "行=星期，列=时段；颜色越亮综合表现越好，格子里的数字=作品数")
                VStack(spacing: 6) {
                    HStack(spacing: 6) {
                        Text("").frame(width: 34)
                        ForEach(TimeBucket.allCases, id: \.self) { bucket in
                            Text(bucket.shortLabel)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(Theme.textSecondary)
                                .frame(maxWidth: .infinity)
                        }
                    }
                    ForEach(1...7, id: \.self) { wd in
                        HStack(spacing: 6) {
                            Text(GrowthService.weekdayName(wd))
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(Theme.textSecondary)
                                .frame(width: 34, alignment: .leading)
                            ForEach(TimeBucket.allCases, id: \.self) { bucket in
                                let slot = heatmap.cells.first(where: { $0.weekday == wd && $0.bucket == bucket })
                                heatCell(slot)
                            }
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(heatmap.statements, id: \.self) { line in
                        Text(line)
                            .font(.caption2)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.gold.opacity(0.08)))
                HStack {
                    Text("已按发布时间统计 \(heatmap.sampleSize) 条作品")
                        .font(.caption2)
                        .foregroundStyle(Theme.textTertiary)
                    Spacer()
                    confidenceDots(heatmap.confidence)
                    Text(String(format: "%.2f", heatmap.confidence))
                        .font(.caption2)
                        .foregroundStyle(Theme.textTertiary)
                }
            }
        }
    }

    @ViewBuilder private func heatCell(_ slot: PublishSlot?) -> some View {
        let count = slot?.count ?? 0
        let intensity = slot?.intensity ?? 0
        let isBest = slot?.isBest ?? false
        ZStack {
            if count == 0 {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.white.opacity(0.04))
            } else {
                // 黑金单色热度：越亮越偏香槟金，不再使用整块亮金
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Theme.gold.opacity(0.14 + 0.50 * intensity),
                                Theme.goldDeep.opacity(0.18 + 0.40 * intensity)
                            ],
                            startPoint: .topLeading, endPoint: .bottomTrailing
                        )
                    )
                    .shadow(color: Theme.gold.opacity(0.12 * intensity), radius: 4, x: 0, y: 2)
            }
            if isBest {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(Theme.gold, lineWidth: 1.5)
            }
            if count > 0 {
                Text("\(count)")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.95))
            }
        }
        .frame(height: 30)
        .frame(maxWidth: .infinity)
    }

    // MARK: - 选题矩阵

    @ViewBuilder private func matrixSection(_ a: GrowthAnalysis) -> some View {
        let m = a.matrix
        if m.cells.isEmpty {
            GlassCard {
                EmptyStateView(
                    icon: "square.grid.3x3.fill",
                    title: "还没有可用的选题矩阵",
                    message: m.note
                )
            }
            .appear()
        } else {
            scatterCard(m)
                .appear(delay: 0.04)
            opportunityList(m)
                .appear(delay: 0.08)
        }
        if !m.topics.isEmpty {
            topicCard(m.topics)
                .appear(delay: 0.12)
        }
        honestyNote("\(m.note) 统计置信度 \(String(format: "%.2f", m.confidence))（样本 \(m.sampleSize) 条）。", confidence: m.confidence, sample: m.sampleSize)
            .appear(delay: 0.16)
    }

    private func scatterCard(_ m: OpportunityMatrix) -> some View {
        let cells = m.cells
        let maxCount = max(1, cells.map { $0.count }.max() ?? 1)
        let maxIndex = max(140.0, (cells.map { $0.performanceIndex }.max() ?? 120) + 12)
        let topIds = Set(cells.sorted { $0.performanceIndex > $1.performanceIndex }.prefix(4).map { $0.id })
        let avgCount = Double(max(1, cells.map { $0.count }.reduce(0, +) / max(1, cells.count)))

        return GlassCard(glow: Theme.mint) {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(title: "选题机会四象限", subtitle: "横轴=作品数（越左越空白），纵轴=表现指数（100=账号均值）")
                Chart {
                    RuleMark(y: .value("账号均值", 100))
                        .foregroundStyle(Theme.textTertiary.opacity(0.55))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    RuleMark(x: .value("平均产量", avgCount))
                        .foregroundStyle(Theme.textTertiary.opacity(0.3))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    ForEach(cells) { cell in
                        PointMark(
                            x: .value("作品数", cell.count),
                            y: .value("表现指数", cell.performanceIndex)
                        )
                        .symbolSize(CGFloat(140 + min(cell.count, 12) * 46))
                        .foregroundStyle(tagColor(cell.tag))
                        .opacity(0.86)
                        .annotation(position: .top, alignment: .center) {
                            if topIds.contains(cell.id) {
                                Text("\(cell.scene)·\(cell.emotion)")
                                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                                    .foregroundStyle(Theme.textSecondary)
                                    .lineLimit(1)
                                    .fixedSize()
                            }
                        }
                    }
                }
                .chartXScale(domain: 0...Double(maxCount + 1))
                .chartYScale(domain: 0...maxIndex)
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                        AxisGridLine().foregroundStyle(Theme.cardStroke)
                        AxisValueLabel().foregroundStyle(Theme.textTertiary)
                    }
                }
                .chartYAxis {
                    AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                        AxisGridLine().foregroundStyle(Theme.cardStroke)
                        AxisValueLabel().foregroundStyle(Theme.textTertiary)
                    }
                }
                .frame(height: 230)
                HStack(spacing: 10) {
                    legendDot("高潜机会", color: Theme.gold)
                    legendDot("已验证主力", color: Theme.green)
                    legendDot("待优化", color: Theme.red)
                    legendDot("常规", color: Theme.purpleLight)
                }
            }
        }
    }

    private func legendDot(_ title: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(title).font(.system(size: 9, weight: .medium)).foregroundStyle(Theme.textSecondary)
        }
    }

    private func opportunityList(_ m: OpportunityMatrix) -> some View {
        VStack(spacing: 10) {
            ForEach(Array(m.cells.prefix(8))) { cell in
                GlassCard(padding: 14, glow: tagColor(cell.tag)) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Text("\(cell.scene) × \(cell.emotion)")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.textPrimary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                            Spacer(minLength: 4)
                            tagChip(cell.tag)
                        }
                        HStack(spacing: 10) {
                            miniMetric("表现指数", String(format: "%.0f", cell.performanceIndex), color: tagColor(cell.tag))
                            miniMetric("作品数", "\(cell.count)", color: Theme.textPrimary)
                            miniMetric("播放中位", cell.medianPlays.map { formatNumber(Int($0)) } ?? "待录入", color: Theme.textPrimary)
                            miniMetric("涨粉率", cell.medianFollowRate.map { String(format: "%.3f%%", $0 * 100) } ?? "待录入", color: Theme.textPrimary)
                        }
                        Text(cell.rationale)
                            .font(.caption2)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 6) {
                            confidenceDots(cell.confidence)
                            Text("置信度 \(String(format: "%.2f", cell.confidence))")
                                .font(.system(size: 10))
                                .foregroundStyle(Theme.textTertiary)
                        }
                    }
                }
            }
        }
    }

    private func topicCard(_ topics: [TopicOpportunity]) -> some View {
        let list = Array(topics.prefix(6))
        return GlassCard(glow: Theme.gold) {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(title: "话题机会", subtitle: "按话题聚合的播放、互动与涨粉表现（100=账号均值）")
                ForEach(Array(list.enumerated()), id: \.element.id) { pair in
                    HStack(spacing: 8) {
                        Text("#\(pair.element.topic)")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(1)
                        tagChip(pair.element.tag)
                        Spacer(minLength: 4)
                        VStack(alignment: .trailing, spacing: 1) {
                            Text("指数 \(String(format: "%.0f", pair.element.performanceIndex))")
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                                .foregroundStyle(tagColor(pair.element.tag))
                            Text("\(pair.element.count) 条作品")
                                .font(.system(size: 10))
                                .foregroundStyle(Theme.textTertiary)
                        }
                    }
                    .padding(.vertical, 3)
                    if pair.offset < list.count - 1 {
                        Divider().overlay(Theme.cardStroke.opacity(0.5))
                    }
                }
            }
        }
    }

    // MARK: - 增长策略

    @ViewBuilder private func strategySection(_ a: GrowthAnalysis) -> some View {
        let p = a.plan
        planHeadlineCard(p)
            .appear(delay: 0.04)
        planBulletCard(title: "数据诊断", icon: "stethoscope", color: Theme.sky, items: p.diagnosis)
            .appear(delay: 0.07)
        planActionsCard(p.actions)
            .appear(delay: 0.10)
        planIdeasCard(p.ideas)
            .appear(delay: 0.13)
        planScheduleCard(p.schedule)
            .appear(delay: 0.16)
        planBulletCard(title: "增长实验", icon: "flask.fill", color: Theme.mint, items: p.experiments)
            .appear(delay: 0.19)
        planBulletCard(title: "风险与边界", icon: "exclamationmark.shield.fill", color: Theme.amber, items: p.risks)
            .appear(delay: 0.22)
        aiPlanSection(a)
            .appear(delay: 0.25)
        honestyNote(
            "本地策略由规则引擎基于本机统计生成；AI 方案只在你点击后发送统计文字（不含截图与原图），且必须标注依据与风险。",
            confidence: a.confidence, sample: a.sampleSize
        )
        .appear(delay: 0.28)
    }

    private func planHeadlineCard(_ p: LocalGrowthPlan) -> some View {
        GlassCard(padding: 18, glow: Theme.pink) {
            ZStack(alignment: .topTrailing) {
                GlowOrb(color: Theme.pink, size: 120, opacity: 0.2)
                    .offset(x: 44, y: -50)
                    .allowsHitTesting(false)
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        IconBadge(systemName: "sparkles", gradient: Theme.sunsetGradient, size: 36)
                        Text("本地增长方案")
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.textPrimary)
                        Spacer()
                        infoChip("重点：\(p.metricFocus)", icon: "scope", color: Theme.pink)
                    }
                    Text(p.headline)
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("无需 AI，完全基于本机历史数据即时生成；可在下方再用 DeepSeek 生成深度方案。")
                        .font(.caption2)
                        .foregroundStyle(Theme.textTertiary)
                }
            }
        }
    }

    private func planBulletCard(title: String, icon: String, color: Color, items: [String]) -> some View {
        Group {
            if !items.isEmpty {
                GlassCard(glow: color) {
                    VStack(alignment: .leading, spacing: 9) {
                        HStack(spacing: 7) {
                            Image(systemName: icon).font(.caption).foregroundStyle(color)
                            Text(title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.textPrimary)
                        }
                        ForEach(Array(items.enumerated()), id: \.offset) { pair in
                            HStack(alignment: .top, spacing: 7) {
                                Circle().fill(color).frame(width: 4, height: 4).padding(.top, 6)
                                Text(pair.element)
                                    .font(.caption)
                                    .foregroundStyle(Theme.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
            }
        }
    }

    private func planActionsCard(_ actions: [GrowthPlanAction]) -> some View {
        GlassCard(glow: Theme.purple) {
            VStack(alignment: .leading, spacing: 13) {
                SectionTitle(title: "7 天行动清单", subtitle: "每天只推进一件事，按顺序执行并回填数据")
                ForEach(Array(actions.enumerated()), id: \.element.id) { pair in
                    HStack(alignment: .top, spacing: 10) {
                        ZStack {
                            Circle()
                                .fill(pair.offset == 0 ? AnyShapeStyle(Theme.sunsetGradient) : AnyShapeStyle(Theme.purple.opacity(0.22)))
                                .frame(width: 28, height: 28)
                            Text("\(pair.element.day)")
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                                .foregroundStyle(pair.offset == 0 ? .white : Theme.purpleLight)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Text(pair.element.focus)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Theme.textPrimary)
                                Text("观察 \(pair.element.metric)")
                                    .font(.system(size: 9, weight: .semibold))
                                    .foregroundStyle(Theme.pink)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(Theme.pink.opacity(0.14)))
                            }
                            Text(pair.element.task)
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                }
            }
        }
    }

    private func planIdeasCard(_ ideas: [GrowthPlanIdea]) -> some View {
        GlassCard(glow: Theme.gold) {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(title: "选题想法", subtitle: "从已验证结构与高潜机会里长出来的选题")
                ForEach(ideas) { idea in
                    ideaCard(idea)
                }
            }
        }
    }

    private func ideaCard(_ idea: GrowthPlanIdea) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(idea.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Text(idea.angle)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Theme.pink)
            HStack(spacing: 6) {
                if !idea.scene.isEmpty { TagChip(text: idea.scene) }
                if !idea.emotion.isEmpty { TagChip(text: idea.emotion) }
            }
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "text.quote").font(.system(size: 9)).foregroundStyle(Theme.gold).padding(.top, 2)
                Text(idea.hook)
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(idea.reason)
                .font(.caption2)
                .foregroundStyle(Theme.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.bgDeep.opacity(0.35)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.cardStroke, lineWidth: 1))
    }

    private func planScheduleCard(_ schedule: [GrowthPlanSchedule]) -> some View {
        GlassCard(glow: Theme.sky) {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(title: "未来一周排期", subtitle: "优先使用热力图中综合表现更好的时段，并保留验证空间")
                ForEach(schedule) { item in
                    HStack(alignment: .top, spacing: 10) {
                        VStack(spacing: 2) {
                            Image(systemName: "calendar").font(.caption).foregroundStyle(Theme.sky)
                            Text(item.day)
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                .foregroundStyle(Theme.textPrimary)
                                .multilineTextAlignment(.center)
                                .fixedSize()
                        }
                        .frame(width: 54)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.time)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Theme.textPrimary)
                            Text("\(item.scene) × \(item.emotion)")
                                .font(.caption2)
                                .foregroundStyle(Theme.pink)
                            Text(item.note)
                                .font(.caption2)
                                .foregroundStyle(Theme.textTertiary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Theme.bgDeep.opacity(0.3)))
                    .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(Theme.cardStroke, lineWidth: 1))
                }
            }
        }
    }

    @ViewBuilder private func aiPlanSection(_ a: GrowthAnalysis) -> some View {
        let configured = app.settings.isConfigured
        let canRun = configured && a.sampleSize >= 3 && !aiWorking
        GlassCard(glow: Theme.sky) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    IconBadge(systemName: "sparkles", gradient: Theme.sunsetGradient, size: 36)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("AI 深度增长方案")
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.textPrimary)
                        Text("把本地统计事实交给 DeepSeek，生成诊断、选题与排期；只发送文字，不发送截图原图")
                            .font(.caption2)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Button {
                    generateAI(a)
                } label: {
                    if aiWorking {
                        HStack(spacing: 8) {
                            EqualizerBars(color: .white, barCount: 4, maxHeight: 16)
                            Text("AI 正在分析账号数据…")
                        }
                    } else {
                        Text(aiResult == nil ? "生成 AI 深度增长方案" : "重新生成 AI 方案")
                    }
                }
                .buttonStyle(PrimaryButtonStyle(disabled: !canRun))
                .disabled(!canRun)

                if !configured {
                    Text("还没有配置 DeepSeek Key：请到「我的 → AI 接口设置」填写后再生成。")
                        .font(.caption2)
                        .foregroundStyle(Theme.amber)
                }
                if a.sampleSize < 3 {
                    Text("有效样本仅 \(a.sampleSize) 条，至少 3 条带指标的作品才能生成 AI 方案；上方本地策略仍可参考。")
                        .font(.caption2)
                        .foregroundStyle(Theme.amber)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let aiError = aiError {
                    Text(aiError)
                        .font(.caption)
                        .foregroundStyle(Theme.red)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let result = aiResult {
                    aiResultView(result)
                }
            }
        }
    }

    @ViewBuilder private func aiResultView(_ result: GrowthAIResult) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if let report = aiReport {
                HStack(spacing: 8) {
                    PulseDot(color: Theme.green, size: 5)
                    Text("生成于 \(formatDate(report.createdAt)) · 窗口 \(report.periodDays.map { "近\($0)天" } ?? "全部作品") · 样本 \(report.sampleSize) 条 · 置信度 \(String(format: "%.2f", report.confidence))")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if let summary = result.summary, !summary.isEmpty {
                Text(summary)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.purple.opacity(0.12)))
            }
            if let diagnosis = result.diagnosis, !diagnosis.isEmpty {
                planBulletCard(title: "AI 诊断", icon: "waveform.path.ecg", color: Theme.sky, items: diagnosis)
            }
            if let actions = result.actions, !actions.isEmpty {
                VStack(alignment: .leading, spacing: 9) {
                    Text("AI 行动建议")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.sky)
                    ForEach(actions) { action in
                        HStack(alignment: .top, spacing: 8) {
                            Text("D\(action.day)")
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(Theme.purpleGradient, in: Capsule())
                            VStack(alignment: .leading, spacing: 2) {
                                Text(action.focus)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Theme.textPrimary)
                                Text(action.task)
                                    .font(.caption2)
                                    .foregroundStyle(Theme.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                                if !action.metric.isEmpty {
                                    Text("观察：\(action.metric)")
                                        .font(.system(size: 10))
                                        .foregroundStyle(Theme.textTertiary)
                                }
                            }
                            Spacer(minLength: 0)
                        }
                    }
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.bgDeep.opacity(0.3)))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.cardStroke, lineWidth: 1))
            }
            if let ideas = result.ideas, !ideas.isEmpty {
                VStack(alignment: .leading, spacing: 9) {
                    Text("AI 选题方案")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.gold)
                    ForEach(ideas) { idea in
                        ideaCard(idea)
                    }
                }
            }
            if let schedule = result.schedule, !schedule.isEmpty {
                VStack(alignment: .leading, spacing: 9) {
                    Text("AI 排期建议")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.mint)
                    ForEach(schedule) { item in
                        HStack(alignment: .top, spacing: 8) {
                            Text(item.day)
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                .foregroundStyle(Theme.textPrimary)
                                .frame(width: 72, alignment: .leading)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.time)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(Theme.mint)
                                if !item.scene.isEmpty || !item.emotion.isEmpty {
                                    Text("\(item.scene) × \(item.emotion)")
                                        .font(.caption2)
                                        .foregroundStyle(Theme.textPrimary)
                                }
                                if !item.note.isEmpty {
                                    Text(item.note)
                                        .font(.caption2)
                                        .foregroundStyle(Theme.textTertiary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            Spacer(minLength: 0)
                        }
                    }
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.bgDeep.opacity(0.3)))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.cardStroke, lineWidth: 1))
            }
            if let experiments = result.experiments, !experiments.isEmpty {
                planBulletCard(title: "AI 实验建议", icon: "flask.fill", color: Theme.mint, items: experiments)
            }
            if let risks = result.risks, !risks.isEmpty {
                planBulletCard(title: "AI 提示的风险", icon: "exclamationmark.shield.fill", color: Theme.amber, items: risks)
            }
        }
        .padding(.top, 4)
    }

    // MARK: - 小部件

    private func statusChip(_ status: String) -> some View {
        let color: Color
        switch status {
        case "great", "good": color = Theme.green
        case "weak": color = Theme.red
        case "neutral": color = Theme.sky
        default: color = Theme.textTertiary
        }
        return Text(GrowthService.statusText(status))
            .font(.system(size: 9, weight: .semibold, design: .rounded))
            .foregroundStyle(color)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(color.opacity(0.14)))
    }

    private func tagChip(_ tag: String) -> some View {
        let color = tagColor(tag)
        return Text(tag)
            .font(.system(size: 9, weight: .semibold, design: .rounded))
            .foregroundStyle(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Capsule().fill(color.opacity(0.15)))
            .overlay(Capsule().stroke(color.opacity(0.35), lineWidth: 1))
    }

    private func infoChip(_ text: String, icon: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 9, weight: .semibold)).foregroundStyle(color)
            Text(text)
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(Capsule().fill(Theme.bgDeep.opacity(0.4)))
        .overlay(Capsule().stroke(Theme.cardStroke, lineWidth: 1))
    }

    private func miniMetric(_ label: String, _ value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.system(size: 9)).foregroundStyle(Theme.textTertiary)
            Text(value)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func confidenceDots(_ confidence: Double) -> some View {
        let level = confidence >= 0.6 ? 3 : (confidence >= 0.4 ? 2 : 1)
        let color: Color = level == 3 ? Theme.green : (level == 2 ? Theme.amber : Theme.red)
        return HStack(spacing: 2) {
            ForEach(0..<3, id: \.self) { i in
                Circle()
                    .fill(i < level ? color : Theme.purple.opacity(0.2))
                    .frame(width: 5, height: 5)
            }
        }
    }

    private func honestyNote(_ text: String, confidence: Double, sample: Int) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "info.circle.fill").font(.caption).foregroundStyle(Theme.purpleLight)
            VStack(alignment: .leading, spacing: 3) {
                Text(text)
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text("样本 \(sample) 条 · 综合置信度 \(String(format: "%.2f", confidence))")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.textTertiary)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.card.opacity(0.6)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.cardStroke, lineWidth: 1))
    }

    private func funnelColor(_ key: String) -> Color {
        switch key {
        case "plays": return Theme.sky
        case "engage": return Theme.pink
        case "follow": return Theme.purpleLight
        default: return Theme.mint
        }
    }

    private func funnelIcon(_ key: String) -> String {
        switch key {
        case "plays": return "play.circle.fill"
        case "engage": return "heart.fill"
        case "follow": return "person.badge.plus"
        default: return "person.2.fill"
        }
    }

    private func funnelGradient(_ key: String) -> LinearGradient {
        switch key {
        case "plays": return LinearGradient(colors: [Theme.sky, Theme.blue], startPoint: .topLeading, endPoint: .bottomTrailing)
        case "engage": return LinearGradient(colors: [Theme.pink, Theme.peach], startPoint: .topLeading, endPoint: .bottomTrailing)
        case "follow": return Theme.purpleGradient
        default: return Theme.mintGradient
        }
    }

    private func tagColor(_ tag: String) -> Color {
        switch tag {
        case "高潜机会": return Theme.gold
        case "已验证主力": return Theme.green
        case "待优化": return Theme.red
        default: return Theme.purpleLight
        }
    }

    private func liftColor(_ lift: Double) -> Color {
        if lift >= 1.15 { return Theme.green }
        if lift <= 0.85 { return Theme.red }
        return Theme.textSecondary
    }

    private func liftGradient(_ lift: Double) -> LinearGradient {
        if lift >= 1.15 {
            return LinearGradient(colors: [Theme.green.opacity(0.7), Theme.mint], startPoint: .leading, endPoint: .trailing)
        }
        if lift <= 0.85 {
            return LinearGradient(colors: [Theme.red.opacity(0.7), Theme.amber], startPoint: .leading, endPoint: .trailing)
        }
        return LinearGradient(colors: [Theme.purple, Theme.purpleLight], startPoint: .leading, endPoint: .trailing)
    }

    private func metricText(_ value: Double, metric: GrowthMetric) -> String {
        switch metric {
        case .plays: return formatNumber(Int(value))
        case .followRate, .engageRate: return String(format: "%.3f%%", value * 100)
        }
    }

    // MARK: - 数据与操作

    private func fetchFollowers() -> Int? {
        do { return try StatsService(db: app.db).accountFollowers() } catch { return nil }
    }

    private func load() {
        let service = GrowthService(db: app.db)
        let period: Int? = periodDays == 0 ? nil : periodDays
        do {
            analysis = try service.analyze(periodDays: period)
            loadError = nil
        } catch {
            analysis = nil
            loadError = error.localizedDescription
        }
        do {
            progress = try service.goalProgress()
        } catch {
            progress = nil
        }
        if aiReport == nil {
            if let report = try? service.latestReport() {
                aiReport = report
                aiResult = JSONCoding.decode(GrowthAIResult.self, from: report.aiJson)
            }
        }
    }

    private func saveGoal(_ goal: GrowthGoal?) {
        let service = GrowthService(db: app.db)
        do {
            try service.saveGoal(goal)
            progress = try service.goalProgress()
            app.showToast(goal == nil ? "已清除涨粉目标" : "涨粉目标已保存")
        } catch {
            app.showToast("保存失败：\(error.localizedDescription)")
        }
    }

    private func generateAI(_ a: GrowthAnalysis) {
        guard !aiWorking else { return }
        guard app.settings.isConfigured else {
            aiError = "请先在「我的 → AI 接口设置」配置 DeepSeek API Key"
            return
        }
        aiWorking = true
        aiError = nil
        let service = GrowthService(db: app.db)
        let ai = AIService(db: app.db, settings: app.settings)
        let period: Int? = periodDays == 0 ? nil : periodDays
        Task {
            do {
                let report = try await service.generateAIReport(analysis: a, periodDays: period, ai: ai)
                aiReport = report
                aiResult = JSONCoding.decode(GrowthAIResult.self, from: report.aiJson)
                app.showToast("AI 增长方案已生成")
            } catch {
                aiError = error.localizedDescription
            }
            aiWorking = false
        }
    }
}

// MARK: - 涨粉目标编辑

struct GoalEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    let goal: GrowthGoal?
    let currentFollowers: Int?
    var onSave: (GrowthGoal?) -> Void

    @State private var targetText: String = ""
    @State private var deadline: Date = Date().addingTimeInterval(30 * 86400)
    @State private var baseText: String = ""
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground().ignoresSafeArea()
                ScrollView {
                    VStack(spacing: 16) {
                        GlassCard(glow: Theme.pink) {
                            VStack(alignment: .leading, spacing: 14) {
                                SectionTitle(title: "设定涨粉目标", subtitle: "只保存在本机，用于计算进度与每日所需涨粉节奏")
                                LabeledField(label: "目标新增粉丝数", text: $targetText, placeholder: "例如 5000", keyboard: .numberPad)
                                VStack(alignment: .leading, spacing: 6) {
                                    Text("截止日期").font(.caption).foregroundStyle(Theme.textSecondary)
                                    DatePicker("截止日期", selection: $deadline, displayedComponents: .date)
                                        .datePickerStyle(.compact)
                                        .labelsHidden()
                                        .tint(Theme.purpleLight)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 6)
                                        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Theme.bgDeep.opacity(0.6)))
                                        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(Theme.glassStroke, lineWidth: 1))
                                }
                                LabeledField(label: "起始粉丝数（用于计算已涨粉）", text: $baseText, placeholder: currentFollowers.map { String($0) } ?? "如 12000", keyboard: .numberPad)
                                Text(currentFollowers == nil
                                     ? "当前还没有录入粉丝数：可以先保存目标，之后在总览页录入粉丝数再查看进度。"
                                     : "当前已录入粉丝数 \(currentFollowers ?? 0)。起始值默认等于当前粉丝数，也可以手动修改。")
                                    .font(.caption2)
                                    .foregroundStyle(Theme.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                                if let errorText = errorText {
                                    Text(errorText).font(.caption).foregroundStyle(Theme.red)
                                }
                                Button {
                                    save()
                                } label: {
                                    Text("保存目标")
                                }
                                .buttonStyle(PrimaryButtonStyle())
                                if goal != nil {
                                    Button {
                                        onSave(nil)
                                        dismiss()
                                    } label: {
                                        Text("清除目标").frame(maxWidth: .infinity)
                                    }
                                    .buttonStyle(SecondaryButtonStyle())
                                }
                            }
                        }
                    }
                    .padding(16)
                }
            }
            .navigationTitle("涨粉目标")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        dismiss()
                    } label: {
                        Text("取消").foregroundStyle(Theme.textSecondary)
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            if let g = goal {
                targetText = String(g.targetFollowersGain)
                deadline = g.deadline
                baseText = g.baseFollowers.map { String($0) } ?? ""
            } else if let cur = currentFollowers {
                baseText = String(cur)
            }
        }
    }

    private func save() {
        guard let target = Int(targetText.trimmingCharacters(in: .whitespaces)), target > 0 else {
            errorText = "请输入大于 0 的目标涨粉数"
            return
        }
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let deadlineDay = cal.startOfDay(for: deadline)
        guard deadlineDay >= today else {
            errorText = "截止日期不能早于今天"
            return
        }
        let base: Int?
        if let text = Int(baseText.trimmingCharacters(in: .whitespaces)) {
            base = text
        } else {
            base = currentFollowers
        }
        let newGoal = GrowthGoal(
            targetFollowersGain: target,
            deadline: deadline,
            baseFollowers: base,
            createdAt: goal?.createdAt ?? Date()
        )
        onSave(newGoal)
        dismiss()
    }
}
