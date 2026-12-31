import SwiftUI

struct KnowledgeBaseView: View {
    @EnvironmentObject private var app: AppState
    @State private var items: [KnowledgeItem] = []
    @State private var selectedCategory: String = "all"
    @State private var working = false
    @State private var errorText: String?

    private var categories: [(id: String, label: String)] {
        [("all", "全部")] + KnowledgeCategory.allCases.map { ($0.rawValue, $0.label) }
    }

    private var filtered: [KnowledgeItem] {
        if selectedCategory == "all" { return items }
        return items.filter { $0.category == selectedCategory }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                introCard
                actionRow
                if let errorText = errorText {
                    Text(errorText).font(.caption).foregroundStyle(Theme.red)
                }
                categoryChips
                if filtered.isEmpty {
                    EmptyStateView(icon: "brain", title: "知识库暂无内容", message: "在录入 ≥5 条带指标的作品后点击「重建知识库」，系统会按场景、情绪、开头、话题、时段、时长统计出经验条目。")
                } else {
                    ForEach(filtered) { item in
                        itemCard(item)
                            .contextMenu {
                                Button {
                                    toggleStatus(item)
                                } label: {
                                    Label(item.status == "archived" ? "重新启用" : "停用此条", systemImage: item.status == "archived" ? "play.circle" : "pause.circle")
                                }
                                Button(role: .destructive) {
                                    remove(item)
                                } label: {
                                    Label("删除", systemImage: "trash")
                                }
                            }
                    }
                }
                formulaNote
            }
            .padding(16)
            .padding(.bottom, 30)
        }
        .screenBackground()
        .navigationTitle("账号知识库")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: app.dataVersion) { load() }
    }

    private var introCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "brain.head.profile").foregroundStyle(Theme.purpleLight)
                    Text("账号长期记忆")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                }
                Text("这里沉淀「然羽的声音」过去发过什么、哪类作品表现更好。灵感扩展、文案生成、作品预测时，AI 会自动调用这里的经验，并在结果中标注引用的条目。")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var actionRow: some View {
        HStack(spacing: 10) {
            Button {
                rebuild()
            } label: {
                HStack(spacing: 6) {
                    if working { ProgressView().tint(.white).scaleEffect(0.8) }
                    Text(working ? "计算中…" : "重建知识库")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(SecondaryButtonStyle())
            .disabled(working)

            Button {
                applyDecay()
            } label: {
                Text("应用时间衰减")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(SecondaryButtonStyle())
        }
    }

    private var categoryChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(categories.indices, id: \.self) { idx in
                    let cat = categories[idx]
                    Button {
                        selectedCategory = cat.id
                    } label: {
                        TagChip(text: cat.label, selected: selectedCategory == cat.id)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func itemCard(_ item: KnowledgeItem) -> some View {
        GlassCard(padding: 14) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    TagChip(text: item.categoryLabel, selected: true)
                    statusChip(item.status)
                    Spacer()
                    Text("置信度 \(String(format: "%.2f", item.confidence))")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.textTertiary)
                }
                Text(item.statement)
                    .font(.subheadline)
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 12) {
                    Text("样本 \(item.sampleSize) 条")
                    Text("相对均值 \(String(format: "%.2f", item.effectSize)) 倍")
                    Text("确认于 \(formatDate(item.lastConfirmedAt, format: "yyyy-MM-dd"))")
                }
                .font(.caption2)
                .foregroundStyle(Theme.textTertiary)
            }
        }
    }

    private func statusChip(_ status: String) -> some View {
        let text: String
        let color: Color
        switch status {
        case "active": text = "已验证"; color = Theme.green
        case "observing": text = "观察中"; color = Theme.amber
        case "weakening": text = "可能过时"; color = Theme.amber
        default: text = "已停用"; color = Theme.textTertiary
        }
        return Text(text)
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(color)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(color.opacity(0.16)))
    }

    private var formulaNote: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 6) {
                Text("口径说明")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                Text("• 分组样本 ≥5 条才会生成「已验证」条目；1~4 条标记为「观察中」，置信度封顶 0.30\n• 置信度 = (1 - e^(-样本数/8)) × 表现优于账号均值的占比\n• 长时间未再被新数据确认的条目会自动变为「可能过时」\n• 所有条目均可长按停用或删除，不影响作品原始数据")
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func load() {
        items = (try? KnowledgeService(db: app.db).allKnowledge()) ?? []
    }

    private func rebuild() {
        guard !working else { return }
        working = true
        errorText = nil
        do {
            let count = try KnowledgeService(db: app.db).rebuild()
            app.showToast("知识库已更新，共 \(count) 条经验")
            load()
        } catch {
            errorText = error.localizedDescription
        }
        working = false
    }

    private func applyDecay() {
        do {
            try KnowledgeService(db: app.db).applyTimeDecay()
            app.showToast("已按时间衰减更新经验状态")
            load()
        } catch {
            errorText = error.localizedDescription
        }
    }

    private func toggleStatus(_ item: KnowledgeItem) {
        let newStatus = item.status == "archived" ? "active" : "archived"
        try? KnowledgeService(db: app.db).setStatus(id: item.id, status: newStatus)
        load()
    }

    private func remove(_ item: KnowledgeItem) {
        try? KnowledgeService(db: app.db).delete(id: item.id)
        load()
        app.showToast("已删除经验条目")
    }
}
