import SwiftUI
import UIKit

struct ScriptLibraryView: View {
    @EnvironmentObject private var app: AppState
    @State private var scripts: [Script] = []
    @State private var searchText = ""
    @State private var onlyFavorite = false
    @State private var showEditor = false

    private var filtered: [Script] {
        var list = scripts
        if onlyFavorite { list = list.filter { $0.isFavorite } }
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !q.isEmpty {
            list = list.filter {
                $0.title.lowercased().contains(q) ||
                $0.body.lowercased().contains(q) ||
                $0.scene.lowercased().contains(q) ||
                $0.emotion.lowercased().contains(q)
            }
        }
        return list
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                searchBar
                HStack(spacing: 8) {
                    Button {
                        onlyFavorite.toggle()
                    } label: {
                        TagChip(text: "只看收藏", selected: onlyFavorite)
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    Text("共 \(filtered.count) 条")
                        .font(.caption)
                        .foregroundStyle(Theme.textTertiary)
                }
                if filtered.isEmpty {
                    EmptyStateView(
                        icon: "books.vertical",
                        title: scripts.isEmpty ? "脚本库还是空的" : "没有匹配的脚本",
                        message: scripts.isEmpty ? "在「文案」页生成原创文案，或把参考文案「转脚本」，也可以点击右上角手动录入一条。" : "换个关键词试试"
                    )
                    .padding(.top, 30)
                } else {
                    LazyVStack(spacing: 10) {
                        ForEach(filtered) { script in
                            NavigationLink {
                                ScriptResultView(scriptId: script.id)
                            } label: {
                                scriptRow(script)
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button {
                                    toggleFavorite(script)
                                } label: {
                                    Label(script.isFavorite ? "取消收藏" : "收藏", systemImage: script.isFavorite ? "star.slash" : "star")
                                }
                                Button {
                                    UIPasteboard.general.string = "\(script.title)\n\n\(script.body)"
                                    app.showToast("已复制标题与台词")
                                } label: {
                                    Label("复制标题与台词", systemImage: "doc.on.doc")
                                }
                                Button(role: .destructive) {
                                    delete(script)
                                } label: {
                                    Label("删除", systemImage: "trash")
                                }
                            }
                        }
                    }
                }
            }
            .padding(16)
            .padding(.bottom, 30)
        }
        .screenBackground()
        .navigationTitle("脚本库")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    showEditor = true
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .sheet(isPresented: $showEditor) {
            NavigationStack {
                ScriptEditorView()
            }
        }
        .task(id: app.dataVersion) { load() }
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(Theme.textTertiary)
            TextField("搜索标题、台词、场景、情绪", text: $searchText)
                .foregroundStyle(Theme.textPrimary)
                .autocorrectionDisabled()
            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.textTertiary)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 14).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.cardStroke, lineWidth: 1))
    }

    private func scriptRow(_ script: Script) -> some View {
        GlassCard(padding: 14) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Text(script.title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Spacer()
                    if script.isFavorite {
                        Image(systemName: "star.fill")
                            .font(.caption)
                            .foregroundStyle(Theme.amber)
                    }
                }
                Text(script.body)
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(2)
                HStack(spacing: 6) {
                    if !script.scene.isEmpty { TagChip(text: script.scene) }
                    if !script.emotion.isEmpty { TagChip(text: script.emotion) }
                    TagChip(text: "\(script.durationSec)秒")
                    Spacer()
                    Text(formatDate(script.updatedAt, format: "MM-dd"))
                        .font(.caption2)
                        .foregroundStyle(Theme.textTertiary)
                }
            }
        }
    }

    private func load() {
        scripts = (try? ScriptRepo(db: app.db).fetchAll()) ?? []
    }

    private func toggleFavorite(_ script: Script) {
        try? ScriptRepo(db: app.db).setFavorite(id: script.id, value: !script.isFavorite)
        load()
    }

    private func delete(_ script: Script) {
        try? ScriptRepo(db: app.db).softDelete(id: script.id)
        app.showToast("已删除文案")
        load()
    }
}

// MARK: - 手动录入 / 编辑文案

struct ScriptEditorView: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss

    var scriptId: String? = nil

    @State private var title = ""
    @State private var bodyText = ""
    @State private var performanceGuide = ""
    @State private var coverText = ""
    @State private var publishCopy = ""
    @State private var topicsText = ""
    @State private var scene = Scene.clingyPuppy.rawValue
    @State private var emotion = EmotionTag.cute.rawValue
    @State private var duration = 45
    @State private var category = "未分类"
    @State private var errorText: String?
    @State private var loaded = false

    private let durations = [15, 30, 45, 60, 90, 120]

    var body: some View {
        ZStack {
            AppBackground(particles: false)
            ScrollView {
                VStack(spacing: 14) {
                    GlassCard {
                        VStack(spacing: 14) {
                            LabeledField(label: "标题（必填）", text: $title, placeholder: "文案标题")
                            editorField(label: "完整配音台词（必填）", text: $bodyText, minHeight: 150)
                            editorField(label: "语气 / 停顿 / 节奏指导", text: $performanceGuide, minHeight: 80)
                            LabeledField(label: "封面文字", text: $coverText)
                            LabeledField(label: "发布文案", text: $publishCopy)
                            LabeledField(label: "话题（空格分隔）", text: $topicsText, placeholder: "#声控男友 #氛围感配音")
                        }
                    }
                    GlassCard {
                        VStack(spacing: 14) {
                            pickerRow("场景", $scene, Scene.allCases.map { $0.rawValue })
                            pickerRow("情绪", $emotion, EmotionTag.allCases.map { $0.rawValue })
                            pickerRow("时长（秒）", Binding(get: { String(duration) }, set: { duration = Int($0) ?? 45 }), durations.map { String($0) })
                            LabeledField(label: "分类", text: $category, placeholder: "如 哄睡 / 撒娇")
                        }
                    }
                    if let errorText = errorText {
                        Text(errorText).font(.caption).foregroundStyle(Theme.red)
                    }
                    Button {
                        save()
                    } label: {
                        Text(scriptId == nil ? "保存到脚本库" : "保存修改")
                    }
                    .buttonStyle(PrimaryButtonStyle())
                }
                .padding(16)
                .padding(.bottom, 30)
            }
        }
        .navigationTitle(scriptId == nil ? "手动录入文案" : "编辑文案")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { loadIfNeeded() }
    }

    private func editorField(label: String, text: Binding<String>, minHeight: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.caption).foregroundStyle(Theme.textSecondary)
            TextEditor(text: text)
                .frame(minHeight: minHeight)
                .scrollContentBackground(.hidden)
                .foregroundStyle(Theme.textPrimary)
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 12).fill(Theme.bgSoft.opacity(0.9)))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.cardStroke, lineWidth: 1))
        }
    }

    private func pickerRow(_ label: String, _ value: Binding<String>, _ options: [String]) -> some View {
        HStack {
            Text(label).font(.caption).foregroundStyle(Theme.textSecondary)
            Spacer()
            Picker(label, selection: value) {
                ForEach(options, id: \.self) { Text($0).tag($0) }
            }
            .pickerStyle(.menu)
            .tint(Theme.purpleLight)
        }
    }

    private func loadIfNeeded() {
        guard !loaded else { return }
        loaded = true
        guard let scriptId = scriptId, let s = try? ScriptRepo(db: app.db).fetch(id: scriptId) else { return }
        title = s.title
        bodyText = s.body
        performanceGuide = s.performanceGuide
        coverText = s.coverText
        publishCopy = s.publishCopy
        topicsText = s.topics.joined(separator: " ")
        scene = s.scene.isEmpty ? Scene.clingyPuppy.rawValue : s.scene
        emotion = s.emotion.isEmpty ? EmotionTag.cute.rawValue : s.emotion
        duration = durations.contains(s.durationSec) ? s.durationSec : 45
        category = s.category
    }

    private func save() {
        errorText = nil
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let b = bodyText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { errorText = "请填写标题"; return }
        guard !b.isEmpty else { errorText = "请填写配音台词"; return }

        let topics = topicsText
            .split(whereSeparator: { " #、,，\n".contains($0) })
            .map(String.init)
            .filter { !$0.isEmpty }

        do {
            var script: Script
            if let scriptId = scriptId, let existing = try? ScriptRepo(db: app.db).fetch(id: scriptId) {
                script = existing
            } else {
                script = Script(
                    id: ID.new(), title: t, body: b, performanceGuide: "", coverText: "",
                    publishCopy: "", topics: [], scene: scene, emotion: emotion, durationSec: duration,
                    characterRelation: "", intensity: "中等", openingStyle: "", endingHook: "",
                    targetAudience: "", category: category, isFavorite: false, source: "manual",
                    sourceWorkId: nil, parentScriptId: nil, inspirationSessionId: nil,
                    createdAt: Date(), updatedAt: Date(), deletedAt: nil
                )
            }
            script.title = t
            script.body = b
            script.performanceGuide = performanceGuide
            script.coverText = coverText
            script.publishCopy = publishCopy
            script.topics = topics
            script.scene = scene
            script.emotion = emotion
            script.durationSec = duration
            script.category = category.isEmpty ? "未分类" : category
            script.updatedAt = Date()
            try ScriptRepo(db: app.db).save(script)
            app.showToast("文案已保存")
            dismiss()
        } catch {
            errorText = error.localizedDescription
        }
    }
}
