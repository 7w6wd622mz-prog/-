import SwiftUI
import PhotosUI

private struct BatchCalibration {
    let targetId: String
    let outcome: CalibrationOutcome
}

private struct BatchTarget {
    let id: String
    let label: String
    let screenIds: [String]
    let screenType: String
    let values: [String: String]
    let confidences: [String: Double]
    let allowedKeys: Set<String>
}

struct ImportView: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var outcomes: [ScreenshotParseOutcome] = []
    @State private var currentIndex = 0
    @State private var processing = false
    @State private var processingText = ""
    @State private var errorText: String?
    @State private var fieldValues: [String: String] = [:]
    @State private var screenType = "unknown"
    @State private var saving = false
    @State private var doneCount = 0
    @State private var calibrating = false
    @State private var calibratingBatch = false
    @State private var calibrationSummary: String?
    @State private var batchCalibration: BatchCalibration?

    private var currentOutcome: ScreenshotParseOutcome? {
        guard currentIndex >= 0, currentIndex < outcomes.count else { return nil }
        return outcomes[currentIndex]
    }

    /// 把一次识别结果转成合并分析输入（支持作品类与粉丝类）
    private func batchInput(from outcome: ScreenshotParseOutcome) -> ScreenshotBatchMerger.Input {
        let isCurrent = outcome.record.id == currentOutcome?.record.id
        var values: [String: String] = [:]
        var confidences: [String: Double] = [:]
        var ambiguities: [String: Int] = [:]
        for f in outcome.fields {
            let v: String
            if isCurrent, let edited = fieldValues[f.fieldKey] {
                v = edited
            } else if f.ambiguity == 2 {
                v = f.confirmedValue ?? ""
            } else {
                v = f.confirmedValue ?? f.parsedValue ?? f.rawValue ?? ""
            }
            values[f.fieldKey] = v.trimmingCharacters(in: .whitespacesAndNewlines)
            confidences[f.fieldKey] = f.confidence
            ambiguities[f.fieldKey] = f.ambiguity
        }
        return ScreenshotBatchMerger.Input(screenshotId: outcome.record.id, screenType: outcome.screenType,
                                           values: values, fieldConfidences: confidences, ambiguities: ambiguities)
    }

    /// 本次选择里所有截图的字段值（当前正在核对的那张以输入框里的编辑值为准）
    private var allInputs: [ScreenshotBatchMerger.Input] {
        outcomes.map { batchInput(from: $0) }
    }

    /// 一次选了 2 张及以上作品类截图（单作品数据 / 作品分析）时，给出合并分析方案
    private var batchPlan: ScreenshotBatchMerger.Plan? {
        let inputs = allInputs
        guard inputs.count >= 2 else { return nil }
        let plan = ScreenshotBatchMerger.plan(inputs: inputs)
        return plan.canMerge ? plan : nil
    }

    /// 叠加 AI 校准结果后的展示/保存用计划
    private var displayPlan: ScreenshotBatchMerger.Plan? {
        guard let plan = batchPlan else { return nil }
        guard let cal = batchCalibration else { return plan }
        return plan.applying(calibration: cal.outcome, targetId: cal.targetId)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                pickerCard
                if processing {
                    LoadBanner(text: processingText)
                }
                if let errorText = errorText, !errorText.isEmpty {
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
                if let plan = displayPlan {
                    batchCard(plan)
                }
                if let outcome = currentOutcome {
                    confirmCard(outcome)
                } else if !processing && doneCount > 0 {
                    EmptyStateView(icon: "checkmark.seal.fill", title: "已处理 \(doneCount) 张截图", message: "可以在「作品」列表查看识别后的作品数据。")
                    Button {
                        dismiss()
                    } label: {
                        Text("返回作品列表")
                    }
                    .buttonStyle(PrimaryButtonStyle())
                }
            }
            .padding(16)
            .padding(.bottom, 30)
        }
        .screenBackground()
        .navigationTitle("截图识别")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: pickerItems) { items in
            process(items)
        }
    }

    private var pickerCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.system(size: 22))
                        .foregroundStyle(Theme.purpleLight)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("选择抖音截图")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.textPrimary)
                        Text("支持 5 类真实截图：单作品数据详情、作品分析（前几个作品）、粉丝分析、粉丝画像、粉丝兴趣；也兼容账号主页与评论区。一次可多选：单作品数据的三张分屏（标题/流量、平均播放时长与涨粉、脱粉等）会自动合并为同一条作品并填入指标，粉丝分析/画像/兴趣的同类型多张截图也会合并互补。先本地 Vision OCR + 规则解析并显示识别置信度，配置 DeepSeek 后还可点击「AI 校准置信度」复核；发送给接口的只有识别出的文字，不发送原图。")
                            .font(.caption2)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                PhotosPicker(selection: $pickerItems, maxSelectionCount: 8, matching: .images) {
                    Label("从相册选择截图", systemImage: "plus.square.on.square")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Theme.purpleGradient, in: RoundedRectangle(cornerRadius: 14))
                }
                .disabled(processing)
            }
        }
    }

    // MARK: 多图合并分析

    private func pctText(_ c: Double) -> String { ScreenshotCalibration.percentText(c) }
    private func confColor(_ c: Double) -> Color {
        c >= 0.85 ? Theme.green : (c >= 0.70 ? Theme.amber : Theme.red)
    }

    private func batchCard(_ plan: ScreenshotBatchMerger.Plan) -> some View {
        let workCount = plan.groups.count
        let fanCount = plan.fanGroups.count
        var subtitleParts: [String] = []
        if workCount > 0 { subtitleParts.append("\(workCount) 条作品") }
        if fanCount > 0 { subtitleParts.append("\(fanCount) 组粉丝数据") }
        let subtitle = "\(plan.mergedScreenshotIds.count) 张截图 → " + subtitleParts.joined(separator: " + ") + "，自动合并并补齐空缺字段"
        let saveTitle: String
        if workCount > 0 && fanCount > 0 {
            saveTitle = "合并保存 \(workCount) 条作品 + \(fanCount) 组粉丝数据"
        } else if workCount > 0 {
            saveTitle = "合并保存 \(workCount) 条作品"
        } else {
            saveTitle = "合并保存 \(fanCount) 组粉丝数据"
        }
        let target = batchTarget(plan)
        return GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(title: "多图合并分析", subtitle: subtitle)
                Text("同一作品的数据分散在多张截图（含只有指标、没有标题的分屏）时会自动归为一条；粉丝分析 / 粉丝画像 / 粉丝兴趣的同类型多张截图也会合并互补。保存时与已有数据非破坏合并，不会清空原有指标。")
                    .font(.caption2)
                    .foregroundStyle(Theme.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(plan.groups) { group in
                    batchGroupRow(group)
                }
                ForEach(plan.fanGroups) { group in
                    batchFanGroupRow(group)
                }
                if plan.filledGapCount > 0 {
                    Text("跨截图补齐空缺 \(plan.filledGapCount) 项")
                        .font(.caption2)
                        .foregroundStyle(Theme.green)
                }
                if !plan.otherScreenshotIds.isEmpty {
                    Text("还有 \(plan.otherScreenshotIds.count) 张截图未匹配到合并组，可在下方逐张确认保存")
                        .font(.caption2)
                        .foregroundStyle(Theme.amber)
                }
                if target != nil {
                    Button {
                        calibrateBatch(plan)
                    } label: {
                        Label(calibratingBatch ? "AI 校准中…" : "AI 校准置信度", systemImage: "sparkles")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.goldLight)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.bgSoft.opacity(0.9)))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.gold.opacity(0.45), lineWidth: 1))
                    }
                    .buttonStyle(PlainButtonStyle())
                    .disabled(calibratingBatch || saving)
                    .accessibilityIdentifier("batch_ai_calibrate")
                    if let cal = batchCalibration {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("AI 校准后综合置信度 \(pctText(cal.outcome.overallConfidence))（\(ScreenshotCalibration.level(cal.outcome.overallConfidence))）")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(confColor(cal.outcome.overallConfidence))
                            let detail = calibrationDetail(cal.outcome)
                            if !detail.isEmpty {
                                Text(detail)
                                    .font(.caption2)
                                    .foregroundStyle(Theme.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            if let note = cal.outcome.notes.first, !note.isEmpty {
                                Text("说明：\(note)")
                                    .font(.caption2)
                                    .foregroundStyle(Theme.textTertiary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .accessibilityIdentifier("batch_calibration_summary")
                    } else {
                        Text("可点击「AI 校准置信度」让 DeepSeek 只依据 OCR 文字复核数值、补齐漏识别字段并重新评估置信度（只发送文字，不发送原图）")
                            .font(.caption2)
                            .foregroundStyle(Theme.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Button {
                    saveMerged(plan)
                } label: {
                    Text(saving ? "正在保存…" : saveTitle)
                }
                .buttonStyle(PrimaryButtonStyle(disabled: saving || calibratingBatch))
                .disabled(saving || calibratingBatch)
                .accessibilityIdentifier("batch_merge_save")
            }
        }
    }

    private func batchGroupRow(_ group: ScreenshotBatchMerger.WorkGroup) -> some View {
        let pairs = group.metricPairs
        return VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .top, spacing: 6) {
                Text(group.title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(2)
                Spacer(minLength: 4)
                Text("\(group.sourceScreenshotIds.count) 张截图")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Theme.purpleLight)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Theme.purple.opacity(0.14)))
            }
            HStack(spacing: 6) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(confColor(group.confidence))
                Text("综合置信度 \(pctText(group.confidence))（\(ScreenshotCalibration.level(group.confidence))）")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(confColor(group.confidence))
                Text("· 完整度 \(Int((group.coverage * 100).rounded()))%")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.textTertiary)
            }
            if pairs.isEmpty {
                Text("未识别到指标，保存后可在作品详情里手动补充")
                    .font(.caption2)
                    .foregroundStyle(Theme.textTertiary)
            } else {
                Text(pairs.map { "\($0.label) \($0.value)" }.joined(separator: " · "))
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !group.missingMetricLabels.isEmpty {
                Text("仍缺：\(group.missingMetricLabels.joined(separator: "、"))")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.amber)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.bgDeep.opacity(0.45)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.cardStroke, lineWidth: 1))
    }

    private func batchFanGroupRow(_ group: ScreenshotBatchMerger.FanGroup) -> some View {
        let pairs = group.fieldPairs
        return VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .top, spacing: 6) {
                Text(group.kindLabel)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                Spacer(minLength: 4)
                Text("\(group.sourceScreenshotIds.count) 张截图")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Theme.goldLight)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Theme.gold.opacity(0.16)))
            }
            HStack(spacing: 6) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(confColor(group.confidence))
                Text("综合置信度 \(pctText(group.confidence))（\(ScreenshotCalibration.level(group.confidence))）")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(confColor(group.confidence))
                Text("· 完整度 \(Int((group.coverage * 100).rounded()))%")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.textTertiary)
            }
            if pairs.isEmpty {
                Text("未识别到粉丝数据，保存后可在体检页重新截图")
                    .font(.caption2)
                    .foregroundStyle(Theme.textTertiary)
            } else {
                Text(pairs.map { "\($0.label) \($0.value)" }.joined(separator: " · "))
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !group.missingLabels.isEmpty {
                Text("仍缺：\(group.missingLabels.joined(separator: "、"))")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.amber)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.bgDeep.opacity(0.45)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.gold.opacity(0.25), lineWidth: 1))
    }

    private func calibrationDetail(_ outcome: CalibrationOutcome) -> String {
        var parts: [String] = []
        if outcome.changedCount > 0 {
            let items = outcome.changedKeys.prefix(4).map { key -> String in
                guard let f = outcome.fields[key] else { return key }
                return "\(OCRService.fieldLabel(key)) \(f.previousValue ?? "空")→\(f.value)"
            }
            parts.append("修正 \(outcome.changedCount) 项：" + items.joined(separator: "、") + (outcome.changedCount > 4 ? " 等" : ""))
        }
        if outcome.fields.count > 0 {
            parts.append("复核 \(outcome.fields.count) 项")
        }
        return parts.joined(separator: " · ")
    }

    // MARK: 确认页

    private func confirmCard(_ outcome: ScreenshotParseOutcome) -> some View {
        let conf = ScreenshotCalibration.overall(screenshotFields: outcome.fields, values: fieldValues, screenType: screenType)
        let filledCount = outcome.fields.filter { f in
            let v = (fieldValues[f.fieldKey] ?? f.confirmedValue ?? f.parsedValue ?? f.rawValue ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return !v.isEmpty
        }.count
        return VStack(spacing: 14) {
            GlassCard {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("第 \(currentIndex + 1) / \(outcomes.count) 张 · 识别确认")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                        Spacer()
                        Text("请核对每个字段后再保存")
                            .font(.caption2)
                            .foregroundStyle(Theme.textTertiary)
                    }
                    if let image = OCRService.loadImage(relativePath: outcome.record.localPath) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .frame(maxHeight: 220)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.cardStroke, lineWidth: 1))
                            .frame(maxWidth: .infinity)
                    }
                    HStack(alignment: .center, spacing: 8) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 16))
                            .foregroundStyle(confColor(conf))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("分析置信度 \(pctText(conf))（\(ScreenshotCalibration.level(conf))）")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(confColor(conf))
                            Text("已填 \(filledCount) / \(outcome.fields.count) 个字段 · 综合字段置信度与必需字段完整度")
                                .font(.caption2)
                                .foregroundStyle(Theme.textTertiary)
                        }
                        Spacer(minLength: 4)
                        if calibrationSummary != nil {
                            Text("AI 校准")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(Theme.purpleLight)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Theme.purple.opacity(0.18)))
                        }
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.bgDeep.opacity(0.45)))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(confColor(conf).opacity(0.35), lineWidth: 1))
                    .accessibilityIdentifier("import_confidence_summary")
                    if let summary = calibrationSummary, !summary.isEmpty {
                        Text(summary)
                            .font(.caption2)
                            .foregroundStyle(Theme.green)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("import_calibration_summary")
                    }
                    HStack {
                        Text("截图类型")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                        Spacer()
                        Picker("截图类型", selection: $screenType) {
                            ForEach(OCRService.screenTypeLabels) { item in
                                Text(item.label).tag(item.id)
                            }
                            Text("未识别").tag("unknown")
                        }
                        .pickerStyle(.menu)
                        .tint(Theme.purpleLight)
                    }
                    if !outcome.warnings.isEmpty {
                        ForEach(outcome.warnings, id: \.self) { w in
                            Text("提示：\(w)")
                                .font(.caption2)
                                .foregroundStyle(Theme.amber)
                        }
                    }
                }
            }

            GlassCard {
                VStack(alignment: .leading, spacing: 12) {
                    SectionTitle(title: "识别结果", subtitle: "黄色表示模糊/歧义，灰色表示缺失；缺失字段留空不会填 0")
                    ForEach(outcome.fields) { field in
                        fieldRow(field)
                    }
                }
            }

            if let errorText = errorText, !errorText.isEmpty {
                Text(errorText).font(.caption).foregroundStyle(Theme.red)
            }

            VStack(spacing: 10) {
                Button {
                    calibrateCurrent()
                } label: {
                    Label(calibrating ? "AI 校准中…" : "AI 校准置信度", systemImage: "sparkles")
                }
                .buttonStyle(SecondaryButtonStyle())
                .disabled(calibrating || saving || processing)
                .accessibilityIdentifier("import_ai_calibrate")
                .help("让 DeepSeek 只依据本张截图 OCR 文字复核数值、补齐漏识别字段并重新评估置信度（只发送 OCR 文字，不发送原图）")

                Button {
                    confirmCurrent()
                } label: {
                    if saving {
                        Text("正在保存…")
                    } else {
                        Text("确认并保存")
                    }
                }
                .buttonStyle(PrimaryButtonStyle(disabled: saving))
                .disabled(saving)

                Button(role: .destructive) {
                    discardCurrent()
                } label: {
                    Text("丢弃这张截图")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(SecondaryButtonStyle())
            }
        }
    }

    private func fieldRow(_ field: ScreenshotField) -> some View {
        let key = field.fieldKey
        let binding = Binding<String>(
            get: { fieldValues[key] ?? "" },
            set: {
                fieldValues[key] = $0
                if batchCalibration != nil { batchCalibration = nil }
            }
        )
        let borderColor: Color = field.ambiguity == 2 ? Theme.textTertiary.opacity(0.5)
            : (field.ambiguity == 0 ? Theme.cardStroke : Theme.amber)

        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(OCRService.fieldLabel(key))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary)
                if field.ambiguity == 1 {
                    Text("模糊").font(.system(size: 9)).foregroundStyle(Theme.amber)
                        .padding(.horizontal, 5).padding(.vertical, 1)
                        .background(Capsule().fill(Theme.amber.opacity(0.18)))
                } else if field.ambiguity == 2 {
                    Text("未识别").font(.system(size: 9)).foregroundStyle(Theme.textTertiary)
                        .padding(.horizontal, 5).padding(.vertical, 1)
                        .background(Capsule().fill(Theme.textTertiary.opacity(0.18)))
                } else if field.ambiguity == 3 {
                    Text("有歧义").font(.system(size: 9)).foregroundStyle(Theme.amber)
                        .padding(.horizontal, 5).padding(.vertical, 1)
                        .background(Capsule().fill(Theme.amber.opacity(0.18)))
                }
                Spacer()
                let isAICalibrated = (field.issueNote ?? "").hasPrefix("AI 校准")
                if field.confidence > 0 {
                    Text(isAICalibrated ? "AI 校准 \(pctText(field.confidence))" : "置信 \(pctText(field.confidence))")
                        .font(.system(size: 9, weight: isAICalibrated ? .semibold : .regular))
                        .foregroundStyle(isAICalibrated ? Theme.purpleLight : confColor(field.confidence))
                }
            }
            TextField(field.ambiguity == 2 ? "未识别，可手动补充" : "请输入", text: binding)
                .font(.subheadline)
                .foregroundStyle(Theme.textPrimary)
                .autocorrectionDisabled()
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(RoundedRectangle(cornerRadius: 10).fill(Theme.bgSoft.opacity(0.9)))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(borderColor, lineWidth: 1))
            if let note = field.issueNote, !note.isEmpty {
                Text(note)
                    .font(.caption2)
                    .foregroundStyle((field.issueNote ?? "").hasPrefix("AI 校准") ? Theme.textSecondary
                        : (field.ambiguity == 2 ? Theme.textTertiary : Theme.amber))
            }
        }
    }

    // MARK: 处理逻辑

    private func process(_ items: [PhotosPickerItem]) {
        guard !items.isEmpty, !processing else { return }
        processing = true
        errorText = nil
        outcomes = []
        currentIndex = 0
        fieldValues = [:]
        doneCount = 0
        batchCalibration = nil
        calibrationSummary = nil
        calibrating = false
        calibratingBatch = false
        let settings = app.settings
        let db = app.db

        Task {
            let ai = AIService(db: db, settings: settings)
            var newOutcomes: [ScreenshotParseOutcome] = []
            var errors: [String] = []
            for (idx, item) in items.enumerated() {
                processingText = "正在识别第 \(idx + 1)/\(items.count) 张截图…"
                do {
                    guard let data = try await item.loadTransferable(type: Data.self) else {
                        errors.append("第 \(idx + 1) 张图片读取失败")
                        continue
                    }
                    let sha = OCRService.sha256Hex(data)
                    if let existing = try? ScreenshotRepo(db: db).fetchBySha(sha) {
                        errors.append("第 \(idx + 1) 张已导入过（\(OCRService.screenTypeLabel(existing.screenType))），已跳过避免重复")
                        continue
                    }
                    let outcome = try await OCRService.processScreenshot(
                        data: data, fileName: "screenshot-\(idx + 1).jpg", db: db, ai: ai
                    )
                    newOutcomes.append(outcome)
                } catch {
                    errors.append("第 \(idx + 1) 张识别失败：\(error.localizedDescription)")
                }
            }
            outcomes = newOutcomes
            currentIndex = 0
            if !errors.isEmpty {
                errorText = errors.joined(separator: "\n")
            }
            if !newOutcomes.isEmpty {
                prepareCurrent()
            }
            processing = false
            pickerItems = []
        }
    }

    private func prepareCurrent() {
        guard let outcome = currentOutcome else { return }
        screenType = outcome.screenType
        var values: [String: String] = [:]
        for f in outcome.fields {
            let v = f.confirmedValue ?? f.parsedValue ?? f.rawValue ?? ""
            values[f.fieldKey] = f.ambiguity == 2 ? (f.confirmedValue ?? "") : v
        }
        fieldValues = values
        errorText = nil
        calibrationSummary = nil
    }

    private func confirmCurrent() {
        guard let outcome = currentOutcome, !saving else { return }
        saving = true
        errorText = nil
        do {
            let result = try ScreenshotImporter.apply(
                db: app.db, screenshot: outcome.record, screenType: screenType,
                fields: outcome.fields, values: fieldValues
            )
            _ = try? KnowledgeService(db: app.db).rebuild()
            app.showToast(result.message)
            doneCount += 1
            advance()
        } catch {
            errorText = error.localizedDescription
        }
        saving = false
    }

    private func discardCurrent() {
        guard let outcome = currentOutcome else { return }
        try? ScreenshotRepo(db: app.db).delete(id: outcome.record.id)
        advance()
    }

    private func saveMerged(_ plan: ScreenshotBatchMerger.Plan) {
        guard !saving else { return }
        saving = true
        errorText = nil
        do {
            let result = try ScreenshotImporter.applyMergedPlan(db: app.db, plan: plan)
            _ = try? KnowledgeService(db: app.db).rebuild()
            app.showToast(result.message)
            let ids = Set(plan.mergedScreenshotIds)
            doneCount += ids.count
            outcomes.removeAll { ids.contains($0.record.id) }
            batchCalibration = nil
            calibrationSummary = nil
            if outcomes.isEmpty {
                currentIndex = 0
                fieldValues = [:]
                app.showToast("截图处理完成")
            } else {
                if currentIndex >= outcomes.count { currentIndex = outcomes.count - 1 }
                prepareCurrent()
            }
        } catch {
            errorText = error.localizedDescription
        }
        saving = false
    }

    // MARK: AI 校准置信度（只发送 OCR 文字，不发送原图）

    private func currentValues(for outcome: ScreenshotParseOutcome) -> [String: String] {
        let isCurrent = outcome.record.id == currentOutcome?.record.id
        var values: [String: String] = [:]
        for f in outcome.fields {
            let v: String
            if isCurrent, let edited = fieldValues[f.fieldKey] {
                v = edited
            } else if f.ambiguity == 2 {
                v = f.confirmedValue ?? ""
            } else {
                v = f.confirmedValue ?? f.parsedValue ?? f.rawValue ?? ""
            }
            values[f.fieldKey] = v.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return values
    }

    private func currentConfidences(for outcome: ScreenshotParseOutcome) -> [String: Double] {
        var map: [String: Double] = [:]
        for f in outcome.fields { map[f.fieldKey] = f.confidence }
        return map
    }

    private func calibrateCurrent() {
        guard let outcome = currentOutcome, !calibrating, !saving else { return }
        guard app.settings.isConfigured else {
            errorText = AIError.notConfigured.localizedDescription
            return
        }
        calibrating = true
        errorText = nil
        calibrationSummary = nil
        let idx = currentIndex
        let vals = currentValues(for: outcome)
        let confs = currentConfidences(for: outcome)
        let type = screenType
        let screen = CalibrationScreenInput(id: outcome.record.id, screenType: type,
                                            ocrText: outcome.record.ocrText ?? "", values: vals, confidences: confs)
        let ai = AIService(db: app.db, settings: app.settings)
        let label = "第 \(idx + 1) 张 · \(OCRService.screenTypeLabel(type))"
        Task {
            do {
                let res = try await ScreenshotCalibrationService.calibrate(
                    ai: ai, screens: [screen], currentValues: vals, confidences: confs,
                    allowedKeys: nil, targetLabel: label
                )
                applySingleCalibration(res, at: idx)
            } catch {
                errorText = error.localizedDescription
            }
            calibrating = false
        }
    }

    private func applySingleCalibration(_ res: CalibrationOutcome, at idx: Int) {
        guard idx >= 0, idx < outcomes.count else { return }
        let old = outcomes[idx]
        var fields = old.fields
        for i in fields.indices {
            let key = fields[i].fieldKey
            guard let cal = res.fields[key] else { continue }
            fields[i].confidence = cal.confidence
            fields[i].parsedValue = cal.value
            fields[i].confirmedValue = cal.value
            fields[i].isConfirmed = true
            fields[i].ambiguity = 0
            if key == "avg_watch_time" {
                fields[i].normalizedNum = ScreenshotParser.parseDurationSeconds(cal.value)
            } else {
                fields[i].normalizedNum = ScreenshotParser.parseNumber(cal.value)
            }
            if cal.changed {
                let prev = cal.previousValue ?? ""
                fields[i].rawValue = prev.isEmpty ? fields[i].rawValue : prev
                let reason = cal.reason.map { "（\($0)）" } ?? ""
                fields[i].issueNote = "AI 校准：原 \(prev.isEmpty ? "空" : prev) → \(cal.value)\(reason)"
            } else {
                let reason = cal.reason.map { "（\($0)）" } ?? ""
                fields[i].issueNote = "AI 校准确认\(reason)"
            }
        }
        for (key, cal) in res.fields where !fields.contains(where: { $0.fieldKey == key }) {
            let reason = cal.reason.map { "（\($0)）" } ?? ""
            let num: Double? = key == "avg_watch_time"
                ? ScreenshotParser.parseDurationSeconds(cal.value)
                : ScreenshotParser.parseNumber(cal.value)
            fields.append(ScreenshotField(id: ID.new(), screenshotId: old.record.id, fieldKey: key,
                                          rawValue: cal.previousValue, parsedValue: cal.value,
                                          normalizedNum: num, confidence: cal.confidence, ambiguity: 0,
                                          issueNote: "AI 校准新增\(reason)", confirmedValue: cal.value,
                                          isConfirmed: true, bboxJson: nil))
        }
        outcomes[idx] = ScreenshotParseOutcome(record: old.record, fields: fields, warnings: old.warnings,
                                               candidates: old.candidates, screenType: old.screenType)
        if idx == currentIndex {
            var values: [String: String] = [:]
            for f in fields { values[f.fieldKey] = f.confirmedValue ?? f.parsedValue ?? f.rawValue ?? "" }
            fieldValues = values
        }
        var summary = "AI 校准完成：置信度 \(pctText(res.overallConfidence))（\(ScreenshotCalibration.level(res.overallConfidence))）"
        if res.changedCount > 0 { summary += " · 更新 \(res.changedCount) 项" }
        if res.filledCount > 0 { summary += "（其中补齐 \(res.filledCount) 项）" }
        if let note = res.notes.first, !note.isEmpty { summary += " · \(note)" }
        calibrationSummary = summary
    }

    private func batchTarget(_ plan: ScreenshotBatchMerger.Plan) -> BatchTarget? {
        if plan.groups.count == 1 && plan.fanGroups.isEmpty {
            let g = plan.groups[0]
            return BatchTarget(id: g.id, label: "作品《\(g.title)》", screenIds: g.sourceScreenshotIds,
                               screenType: "work_detail", values: g.valueDictionary,
                               confidences: g.fieldConfidences, allowedKeys: ScreenshotBatchMerger.workAllowedKeys)
        }
        if plan.groups.isEmpty && plan.fanGroups.count == 1 {
            let fg = plan.fanGroups[0]
            var keys = Set(ScreenshotBatchMerger.fanKeys(for: fg.screenType))
            for k in fg.values.keys { keys.insert(k) }
            return BatchTarget(id: fg.id, label: fg.kindLabel, screenIds: fg.sourceScreenshotIds,
                               screenType: fg.screenType, values: fg.values,
                               confidences: fg.fieldConfidences, allowedKeys: keys)
        }
        return nil
    }

    private func calibrateBatch(_ plan: ScreenshotBatchMerger.Plan) {
        guard !calibratingBatch, !saving, let target = batchTarget(plan) else { return }
        guard app.settings.isConfigured else {
            errorText = AIError.notConfigured.localizedDescription
            return
        }
        calibratingBatch = true
        errorText = nil
        batchCalibration = nil
        let screens: [CalibrationScreenInput] = target.screenIds.compactMap { sid in
            guard let o = outcomes.first(where: { $0.record.id == sid }) else { return nil }
            return CalibrationScreenInput(id: sid, screenType: o.screenType, ocrText: o.record.ocrText ?? "",
                                          values: currentValues(for: o), confidences: currentConfidences(for: o))
        }
        let ai = AIService(db: app.db, settings: app.settings)
        Task {
            do {
                let res = try await ScreenshotCalibrationService.calibrate(
                    ai: ai, screens: screens, currentValues: target.values,
                    confidences: target.confidences, allowedKeys: target.allowedKeys,
                    targetLabel: target.label
                )
                applyBatchCalibration(res, target: target)
                batchCalibration = BatchCalibration(targetId: target.id, outcome: res)
            } catch {
                errorText = error.localizedDescription
            }
            calibratingBatch = false
        }
    }

    private func applyBatchCalibration(_ res: CalibrationOutcome, target: BatchTarget) {
        let sourceIds = Set(target.screenIds)
        for idx in outcomes.indices where sourceIds.contains(outcomes[idx].record.id) {
            let old = outcomes[idx]
            var fields = old.fields
            for i in fields.indices {
                let key = fields[i].fieldKey
                guard let cal = res.fields[key] else { continue }
                fields[i].confidence = cal.confidence
                fields[i].parsedValue = cal.value
                fields[i].confirmedValue = cal.value
                fields[i].isConfirmed = true
                fields[i].ambiguity = 0
                fields[i].normalizedNum = key == "avg_watch_time"
                    ? ScreenshotParser.parseDurationSeconds(cal.value)
                    : ScreenshotParser.parseNumber(cal.value)
                if cal.changed {
                    let prev = cal.previousValue ?? ""
                    let reason = cal.reason.map { "（\($0)）" } ?? ""
                    fields[i].issueNote = "AI 校准：原 \(prev.isEmpty ? "空" : prev) → \(cal.value)\(reason)"
                } else {
                    let reason = cal.reason.map { "（\($0)）" } ?? ""
                    fields[i].issueNote = "AI 校准确认\(reason)"
                }
            }
            outcomes[idx] = ScreenshotParseOutcome(record: old.record, fields: fields, warnings: old.warnings,
                                                   candidates: old.candidates, screenType: old.screenType)
        }
        if let cur = currentOutcome, sourceIds.contains(cur.record.id) {
            var values: [String: String] = [:]
            for f in cur.fields { values[f.fieldKey] = f.confirmedValue ?? f.parsedValue ?? f.rawValue ?? "" }
            fieldValues = values
        }
    }

    private func advance() {
        if currentIndex >= 0 && currentIndex < outcomes.count {
            outcomes.remove(at: currentIndex)
        }
        calibrationSummary = nil
        if outcomes.isEmpty {
            currentIndex = 0
            fieldValues = [:]
            if doneCount > 0 {
                app.showToast("截图处理完成")
            }
        } else {
            if currentIndex >= outcomes.count { currentIndex = outcomes.count - 1 }
            prepareCurrent()
        }
    }
}
