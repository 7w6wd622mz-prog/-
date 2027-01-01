import SwiftUI

struct WorkDetailView: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss

    let workId: String

    @State private var work: Work?
    @State private var snapshot: MetricSnapshot?
    @State private var history: [MetricSnapshot] = []
    @State private var analysis: WorkAnalysis?
    @State private var analyzing = false
    @State private var errorText: String?
    @State private var showEditor = false
    @State private var showSettle = false
    @State private var loaded = false

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if let work = work {
                    headerCard(work)
                    metricsCard
                    historyCard
                    analysisSection(work)
                    actionButtons
                    settleButton
                } else {
                    EmptyStateView(icon: "doc.questionmark", title: "找不到作品", message: "作品可能已被删除")
                }
                if let errorText = errorText {
                    Text(errorText).font(.caption).foregroundStyle(Theme.red)
                }
            }
            .padding(16)
            .padding(.bottom, 30)
        }
        .screenBackground()
        .navigationTitle("作品详情")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                Button {
                    showEditor = true
                } label: {
                    Image(systemName: "square.and.pencil")
                }
                Button(role: .destructive) {
                    deleteWork()
                } label: {
                    Image(systemName: "trash")
                }
            }
        }
        .sheet(isPresented: $showEditor) {
            NavigationStack { WorkEditorView(workId: workId) }
        }
        .sheet(isPresented: $showSettle) {
            NavigationStack { PredictionSettleSheet(workId: workId) }
        }
        .task(id: app.dataVersion) { load() }
    }

    private func headerCard(_ work: Work) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                Text(work.title)
                    .font(.system(size: 19, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                HStack(spacing: 6) {
                    if let scene = work.scene, !scene.isEmpty { TagChip(text: scene, selected: true) }
                    if let emotion = work.emotion, !emotion.isEmpty { TagChip(text: emotion) }
                    if let opening = work.openingStyle, !opening.isEmpty { TagChip(text: opening) }
                }
                if !work.topics.isEmpty {
                    Text(work.topics.map { "#\($0.replacingOccurrences(of: "#", with: ""))" }.joined(separator: " "))
                        .font(.caption)
                        .foregroundStyle(Theme.purpleLight)
                }
                HStack(spacing: 14) {
                    Label(formatDate(work.publishTime), systemImage: "calendar")
                    if let d = work.durationSec {
                        Label("\(d)s", systemImage: "clock")
                    }
                    Label("来源：\(sourceLabel(work.source))", systemImage: "tray.and.arrow.down")
                }
                .font(.caption2)
                .foregroundStyle(Theme.textTertiary)
            }
        }
    }

    private func sourceLabel(_ source: String) -> String {
        switch source {
        case "ocr": return "截图识别"
        case "import": return "文件导入"
        case "ai": return "AI 创作"
        default: return "手动录入"
        }
    }

    private var metricsCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(title: "作品数据", subtitle: metricsSubtitle)
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    metric("播放", formatNumber(snapshot?.plays))
                    metric("点赞", formatNumber(snapshot?.likes))
                    metric("评论", formatNumber(snapshot?.comments))
                    metric("分享", formatNumber(snapshot?.shares))
                    metric("收藏", formatNumber(snapshot?.collects))
                    metric("涨粉", formatNumber(snapshot?.followersGained))
                    metric("脱粉", formatNumber(snapshot?.followersLost))
                    metric("完播率", formatPercent(snapshot?.completionRate))
                    metric("互动率", formatPercent(snapshot?.engageRate))
                    metric("涨粉率", snapshot?.followRate.map { String(format: "%.3f%%", $0 * 100) } ?? "待录入")
                    metric("平均播放", snapshot?.avgWatchSec.map { String(format: "%.1fs", $0) } ?? "待录入")
                    metric("净涨粉", snapshot?.netFollowers.map { "\($0)" } ?? "待录入")
                }
            }
        }
    }

    private var metricsSubtitle: String {
        guard let s = snapshot else { return "尚未录入指标" }
        var parts: [String] = ["采集时间：\(formatDate(s.capturedAt))"]
        if s.source == "ocr" && s.fieldConfidence > 0 {
            parts.append("识别置信度 \(ScreenshotCalibration.percentText(s.fieldConfidence))（\(ScreenshotCalibration.level(s.fieldConfidence))）")
        }
        return parts.joined(separator: " · ")
    }

    private func metric(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.caption2).foregroundStyle(Theme.textTertiary)
            Text(value)
                .font(.system(size: 16, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var historyCard: some View {
        Group {
            if history.count > 1 {
                GlassCard {
                    VStack(alignment: .leading, spacing: 10) {
                        SectionTitle(title: "数据快照记录", subtitle: "共 \(history.count) 次采集")
                        ForEach(history.reversed()) { snap in
                            HStack {
                                Text(formatDate(snap.capturedAt, format: "MM-dd HH:mm"))
                                    .font(.caption).foregroundStyle(Theme.textSecondary)
                                Spacer()
                                Text("播放 \(formatNumber(snap.plays))")
                                    .font(.caption).foregroundStyle(Theme.textPrimary)
                                if snap.isCurrent {
                                    Text("当前").font(.caption2).foregroundStyle(Theme.purpleLight)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func analysisSection(_ work: Work) -> some View {
        if let analysis = analysis {
            let dict = AnalysisService.parseDict(analysis.scoresJson)
            GlassCard {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        SectionTitle(title: "作品分析", subtitle: "样本 \(analysis.sampleSize) 条 · 置信度 \(String(format: "%.2f", analysis.confidence))")
                        Spacer()
                        ScoreRing(score: analysis.overallScore, size: 64, title: "评分")
                    }
                    ForEach(Array(aspects(from: dict).enumerated()), id: \.offset) { pair in
                        aspectBar(name: pair.element.name, score: pair.element.score, hint: pair.element.hint)
                    }
                    if !aspects(from: dict).isEmpty {
                        Divider().overlay(Theme.cardStroke)
                    }
                    if let summary = dict["summary"] as? String, !summary.isEmpty {
                        Text(summary)
                            .font(.subheadline)
                            .foregroundStyle(Theme.textPrimary)
                    }
                    bulletList(title: "优势", items: AnalysisService.stringList(dict["strengths"]), color: Theme.green)
                    bulletList(title: "问题", items: AnalysisService.stringList(dict["issues"]), color: Theme.amber)
                    bulletList(title: "建议", items: AnalysisService.stringList(dict["suggestions"]), color: Theme.purpleLight)
                }
            }
        } else {
            GlassCard {
                VStack(alignment: .leading, spacing: 8) {
                    Text("作品分析")
                        .font(.headline)
                        .foregroundStyle(Theme.textPrimary)
                    Text("点击下方「分析作品」，将本地统计与 AI 点评结合，分析开头吸引力、情绪感染力、互动与涨粉表现，并与账号历史平均水平比较。")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
        }
    }

    private func aspects(from dict: [String: Any]) -> [(name: String, score: Double, hint: String)] {
        guard let raw = dict["aspects"] as? [[String: Any]] else { return [] }
        return raw.compactMap { a in
            guard let name = a["name"] as? String, let score = a["score"] as? Double else { return nil }
            return (name, score, a["hint"] as? String ?? "")
        }
    }

    private func aspectBar(name: String, score: Double, hint: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(name).font(.caption.weight(.semibold)).foregroundStyle(Theme.textPrimary)
                Spacer()
                Text(String(format: "%.0f", score)).font(.caption.weight(.bold)).foregroundStyle(Theme.purpleLight)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.purple.opacity(0.15))
                    Capsule()
                        .fill(Theme.purpleGradient)
                        .frame(width: max(4, geo.size.width * CGFloat(min(max(score, 0), 100) / 100)))
                }
            }
            .frame(height: 8)
            if !hint.isEmpty {
                Text(hint).font(.caption2).foregroundStyle(Theme.textTertiary)
            }
        }
    }

    private func bulletList(title: String, items: [String], color: Color) -> some View {
        Group {
            if !items.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(title).font(.caption.weight(.semibold)).foregroundStyle(color)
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

    private var actionButtons: some View {
        VStack(spacing: 10) {
            Button {
                analyze()
            } label: {
                if analyzing {
                    HStack(spacing: 8) {
                        ProgressView().tint(.white)
                        Text("正在分析…")
                    }
                } else {
                    Text(analysis == nil ? "分析作品" : "重新分析")
                }
            }
            .buttonStyle(PrimaryButtonStyle(disabled: analyzing))
            .disabled(analyzing)

            HStack(spacing: 10) {
                Button {
                    showEditor = true
                } label: {
                    Text("更新数据 / 编辑")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(SecondaryButtonStyle())
            }
        }
    }

    private var settleButton: some View {
        Group {
            if snapshot != nil {
                Button {
                    showSettle = true
                } label: {
                    Text("回填预测结果")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(SecondaryButtonStyle())
            }
        }
    }

    private func load() {
        let workRepo = WorkRepo(db: app.db)
        let snapRepo = SnapshotRepo(db: app.db)
        let analysisRepo = AnalysisRepo(db: app.db)
        work = try? workRepo.fetch(id: workId)
        snapshot = try? snapRepo.current(workId: workId)
        history = (try? snapRepo.history(workId: workId)) ?? []
        analysis = try? analysisRepo.latestWorkAnalysis(workId: workId)
    }

    private func analyze() {
        guard !analyzing else { return }
        analyzing = true
        errorText = nil
        Task {
            let ai: AIService? = app.settings.isConfigured ? AIService(db: app.db, settings: app.settings) : nil
            do {
                _ = try await AnalysisService(db: app.db).analyzeWork(workId: workId, ai: ai)
                load()
                app.showToast("作品分析完成")
            } catch {
                errorText = error.localizedDescription
            }
            analyzing = false
        }
    }

    private func deleteWork() {
        do {
            try WorkRepo(db: app.db).softDelete(id: workId)
            app.showToast("已删除作品")
            dismiss()
        } catch {
            errorText = error.localizedDescription
        }
    }
}

// MARK: - 预测回填选择页

struct PredictionSettleSheet: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss

    let workId: String
    @State private var predictions: [PredictionRecord] = []
    @State private var errorText: String?

    var body: some View {
        ZStack {
            AppBackground(particles: false)
            ScrollView {
                VStack(spacing: 12) {
                    if predictions.isEmpty {
                        EmptyStateView(icon: "clock.badge.questionmark", title: "没有待回填的预测", message: "在「作品数据预测」里为新作品生成预测后，发布并录入真实数据，再回到这里回填对比。")
                    } else {
                        ForEach(predictions) { p in
                            GlassCard {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text(draftTitle(p))
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(Theme.textPrimary)
                                    Text("预测播放：\(formatNumber(p.playsLow)) ~ \(formatNumber(p.playsHigh)) · 生成于 \(formatDate(p.createdAt, format: "MM-dd HH:mm"))")
                                        .font(.caption)
                                        .foregroundStyle(Theme.textSecondary)
                                    Button {
                                        settle(p)
                                    } label: {
                                        Text("用当前作品数据回填")
                                            .frame(maxWidth: .infinity)
                                    }
                                    .buttonStyle(SecondaryButtonStyle())
                                }
                            }
                        }
                    }
                    if let errorText = errorText {
                        Text(errorText).font(.caption).foregroundStyle(Theme.red)
                    }
                }
                .padding(16)
            }
        }
        .navigationTitle("选择要回填的预测")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("关闭") { dismiss() }
            }
        }
        .onAppear { load() }
    }

    private func load() {
        predictions = (try? PredictionService(db: app.db).pendingPredictions()) ?? []
    }

    private func draftTitle(_ p: PredictionRecord) -> String {
        JSONCoding.decode(PredictionDraft.self, from: p.draftJson)?.title ?? "未命名预测"
    }

    private func settle(_ p: PredictionRecord) {
        guard let snapshot = try? SnapshotRepo(db: app.db).current(workId: workId) else {
            errorText = "当前作品还没有快照数据"
            return
        }
        do {
            _ = try PredictionService(db: app.db).settle(predictionId: p.id, workId: workId, snapshot: snapshot)
            app.showToast("已回填，预测误差已记录")
            dismiss()
        } catch {
            errorText = error.localizedDescription
        }
    }
}
