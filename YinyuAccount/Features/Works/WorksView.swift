import SwiftUI

struct WorksView: View {
    @EnvironmentObject private var app: AppState
    @State private var items: [WorkWithSnapshot] = []
    @State private var searchText = ""
    @State private var showEditor = false
    @State private var loadError: String?

    private var filtered: [WorkWithSnapshot] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return items }
        return items.filter { item in
            item.work.title.lowercased().contains(q) ||
            item.work.topics.contains(where: { $0.lowercased().contains(q) }) ||
            (item.work.scene ?? "").lowercased().contains(q) ||
            (item.work.emotion ?? "").lowercased().contains(q)
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                searchBar
                if let loadError = loadError {
                    Text(loadError).font(.caption).foregroundStyle(Theme.red)
                }
                if items.isEmpty {
                    EmptyStateView(
                        icon: "square.stack.3d.up.slash",
                        title: "还没有作品",
                        message: "从右上角导入截图（自动 OCR 识别后确认保存），或手动添加一条作品。"
                    )
                    .padding(.top, 40)
                    HStack(spacing: 10) {
                        NavigationLink {
                            ImportView()
                        } label: {
                            Label("导入截图", systemImage: "photo.on.rectangle.angled")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 12)
                                .background(Theme.purpleGradient, in: RoundedRectangle(cornerRadius: 14))
                        }
                        Button {
                            showEditor = true
                        } label: {
                            Text("手动添加")
                        }
                        .buttonStyle(SecondaryButtonStyle())
                    }
                } else {
                    LazyVStack(spacing: 10) {
                        ForEach(filtered) { item in
                            NavigationLink {
                                WorkDetailView(workId: item.work.id)
                            } label: {
                                WorkRow(item: item)
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button(role: .destructive) {
                                    delete(item.work.id)
                                } label: {
                                    Label("删除作品", systemImage: "trash")
                                }
                            }
                        }
                        if filtered.isEmpty {
                            Text("没有匹配的作品").font(.caption).foregroundStyle(Theme.textSecondary).padding(.top, 30)
                        }
                    }
                }
            }
            .padding(16)
            .padding(.bottom, 24)
        }
        .screenBackground()
        .navigationTitle("作品")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                NavigationLink {
                    ImportView()
                } label: {
                    Image(systemName: "photo.badge.plus")
                }
                Button {
                    showEditor = true
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .sheet(isPresented: $showEditor) {
            NavigationStack {
                WorkEditorView()
            }
        }
        .task(id: app.dataVersion) { load() }
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(Theme.textTertiary)
            TextField("搜索标题、话题、场景、情绪", text: $searchText)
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

    private func load() {
        do {
            items = try StatsService(db: app.db).worksWithSnapshots(periodDays: nil)
            loadError = nil
        } catch {
            loadError = error.localizedDescription
        }
    }

    private func delete(_ id: String) {
        do {
            try WorkRepo(db: app.db).softDelete(id: id)
            _ = try? KnowledgeService(db: app.db).rebuild()
            app.showToast("已删除作品")
            load()
        } catch {
            app.showToast("删除失败：\(error.localizedDescription)")
        }
    }
}

struct WorkRow: View {
    let item: WorkWithSnapshot

    var body: some View {
        GlassCard(padding: 14) {
            VStack(alignment: .leading, spacing: 8) {
                Text(item.work.title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                HStack(spacing: 6) {
                    if let scene = item.work.scene, !scene.isEmpty { TagChip(text: scene) }
                    if let emotion = item.work.emotion, !emotion.isEmpty { TagChip(text: emotion) }
                }
                HStack(spacing: 12) {
                    statText("播放", formatNumber(item.snapshot?.plays))
                    statText("点赞", formatNumber(item.snapshot?.likes))
                    statText("互动率", formatPercent(item.snapshot?.engageRate))
                    Spacer()
                    Text(formatDate(item.work.publishTime, format: "MM-dd"))
                        .font(.caption2)
                        .foregroundStyle(Theme.textTertiary)
                }
            }
        }
    }

    private func statText(_ label: String, _ value: String) -> some View {
        HStack(spacing: 3) {
            Text(label).font(.caption2).foregroundStyle(Theme.textTertiary)
            Text(value).font(.caption.weight(.semibold)).foregroundStyle(Theme.textSecondary)
        }
    }
}
