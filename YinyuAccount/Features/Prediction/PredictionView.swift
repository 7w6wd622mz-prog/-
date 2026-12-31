import SwiftUI

struct PredictionView: View {
    @EnvironmentObject private var app: AppState

    @State private var title = ""
    @State private var topicsText = ""
    @State private var scene = Scene.clingyPuppy.rawValue
    @State private var emotion = EmotionTag.cute.rawValue
    @State private var duration = 45
    @State private var publishTime = Date()
    @State private var running = false
    @State private var errorText: String?
    @State private var result: PredictionRecord?
    @State private var predictions: [PredictionRecord] = []
    @State private var track: PredictionTrack?
    @State private var actualMap: [String: PredictionActual] = [:]
    @State private var expandedBasis = false

    private let durations = [15, 30, 45, 60, 90, 120]

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                formCard
                if let errorText = errorText {
                    GlassCard {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.amber)
                            Text(errorText)
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                if let result = result {
                    resultCard(result)
                }
                trackCard
                historySection
                disclaimerCard
            }
            .padding(16)
            .padding(.bottom, 30)
        }
        .screenBackground()
        .navigationTitle("作品数据预测")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: app.dataVersion) { load() }
    }

    // MARK: 表单

    private var formCard: some View {
        GlassCard {
            VStack(spacing: 14) {
                SectionTitle(title: "新作品预测", subtitle: "基于账号历史同类作品给出合理区间，并标注样本量与置信度")
                LabeledField(label: "标题（必填）", text: $title, placeholder: "计划发布的作品标题")
                LabeledField(label: "话题（空格分隔，可选）", text: $topicsText, placeholder: "#声控男友 #氛围感配音")
                HStack {
                    Text("场景").font(.caption).foregroundStyle(Theme.textSecondary)
                    Spacer()
                    Picker("场景", selection: $scene) {
                        ForEach(Scene.allCases) { Text($0.rawValue).tag($0.rawValue) }
                    }
                    .pickerStyle(.menu)
                    .tint(Theme.purpleLight)
                }
                HStack {
                    Text("情绪").font(.caption).foregroundStyle(Theme.textSecondary)
                    Spacer()
                    Picker("情绪", selection: $emotion) {
                        ForEach(EmotionTag.allCases) { Text($0.rawValue).tag($0.rawValue) }
                    }
                    .pickerStyle(.menu)
                    .tint(Theme.purpleLight)
                }
                HStack {
                    Text("时长").font(.caption).foregroundStyle(Theme.textSecondary)
                    Spacer()
                    Picker("时长", selection: $duration) {
                        ForEach(durations, id: \.self) { Text("\($0) 秒").tag($0) }
                    }
                    .pickerStyle(.menu)
                    .tint(Theme.purpleLight)
                }
                DatePicker("计划发布时间", selection: $publishTime, displayedComponents: [.date, .hourAndMinute])
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)

                Button {
                    predict()
                } label: {
                    if running {
                        HStack(spacing: 8) {
                            ProgressView().tint(.white)
                            Text("正在统计历史同类作品…")
                        }
                    } else {
                        Text("生成预测区间")
                    }
                }
                .buttonStyle(PrimaryButtonStyle(disabled: running))
                .disabled(running)
            }
        }
    }

    // MARK: 预测结果

    private func resultCard(_ p: PredictionRecord) -> some View {
        let basis = AnalysisService.parseDict(p.basisJson)
        return GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("预测结果")
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                    Spacer()
                    levelBadge(p.confidenceLevel)
                }
                Text(JSONCoding.decode(PredictionDraft.self, from: p.draftJson)?.title ?? "未命名")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)

                rangeRow("播放", p.playsLow, p.playsHigh)
                rangeRow("点赞", p.likesLow, p.likesHigh)
                rangeRow("评论", p.commentsLow, p.commentsHigh)
                rangeRow("分享", p.sharesLow, p.sharesHigh)
                rangeRow("涨粉", p.followersLow, p.followersHigh)

                HStack(spacing: 16) {
                    infoPill("同类样本", "\(p.sampleSize) 条")
                    infoPill("置信度", String(format: "%.2f", p.confidence))
                    infoPill("模型版本", p.modelVersion)
                }

                if p.confidenceLevel == "low" {
                    Text("同类样本仅 \(p.sampleSize) 条，区间较宽，仅供参考；建议继续积累同类作品后再预测。")
                        .font(.caption2)
                        .foregroundStyle(Theme.amber)
                }

                Divider().overlay(Theme.cardStroke)

                Button {
                    expandedBasis.toggle()
                } label: {
                    HStack {
                        Text("预测依据（样本、因子与计算过程）")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.purpleLight)
                        Spacer()
                        Image(systemName: expandedBasis ? "chevron.up" : "chevron.down")
                            .font(.caption2)
                            .foregroundStyle(Theme.purpleLight)
                    }
                }
                .buttonStyle(.plain)

                if expandedBasis {
                    basisDetails(basis)
                }
            }
        }
    }

    private func basisDetails(_ basis: [String: Any]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if let criteria = basis["criteria"] as? String {
                basisLine("对比范围", criteria)
            }
            if let factors = basis["factors"] as? [String: Any] {
                if let t = factors["publish_time"] as? String { basisLine("发布时段因子", t) }
                if let d = factors["duration"] as? String { basisLine("时长因子", d) }
                if let total = factors["total"] as? Double {
                    basisLine("综合因子", String(format: "x%.2f", total))
                }
            }
            if let q = basis["quartiles"] as? [String: Double] {
                basisLine("播放四分位", String(format: "P25 %.0f / P50 %.0f / P75 %.0f", q["p25"] ?? 0, q["p50"] ?? 0, q["p75"] ?? 0))
            }
            if let spread = basis["calibration_spread"] as? Double {
                basisLine("校准区间系数", String(format: "x%.2f", spread))
            }
            if let peers = basis["peers"] as? [[String: Any]] {
                let names = peers.compactMap { $0["title"] as? String }
                if !names.isEmpty {
                    basisLine("参考作品", names.joined(separator: "、"))
                }
            }
            if let note = basis["note"] as? String {
                Text(note)
                    .font(.caption2)
                    .foregroundStyle(Theme.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func basisLine(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Text("\(label)：").font(.caption2).foregroundStyle(Theme.textTertiary)
            Text(value)
                .font(.caption2)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func rangeRow(_ label: String, _ low: Int?, _ high: Int?) -> some View {
        HStack {
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 36, alignment: .leading)
            if let low = low, let high = high {
                Text("\(formatNumber(low)) ~ \(formatNumber(high))")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
            } else {
                Text("数据不足")
                    .font(.caption)
                    .foregroundStyle(Theme.textTertiary)
            }
            Spacer()
        }
    }

    private func levelBadge(_ level: String) -> some View {
        let color: Color
        switch level {
        case "high": color = Theme.green
        case "medium": color = Theme.purpleLight
        case "low": color = Theme.amber
        default: color = Theme.red
        }
        return Text("置信度\(PredictionService.levelLabel(level))")
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(Capsule().fill(color.opacity(0.16)))
    }

    private func infoPill(_ label: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.caption.weight(.bold)).foregroundStyle(Theme.textPrimary)
            Text(label).font(.caption2).foregroundStyle(Theme.textTertiary)
        }
    }

    // MARK: 预测战绩

    private var trackCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(title: "预测真实性校验", subtitle: "发布后回填真实表现，对比区间命中率与误差")
                if let track = track {
                    if track.settledCount == 0 {
                        Text("样本积累中：还没有回填过真实数据。作品发布后，在作品详情页点击「回填预测结果」，即可对比预测与实际表现。")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        HStack(spacing: 20) {
                            infoPill("已回填", "\(track.settledCount) 条")
                            infoPill("区间命中率", track.hitRate.map { String(format: "%.0f%%", $0 * 100) } ?? "—")
                            infoPill("平均误差", track.avgPctError.map { String(format: "%.0f%%", $0 * 100) } ?? "—")
                            infoPill("模型版本", track.modelVersion)
                        }
                        ForEach(track.byLevel) { level in
                            HStack {
                                Text("置信度\(PredictionService.levelLabel(level.level))")
                                    .font(.caption).foregroundStyle(Theme.textSecondary)
                                Spacer()
                                Text("\(level.count) 条 · 命中 \(String(format: "%.0f%%", level.hitRate * 100)) · 平均误差 \(String(format: "%.0f%%", level.avgError * 100))")
                                    .font(.caption2)
                                    .foregroundStyle(Theme.textTertiary)
                            }
                        }
                        Text("当某置信等级的区间命中率持续偏低时，系统会自动放宽该等级区间系数并升级模型版本，调整记录可追溯。")
                            .font(.caption2)
                            .foregroundStyle(Theme.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    // MARK: 历史记录

    private var historySection: some View {
        VStack(spacing: 10) {
            if !predictions.isEmpty {
                HStack {
                    Text("预测记录")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Spacer()
                    Text("\(predictions.count) 条")
                        .font(.caption)
                        .foregroundStyle(Theme.textTertiary)
                }
                ForEach(predictions.prefix(10)) { p in
                    historyRow(p)
                }
            }
        }
    }

    private func historyRow(_ p: PredictionRecord) -> some View {
        let draft = JSONCoding.decode(PredictionDraft.self, from: p.draftJson)
        let actual = actualMap[p.id]
        return GlassCard(padding: 14) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(draft?.title ?? "未命名")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                    Spacer()
                    Text(p.status == "settled" ? "已回填" : "待回填")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(p.status == "settled" ? Theme.green : Theme.amber)
                        .padding(.horizontal, 7).padding(.vertical, 3)
                        .background(Capsule().fill((p.status == "settled" ? Theme.green : Theme.amber).opacity(0.15)))
                }
                Text("预测播放 \(formatNumber(p.playsLow)) ~ \(formatNumber(p.playsHigh)) · 样本 \(p.sampleSize) 条 · 置信度\(PredictionService.levelLabel(p.confidenceLevel))")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                if let actual = actual {
                    actualRow(actual, prediction: p)
                }
                Text(formatDate(p.createdAt, format: "yyyy-MM-dd HH:mm"))
                    .font(.caption2)
                    .foregroundStyle(Theme.textTertiary)
            }
        }
    }

    private func actualRow(_ actual: PredictionActual, prediction: PredictionRecord) -> some View {
        let actualDict = AnalysisService.parseDict(actual.actualJson)
        let hits = AnalysisService.parseDict(actual.hitInRangeJson)
        let actualPlays = (actualDict["plays"] as? NSNumber)?.intValue
        let hit = (hits["plays"] as? Bool) ?? false
        let biasText: String
        switch actual.biasDirection {
        case "over": biasText = "实际高于预测区间"
        case "under": biasText = "实际低于预测区间"
        default: biasText = "落在预测区间内"
        }
        return HStack(spacing: 8) {
            Text("实际播放 \(formatNumber(actualPlays))")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
            Text(hit ? "区间命中" : biasText)
                .font(.caption2)
                .foregroundStyle(hit ? Theme.green : Theme.amber)
        }
    }

    private var disclaimerCard: some View {
        GlassCard {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "exclamationmark.shield.fill").foregroundStyle(Theme.amber).font(.caption)
                Text("预测是基于账号历史同类作品的统计区间，不是实际数据，也不承诺流量结果。样本不足 3 条时不输出预测数字；置信度会随样本量与离散度自动降低。")
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: 动作

    private func load() {
        let service = PredictionService(db: app.db)
        predictions = (try? service.allPredictions()) ?? []
        track = try? service.trackRecord()
        var map: [String: PredictionActual] = [:]
        for a in ((try? PredictionRepo(db: app.db).fetchAllActuals()) ?? []) {
            map[a.predictionId] = a
        }
        actualMap = map
    }

    private func predict() {
        guard !running else { return }
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else {
            errorText = "请填写计划发布的作品标题"
            return
        }
        let topics = topicsText
            .split(whereSeparator: { " #、,，\n".contains($0) })
            .map(String.init)
            .filter { !$0.isEmpty }
        let draft = PredictionDraft(
            title: trimmedTitle, topics: topics, publishTime: publishTime,
            durationSec: duration, scene: scene, emotion: emotion, scriptId: nil
        )
        running = true
        errorText = nil
        result = nil
        Task {
            do {
                let record = try await PredictionService(db: app.db).predict(draft: draft)
                result = record
                expandedBasis = false
                app.showToast("预测区间已生成")
                load()
            } catch {
                errorText = error.localizedDescription
            }
            running = false
        }
    }
}
