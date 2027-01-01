import SwiftUI

/// 预测记录回填页：直接在预测记录里填写实际表现，不依赖作品详情页或已录入的快照。
/// 已回填的记录可再次进入修改，覆盖同一条回填结果。
struct PredictionBackfillView: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss

    let prediction: PredictionRecord

    @State private var playsText = ""
    @State private var likesText = ""
    @State private var commentsText = ""
    @State private var sharesText = ""
    @State private var followersText = ""
    @State private var errorText: String?
    @State private var loaded = false
    @State private var existingActual: PredictionActual?

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                predictionCard
                formCard
                if let errorText = errorText {
                    GlassCard {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(Theme.amber)
                            Text(errorText)
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                Button {
                    save()
                } label: {
                    Text(existingActual == nil ? "保存回填" : "更新回填")
                }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("backfill_save")
                noteCard
            }
            .padding(16)
            .padding(.bottom, 30)
        }
        .screenBackground()
        .navigationTitle("填写回填数据")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { loadExisting() }
    }

    // MARK: 预测摘要

    private var predictionCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(title: "本次预测", subtitle: "发布后按实际数据回填，对比区间命中与误差")
                Text(draftTitle)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                if let copy = draftCopy {
                    Text("文案：\(copy.replacingOccurrences(of: "\n", with: " "))")
                        .font(.caption2)
                        .foregroundStyle(Theme.textTertiary)
                        .lineLimit(3)
                }
                Text("预测播放 \(formatNumber(prediction.playsLow)) ~ \(formatNumber(prediction.playsHigh))")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.gold)
                HStack(spacing: 12) {
                    infoPill("同类样本", "\(prediction.sampleSize) 条")
                    infoPill("置信度", String(format: "%.2f", prediction.confidence))
                    if let score = copyScore {
                        infoPill("文案综合", "\(score)/100")
                    }
                }
                if let actual = existingActual {
                    Text("已回填于 \(formatDate(actual.settledAt, format: "yyyy-MM-dd HH:mm"))，修改后保存会重新计算命中与误差。")
                        .font(.caption2)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    // MARK: 回填表单

    private var formCard: some View {
        GlassCard {
            VStack(spacing: 14) {
                SectionTitle(title: "实际表现", subtitle: "只有实际播放量必填；其余留空也能回填")
                LabeledField(label: "实际播放（必填）", text: $playsText, placeholder: "例如 9200 或 1.2万", keyboard: .numbersAndPunctuation)
                if let hint = playsHint {
                    HStack(spacing: 6) {
                        Image(systemName: hint.ok ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                            .font(.caption2)
                            .foregroundStyle(hint.ok ? Theme.green : Theme.amber)
                        Text(hint.text)
                            .font(.caption2)
                            .foregroundStyle(hint.ok ? Theme.green : Theme.amber)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                LabeledField(label: "实际点赞（可选）", text: $likesText, placeholder: "例如 3200", keyboard: .numbersAndPunctuation)
                LabeledField(label: "实际评论（可选）", text: $commentsText, placeholder: "例如 260", keyboard: .numbersAndPunctuation)
                LabeledField(label: "实际分享（可选）", text: $sharesText, placeholder: "例如 180", keyboard: .numbersAndPunctuation)
                LabeledField(label: "实际涨粉（可选）", text: $followersText, placeholder: "例如 410", keyboard: .numbersAndPunctuation)
            }
        }
    }

    private var noteCard: some View {
        GlassCard {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "info.circle.fill")
                    .foregroundStyle(Theme.textSecondary)
                    .font(.caption)
                Text("回填只用于评估预测准确度与校准区间系数，不会修改作品或账号数据。可填 9200、9,200 或 1.2万 这类写法；填写的指标越全，命中与误差统计越完整。")
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: 辅助

    private var draftTitle: String {
        JSONCoding.decode(PredictionDraft.self, from: prediction.draftJson)?.title ?? "未命名预测"
    }

    private var draftCopy: String? {
        guard let copy = JSONCoding.decode(PredictionDraft.self, from: prediction.draftJson)?.copyText,
              !copy.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return copy
    }

    private var copyScore: Int? {
        let dict = AnalysisService.parseDict(prediction.basisJson)
        guard let copy = dict["copy"] as? [String: Any] else { return nil }
        return (copy["score"] as? NSNumber)?.intValue
    }

    private var playsHint: (text: String, ok: Bool)? {
        guard let value = PredictionService.parseCountInput(playsText),
              let low = prediction.playsLow, let high = prediction.playsHigh else { return nil }
        if value >= low && value <= high {
            return ("落在预测区间内（\(formatNumber(low)) ~ \(formatNumber(high))）", true)
        }
        if value > high {
            return ("高于预测区间上限 \(formatNumber(high))，将按 over 记录偏差", false)
        }
        return ("低于预测区间下限 \(formatNumber(low))，将按 under 记录偏差", false)
    }

    private func infoPill(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.caption.weight(.bold))
                .foregroundStyle(Theme.textPrimary)
            Text(label)
                .font(.caption2)
                .foregroundStyle(Theme.textTertiary)
        }
    }

    private func loadExisting() {
        guard !loaded else { return }
        loaded = true
        guard let actual = try? PredictionRepo(db: app.db).actual(predictionId: prediction.id) else { return }
        existingActual = actual
        let dict = AnalysisService.parseDict(actual.actualJson)
        func value(_ key: String) -> Int? { (dict[key] as? NSNumber)?.intValue }
        playsText = value("plays").map(String.init) ?? ""
        likesText = value("likes").map(String.init) ?? ""
        commentsText = value("comments").map(String.init) ?? ""
        sharesText = value("shares").map(String.init) ?? ""
        followersText = value("followers_gained").map(String.init) ?? ""
    }

    private func save() {
        errorText = nil
        let playsTrim = playsText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !playsTrim.isEmpty else {
            errorText = "请填写实际播放量"
            return
        }
        guard let plays = PredictionService.parseCountInput(playsTrim) else {
            errorText = "实际播放量格式不正确，可填 9200、9,200 或 1.2万"
            return
        }
        do {
            let metrics = PredictionMetrics(
                plays: plays,
                likes: try parseOptional(likesText, "实际点赞"),
                comments: try parseOptional(commentsText, "实际评论"),
                shares: try parseOptional(sharesText, "实际分享"),
                followersGained: try parseOptional(followersText, "实际涨粉")
            )
            _ = try PredictionService(db: app.db).settleManual(predictionId: prediction.id, metrics: metrics)
            app.showToast(existingActual == nil ? "已回填，预测误差已记录" : "回填已更新，误差已重新计算")
            dismiss()
        } catch {
            errorText = error.localizedDescription
        }
    }

    private func parseOptional(_ text: String, _ label: String) throws -> Int? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        guard let value = PredictionService.parseCountInput(trimmed) else {
            throw ServiceError.invalidInput("\(label)格式不正确，可填 9200、9,200 或 1.2万")
        }
        return value
    }
}
