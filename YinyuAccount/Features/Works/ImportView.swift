import SwiftUI
import PhotosUI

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

    private var currentOutcome: ScreenshotParseOutcome? {
        guard currentIndex >= 0, currentIndex < outcomes.count else { return nil }
        return outcomes[currentIndex]
    }

    /// 本次选择里所有「作品类」截图的字段值（当前正在核对的那张以输入框里的编辑值为准）
    private var workInputs: [ScreenshotBatchMerger.Input] {
        var inputs: [ScreenshotBatchMerger.Input] = []
        for outcome in outcomes {
            guard ScreenshotBatchMerger.isWorkType(outcome.screenType) else { continue }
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
            inputs.append(ScreenshotBatchMerger.Input(screenshotId: outcome.record.id,
                                                      screenType: outcome.screenType, values: values))
        }
        return inputs
    }

    /// 一次选了 2 张及以上作品类截图（单作品数据 / 作品分析）时，给出合并分析方案
    private var batchPlan: ScreenshotBatchMerger.Plan? {
        let inputs = workInputs
        guard inputs.count >= 2 else { return nil }
        let plan = ScreenshotBatchMerger.plan(inputs: inputs)
        return plan.canMerge ? plan : nil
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
                if let plan = batchPlan {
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
                        Text("支持 5 类真实截图：单作品数据详情、作品分析（前几个作品）、粉丝分析、粉丝画像、粉丝兴趣；也兼容账号主页与评论区。一次可选多张：同一条作品的数据分散在多张截图（如列表 + 详情、上下两屏）时会自动合并为一条并补齐空缺字段，保存时与已有作品数据合并、不会清空原有指标。先本地 Vision OCR + 规则解析（不联网也能识别），配置 DeepSeek 后再补充结构化；发送给接口的只有识别出的文字，不发送原图。")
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

    private func batchCard(_ plan: ScreenshotBatchMerger.Plan) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(title: "多图合并分析",
                             subtitle: "\(plan.mergedScreenshotIds.count) 张作品截图 → \(plan.groups.count) 条作品，同一作品自动合并并补齐空缺字段")
                Text("同一作品的数据分散在多张截图时，会按「标题 / 发布时间」自动归为一条，各图非空字段互补；保存时与已有作品数据合并，不会清空原有指标。")
                    .font(.caption2)
                    .foregroundStyle(Theme.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(plan.groups) { group in
                    batchGroupRow(group)
                }
                if plan.filledGapCount > 0 {
                    Text("跨截图补齐空缺指标 \(plan.filledGapCount) 项")
                        .font(.caption2)
                        .foregroundStyle(Theme.green)
                }
                Button {
                    saveMerged(plan)
                } label: {
                    Text(saving ? "正在保存…" : "合并保存 \(plan.groups.count) 条作品")
                }
                .buttonStyle(PrimaryButtonStyle(disabled: saving))
                .disabled(saving)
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
                    .foregroundStyle(Theme.textTertiary)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.bgDeep.opacity(0.45)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.cardStroke, lineWidth: 1))
    }

    // MARK: 确认页

    private func confirmCard(_ outcome: ScreenshotParseOutcome) -> some View {
        VStack(spacing: 14) {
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
            set: { fieldValues[key] = $0 }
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
                if field.confidence > 0 {
                    Text("置信 \(String(format: "%.0f%%", field.confidence * 100))")
                        .font(.system(size: 9))
                        .foregroundStyle(Theme.textTertiary)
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
                    .foregroundStyle(field.ambiguity == 2 ? Theme.textTertiary : Theme.amber)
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
            let result = try ScreenshotImporter.applyMergedWorkGroups(
                db: app.db, groups: plan.groups, screenshotIds: plan.mergedScreenshotIds
            )
            _ = try? KnowledgeService(db: app.db).rebuild()
            app.showToast(result.message)
            let ids = Set(plan.mergedScreenshotIds)
            doneCount += ids.count
            outcomes.removeAll { ids.contains($0.record.id) }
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

    private func advance() {
        if currentIndex >= 0 && currentIndex < outcomes.count {
            outcomes.remove(at: currentIndex)
        }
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
