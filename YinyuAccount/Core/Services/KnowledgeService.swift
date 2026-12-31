import Foundation

struct KnowledgeService {
    let db: SQLiteDatabase
    private let repo: KnowledgeRepo
    private let workRepo: WorkRepo
    private let snapshotRepo: SnapshotRepo

    init(db: SQLiteDatabase) {
        self.db = db
        self.repo = KnowledgeRepo(db: db)
        self.workRepo = WorkRepo(db: db)
        self.snapshotRepo = SnapshotRepo(db: db)
    }

    struct MetricSpec {
        let key: String
        let label: String
        let extract: (MetricSnapshot) -> Double?
    }

    static let metrics: [MetricSpec] = [
        MetricSpec(key: "plays", label: "播放", extract: { $0.plays.map(Double.init) }),
        MetricSpec(key: "engageRate", label: "互动率", extract: { $0.engageRate }),
        MetricSpec(key: "followRate", label: "涨粉率", extract: { $0.followRate }),
        MetricSpec(key: "commentRate", label: "评论率", extract: { $0.commentRate })
    ]

    struct DimSpec {
        let category: KnowledgeCategory
        let label: String
        let extract: (Work) -> [String]
    }

    static let dimensions: [DimSpec] = [
        DimSpec(category: .voiceScene, label: "场景", extract: { w in
            guard let s = w.scene?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return [] }
            return [s]
        }),
        DimSpec(category: .emotion, label: "情绪", extract: { w in
            guard let s = w.emotion?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return [] }
            return [s]
        }),
        DimSpec(category: .opening, label: "开头方式", extract: { w in
            guard let s = w.openingStyle?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return [] }
            return [s]
        }),
        DimSpec(category: .topic, label: "话题", extract: { w in
            w.topics.map { $0.replacingOccurrences(of: "#", with: "").trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        }),
        DimSpec(category: .publishTime, label: "发布时段", extract: { w in
            guard let t = w.publishTime else { return [] }
            let hour = Calendar.current.component(.hour, from: t)
            switch hour {
            case 0..<6: return ["凌晨 0-6 点"]
            case 6..<12: return ["上午 6-12 点"]
            case 12..<18: return ["下午 12-18 点"]
            default: return ["晚间 18-24 点"]
            }
        }),
        DimSpec(category: .duration, label: "作品时长", extract: { w in
            guard let d = w.durationSec, d > 0 else { return [] }
            switch d {
            case ...20: return ["短时长（≤20秒）"]
            case 21...40: return ["中时长（21-40秒）"]
            case 41...60: return ["较长时长（41-60秒）"]
            default: return ["长时长（>60秒）"]
            }
        })
    ]

    // MARK: 全量重建知识库

    func rebuild() throws -> Int {
        let works = try workRepo.fetchAll()
        let snaps = try snapshotRepo.currentAll()
        let items: [WorkWithSnapshot] = works.map { WorkWithSnapshot(work: $0, snapshot: snaps[$0.id]) }

        // 账号整体基准（中位数）
        var overall: [String: Double] = [:]
        for m in KnowledgeService.metrics {
            let values = snaps.values.compactMap { m.extract($0) }
            if let med = StatsService.median(values), med > 0 {
                overall[m.key] = med
            }
        }

        var keptIds: [String] = []
        let now = Date()

        for dim in KnowledgeService.dimensions {
            var groups: [String: [WorkWithSnapshot]] = [:]
            for item in items {
                for key in dim.extract(item.work) {
                    groups[key, default: []].append(item)
                }
            }

            for (groupKey, groupItems) in groups {
                let n = groupItems.count
                if n == 0 { continue }
                let groupSnaps = groupItems.compactMap { $0.snapshot }

                for metric in KnowledgeService.metrics {
                    let rawValues = groupSnaps.compactMap { metric.extract($0) }
                    guard !rawValues.isEmpty, let base = overall[metric.key], base > 0 else { continue }
                    let groupMean = rawValues.reduce(0, +) / Double(rawValues.count)
                    let effect = groupMean / base
                    let consistency = Double(rawValues.filter { $0 > base }.count) / Double(rawValues.count)

                    let confidence = (1 - exp(-Double(n) / 8.0)) * consistency
                    let status: String
                    if n >= 5 {
                        status = confidence >= 0.35 ? "active" : "observing"
                    } else {
                        status = "observing"
                    }
                    let direction: String
                    if effect >= 1.1 { direction = "positive" }
                    else if effect <= 0.9 { direction = "negative" }
                    else { direction = "neutral" }

                    let cappedConfidence = n >= 5 ? min(confidence, 0.95) : min(confidence, 0.3)
                    let statement = KnowledgeService.makeStatement(
                        dimLabel: dim.label, groupKey: groupKey, metricLabel: metric.label,
                        effect: effect, n: n, status: status
                    )

                    let existingId = try existingItemId(category: dim.category.rawValue, itemKey: groupKey, metric: metric.key)
                    let item = KnowledgeItem(
                        id: existingId ?? ID.new(),
                        category: dim.category.rawValue,
                        itemKey: groupKey,
                        statement: statement,
                        effectMetric: metric.key,
                        effectSize: (effect * 100).rounded() / 100,
                        direction: direction,
                        sampleSize: n,
                        supportWorks: groupItems.map { $0.work.id },
                        confidence: (cappedConfidence * 100).rounded() / 100,
                        status: status,
                        validFrom: now,
                        lastConfirmedAt: now,
                        halfLifeDays: 90,
                        generatedBy: "stats"
                    )
                    try repo.upsert(item)
                    try repo.replaceEvidence(knowledgeId: item.id, workIds: groupItems.map { $0.work.id })
                    keptIds.append(item.id)
                }
            }
        }

        // 未再出现的旧条目归档（保留手动条目）
        try archiveStale(keeping: keptIds)
        return keptIds.count
    }

    static func makeStatement(dimLabel: String, groupKey: String, metricLabel: String, effect: Double, n: Int, status: String) -> String {
        let prefix = status == "observing" ? "观察到（样本不足）" : ""
        let effectText: String
        if effect >= 1.1 {
            effectText = String(format: "约为账号均值的 %.2f 倍（高于均值）", effect)
        } else if effect <= 0.9 {
            effectText = String(format: "约为账号均值的 %.2f 倍（低于均值）", effect)
        } else {
            effectText = String(format: "与账号均值接近（%.2f 倍）", effect)
        }
        return "\(prefix)「\(dimLabel)：\(groupKey)」的作品，\(metricLabel)\(effectText)，样本 \(n) 条"
    }

    private func existingItemId(category: String, itemKey: String, metric: String) throws -> String? {
        try db.query(
            "SELECT id FROM knowledge_items WHERE category = ? AND item_key = ? AND effect_metric = ?",
            [category, itemKey, metric]
        ).first?.string("id")
    }

    private func archiveStale(keeping ids: [String]) throws {
        let all = try repo.fetchAll()
        let keepSet = Set(ids)
        for item in all where item.generatedBy == "stats" && !keepSet.contains(item.id) && item.status != "archived" {
            try repo.setStatus(id: item.id, status: "archived")
        }
    }

    // MARK: 时间衰减

    func applyTimeDecay() throws {
        let all = try repo.fetchAll()
        let now = Date()
        for item in all where item.status == "active" {
            let days = now.timeIntervalSince(item.lastConfirmedAt) / 86400
            let recency = pow(0.5, days / max(item.halfLifeDays, 1))
            if recency < 0.5 {
                try repo.setStatus(id: item.id, status: "weakening")
            }
        }
    }

    // MARK: 检索（供灵感扩展 / 文案 / 预测注入）

    func relevantKnowledge(scene: String?, emotion: String?, topics: [String], limit: Int = 8) throws -> [KnowledgeItem] {
        let active = try repo.fetchActive()
        guard !active.isEmpty else { return [] }

        func score(_ k: KnowledgeItem) -> Double {
            var s = 1.0
            let key = k.itemKey
            if let scene = scene, !scene.isEmpty, key == scene { s += 6 }
            if let emotion = emotion, !emotion.isEmpty, key == emotion { s += 5 }
            for t in topics {
                let clean = t.replacingOccurrences(of: "#", with: "")
                if !clean.isEmpty && (key == clean || key.contains(clean)) { s += 3 }
            }
            if k.category == "voiceScene" { s += 1.2 }
            if k.category == "emotion" { s += 1.0 }
            if k.category == "opening" { s += 0.8 }
            if k.category == "topic" { s += 0.6 }
            if k.category == "copyPattern" { s += 0.5 }
            return s * k.confidence * max(abs(k.effectSize), 0.5)
        }

        return active
            .sorted { score($0) > score($1) }
            .prefix(limit)
            .map { $0 }
    }

    func allKnowledge() throws -> [KnowledgeItem] {
        try repo.fetchAll()
    }

    func setStatus(id: String, status: String) throws {
        try repo.setStatus(id: id, status: status)
    }

    func delete(id: String) throws {
        try repo.delete(id: id)
    }

    // MARK: 表现较好的同类作品

    func topWorks(scene: String? = nil, emotion: String? = nil, limit: Int = 5) throws -> [WorkWithSnapshot] {
        let works = try workRepo.fetchAll()
        let snaps = try snapshotRepo.currentAll()
        var items: [WorkWithSnapshot] = works.map { WorkWithSnapshot(work: $0, snapshot: snaps[$0.id]) }
            .filter { $0.snapshot?.plays != nil }

        let matched = items.filter { item in
            var ok = true
            if let scene = scene, !scene.isEmpty { ok = ok && item.work.scene == scene }
            if let emotion = emotion, !emotion.isEmpty { ok = ok && item.work.emotion == emotion }
            return ok
        }
        if matched.count >= 3 { items = matched }

        return items.sorted { a, b in
            let ea = a.snapshot?.engageRate ?? 0
            let eb = b.snapshot?.engageRate ?? 0
            if ea == eb { return (a.snapshot?.plays ?? 0) > (b.snapshot?.plays ?? 0) }
            return ea > eb
        }.prefix(limit).map { $0 }
    }

    /// 是否有足够的账号数据支撑（默认：至少 5 条有效作品）
    func hasEnoughData() throws -> Bool {
        let works = try workRepo.fetchAll()
        let snaps = try snapshotRepo.currentAll()
        let valid = works.filter { snaps[$0.id]?.plays != nil }.count
        return valid >= 5
    }
}
