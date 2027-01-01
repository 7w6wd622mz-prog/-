import Foundation

/// 生成参考文案时读取的账号历史摘要（只含本地统计，不包含原图）
struct CopyLibraryInsight {
    let workCount: Int
    let topTopics: [TopicStat]
    let topWorks: [WorkWithSnapshot]
    let sceneLines: [String]
    let fanLines: [String]
    let knowledgeLines: [String]
    let promptBlock: String
    let hasEnoughData: Bool
}

struct CopyLibraryService {
    let db: SQLiteDatabase
    private let workRepo: WorkRepo
    private let snapshotRepo: SnapshotRepo
    private let statsService: StatsService
    private let fanStore: FanInsightStore
    private let knowledgeService: KnowledgeService
    private let draftRepo: CopyDraftRepo
    private let scriptRepo: ScriptRepo

    init(db: SQLiteDatabase) {
        self.db = db
        self.workRepo = WorkRepo(db: db)
        self.snapshotRepo = SnapshotRepo(db: db)
        self.statsService = StatsService(db: db)
        self.fanStore = FanInsightStore(db: db)
        self.knowledgeService = KnowledgeService(db: db)
        self.draftRepo = CopyDraftRepo(db: db)
        self.scriptRepo = ScriptRepo(db: db)
    }

    // MARK: 账号历史摘要（历史作品 / 历史话题 / 创作方向 / 粉丝偏好）

    func buildInsight() throws -> CopyLibraryInsight {
        let works = try workRepo.fetchAll()
        guard !works.isEmpty else {
            throw ServiceError.noData("还没有历史作品：先导入作品截图或手动录入，AI 才能根据你的账号出参考文案")
        }
        let snaps = try snapshotRepo.currentAll()
        let items: [WorkWithSnapshot] = works.map { WorkWithSnapshot(work: $0, snapshot: snaps[$0.id]) }

        // 历史话题：按使用次数与平均播放排序
        let topicStats = try statsService.topicStats(items)
        let topTopics = Array(topicStats.prefix(8))

        // 表现较好的历史作品（按播放降序，最多 6 条）
        let topWorks: [WorkWithSnapshot] = items
            .filter { $0.snapshot?.plays != nil }
            .sorted { ($0.snapshot?.plays ?? 0) > ($1.snapshot?.plays ?? 0) }
            .prefix(6)
            .map { $0 }

        // 内容创作方向：按场景汇总平均播放
        var sceneGroups: [String: [(plays: Int, engage: Double?)]] = [:]
        for item in items {
            let scene = (item.work.scene ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !scene.isEmpty else { continue }
            sceneGroups[scene, default: []].append((item.snapshot?.plays ?? 0, item.snapshot?.engageRate))
        }
        let sceneStats: [(scene: String, count: Int, avgPlays: Double)] = sceneGroups.map { key, arr -> (scene: String, count: Int, avgPlays: Double) in
            let count = arr.count
            let total = arr.reduce(0) { $0 + $1.plays }
            let avgPlays = Double(total) / Double(max(1, count))
            return (scene: key, count: count, avgPlays: avgPlays)
        }
        let sortedScenes = sceneStats.sorted { a, b in
            if a.avgPlays == b.avgPlays { return a.count > b.count }
            return a.avgPlays > b.avgPlays
        }
        let sceneLines: [String] = sortedScenes.prefix(5).map { item in
            "\(item.scene)：\(item.count) 条，平均播放 \(Self.formatCount(item.avgPlays))"
        }

        // 知识库已验证经验（最多 4 条）
        let knowledge = (try? knowledgeService.allKnowledge())?.filter { $0.status == "active" } ?? []
        let knowledgeLines: [String] = knowledge.prefix(4).map { k in
            "\(k.categoryLabel)：\(k.statement)（样本 \(k.sampleSize) 条）"
        }

        // 粉丝画像 / 粉丝兴趣 / 粉丝分析（来自粉丝截图）
        var fanLines: [String] = []
        if let p = fanStore.latestPortrait() {
            var parts: [String] = []
            if let m = p.genderMale, let f = p.genderFemale {
                parts.append("性别 男 \(Int((m * 100).rounded()))% / 女 \(Int((f * 100).rounded()))%")
            }
            if let age = p.ageTop, !age.isEmpty { parts.append("年龄最多 \(age)") }
            if let city = p.cityTop, !city.isEmpty { parts.append("城市最多 \(city)") }
            if !parts.isEmpty { fanLines.append("粉丝画像：" + parts.joined(separator: "，")) }
        }
        if let i = fanStore.latestInterest() {
            if !i.list.isEmpty { fanLines.append("粉丝兴趣：" + i.list.prefix(6).joined(separator: "、")) }
            if !i.searches.isEmpty { fanLines.append("粉丝常搜：" + i.searches.prefix(3).joined(separator: "、")) }
        }
        if let a = fanStore.latestAnalysis() {
            var parts: [String] = []
            if let idx = a.fanIndex { parts.append("粉丝指数 \(idx)") }
            if let g30 = a.netGain30d { parts.append("30日净增 \(g30)") }
            if let g7 = a.netGain7d { parts.append("7日净增 \(g7)") }
            if let src = a.sourceTop, !src.isEmpty { parts.append("主要关注来源 \(src)") }
            if !parts.isEmpty { fanLines.append("粉丝分析：" + parts.joined(separator: "，")) }
        }

        let hasEnough = works.count >= 5 && topTopics.count >= 2

        var lines: [String] = []
        lines.append("【账号历史作品】（共 \(works.count) 条；\(hasEnough ? "样本充足" : "样本不足 5 条，请标注「历史样本不足，属通用参考」")）")
        if !topWorks.isEmpty {
            lines.append("表现较好的历史作品：")
            for w in topWorks {
                let topics = w.work.topics.isEmpty ? "无" : w.work.topics.joined(separator: " ")
                let plays = w.snapshot?.plays.map { Self.formatCount(Double($0)) } ?? "待录入"
                let engage = w.snapshot?.engageRate.map { String(format: "%.1f%%", $0 * 100) } ?? "待录入"
                let follow = w.snapshot?.followRate.map { String(format: "%.2f%%", $0 * 100) } ?? "待录入"
                lines.append("- 《\(w.work.title)》 场景:\(w.work.scene ?? "未标注") 情绪:\(w.work.emotion ?? "未标注") 话题:\(topics) 播放:\(plays) 互动率:\(engage) 涨粉率:\(follow)")
            }
        } else {
            lines.append("历史作品暂无播放数据，仅能参考标题与话题。")
        }
        if !topTopics.isEmpty {
            lines.append("\n【历史话题】（按使用次数与平均播放）")
            for t in topTopics {
                let engage = t.avgEngageRate.map { String(format: "%.1f%%", $0 * 100) } ?? "待录入"
                lines.append("- #\(t.topic)：\(t.count) 条，平均播放 \(Self.formatCount(t.avgPlays))，平均互动率 \(engage)")
            }
        }
        if !sceneLines.isEmpty {
            lines.append("\n【内容创作方向参考】（按场景历史表现）")
            for l in sceneLines { lines.append("- " + l) }
        }
        if !knowledgeLines.isEmpty {
            lines.append("\n【已验证经验】")
            for l in knowledgeLines { lines.append("- " + l) }
        }
        if !fanLines.isEmpty {
            lines.append("\n【粉丝偏好】")
            for l in fanLines { lines.append("- " + l) }
        }

        return CopyLibraryInsight(
            workCount: works.count,
            topTopics: topTopics,
            topWorks: topWorks,
            sceneLines: sceneLines,
            fanLines: fanLines,
            knowledgeLines: knowledgeLines,
            promptBlock: lines.joined(separator: "\n"),
            hasEnoughData: hasEnough
        )
    }

    // MARK: 生成一批参考文案并落库

    func generateDrafts(count: Int = 5, focus: String = "", extra: String = "",
                        ai: AIService) async throws -> (batchId: String, drafts: [CopyDraft]) {
        guard (1...10).contains(count) else {
            throw ServiceError.invalidInput("一次生成 1~10 条参考文案")
        }
        let insight = try buildInsight()
        let result = try await ai.chatJSON(
            CopyLibraryAIResult.self,
            purpose: .copyLibrary,
            system: PromptTemplates.copyLibrarySystem,
            user: PromptTemplates.copyLibraryUser(insight: insight.promptBlock, count: count, focus: focus, extra: extra),
            temperature: 0.95
        )
        let batchId = ID.new()
        let drafts = Self.makeDrafts(items: result.items ?? [], count: count, batchId: batchId)
        guard !drafts.isEmpty else {
            throw ServiceError.aiUnavailable("AI 没有返回可用的参考文案，请重试")
        }
        for d in drafts {
            try draftRepo.save(d)
        }
        return (batchId, drafts)
    }

    /// 把 AI 返回的条目标准化成可编辑草稿（纯函数，便于单测）
    static func makeDrafts(items: [CopyLibraryAIItem], count: Int, batchId: String, now: Date = Date()) -> [CopyDraft] {
        var result: [CopyDraft] = []
        var seenTitles = Set<String>()
        for item in items {
            if result.count >= count { break }
            let title = (item.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let body = (item.body ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty, !body.isEmpty else { continue }
            guard !seenTitles.contains(title) else { continue }
            seenTitles.insert(title)
            let direction = (item.direction ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let rationale = (item.rationale ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let scene = (item.scene ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let emotion = (item.emotion ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let duration = min(max(item.durationSec ?? 30, 10), 180)
            let topics = normalizeTopics((item.topics ?? []).joined(separator: " "))
            result.append(CopyDraft(
                id: ID.new(), title: title, body: body, topics: topics,
                direction: direction.isEmpty ? "参考方向" : direction,
                rationale: rationale.isEmpty ? "AI 根据账号历史生成的参考文案" : rationale,
                scene: scene, emotion: emotion, durationSec: duration,
                status: "draft", source: "ai", isFavorite: false, batchId: batchId,
                createdAt: now, updatedAt: now, deletedAt: nil
            ))
        }
        return result
    }

    /// 话题规整：去重、补 # 前缀
    static func normalizeTopics(_ text: String) -> [String] {
        let parts = text
            .split(whereSeparator: { " #、,，;；\n\t".contains($0) })
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        var out: [String] = []
        for p in parts {
            let tag = p.hasPrefix("#") ? p : "#" + p
            if !out.contains(tag) { out.append(tag) }
        }
        return out
    }

    static func formatCount(_ value: Double) -> String {
        if value >= 100_000_000 { return String(format: "%.1f亿", value / 100_000_000) }
        if value >= 10_000 { return String(format: "%.1f万", value / 10_000) }
        return String(format: "%.0f", value)
    }

    // MARK: 读取 / 改写 / 状态 / 删除

    func allDrafts() throws -> [CopyDraft] {
        try draftRepo.fetchAll()
    }

    @discardableResult
    func updateDraft(id: String, title: String, body: String, topicsText: String,
                     direction: String, status: String) throws -> CopyDraft {
        guard var draft = try draftRepo.fetch(id: id), draft.deletedAt == nil else {
            throw ServiceError.noData("找不到这条参考文案")
        }
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let b = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { throw ServiceError.invalidInput("标题不能为空") }
        guard !b.isEmpty else { throw ServiceError.invalidInput("文案正文不能为空") }
        let dir = direction.trimmingCharacters(in: .whitespacesAndNewlines)
        draft.title = t
        draft.body = b
        draft.topics = Self.normalizeTopics(topicsText)
        draft.direction = dir.isEmpty ? "参考方向" : dir
        draft.status = ["draft", "ready", "used"].contains(status) ? status : "draft"
        draft.updatedAt = Date()
        try draftRepo.save(draft)
        return draft
    }

    func setStatus(id: String, status: String) throws {
        guard ["draft", "ready", "used"].contains(status) else { return }
        guard var draft = try draftRepo.fetch(id: id) else {
            throw ServiceError.noData("找不到这条参考文案")
        }
        draft.status = status
        draft.updatedAt = Date()
        try draftRepo.save(draft)
    }

    func setFavorite(id: String, value: Bool) throws {
        try draftRepo.setFavorite(id: id, value: value)
    }

    func delete(id: String) throws {
        try draftRepo.softDelete(id: id)
    }

    /// 把参考文案转成可继续 AI 改写 / 配音的脚本
    @discardableResult
    func convertToScript(draftId: String) throws -> Script {
        guard var draft = try draftRepo.fetch(id: draftId), draft.deletedAt == nil else {
            throw ServiceError.noData("找不到这条参考文案")
        }
        let now = Date()
        let script = Script(
            id: ID.new(), title: draft.title, body: draft.body, performanceGuide: "",
            coverText: "", publishCopy: "", topics: draft.topics,
            scene: draft.scene.isEmpty ? Scene.clingyPuppy.rawValue : draft.scene,
            emotion: draft.emotion.isEmpty ? EmotionTag.cute.rawValue : draft.emotion,
            durationSec: draft.durationSec, characterRelation: "", intensity: "中等",
            openingStyle: "", endingHook: "", targetAudience: "",
            category: draft.direction.isEmpty ? "AI 文案库" : draft.direction,
            isFavorite: false, source: "copy_library", sourceWorkId: nil, parentScriptId: nil,
            inspirationSessionId: nil, createdAt: now, updatedAt: now, deletedAt: nil
        )
        try scriptRepo.save(script)
        draft.status = "used"
        draft.updatedAt = now
        try draftRepo.save(draft)
        return script
    }
}
