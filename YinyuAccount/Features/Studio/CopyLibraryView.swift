import SwiftUI
import UIKit

/// 文案库：根据历史作品、历史话题与内容方向让 AI 出一批参考文案，支持自行改写、复制、转脚本。
/// 作为「文案工坊」的第三分段使用（不自带 ScrollView）。
struct CopyLibraryPanel: View {
    @EnvironmentObject private var app: AppState

    @State private var insight: CopyLibraryInsight?
    @State private var drafts: [CopyDraft] = []
    @State private var count = 5
    @State private var focus = "延续爆款"
    @State private var extra = ""
    @State private var generating = false
    @State private var errorText: String?
    @State private var editingDraft: CopyDraft?
    @State private var showAllInsight = false

    private let counts = [3, 5, 8]
    private let focusOptions = ["延续爆款", "拓展新场景", "强化涨粉", "粉丝兴趣定制"]

    var body: some View {
        VStack(spacing: 14) {
            headerCard
            if let insight = insight {
                insightCard(insight)
            } else {
                noHistoryCard
            }
            generatorCard
            if let errorText = errorText {
                Text(errorText)
                    .font(.caption)
                    .foregroundStyle(Theme.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            draftsSection
        }
        .task(id: app.dataVersion) { load() }
        .sheet(item: $editingDraft) { draft in
            NavigationStack {
                CopyDraftEditorView(draft: draft) { load() }
            }
        }
    }

    // MARK: 顶部说明

    private var headerCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(title: "AI 文案库", subtitle: "根据历史作品、历史话题与内容方向，一次生成一批参考文案；每一条都可以自行改写成你自己的版本。")
                HStack(spacing: 6) {
                    Image(systemName: "lock.shield.fill").font(.system(size: 10)).foregroundStyle(Theme.green)
                    Text("只发送历史标题、话题与统计摘要给 DeepSeek，不上传截图原图")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.textTertiary)
                }
            }
        }
    }

    // MARK: 历史依据

    private func insightCard(_ insight: CopyLibraryInsight) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    Text("账号历史依据")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Spacer()
                    Text("\(insight.workCount) 条作品 · \(insight.topTopics.count) 个话题")
                        .font(.caption2)
                        .foregroundStyle(Theme.textTertiary)
                }
                if !insight.topTopics.isEmpty {
                    FlowLayout(spacing: 6) {
                        ForEach(insight.topTopics.prefix(showAllInsight ? 8 : 5)) { t in
                            TagChip(text: "#\(t.topic) ×\(t.count)")
                        }
                    }
                }
                if showAllInsight {
                    if !insight.topWorks.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("表现较好的历史作品")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(Theme.purpleLight)
                            ForEach(insight.topWorks.prefix(3), id: \.work.id) { item in
                                Text("· 《\(item.work.title)》 播放 \(formatNumber(item.snapshot?.plays ?? 0))")
                                    .font(.caption)
                                    .foregroundStyle(Theme.textSecondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                    if !insight.sceneLines.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("内容方向参考（按场景历史表现）")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(Theme.purpleLight)
                            ForEach(insight.sceneLines.prefix(3), id: \.self) { line in
                                Text("· " + line)
                                    .font(.caption)
                                    .foregroundStyle(Theme.textSecondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                    if !insight.fanLines.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("粉丝偏好")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(Theme.purpleLight)
                            ForEach(insight.fanLines.prefix(3), id: \.self) { line in
                                Text("· " + line)
                                    .font(.caption)
                                    .foregroundStyle(Theme.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
                Button {
                    withAnimation(Theme.motionEnabled ? .easeInOut(duration: 0.22) : nil) {
                        showAllInsight.toggle()
                    }
                } label: {
                    Text(showAllInsight ? "收起历史依据" : "展开全部历史依据")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.purpleLight)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var noHistoryCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 6) {
                Text("还没有可用的历史作品")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                Text("先在「作品」页导入作品截图或手动录入，把历史标题、话题和播放数据积累起来，AI 才能基于你的账号生成参考文案。")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: 生成控制

    private var generatorCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                Text("生成参考文案")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                HStack(spacing: 8) {
                    Text("条数").font(.caption).foregroundStyle(Theme.textSecondary)
                    ForEach(counts, id: \.self) { n in
                        Button {
                            count = n
                        } label: {
                            TagChip(text: "\(n) 条", selected: count == n)
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer()
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("侧重方向").font(.caption).foregroundStyle(Theme.textSecondary)
                    FlowLayout(spacing: 6) {
                        ForEach(focusOptions, id: \.self) { option in
                            Button {
                                focus = option
                            } label: {
                                TagChip(text: option, selected: focus == option)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                LabeledField(label: "补充要求（可选）", text: $extra, placeholder: "如：偏睡前哄睡、每条 30 秒内、结尾引导评论")
                Button {
                    generate()
                } label: {
                    if generating {
                        HStack(spacing: 8) {
                            ProgressView().tint(.white)
                            Text("正在结合历史作品写参考文案…")
                        }
                    } else {
                        Text("AI 生成参考文案")
                    }
                }
                .buttonStyle(PrimaryButtonStyle(disabled: generating || insight == nil))
                .disabled(generating || insight == nil)
                .accessibilityIdentifier("copy_generate")
                Text("生成后可逐条「改写」自行调整；满意的话可以复制，或「转脚本」继续用 AI 改写与配音。")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: 文案列表

    private var draftsSection: some View {
        VStack(spacing: 10) {
            if !drafts.isEmpty {
                HStack {
                    Text("参考文案")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Spacer()
                    Text("共 \(drafts.count) 条 · 草稿 \(drafts.filter { $0.status == "draft" }.count) · 可用 \(drafts.filter { $0.status == "ready" }.count)")
                        .font(.caption2)
                        .foregroundStyle(Theme.textTertiary)
                }
                ForEach(drafts) { draft in
                    draftCard(draft)
                }
            } else {
                EmptyStateView(
                    icon: "square.and.pencil",
                    title: "文案库还是空的",
                    message: "点击上方「AI 生成参考文案」，会根据你的历史作品、历史话题与粉丝偏好出 3~8 条不同方向的参考文案。"
                )
                .padding(.top, 8)
            }
        }
    }

    private func draftCard(_ draft: CopyDraft) -> some View {
        GlassCard(padding: 14) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Text(draft.direction.isEmpty ? "参考方向" : draft.direction)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Theme.goldLight)
                        .padding(.horizontal, 7).padding(.vertical, 3)
                        .background(Capsule().fill(Color.white.opacity(0.055)))
                        .overlay(Capsule().stroke(Theme.gold.opacity(0.32), lineWidth: 1))
                    Text(draft.statusLabel)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(statusColor(draft.status))
                        .padding(.horizontal, 7).padding(.vertical, 3)
                        .background(Capsule().fill(statusColor(draft.status).opacity(0.15)))
                    Spacer()
                    Button {
                        toggleFavorite(draft)
                    } label: {
                        Image(systemName: draft.isFavorite ? "star.fill" : "star")
                            .font(.caption)
                            .foregroundStyle(draft.isFavorite ? Theme.amber : Theme.textTertiary)
                    }
                    .buttonStyle(.plain)
                }
                Text(draft.title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .multilineTextAlignment(.leading)
                Text(draft.body)
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(4)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                if !draft.topics.isEmpty {
                    FlowLayout(spacing: 6) {
                        ForEach(draft.topics, id: \.self) { tag in
                            TagChip(text: tag)
                        }
                    }
                }
                if !draft.rationale.isEmpty {
                    Text("依据：\(draft.rationale)")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.textTertiary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 8) {
                    Button {
                        editingDraft = draft
                    } label: {
                        Text("改写")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.goldLight)
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(RoundedRectangle(cornerRadius: 9).fill(Color.white.opacity(0.06)))
                            .overlay(RoundedRectangle(cornerRadius: 9).stroke(Theme.gold.opacity(0.36), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("copy_draft_edit")
                    Button {
                        UIPasteboard.general.string = "\(draft.title)\n\n\(draft.body)\n\(draft.topics.joined(separator: " "))"
                        app.showToast("已复制参考文案")
                    } label: {
                        Text("复制")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.textPrimary)
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(RoundedRectangle(cornerRadius: 9).fill(Color.white.opacity(0.045)))
                            .overlay(RoundedRectangle(cornerRadius: 9).stroke(Color.white.opacity(0.08), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    Button {
                        convert(draft)
                    } label: {
                        Text(draft.status == "used" ? "再转脚本" : "转脚本")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.textPrimary)
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(RoundedRectangle(cornerRadius: 9).fill(Color.white.opacity(0.045)))
                            .overlay(RoundedRectangle(cornerRadius: 9).stroke(Color.white.opacity(0.08), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    Button {
                        delete(draft)
                    } label: {
                        Image(systemName: "trash")
                            .font(.caption)
                            .foregroundStyle(Theme.textTertiary)
                            .padding(6)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func statusColor(_ status: String) -> Color {
        switch status {
        case "ready": return Theme.green
        case "used": return Theme.purpleLight
        default: return Theme.amber
        }
    }

    // MARK: 动作

    private func load() {
        let service = CopyLibraryService(db: app.db)
        drafts = (try? service.allDrafts()) ?? []
        do {
            insight = try service.buildInsight()
        } catch {
            insight = nil
        }
    }

    private func generate() {
        guard !generating else { return }
        guard app.settings.isConfigured else {
            errorText = AIError.notConfigured.localizedDescription
            return
        }
        guard insight != nil else {
            errorText = "还没有历史作品，无法生成参考文案"
            return
        }
        generating = true
        errorText = nil
        Task {
            let ai = AIService(db: app.db, settings: app.settings)
            do {
                let result = try await CopyLibraryService(db: app.db).generateDrafts(
                    count: count, focus: focus, extra: extra, ai: ai
                )
                load()
                app.showToast("已生成 \(result.drafts.count) 条参考文案，可点「改写」调整")
            } catch {
                errorText = error.localizedDescription
            }
            generating = false
        }
    }

    private func toggleFavorite(_ draft: CopyDraft) {
        try? CopyLibraryService(db: app.db).setFavorite(id: draft.id, value: !draft.isFavorite)
        load()
    }

    private func convert(_ draft: CopyDraft) {
        do {
            _ = try CopyLibraryService(db: app.db).convertToScript(draftId: draft.id)
            load()
            app.showToast("已转为脚本，可在右上角脚本库继续改写")
        } catch {
            app.showToast(error.localizedDescription)
        }
    }

    private func delete(_ draft: CopyDraft) {
        try? CopyLibraryService(db: app.db).delete(id: draft.id)
        load()
        app.showToast("已删除参考文案")
    }
}

// MARK: - 改写参考文案

struct CopyDraftEditorView: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss

    let draft: CopyDraft
    var onSaved: () -> Void

    @State private var title = ""
    @State private var bodyText = ""
    @State private var topicsText = ""
    @State private var direction = ""
    @State private var status = "draft"
    @State private var errorText: String?
    @State private var loaded = false

    private let statuses: [(value: String, label: String)] = [("draft", "草稿"), ("ready", "可用"), ("used", "已用")]

    var body: some View {
        ZStack {
            AppBackground(particles: false)
            ScrollView {
                VStack(spacing: 14) {
                    GlassCard {
                        VStack(alignment: .leading, spacing: 12) {
                            SectionTitle(title: "改写参考文案", subtitle: "标题、正文、话题、方向与状态都可以自行修改，保存后更新到文案库")
                            VStack(alignment: .leading, spacing: 6) {
                                Text("标题").font(.caption).foregroundStyle(Theme.textSecondary)
                                TextField("标题", text: $title)
                                    .foregroundStyle(Theme.textPrimary)
                                    .padding(10)
                                    .background(RoundedRectangle(cornerRadius: 12).fill(Theme.bgSoft.opacity(0.9)))
                                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.cardStroke, lineWidth: 1))
                                    .accessibilityIdentifier("copy_draft_title_field")
                            }
                            VStack(alignment: .leading, spacing: 6) {
                                Text("正文 / 口播文案").font(.caption).foregroundStyle(Theme.textSecondary)
                                TextEditor(text: $bodyText)
                                    .frame(minHeight: 170)
                                    .scrollContentBackground(.hidden)
                                    .foregroundStyle(Theme.textPrimary)
                                    .padding(8)
                                    .background(RoundedRectangle(cornerRadius: 12).fill(Theme.bgSoft.opacity(0.9)))
                                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.cardStroke, lineWidth: 1))
                                    .accessibilityIdentifier("copy_draft_body_field")
                            }
                            LabeledField(label: "话题（空格分隔）", text: $topicsText, placeholder: "#撒娇 #晚安")
                            LabeledField(label: "内容方向", text: $direction, placeholder: "如 延续爆款·撒娇")
                            VStack(alignment: .leading, spacing: 6) {
                                Text("状态").font(.caption).foregroundStyle(Theme.textSecondary)
                                HStack(spacing: 8) {
                                    ForEach(statuses, id: \.value) { item in
                                        Button {
                                            status = item.value
                                        } label: {
                                            TagChip(text: item.label, selected: status == item.value)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                            if !draft.rationale.isEmpty {
                                Text("参考依据：\(draft.rationale)")
                                    .font(.system(size: 10))
                                    .foregroundStyle(Theme.textTertiary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    if let errorText = errorText {
                        Text(errorText).font(.caption).foregroundStyle(Theme.red)
                    }
                    Button {
                        save()
                    } label: {
                        Text("保存修改")
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .accessibilityIdentifier("copy_draft_save")
                }
                .padding(16)
                .padding(.bottom, 30)
            }
        }
        .navigationTitle("改写参考文案")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button("取消") { dismiss() }
            }
        }
        .onAppear { loadIfNeeded() }
    }

    private func loadIfNeeded() {
        guard !loaded else { return }
        loaded = true
        title = draft.title
        bodyText = draft.body
        topicsText = draft.topics.joined(separator: " ")
        direction = draft.direction
        status = draft.status
    }

    private func save() {
        errorText = nil
        do {
            _ = try CopyLibraryService(db: app.db).updateDraft(
                id: draft.id, title: title, body: bodyText,
                topicsText: topicsText, direction: direction, status: status
            )
            onSaved()
            app.showToast("已保存修改")
            dismiss()
        } catch {
            errorText = error.localizedDescription
        }
    }
}
