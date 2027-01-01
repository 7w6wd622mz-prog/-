import SwiftUI
import UIKit

struct StudioView: View {
    @EnvironmentObject private var app: AppState

    @State private var mode = 0                    // 0 灵感扩展 / 1 直接创作 / 2 AI 文案库
    @State private var seed = ""
    @State private var constraints = ""
    @State private var directions: [InspirationOption] = []
    @State private var sessionId: String?
    @State private var expanding = false
    @State private var inspirationError: String?
    @State private var memorySummary = "账号记忆读取中…"

    @State private var theme = ""
    @State private var scene = Scene.clingyPuppy.rawValue
    @State private var emotion = EmotionTag.cute.rawValue
    @State private var duration = 45
    @State private var relation = ""
    @State private var intensity = "中等"
    @State private var openingStyle = OpeningStyle.dialogue.rawValue
    @State private var endingHook = ""
    @State private var targetAudience = ""
    @State private var generating = false
    @State private var generationError: String?
    @State private var generatedScript: Script?
    @State private var selectedOptionId: String?
    @State private var activeSessionId: String?

    private let durations = [15, 30, 45, 60, 90, 120]
    private let intensities = ["轻柔", "中等", "强烈"]

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                segmentPicker
                memoryBadge
                if mode == 0 { inspirationSection } else if mode == 1 { generatorSection } else { CopyLibraryPanel() }
                if let generationError = generationError {
                    Text(generationError).font(.caption).foregroundStyle(Theme.red)
                }
            }
            .padding(16)
            .padding(.bottom, 30)
        }
        .screenBackground()
        .navigationTitle("文案工坊")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                NavigationLink {
                    ScriptLibraryView()
                } label: {
                    Image(systemName: "books.vertical.fill")
                }
            }
        }
        .task(id: app.dataVersion) { loadMemorySummary() }
        .sheet(item: $generatedScript) { script in
            NavigationStack {
                ScriptResultView(scriptId: script.id)
            }
        }
    }

    private var segmentPicker: some View {
        HStack(spacing: 8) {
            segmentButton("灵感扩展", 0)
            segmentButton("直接创作", 1)
            segmentButton("文案库", 2)
        }
    }

    private func segmentButton(_ title: String, _ value: Int) -> some View {
        Button {
            mode = value
        } label: {
            Text(title)
                .font(.subheadline.weight(mode == value ? .semibold : .regular))
                .foregroundStyle(mode == value ? .white : Theme.textSecondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(RoundedRectangle(cornerRadius: 12).fill(mode == value ? AnyShapeStyle(Theme.purpleGradient) : AnyShapeStyle(Color.white.opacity(0.045))))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(mode == value ? Theme.gold.opacity(0.45) : Color.white.opacity(0.07), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var memoryBadge: some View {
        HStack(spacing: 8) {
            Image(systemName: "brain.head.profile").font(.caption).foregroundStyle(Theme.purpleLight)
            Text(memorySummary)
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
            Spacer()
            NavigationLink {
                KnowledgeBaseView()
            } label: {
                Text("查看")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.purpleLight)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 14).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.cardStroke, lineWidth: 1))
    }

    // MARK: 灵感扩展

    private var inspirationSection: some View {
        VStack(spacing: 14) {
            GlassCard {
                VStack(alignment: .leading, spacing: 12) {
                    SectionTitle(title: "灵感扩展模式", subtitle: "只输入一句话或几个关键词，AI 先结合账号历史数据确定方向，再给多个原创方案")
                    TextEditor(text: $seed)
                        .frame(minHeight: 86, maxHeight: 140)
                        .scrollContentBackground(.hidden)
                        .foregroundStyle(Theme.textPrimary)
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.bgSoft.opacity(0.9)))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.cardStroke, lineWidth: 1))
                        .overlay(alignment: .topLeading) {
                            if seed.isEmpty {
                                Text("例如：如果今天可以任性一次，我想让你陪我久一点")
                                    .font(.subheadline)
                                    .foregroundStyle(Theme.textTertiary)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 16)
                                    .allowsHitTesting(false)
                            }
                        }
                    LabeledField(label: "额外约束（可选）", text: $constraints, placeholder: "如：时长 45 秒、偏温柔、双人对话")
                    Button {
                        expand()
                    } label: {
                        if expanding {
                            HStack(spacing: 8) {
                                ProgressView().tint(.white)
                                Text("正在分析账号记忆并扩展…")
                            }
                        } else {
                            Text("扩展创作方向")
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle(disabled: expanding))
                    .disabled(expanding)
                    if let inspirationError = inspirationError {
                        Text(inspirationError).font(.caption).foregroundStyle(Theme.red)
                    }
                }
            }

            if !directions.isEmpty {
                HStack {
                    Text("AI 根据账号历史给出的方向")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Spacer()
                    Text("\(directions.count) 个方案")
                        .font(.caption)
                        .foregroundStyle(Theme.textTertiary)
                }
                ForEach(Array(directions.enumerated()), id: \.element.id) { pair in
                    directionCard(pair.element, index: pair.offset)
                        .appear(delay: Double(pair.offset) * 0.06)
                }
            } else if !expanding {
                EmptyStateView(icon: "sparkles", title: "等待灵感种子", message: "输入一句灵感，点击「扩展创作方向」。方向会基于已导入的历史作品与数据，而不是简单扩写同义词。")
            }
        }
    }

    private func directionCard(_ option: InspirationOption, index: Int) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 8) {
                    Text("方向 \(index + 1)")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7).padding(.vertical, 3)
                        .background(Theme.purpleGradient, in: Capsule())
                    Text(option.name)
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                    Spacer()
                    supportBadge(option.isDataBacked)
                }
                if !option.styleTags.isEmpty {
                    FlowLayout(spacing: 6) {
                        ForEach(option.styleTags, id: \.self) { tag in
                            TagChip(text: tag)
                        }
                    }
                }
                HStack(spacing: 12) {
                    metaItem("情绪", option.emotion.isEmpty ? "未标注" : option.emotion)
                    metaItem("关系", option.relation.isEmpty ? "未标注" : option.relation)
                    metaItem("建议时长", "\(option.suggestedDurationSec)秒")
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("推荐依据")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Theme.purpleLight)
                    Text(option.rationale)
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack {
                    Text("置信度 \(String(format: "%.2f", option.confidence))")
                        .font(.caption2)
                        .foregroundStyle(Theme.textTertiary)
                    Spacer()
                    Button {
                        useDirection(option, seedText: seed)
                    } label: {
                        Text("用这个方向创作")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(Theme.purpleGradient, in: RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func supportBadge(_ isDataBacked: Bool) -> some View {
        let text = isDataBacked ? "有账号数据支撑" : "通用建议"
        let color = isDataBacked ? Theme.green : Theme.amber
        return Text(text)
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(color)
            .padding(.horizontal, 7).padding(.vertical, 3)
            .background(Capsule().fill(color.opacity(0.15)))
    }

    private func metaItem(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label).font(.system(size: 9)).foregroundStyle(Theme.textTertiary)
            Text(value).font(.caption.weight(.semibold)).foregroundStyle(Theme.textSecondary)
        }
    }

    // MARK: 直接创作

    private var generatorSection: some View {
        VStack(spacing: 14) {
            GlassCard {
                VStack(spacing: 14) {
                    SectionTitle(title: "原创文案生成", subtitle: "输出标题、完整台词、语气节奏、封面文字、发布文案、话题与创作依据")
                    LabeledField(label: "主题 / 一句话灵感（必填）", text: $theme, placeholder: "例如：如果今天可以任性一次，我想让你陪我久一点")

                    pickerRow(title: "场景", value: $scene, options: Scene.allCases.map { $0.rawValue })
                    pickerRow(title: "情绪", value: $emotion, options: EmotionTag.allCases.map { $0.rawValue })
                    pickerRow(title: "时长（秒）", value: Binding(
                        get: { String(duration) },
                        set: { duration = Int($0) ?? 45 }
                    ), options: durations.map { String($0) })
                    pickerRow(title: "表达强度", value: $intensity, options: intensities)
                    pickerRow(title: "开头方式", value: $openingStyle, options: OpeningStyle.allCases.map { $0.rawValue })

                    LabeledField(label: "人物关系", text: $relation, placeholder: "如：年下弟弟 × 姐姐 / 双向暗恋")
                    LabeledField(label: "结尾互动", text: $endingHook, placeholder: "如：引导评论区说晚安")
                    LabeledField(label: "目标粉丝", text: $targetAudience, placeholder: "如：喜欢声控男友的成年用户")
                }
            }

            Button {
                generate()
            } label: {
                if generating {
                    HStack(spacing: 8) {
                        ProgressView().tint(.white)
                        Text("正在结合账号记忆创作…")
                    }
                } else {
                    Text("生成原创文案")
                }
            }
            .buttonStyle(PrimaryButtonStyle(disabled: generating))
            .disabled(generating)
        }
    }

    private func pickerRow(title: String, value: Binding<String>, options: [String]) -> some View {
        HStack {
            Text(title).font(.caption).foregroundStyle(Theme.textSecondary)
            Spacer()
            Picker(title, selection: value) {
                ForEach(options, id: \.self) { Text($0).tag($0) }
            }
            .pickerStyle(.menu)
            .tint(Theme.purpleLight)
        }
    }

    // MARK: 动作

    private func loadMemorySummary() {
        do {
            let memory = try StudioService(db: app.db).buildMemory()
            let activeCount = memory.knowledge.count
            if memory.hasEnoughData {
                memorySummary = "账号记忆：已载入 \(activeCount) 条有效经验 · 历史样本充足"
            } else {
                memorySummary = "账号记忆：\(activeCount) 条经验 · 历史样本不足 5 条，创作将标注「通用建议」"
            }
        } catch {
            memorySummary = "账号记忆读取失败"
        }
    }

    private func expand() {
        guard !expanding else { return }
        let trimmed = seed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            inspirationError = "请先输入一句灵感或关键词"
            return
        }
        guard app.settings.isConfigured else {
            inspirationError = AIError.notConfigured.localizedDescription
            return
        }
        expanding = true
        inspirationError = nil
        directions = []
        Task {
            let ai = AIService(db: app.db, settings: app.settings)
            do {
                let (session, options) = try await StudioService(db: app.db).expandInspiration(
                    seed: trimmed, constraints: constraints, ai: ai
                )
                sessionId = session.id
                directions = options
            } catch {
                inspirationError = error.localizedDescription
            }
            expanding = false
        }
    }

    private func useDirection(_ option: InspirationOption, seedText: String) {
        if theme.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            theme = seedText
        }
        if let matchedScene = Scene.allCases.first(where: { option.name.contains($0.rawValue) }) {
            scene = matchedScene.rawValue
        } else if !option.emotion.isEmpty, let matchedEmotion = EmotionTag.allCases.first(where: { option.emotion.contains($0.rawValue) }) {
            emotion = matchedEmotion.rawValue
        }
        if let matchedEmotion = EmotionTag.allCases.first(where: { option.emotion.contains($0.rawValue) }) {
            emotion = matchedEmotion.rawValue
        }
        relation = option.relation
        if durations.contains(option.suggestedDurationSec) {
            duration = option.suggestedDurationSec
        }
        selectedOptionId = option.id
        activeSessionId = sessionId
        mode = 1
        app.showToast("已带入方向「\(option.name)」，点击生成原创文案")
    }

    private func generate() {
        guard !generating else { return }
        guard app.settings.isConfigured else {
            generationError = AIError.notConfigured.localizedDescription
            return
        }
        let trimmedTheme = theme.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTheme.isEmpty else {
            generationError = "请填写主题或一句话灵感"
            return
        }
        generating = true
        generationError = nil
        Task {
            let ai = AIService(db: app.db, settings: app.settings)
            do {
                let script = try await StudioService(db: app.db).generateScript(
                    theme: trimmedTheme, scene: scene, emotion: emotion, durationSec: duration,
                    relation: relation, intensity: intensity, openingStyle: openingStyle,
                    endingHook: endingHook, targetAudience: targetAudience,
                    sessionId: activeSessionId, optionId: selectedOptionId, ai: ai
                )
                generatedScript = script
            } catch {
                generationError = error.localizedDescription
            }
            generating = false
        }
    }
}

// MARK: - 文案结果页（含连续追问改写）

struct ScriptResultView: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss

    let scriptId: String
    @State private var script: Script?
    @State private var rewriteRequest = ""
    @State private var rewriting = false
    @State private var errorText: String?
    @State private var showVersions = false
    @State private var versions: [ScriptVersion] = []

    private let quickRequests = ["增强撒娇感", "情绪更温柔", "改成双人对话", "缩短到30秒", "延长到90秒", "降低套路感", "再来一版"]

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                if let script = script {
                    headerCard(script)
                    textCard(title: "完整配音台词", content: script.body, selectable: true)
                    if !script.performanceGuide.isEmpty {
                        textCard(title: "语气 / 停顿 / 节奏指导", content: script.performanceGuide)
                    }
                    infoCard(script)
                    rewriteCard
                    if let errorText = errorText {
                        Text(errorText).font(.caption).foregroundStyle(Theme.red)
                    }
                    actionRow(script)
                } else {
                    LoadBanner(text: "正在读取文案…")
                }
            }
            .padding(16)
            .padding(.bottom, 30)
        }
        .screenBackground()
        .navigationTitle("文案结果")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("完成") { dismiss() }
            }
        }
        .onAppear { load() }
        .sheet(isPresented: $showVersions) {
            NavigationStack {
                ScrollView {
                    VStack(spacing: 12) {
                        if versions.isEmpty {
                            EmptyStateView(icon: "clock.arrow.circlepath", title: "暂无历史版本", message: "每次改写都会留档在这里。")
                        }
                        ForEach(versions) { v in
                            GlassCard {
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Text("版本 \(v.versionNo)").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textPrimary)
                                        Spacer()
                                        Text(formatDate(v.createdAt, format: "MM-dd HH:mm")).font(.caption2).foregroundStyle(Theme.textTertiary)
                                    }
                                    Text(v.changeSummary.isEmpty ? "未填写修改说明" : v.changeSummary)
                                        .font(.caption)
                                        .foregroundStyle(Theme.textSecondary)
                                }
                            }
                        }
                    }
                    .padding(16)
                }
                .screenBackground()
                .navigationTitle("历史版本")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button("关闭") { showVersions = false }
                    }
                }
            }
        }
    }

    private func headerCard(_ script: Script) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                Text(script.title)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                HStack(spacing: 6) {
                    if !script.scene.isEmpty { TagChip(text: script.scene, selected: true) }
                    if !script.emotion.isEmpty { TagChip(text: script.emotion) }
                    TagChip(text: "\(script.durationSec)秒")
                    TagChip(text: script.source == "ai" ? "AI 生成" : "手动")
                }
            }
        }
    }

    private func textCard(title: String, content: String, selectable: Bool = false) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.purpleLight)
                Text(content)
                    .font(.system(size: 15))
                    .lineSpacing(6)
                    .foregroundStyle(Theme.textPrimary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func infoCard(_ script: Script) -> some View {
        VStack(spacing: 12) {
            if !script.coverText.isEmpty {
                GlassCard {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("封面文字").font(.caption.weight(.semibold)).foregroundStyle(Theme.purpleLight)
                        Text(script.coverText).font(.subheadline).foregroundStyle(Theme.textPrimary)
                    }
                }
            }
            if !script.publishCopy.isEmpty {
                GlassCard {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("发布文案").font(.caption.weight(.semibold)).foregroundStyle(Theme.purpleLight)
                        Text(script.publishCopy).font(.subheadline).foregroundStyle(Theme.textPrimary).textSelection(.enabled)
                    }
                }
            }
            if !script.topics.isEmpty {
                GlassCard {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("推荐话题").font(.caption.weight(.semibold)).foregroundStyle(Theme.purpleLight)
                        FlowLayout(spacing: 6) {
                            ForEach(script.topics, id: \.self) { topic in
                                TagChip(text: topic.hasPrefix("#") ? topic : "#\(topic)")
                            }
                        }
                    }
                }
            }
        }
    }

    private var rewriteCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(title: "连续追问改写", subtitle: "每次改写都会生成新版本，不覆盖历史")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(quickRequests, id: \.self) { req in
                            Button {
                                rewrite(req)
                            } label: {
                                TagChip(text: req)
                            }
                            .buttonStyle(.plain)
                            .disabled(rewriting)
                        }
                    }
                }
                HStack(spacing: 8) {
                    TextField("自定义改写要求", text: $rewriteRequest)
                        .foregroundStyle(Theme.textPrimary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Theme.bgSoft.opacity(0.9)))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.cardStroke, lineWidth: 1))
                    Button {
                        rewrite(rewriteRequest)
                    } label: {
                        if rewriting {
                            ProgressView().tint(Theme.purpleLight)
                        } else {
                            Text("改写")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)
                                .background(Theme.purpleGradient, in: RoundedRectangle(cornerRadius: 10))
                        }
                    }
                    .disabled(rewriting)
                }
            }
        }
    }

    private func actionRow(_ script: Script) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Button {
                    UIPasteboard.general.string = copyText(script)
                    app.showToast("已复制文案全文")
                } label: {
                    Text("复制全文").frame(maxWidth: .infinity)
                }
                .buttonStyle(SecondaryButtonStyle())
                Button {
                    toggleFavorite(script)
                } label: {
                    Text(script.isFavorite ? "取消收藏" : "收藏").frame(maxWidth: .infinity)
                }
                .buttonStyle(SecondaryButtonStyle())
                Button {
                    loadVersions()
                    showVersions = true
                } label: {
                    Text("历史版本").frame(maxWidth: .infinity)
                }
                .buttonStyle(SecondaryButtonStyle())
            }
        }
    }

    private func copyText(_ script: Script) -> String {
        var lines: [String] = [script.title, "", script.body, ""]
        if !script.performanceGuide.isEmpty { lines.append("【语气指导】\n\(script.performanceGuide)") }
        if !script.coverText.isEmpty { lines.append("【封面文字】\(script.coverText)") }
        if !script.publishCopy.isEmpty { lines.append("【发布文案】\(script.publishCopy)") }
        if !script.topics.isEmpty { lines.append(script.topics.map { $0.hasPrefix("#") ? $0 : "#\($0)" }.joined(separator: " ")) }
        return lines.joined(separator: "\n")
    }

    private func load() {
        script = try? ScriptRepo(db: app.db).fetch(id: scriptId)
    }

    private func rewrite(_ request: String) {
        let req = request.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !req.isEmpty else {
            errorText = "请输入改写要求或点击快捷标签"
            return
        }
        guard !rewriting else { return }
        guard app.settings.isConfigured else {
            errorText = AIError.notConfigured.localizedDescription
            return
        }
        guard let current = script else { return }
        rewriting = true
        errorText = nil
        Task {
            let ai = AIService(db: app.db, settings: app.settings)
            do {
                let updated = try await StudioService(db: app.db).rewriteScript(script: current, request: req, ai: ai)
                script = updated
                rewriteRequest = ""
                app.showToast("已改写并保存新版本")
            } catch {
                errorText = error.localizedDescription
            }
            rewriting = false
        }
    }

    private func toggleFavorite(_ script: Script) {
        let newValue = !script.isFavorite
        try? ScriptRepo(db: app.db).setFavorite(id: script.id, value: newValue)
        self.script?.isFavorite = newValue
        app.showToast(newValue ? "已收藏" : "已取消收藏")
    }

    private func loadVersions() {
        versions = (try? StudioService(db: app.db).versions(scriptId: scriptId)) ?? []
    }
}
