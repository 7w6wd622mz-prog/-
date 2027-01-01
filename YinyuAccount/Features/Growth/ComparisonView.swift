import SwiftUI

/// 高低作品对比：自动从近期作品中挑出综合表现最高与最低各一条，对比指标与内容特征，
/// 给出本地归因、可执行建议，并可调用 DeepSeek 做深入归因（只发送文字统计，不发送截图）。
struct ComparisonView: View {
    @EnvironmentObject private var app: AppState

    @State private var periodDays: Int = 30
    @State private var comparison: WorkComparison?
    @State private var loadError: String?
    @State private var aiReport: ComparisonReport?
    @State private var aiResult: ComparisonAIResult?
    @State private var aiWorking = false
    @State private var aiError: String?

    private let periodOptions: [(label: String, value: Int)] = [("近7天", 7), ("近30天", 30), ("近90天", 90)]

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                periodPicker
                if let error = loadError {
                    errorCard(error)
                }
                if let c = comparison {
                    headlineCard(c)
                    vsCard(c)
                    metricsCard(c)
                    reasonsCard(c)
                    factorsCard(c)
                    actionsCard(c)
                    caveatsCard(c)
                    aiSection(c)
                } else if loadError == nil {
                    LoadBanner(text: "正在对比近期作品…")
                }
                disclaimer
            }
            .padding(16)
            .padding(.bottom, 36)
        }
        .screenBackground()
        .navigationTitle("高低作品对比")
        .navigationBarTitleDisplayMode(.large)
        .task(id: app.dataVersion) { load() }
        .onChange(of: periodDays) { _ in
            aiReport = nil
            aiResult = nil
            aiError = nil
            load()
        }
    }

    // MARK: - 周期与加载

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
                                .fill(selected ? AnyShapeStyle(Theme.purpleGradient) : AnyShapeStyle(Color.white.opacity(0.045)))
                        )
                        .overlay(Capsule().strokeBorder(selected ? AnyShapeStyle(Theme.gold.opacity(0.45)) : AnyShapeStyle(Color.white.opacity(0.07)), lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }
    }

    private func load() {
        let service = ComparisonService(db: app.db)
        do {
            let c = try service.analyze(periodDays: periodDays)
            comparison = c
            loadError = nil
            if aiReport == nil, let report = try? service.latestReport(),
               let saved = JSONCoding.decode(WorkComparison.self, from: report.localJson),
               saved.high.workId == c.high.workId, saved.low.workId == c.low.workId,
               saved.periodDays == c.periodDays {
                aiReport = report
                aiResult = JSONCoding.decode(ComparisonAIResult.self, from: report.aiJson)
            }
        } catch {
            comparison = nil
            loadError = error.localizedDescription
        }
    }

    private func errorCard(_ text: String) -> some View {
        GlassCard(padding: 18) {
            EmptyStateView(
                icon: "arrow.left.arrow.right.circle",
                title: "暂时无法自动对比",
                message: text,
                actionTitle: "去导入作品",
                action: { app.selectedTab = 1 }
            )
        }
        .appear()
    }

    // MARK: - 结论

    private func headlineCard(_ c: WorkComparison) -> some View {
        GlassCard(padding: 18, glow: Theme.gold) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    IconBadge(systemName: "arrow.left.arrow.right", gradient: Theme.goldGradient, size: 36)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("自动对比结论")
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.textPrimary)
                        Text("从近期作品中自行挑选最高分与最低分各 1 条，对比差距来源")
                            .font(.caption2)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Text(c.headline)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.gold.opacity(0.12)))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.cardStroke, lineWidth: 1))
                HStack(spacing: 8) {
                    infoChip("样本 \(c.poolSize) 条", icon: "square.stack.3d.up.fill", color: Theme.gold)
                    infoChip(String(format: "置信度 %.2f", c.confidence), icon: "checkmark.seal.fill", color: c.confidence >= 0.5 ? Theme.green : Theme.amber)
                    if c.excludedRecentCount > 0 {
                        infoChip("排除 \(c.excludedRecentCount) 条新作品", icon: "clock.fill", color: Theme.sky)
                    }
                    Spacer(minLength: 0)
                }
                Text(c.rule)
                    .font(.caption2)
                    .foregroundStyle(Theme.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .appear()
    }

    private func infoChip(_ text: String, icon: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 9, weight: .semibold))
            Text(text).font(.system(size: 10, weight: .semibold, design: .rounded))
        }
        .foregroundStyle(color)
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(Capsule().fill(color.opacity(0.14)))
        .overlay(Capsule().strokeBorder(color.opacity(0.26), lineWidth: 1))
        .fixedSize(horizontal: true, vertical: false)
    }

    // MARK: - 两条作品

    private func vsCard(_ c: WorkComparison) -> some View {
        HStack(alignment: .top, spacing: 12) {
            workCard(c.high, score: c.highScore, isHigh: true)
            workCard(c.low, score: c.lowScore, isHigh: false)
        }
    }

    private func workCard(_ w: ComparedWork, score: WorkQualityScore, isHigh: Bool) -> some View {
        GlassCard(padding: 14, glow: isHigh ? Theme.gold : Theme.sky.opacity(0.5)) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: isHigh ? "arrow.up.circle.fill" : "arrow.down.circle.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(isHigh ? Theme.gold : Theme.sky)
                    Text(isHigh ? "高质量作品" : "低质量作品")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isHigh ? Theme.gold : Theme.sky)
                    Spacer(minLength: 0)
                }
                Text(w.title)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(String(format: "%.0f", score.index))
                        .font(.system(size: 26, weight: .heavy, design: .rounded))
                        .foregroundStyle(isHigh ? Theme.gold : Theme.textSecondary)
                    Text("表现指数")
                        .font(.caption2)
                        .foregroundStyle(Theme.textTertiary)
                }
                AnimatedProgressBar(
                    value: min(max(score.index / 200, 0), 1),
                    height: 5,
                    gradient: isHigh ? Theme.goldGradient : LinearGradient(colors: [Theme.sky.opacity(0.75), Theme.sky.opacity(0.35)], startPoint: .leading, endPoint: .trailing)
                )
                Text(workMeta(w))
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func workMeta(_ w: ComparedWork) -> String {
        var parts: [String] = []
        parts.append(formatDate(w.publishTime, format: "MM-dd HH:mm"))
        if let s = ComparisonService.nonEmpty(w.scene) { parts.append(s) }
        if let e = ComparisonService.nonEmpty(w.emotion) { parts.append(e) }
        if let d = w.durationSec { parts.append("\(d)秒") }
        parts.append("播放 \(w.plays.map { formatNumber($0) } ?? "未录入")")
        return parts.joined(separator: " · ")
    }

    // MARK: - 指标对比

    private func metricsCard(_ c: WorkComparison) -> some View {
        GlassCard(padding: 16) {
            VStack(alignment: .leading, spacing: 14) {
                SectionTitle(title: "指标对比", subtitle: "金色 = 高质量作品，银灰 = 低质量作品")
                if c.metrics.isEmpty {
                    Text("两条作品都缺少可对比的指标。")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
                ForEach(c.metrics) { m in
                    metricRow(m)
                }
            }
        }
        .appear()
    }

    private func metricRow(_ m: ComparisonMetric) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: m.icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.gold)
                    .frame(width: 16)
                Text(m.label)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                Spacer(minLength: 0)
                Text(m.verdict)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(m.verdict.contains("持平") || m.verdict == "数据不全" ? Theme.textTertiary : Theme.gold)
            }
            HStack(spacing: 6) {
                Text(m.highText)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.gold)
                Text("vs")
                    .font(.caption2)
                    .foregroundStyle(Theme.textTertiary)
                Text(m.lowText)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.textSecondary)
                Spacer(minLength: 0)
            }
            if let hf = m.highFraction {
                AnimatedProgressBar(value: hf, height: 4, gradient: Theme.goldGradient)
            }
            if let lf = m.lowFraction {
                AnimatedProgressBar(
                    value: lf,
                    height: 4,
                    gradient: LinearGradient(colors: [Theme.sky.opacity(0.7), Theme.sky.opacity(0.35)], startPoint: .leading, endPoint: .trailing)
                )
            }
            if let note = m.note, !note.isEmpty {
                Text(note)
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.textTertiary)
            }
        }
    }

    // MARK: - 归因

    private func reasonsCard(_ c: WorkComparison) -> some View {
        GlassCard(padding: 16, glow: Theme.gold) {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(title: "差距归因", subtitle: "按差距幅度与样本支持度排序；只说明差距体现在哪里，不等于因果")
                ForEach(c.reasons) { r in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            Text(r.category)
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .foregroundStyle(.black)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(Theme.gold))
                            Text(r.supported ? "有数据支持" : "待验证假设")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(r.supported ? Theme.green : Theme.amber)
                            Spacer(minLength: 0)
                            Text(String(format: "权重 %.2f", r.weight))
                                .font(.system(size: 10))
                                .foregroundStyle(Theme.textTertiary)
                        }
                        Text(r.text)
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        AnimatedProgressBar(
                            value: min(max(r.weight, 0), 1),
                            height: 3,
                            gradient: r.supported ? Theme.goldGradient : LinearGradient(colors: [Theme.amber.opacity(0.8), Theme.amber.opacity(0.4)], startPoint: .leading, endPoint: .trailing)
                        )
                    }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Theme.bgDeep.opacity(0.32)))
                    .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(Theme.cardStroke, lineWidth: 1))
                }
            }
        }
        .appear()
    }

    // MARK: - 内容差异

    private func factorsCard(_ c: WorkComparison) -> some View {
        GlassCard(padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(title: "内容特征差异", subtitle: "场景 / 情绪 / 开头 / 时段 / 时长 / 标题 / 话题")
                ForEach(c.factors) { f in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(f.different ? Theme.gold : Theme.textTertiary.opacity(0.5))
                                .frame(width: 6, height: 6)
                            Text(f.dimension)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Theme.textPrimary)
                            Spacer(minLength: 0)
                            Text(f.different ? "不同" : "相同")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(f.different ? Theme.gold : Theme.textTertiary)
                        }
                        Text(f.note)
                            .font(.caption2)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        if let ev = f.evidence, !ev.isEmpty {
                            Text(ev)
                                .font(.system(size: 10))
                                .foregroundStyle(Theme.textTertiary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .appear()
    }

    // MARK: - 建议与局限

    private func actionsCard(_ c: WorkComparison) -> some View {
        GlassCard(padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(title: "可执行建议", subtitle: "基于两条作品差距给出，先小范围验证再固化")
                ForEach(Array(c.actions.enumerated()), id: \.offset) { idx, text in
                    HStack(alignment: .top, spacing: 8) {
                        Text("\(idx + 1)")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(.black)
                            .frame(width: 18, height: 18)
                            .background(Circle().fill(Theme.gold))
                        Text(text)
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .appear()
    }

    private func caveatsCard(_ c: WorkComparison) -> some View {
        GlassCard(padding: 16) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(Theme.amber)
                    Text("样本与局限")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                }
                ForEach(Array(c.caveats.enumerated()), id: \.offset) { _, text in
                    HStack(alignment: .top, spacing: 6) {
                        Text("·").font(.caption2).foregroundStyle(Theme.textTertiary)
                        Text(text)
                            .font(.caption2)
                            .foregroundStyle(Theme.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .appear()
    }

    // MARK: - AI 深入归因

    @ViewBuilder private func aiSection(_ c: WorkComparison) -> some View {
        let configured = app.settings.isConfigured
        let canRun = configured && !aiWorking
        GlassCard(padding: 16, glow: Theme.gold) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    IconBadge(systemName: "sparkles", gradient: Theme.sunsetGradient, size: 36)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("AI 深入归因")
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.textPrimary)
                        Text("把两条作品的本地统计事实交给 DeepSeek，深入解释差距原因；只发送文字，不发送截图原图")
                            .font(.caption2)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Button {
                    generateAI(c)
                } label: {
                    if aiWorking {
                        HStack(spacing: 8) {
                            EqualizerBars(color: .white, barCount: 4, maxHeight: 16)
                            Text("AI 正在对比两条作品…")
                        }
                    } else {
                        Text(aiResult == nil ? "生成 AI 深入归因" : "重新生成 AI 归因")
                    }
                }
                .buttonStyle(PrimaryButtonStyle(disabled: !canRun))
                .disabled(!canRun)

                if !configured {
                    Text("还没有配置 DeepSeek Key：请到「我的 → AI 接口设置」填写后再生成。")
                        .font(.caption2)
                        .foregroundStyle(Theme.amber)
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
        .appear()
    }

    @ViewBuilder private func aiResultView(_ result: ComparisonAIResult) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if let report = aiReport {
                HStack(spacing: 8) {
                    PulseDot(color: Theme.green, size: 5)
                    Text("生成于 \(formatDate(report.createdAt)) · 窗口 \(report.periodDays > 0 ? "近\(report.periodDays)天" : "全部") · 样本 \(report.sampleSize) 条 · 置信度 \(String(format: "%.2f", report.confidence))")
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
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.gold.opacity(0.12)))
            }
            if let reasons = result.reasons, !reasons.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("AI 判断的原因（按可能性排序）")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                    ForEach(Array(reasons.enumerated()), id: \.offset) { idx, r in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Text("#\(idx + 1)")
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .foregroundStyle(Theme.gold)
                                Text(r.title)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Theme.textPrimary)
                                Spacer(minLength: 0)
                                if let cf = r.confidence {
                                    Text(String(format: "%.2f", cf))
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(Theme.textTertiary)
                                }
                            }
                            if !r.detail.isEmpty {
                                Text(r.detail)
                                    .font(.caption2)
                                    .foregroundStyle(Theme.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            if let ev = r.evidence, !ev.isEmpty {
                                Text("依据：\(ev)")
                                    .font(.system(size: 10))
                                    .foregroundStyle(Theme.textTertiary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Theme.bgDeep.opacity(0.32)))
                        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(Theme.cardStroke, lineWidth: 1))
                    }
                }
            }
            if let actions = result.actions, !actions.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("AI 建议的动作")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                    ForEach(Array(actions.enumerated()), id: \.offset) { idx, text in
                        HStack(alignment: .top, spacing: 6) {
                            Text("\(idx + 1).")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(Theme.gold)
                            Text(text)
                                .font(.caption2)
                                .foregroundStyle(Theme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            if let caveats = result.caveats, !caveats.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("AI 提醒的局限")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                    ForEach(Array(caveats.enumerated()), id: \.offset) { _, text in
                        HStack(alignment: .top, spacing: 6) {
                            Text("·").font(.caption2).foregroundStyle(Theme.amber)
                            Text(text)
                                .font(.caption2)
                                .foregroundStyle(Theme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
    }

    private func generateAI(_ c: WorkComparison) {
        guard !aiWorking else { return }
        guard app.settings.isConfigured else {
            aiError = "请先在「我的 → AI 接口设置」配置 DeepSeek API Key"
            return
        }
        aiWorking = true
        aiError = nil
        let service = ComparisonService(db: app.db)
        let ai = AIService(db: app.db, settings: app.settings)
        Task {
            do {
                let report = try await service.generateAIReport(comparison: c, ai: ai)
                aiReport = report
                aiResult = JSONCoding.decode(ComparisonAIResult.self, from: report.aiJson)
                app.showToast("AI 对比归因已生成")
            } catch {
                aiError = error.localizedDescription
            }
            aiWorking = false
        }
    }

    private var disclaimer: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "lock.shield.fill").font(.caption).foregroundStyle(Theme.purpleLight)
            Text("对比只读取本机已录入的作品快照，不抓取平台实时数据、不编造热点；自动挑选与归因规则全部写在界面上，样本不足时会明确提示。")
                .font(.caption2)
                .foregroundStyle(Theme.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 4)
    }
}
