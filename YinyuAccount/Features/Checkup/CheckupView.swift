import SwiftUI
import UIKit

struct CheckupView: View {
    @EnvironmentObject private var app: AppState

    @State private var segment = 0
    @State private var periodDays = 30
    @State private var checkup: AccountCheckup?
    @State private var persona: FanPersonaSnapshot?
    @State private var fanAnalysis: FanAnalysisInsight?
    @State private var fanPortrait: FanPortraitInsight?
    @State private var fanInterest: FanInterestInsight?
    @State private var topics: [TopicStat] = []
    @State private var running = false
    @State private var runningPersona = false
    @State private var errorText: String?
    @State private var personaError: String?

    private let periodOptions: [(label: String, value: Int)] = [("7天", 7), ("30天", 30), ("90天", 90), ("全部", 0)]

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                segmentPicker
                if segment == 0 { checkupSection }
                if segment == 1 { personaSection }
                if segment == 2 { topicSection }
            }
            .padding(16)
            .padding(.bottom, 30)
        }
        .screenBackground()
        .navigationTitle("账号体检")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                NavigationLink {
                    KnowledgeBaseView()
                } label: {
                    Image(systemName: "brain.head.profile")
                }
            }
        }
        .task(id: app.dataVersion) { load() }
    }

    private var segmentPicker: some View {
        HStack(spacing: 8) {
            segmentButton("账号体检", 0)
            segmentButton("粉丝画像", 1)
            segmentButton("话题分析", 2)
        }
    }

    private func segmentButton(_ title: String, _ value: Int) -> some View {
        Button {
            segment = value
        } label: {
            Text(title)
                .font(.subheadline.weight(segment == value ? .semibold : .regular))
                .foregroundStyle(segment == value ? .white : Theme.textSecondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(segment == value ? AnyShapeStyle(Theme.purpleGradient) : AnyShapeStyle(Color.white.opacity(0.045)))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(segment == value ? Theme.gold.opacity(0.45) : Color.white.opacity(0.07), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    // MARK: 账号体检

    private var checkupSection: some View {
        VStack(spacing: 16) {
            HStack(spacing: 8) {
                ForEach(periodOptions.indices, id: \.self) { idx in
                    let option = periodOptions[idx]
                    Button {
                        periodDays = option.value
                    } label: {
                        Text("近\(option.label)")
                            .font(.caption.weight(periodDays == option.value ? .semibold : .regular))
                            .foregroundStyle(periodDays == option.value ? .white : Theme.textSecondary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(periodDays == option.value ? AnyShapeStyle(Theme.purpleGradient) : AnyShapeStyle(Color.white.opacity(0.045))))
                            .overlay(Capsule().stroke(periodDays == option.value ? Theme.gold.opacity(0.45) : Color.white.opacity(0.07), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }

            Button {
                runCheckup()
            } label: {
                if running {
                    HStack(spacing: 8) {
                        ProgressView().tint(.white)
                        Text("正在体检…")
                    }
                } else {
                    Text(checkup == nil ? "开始账号体检" : "重新体检")
                }
            }
            .buttonStyle(PrimaryButtonStyle(disabled: running))
            .disabled(running)

            if let errorText = errorText {
                Text(errorText).font(.caption).foregroundStyle(Theme.red)
            }

            if let c = checkup {
                GlassCard {
                    VStack(spacing: 12) {
                        ScoreRing(score: c.overallScore, size: 150, title: "综合评分")
                        HStack(spacing: 18) {
                            infoPill("样本", "\(c.sampleSize) 条")
                            infoPill("置信度", String(format: "%.2f", c.confidence))
                            infoPill("周期", c.periodDays.map { "近\($0)天" } ?? "全部")
                        }
                        if c.confidence < 0.5 {
                            Text("样本量或数据覆盖率偏低，本次体检结论置信度较低，仅供参考")
                                .font(.caption2)
                                .foregroundStyle(Theme.amber)
                                .multilineTextAlignment(.center)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }

                GlassCard {
                    VStack(alignment: .leading, spacing: 14) {
                        SectionTitle(title: "分项评分", subtitle: "每项都附计算依据，评分为 0~100")
                        ForEach(c.dimensions, id: \.name) { dim in
                            VStack(alignment: .leading, spacing: 5) {
                                HStack {
                                    Text(dim.name).font(.caption.weight(.semibold)).foregroundStyle(Theme.textPrimary)
                                    Spacer()
                                    Text(String(format: "%.0f", dim.score))
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(dim.score >= 70 ? Theme.green : (dim.score >= 50 ? Theme.purpleLight : Theme.amber))
                                }
                                AnimatedProgressBar(
                                    value: min(max(dim.score, 0), 100) / 100,
                                    height: 7,
                                    gradient: dim.score >= 70 ? Theme.mintGradient : Theme.purpleGradient
                                )
                                Text(dim.evidence)
                                    .font(.caption2)
                                    .foregroundStyle(Theme.textTertiary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }

                if !c.dataCoverage.isEmpty {
                    GlassCard {
                        VStack(alignment: .leading, spacing: 10) {
                            SectionTitle(title: "数据覆盖率", subtitle: "各项指标已录入作品占比")
                            ForEach(Array(c.dataCoverage.keys.sorted()), id: \.self) { key in
                                HStack {
                                    Text(key).font(.caption).foregroundStyle(Theme.textSecondary)
                                    Spacer()
                                    Text(String(format: "%.0f%%", (c.dataCoverage[key] ?? 0) * 100))
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle((c.dataCoverage[key] ?? 0) >= 0.8 ? Theme.green : ((c.dataCoverage[key] ?? 0) >= 0.4 ? Theme.amber : Theme.red))
                                }
                            }
                        }
                    }
                }

                reportCard(title: "优势", items: c.strengths, color: Theme.green, icon: "checkmark.circle.fill")
                reportCard(title: "问题", items: c.issues, color: Theme.amber, icon: "exclamationmark.circle.fill")
                reportCard(title: "风险", items: c.risks, color: Theme.red, icon: "exclamationmark.triangle.fill")
                reportCard(title: "可执行建议", items: c.suggestions, color: Theme.purpleLight, icon: "lightbulb.fill")
            } else {
                EmptyStateView(icon: "stethoscope", title: "还没有体检报告", message: "先导入作品截图或手动录入数据，再点击「开始账号体检」。体检评分全部由本地统计计算，样本不足时会降低置信度。")
            }
        }
    }

    private func infoPill(_ label: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.caption.weight(.bold)).foregroundStyle(Theme.textPrimary)
            Text(label).font(.caption2).foregroundStyle(Theme.textTertiary)
        }
    }

    private func reportCard(title: String, items: [String], color: Color, icon: String) -> some View {
        Group {
            if !items.isEmpty {
                GlassCard {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 6) {
                            Image(systemName: icon).foregroundStyle(color).font(.caption)
                            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textPrimary)
                        }
                        ForEach(items, id: \.self) { item in
                            HStack(alignment: .top, spacing: 6) {
                                Text("•").foregroundStyle(color)
                                Text(item)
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

    // MARK: 粉丝画像

    private var personaSection: some View {
        VStack(spacing: 16) {
            fanInsightCards
            GlassCard {
                VStack(alignment: .leading, spacing: 10) {
                    Text("粉丝画像")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Text("上方展示从粉丝分析 / 粉丝画像 / 粉丝兴趣截图识别并确认保存的数据；下方画像由 AI 结合评论样本与粉丝截图归纳。样本量会在画像中标注，少量样本不会推断为全体粉丝事实，也不编造实时话题热度。")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button {
                        runPersona()
                    } label: {
                        if runningPersona {
                            HStack(spacing: 8) {
                                ProgressView().tint(.white)
                                Text("正在生成画像…")
                            }
                        } else {
                            Text(persona == nil ? "生成粉丝画像" : "更新粉丝画像")
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle(disabled: runningPersona))
                    .disabled(runningPersona)
                    if let personaError = personaError {
                        Text(personaError).font(.caption).foregroundStyle(Theme.red)
                    }
                }
            }

            if let p = persona {
                GlassCard {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("最近画像")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.textPrimary)
                            Spacer()
                            Text("样本 \(p.sampleSize) 条 · 置信度 \(String(format: "%.2f", p.confidence))")
                                .font(.caption2)
                                .foregroundStyle(Theme.textTertiary)
                        }
                        Text("更新于 \(formatDate(p.capturedAt))")
                            .font(.caption2)
                            .foregroundStyle(Theme.textTertiary)
                        if !p.caveats.isEmpty {
                            ForEach(p.caveats, id: \.self) { caveat in
                                HStack(alignment: .top, spacing: 6) {
                                    Image(systemName: "info.circle").font(.caption2).foregroundStyle(Theme.amber)
                                    Text(caveat)
                                        .font(.caption2)
                                        .foregroundStyle(Theme.amber)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }
                }
                personaList(title: "兴趣方向", items: p.interests)
                personaList(title: "配音偏好", items: p.voicePrefs)
                personaList(title: "情绪偏好", items: p.emotionPrefs)
                personaList(title: "标题风格", items: p.titleStyles)
                personaList(title: "评论关键词", items: p.keywords)
                personaList(title: "互动习惯", items: p.habits)
            } else {
                EmptyStateView(icon: "person.2.wave.2", title: "还没有粉丝画像", message: "导入评论区或粉丝分析 / 粉丝画像 / 粉丝兴趣截图并确认保存后，点击「生成粉丝画像」。")
            }
        }
    }

    // MARK: 粉丝截图识别数据（粉丝分析 / 粉丝画像 / 粉丝兴趣）

    private let insightColumns = [GridItem(.adaptive(minimum: 128), spacing: 8)]

    @ViewBuilder
    private var fanInsightCards: some View {
        if fanAnalysis == nil && fanPortrait == nil && fanInterest == nil {
            GlassCard(glow: Theme.gold) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        IconBadge(systemName: "photo.on.rectangle.angled", gradient: Theme.goldGradient, size: 28)
                        Text("截图识别数据")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.textPrimary)
                    }
                    Text("在「作品 → 截图识别」导入粉丝分析 / 粉丝画像 / 粉丝兴趣截图并确认保存后，这里会显示识别出的粉丝指数、互动/净增/取关/回访、关注来源、性别、年龄、城市、兴趣与常搜词。")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        } else {
            if let a = fanAnalysis { analysisInsightCard(a) }
            if let p = fanPortrait { portraitInsightCard(p) }
            if let it = fanInterest { interestInsightCard(it) }
        }
    }

    private func signedPct(_ v: Double) -> String {
        let p = v * 100
        return String(format: "%@%.2f%%", p >= 0 ? "+" : "", p)
    }

    private func sourceHint(_ a: FanAnalysisInsight) -> String {
        var hints: [String] = []
        if let s = a.sourceTopShare { hints.append(String(format: "占比 %.1f%%", s * 100)) }
        if let c = a.sourceTopChange { hints.append("较7日 \(c)") }
        return hints.joined(separator: " · ")
    }

    @ViewBuilder
    private func insightConfidenceChip(_ confidence: Double?) -> some View {
        if let c = confidence, c > 0 {
            Text("置信 \(ScreenshotCalibration.percentText(c))")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(c >= 0.85 ? Theme.green : (c >= 0.70 ? Theme.amber : Theme.red))
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(Theme.bgDeep.opacity(0.6)))
        }
    }

    private func insightCell(_ title: String, _ value: String, _ hint: String?) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.caption2).foregroundStyle(Theme.textTertiary)
            Text(value)
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            if let hint = hint, !hint.isEmpty {
                Text(hint)
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.bgDeep.opacity(0.4)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.cardStroke, lineWidth: 1))
    }

    private func analysisInsightCard(_ a: FanAnalysisInsight) -> some View {
        GlassCard(glow: Theme.gold) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    IconBadge(systemName: "chart.line.uptrend.xyaxis", gradient: Theme.goldGradient, size: 28)
                    Text("粉丝分析（截图识别）")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Spacer()
                    insightConfidenceChip(a.confidence)
                    Text(formatDate(a.capturedAt, format: "MM-dd HH:mm"))
                        .font(.caption2)
                        .foregroundStyle(Theme.textTertiary)
                }
                LazyVGrid(columns: insightColumns, alignment: .leading, spacing: 8) {
                    if let v = a.fanIndex {
                        insightCell("粉丝指数", "\(v)", a.fanIndexChange7d.map { "近7日 " + signedPct($0) })
                    }
                    if let v = a.active30d {
                        insightCell("30日互动粉丝", "\(v)", a.activeChange7d.map { "近7日 " + signedPct($0) })
                    }
                    if let v = a.netGain30d {
                        insightCell("30日净增粉丝", "\(v)", a.netGain7d.map { "7日净增 \($0)" })
                    }
                    if let v = a.unfollow30d {
                        insightCell("30日取关粉丝", "\(v)", a.unfollow7d.map { "7日取关 \($0)" })
                    }
                    if let v = a.revisit30d {
                        insightCell("30日回访粉丝", "\(v)", a.revisit7d.map { "7日回访 \($0)" })
                    }
                    if let src = a.sourceTop {
                        insightCell("关注来源首位", src, sourceHint(a))
                    }
                }
                if let s = a.sourceSummary, !s.isEmpty {
                    Text(s)
                        .font(.caption2)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func portraitInsightCard(_ p: FanPortraitInsight) -> some View {
        GlassCard(glow: Theme.gold) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    IconBadge(systemName: "person.2.wave.2.fill", gradient: Theme.goldGradient, size: 28)
                    Text("粉丝画像（截图识别）")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Spacer()
                    insightConfidenceChip(p.confidence)
                    Text(formatDate(p.capturedAt, format: "MM-dd HH:mm"))
                        .font(.caption2)
                        .foregroundStyle(Theme.textTertiary)
                }
                if let conclusion = p.conclusion, !conclusion.isEmpty {
                    Text(conclusion)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.goldLight)
                }
                if let m = p.genderMale, let f = p.genderFemale {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("性别").font(.caption2).foregroundStyle(Theme.textTertiary)
                            Spacer()
                            Text(String(format: "男 %.0f%% · 女 %.0f%%", m * 100, f * 100))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Theme.textSecondary)
                        }
                        GeometryReader { geo in
                            HStack(spacing: 2) {
                                Capsule().fill(Theme.gold).frame(width: max(2, (geo.size.width - 2) * CGFloat(m)))
                                Capsule().fill(Theme.sky.opacity(0.75)).frame(width: max(2, (geo.size.width - 2) * CGFloat(f)))
                            }
                        }
                        .frame(height: 8)
                    }
                }
                LazyVGrid(columns: insightColumns, alignment: .leading, spacing: 8) {
                    if let v = p.ageTop { insightCell("人数最多年龄段", v, "按截图结论") }
                    if let v = p.cityTop { insightCell("人数最多城市", v, "按截图结论") }
                }
                if !p.ageList.isEmpty {
                    FlowLayout(spacing: 6) {
                        ForEach(p.ageList, id: \.self) { TagChip(text: $0) }
                    }
                }
                if !p.cityList.isEmpty {
                    FlowLayout(spacing: 6) {
                        ForEach(p.cityList, id: \.self) { TagChip(text: $0) }
                    }
                }
                Text("柱状图未标注各分段具体百分比，因此只记录最多项与标签顺序，不推算占比。")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.textTertiary)
            }
        }
    }

    private func interestInsightCard(_ it: FanInterestInsight) -> some View {
        GlassCard(glow: Theme.gold) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    IconBadge(systemName: "sparkles", gradient: Theme.goldGradient, size: 28)
                    Text("粉丝兴趣（截图识别）")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Spacer()
                    insightConfidenceChip(it.confidence)
                    Text(formatDate(it.capturedAt, format: "MM-dd HH:mm"))
                        .font(.caption2)
                        .foregroundStyle(Theme.textTertiary)
                }
                if let top = it.top, !top.isEmpty {
                    Text("最感兴趣：\(top)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.goldLight)
                }
                if !it.list.isEmpty {
                    FlowLayout(spacing: 6) {
                        ForEach(it.list, id: \.self) { TagChip(text: $0) }
                    }
                }
                if !it.searches.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("全部粉丝常搜的词").font(.caption2).foregroundStyle(Theme.textTertiary)
                        ForEach(it.searches, id: \.self) { s in
                            Text("· \(s)").font(.caption).foregroundStyle(Theme.textSecondary)
                        }
                    }
                }
                if let c = it.conclusion, !c.isEmpty {
                    Text(c)
                        .font(.caption2)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text("兴趣分布柱状图未标注具体百分比，只记录最感兴趣项与标签顺序。")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.textTertiary)
            }
        }
    }

    private func personaList(title: String, items: [String]) -> some View {
        Group {
            if !items.isEmpty {
                GlassCard {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(title)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.purpleLight)
                        FlowLayout(spacing: 8) {
                            ForEach(items, id: \.self) { item in
                                TagChip(text: item)
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: 话题分析

    private var topicSection: some View {
        VStack(spacing: 12) {
            if topics.isEmpty {
                EmptyStateView(icon: "number", title: "还没有话题数据", message: "为作品填写话题后，这里会按话题统计作品数量、平均播放、互动与涨粉。只统计本地已录入数据，不虚构实时话题热度。")
            } else {
                ForEach(topics.prefix(30)) { stat in
                    GlassCard(padding: 14) {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("#\(stat.topic)")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Theme.textPrimary)
                                Spacer()
                                Text("\(stat.count) 条作品")
                                    .font(.caption)
                                    .foregroundStyle(Theme.textTertiary)
                            }
                            HStack(spacing: 16) {
                                topicMetric("平均播放", String(format: "%.0f", stat.avgPlays))
                                topicMetric("平均互动率", stat.avgEngageRate.map { String(format: "%.2f%%", $0 * 100) } ?? "待录入")
                                topicMetric("累计涨粉", "\(stat.totalFollowersGained)")
                            }
                        }
                    }
                }
            }
        }
    }

    private func topicMetric(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption2).foregroundStyle(Theme.textTertiary)
            Text(value).font(.caption.weight(.semibold)).foregroundStyle(Theme.textSecondary)
        }
    }

    // MARK: 数据与操作

    private func load() {
        let repo = AnalysisRepo(db: app.db)
        checkup = try? repo.latestCheckup()
        persona = try? repo.latestPersona()
        topics = (try? StatsService(db: app.db).topicStats()) ?? []
        let store = FanInsightStore(db: app.db)
        fanAnalysis = store.latestAnalysis()
        fanPortrait = store.latestPortrait()
        fanInterest = store.latestInterest()
    }

    private func runCheckup() {
        guard !running else { return }
        running = true
        errorText = nil
        let period: Int? = periodDays == 0 ? nil : periodDays
        Task {
            let ai: AIService? = app.settings.isConfigured ? AIService(db: app.db, settings: app.settings) : nil
            do {
                let result = try await AnalysisService(db: app.db).runCheckup(periodDays: period, ai: ai)
                checkup = result
                app.showToast("账号体检完成")
            } catch {
                errorText = error.localizedDescription
            }
            running = false
        }
    }

    private func runPersona() {
        guard !runningPersona else { return }
        runningPersona = true
        personaError = nil
        Task {
            let ai: AIService? = app.settings.isConfigured ? AIService(db: app.db, settings: app.settings) : nil
            do {
                let result = try await AnalysisService(db: app.db).runPersona(ai: ai)
                persona = result
                app.showToast("粉丝画像已更新")
            } catch {
                personaError = error.localizedDescription
            }
            runningPersona = false
        }
    }
}

// MARK: - 简单流式布局

struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? UIScreen.main.bounds.width - 60
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x + size.width > maxWidth && x > 0 {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: maxWidth, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX && x > bounds.minX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
