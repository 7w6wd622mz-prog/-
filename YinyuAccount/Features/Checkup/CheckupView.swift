import SwiftUI
import UIKit

struct CheckupView: View {
    @EnvironmentObject private var app: AppState

    @State private var segment = 0
    @State private var periodDays = 30
    @State private var checkup: AccountCheckup?
    @State private var persona: FanPersonaSnapshot?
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
                    RoundedRectangle(cornerRadius: 12).fill(segment == value ? Theme.purple : Theme.purple.opacity(0.14))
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
                            .background(Capsule().fill(periodDays == option.value ? Theme.purple : Theme.purple.opacity(0.14)))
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
                                GeometryReader { geo in
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(Theme.purple.opacity(0.15))
                                        Capsule()
                                            .fill(Theme.purpleGradient)
                                            .frame(width: max(4, geo.size.width * CGFloat(min(max(dim.score, 0), 100) / 100)))
                                    }
                                }
                                .frame(height: 7)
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
            GlassCard {
                VStack(alignment: .leading, spacing: 10) {
                    Text("粉丝画像")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Text("基于已导入的评论样本与粉丝数据截图，由 AI 归纳。样本量会在画像中标注，少量样本不会推断为全体粉丝事实，也不编造实时话题热度。")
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
                EmptyStateView(icon: "person.2.wave.2", title: "还没有粉丝画像", message: "导入评论区或粉丝数据截图并确认保存后，点击「生成粉丝画像」。")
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
