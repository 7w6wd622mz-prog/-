import SwiftUI

struct WorkEditorView: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss

    var workId: String? = nil

    @State private var title = ""
    @State private var hasPublishTime = true
    @State private var publishTime = Date()
    @State private var durationText = ""
    @State private var topicsText = ""
    @State private var scene = ""
    @State private var emotion = ""
    @State private var openingStyle = ""
    @State private var coverText = ""

    @State private var playsText = ""
    @State private var likesText = ""
    @State private var commentsText = ""
    @State private var sharesText = ""
    @State private var collectsText = ""
    @State private var gainedText = ""
    @State private var lostText = ""
    @State private var completionText = ""
    @State private var avgWatchText = ""

    @State private var loaded = false
    @State private var errorText: String?

    private var isEditing: Bool { workId != nil }

    var body: some View {
        ZStack {
            AppBackground(particles: false)
            ScrollView {
                VStack(spacing: 16) {
                    GlassCard {
                        VStack(spacing: 14) {
                            SectionTitle(title: isEditing ? "编辑作品" : "手动添加作品")
                            LabeledField(label: "标题（必填）", text: $title, placeholder: "作品标题")
                            Toggle(isOn: $hasPublishTime) {
                                Text("填写发布时间").font(.caption).foregroundStyle(Theme.textSecondary)
                            }
                            .tint(Theme.purple)
                            if hasPublishTime {
                                DatePicker("发布时间", selection: $publishTime, displayedComponents: [.date, .hourAndMinute])
                                    .font(.caption)
                                    .foregroundStyle(Theme.textSecondary)
                            }
                            LabeledField(label: "时长（秒）", text: $durationText, placeholder: "如 45", keyboard: .numberPad)
                            LabeledField(label: "话题（空格分隔）", text: $topicsText, placeholder: "#声控男友 #氛围感配音")
                            LabeledField(label: "封面文字", text: $coverText, placeholder: "可选")
                        }
                    }

                    GlassCard {
                        VStack(spacing: 14) {
                            SectionTitle(title: "内容标签", subtitle: "用于场景/情绪/开头方式统计与账号记忆")
                            Picker("场景", selection: $scene) {
                                Text("未标注").tag("")
                                ForEach(Scene.allCases) { s in Text(s.rawValue).tag(s.rawValue) }
                            }
                            .pickerStyle(.menu)
                            .tint(Theme.purpleLight)
                            Picker("情绪", selection: $emotion) {
                                Text("未标注").tag("")
                                ForEach(EmotionTag.allCases) { e in Text(e.rawValue).tag(e.rawValue) }
                            }
                            .pickerStyle(.menu)
                            .tint(Theme.purpleLight)
                            Picker("开头方式", selection: $openingStyle) {
                                Text("未标注").tag("")
                                ForEach(OpeningStyle.allCases) { o in Text(o.rawValue).tag(o.rawValue) }
                            }
                            .pickerStyle(.menu)
                            .tint(Theme.purpleLight)
                        }
                    }

                    GlassCard {
                        VStack(spacing: 14) {
                            SectionTitle(title: isEditing ? "记录新数据（留空则不更新）" : "指标（可选，可稍后补充）")
                            LabeledField(label: "播放量", text: $playsText, placeholder: "如 12000 或 1.2万", keyboard: .numbersAndPunctuation)
                            HStack(spacing: 10) {
                                LabeledField(label: "点赞", text: $likesText, placeholder: "如 800", keyboard: .numberPad)
                                LabeledField(label: "评论", text: $commentsText, placeholder: "如 60", keyboard: .numberPad)
                            }
                            HStack(spacing: 10) {
                                LabeledField(label: "分享", text: $sharesText, placeholder: "如 30", keyboard: .numberPad)
                                LabeledField(label: "收藏", text: $collectsText, placeholder: "如 120", keyboard: .numberPad)
                            }
                            HStack(spacing: 10) {
                                LabeledField(label: "涨粉", text: $gainedText, placeholder: "如 45", keyboard: .numberPad)
                                LabeledField(label: "脱粉", text: $lostText, placeholder: "如 2", keyboard: .numberPad)
                            }
                            HStack(spacing: 10) {
                                LabeledField(label: "完播率（%）", text: $completionText, placeholder: "如 32.1", keyboard: .decimalPad)
                                LabeledField(label: "平均播放(秒)", text: $avgWatchText, placeholder: "如 18.5", keyboard: .decimalPad)
                            }
                        }
                    }

                    if let errorText = errorText {
                        Text(errorText).font(.caption).foregroundStyle(Theme.red)
                    }

                    Button {
                        save()
                    } label: {
                        Text(isEditing ? "保存修改" : "保存作品")
                    }
                    .buttonStyle(PrimaryButtonStyle())
                }
                .padding(16)
                .padding(.bottom, 30)
            }
        }
        .navigationTitle(isEditing ? "编辑作品" : "新增作品")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { loadIfNeeded() }
    }

    private func loadIfNeeded() {
        guard !loaded else { return }
        loaded = true
        guard let workId = workId,
              let work = try? WorkRepo(db: app.db).fetch(id: workId) else { return }
        title = work.title
        if let pt = work.publishTime {
            hasPublishTime = true
            publishTime = pt
        } else {
            hasPublishTime = false
        }
        durationText = work.durationSec.map { String($0) } ?? ""
        topicsText = work.topics.joined(separator: " ")
        scene = work.scene ?? ""
        emotion = work.emotion ?? ""
        openingStyle = work.openingStyle ?? ""
        coverText = work.coverText ?? ""
    }

    private func parseNumberField(_ text: String) -> Double? {
        OCRService.parseNumber(text)
    }

    private func save() {
        errorText = nil
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else {
            errorText = "请填写作品标题"
            return
        }
        let workRepo = WorkRepo(db: app.db)
        let snapRepo = SnapshotRepo(db: app.db)

        let duration = Int(parseNumberField(durationText) ?? 0)
        let publish: Date? = hasPublishTime ? publishTime : nil
        let topics = topicsText
            .split(whereSeparator: { " #、,，\n".contains($0) })
            .map(String.init)
            .filter { !$0.isEmpty }

        do {
            var work: Work
            if let workId = workId, let existing = try workRepo.fetch(id: workId) {
                work = existing
            } else {
                let key = Dedupe.workKey(title: trimmedTitle, publishTime: publish, duration: duration > 0 ? duration : nil, platformId: nil)
                if let dup = try workRepo.fetchByDedupe(key) {
                    work = dup
                } else {
                    work = Work(
                        id: ID.new(), platformWorkId: nil, title: trimmedTitle, dedupeKey: key,
                        publishTime: publish, durationSec: duration > 0 ? duration : nil, topics: topics,
                        scene: nil, emotion: nil, openingStyle: nil, coverText: nil, scriptId: nil,
                        source: "manual", createdAt: Date(), updatedAt: Date(), deletedAt: nil
                    )
                }
            }
            work.title = trimmedTitle
            work.publishTime = publish
            work.durationSec = duration > 0 ? duration : nil
            work.topics = topics
            work.scene = scene.isEmpty ? nil : scene
            work.emotion = emotion.isEmpty ? nil : emotion
            work.openingStyle = openingStyle.isEmpty ? nil : openingStyle
            work.coverText = coverText.isEmpty ? nil : coverText
            work.updatedAt = Date()
            if !isEditing { work.source = "manual" }
            try workRepo.save(work)

            let plays = parseNumberField(playsText).map { Int($0.rounded()) }
            let likes = parseNumberField(likesText).map { Int($0.rounded()) }
            let comments = parseNumberField(commentsText).map { Int($0.rounded()) }
            let shares = parseNumberField(sharesText).map { Int($0.rounded()) }
            let collects = parseNumberField(collectsText).map { Int($0.rounded()) }
            let gained = parseNumberField(gainedText).map { Int($0.rounded()) }
            let lost = parseNumberField(lostText).map { Int($0.rounded()) }
            var completion: Double? = parseNumberField(completionText)
            if let c = completion, c > 1 { completion = c / 100 }
            let avgWatch = parseNumberField(avgWatchText)

            if plays != nil || likes != nil || comments != nil || shares != nil || collects != nil ||
                gained != nil || lost != nil || completion != nil || avgWatch != nil {
                let snapshot = MetricSnapshot(
                    id: ID.new(), workId: work.id, capturedAt: Date(),
                    plays: plays, likes: likes, comments: comments, shares: shares, collects: collects,
                    followersGained: gained, followersLost: lost,
                    completionRate: completion, avgWatchSec: avgWatch,
                    source: "manual", screenshotId: nil, fieldConfidence: 1.0, isCurrent: true
                )
                try snapRepo.insert(snapshot)
            }
            _ = try? KnowledgeService(db: app.db).rebuild()
            app.showToast("作品已保存")
            dismiss()
        } catch {
            errorText = "保存失败：\(error.localizedDescription)"
        }
    }
}
