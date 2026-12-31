import Foundation

struct StudioMemory {
    let knowledge: [KnowledgeItem]
    let topWorks: [WorkWithSnapshot]
    let persona: FanPersonaSnapshot?
    let hasEnoughData: Bool
    let promptBlock: String
}

struct StudioService {
    let db: SQLiteDatabase
    private let knowledgeService: KnowledgeService
    private let analysisRepo: AnalysisRepo
    private let scriptRepo: ScriptRepo
    private let inspirationRepo: InspirationRepo

    init(db: SQLiteDatabase) {
        self.db = db
        self.knowledgeService = KnowledgeService(db: db)
        self.analysisRepo = AnalysisRepo(db: db)
        self.scriptRepo = ScriptRepo(db: db)
        self.inspirationRepo = InspirationRepo(db: db)
    }

    // MARK: 账号记忆检索

    func buildMemory(scene: String? = nil, emotion: String? = nil, topics: [String] = []) throws -> StudioMemory {
        let knowledge = try knowledgeService.relevantKnowledge(scene: scene, emotion: emotion, topics: topics, limit: 8)
        let topWorks = try knowledgeService.topWorks(scene: scene, emotion: emotion, limit: 5)
        let persona = try analysisRepo.latestPersona()
        let hasEnough = try knowledgeService.hasEnoughData()
        let block = PromptTemplates.memoryBlock(knowledge: knowledge, topWorks: topWorks, persona: persona, hasEnoughData: hasEnough)
        return StudioMemory(knowledge: knowledge, topWorks: topWorks, persona: persona, hasEnoughData: hasEnough, promptBlock: block)
    }

    // MARK: 灵感扩展

    func expandInspiration(seed: String, constraints: String, ai: AIService) async throws -> (InspirationSession, [InspirationOption]) {
        let trimmed = seed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw ServiceError.noData("请先输入一句灵感或关键词")
        }
        let memory = try buildMemory()

        let result = try await ai.chatJSON(
            InspirationAIResult.self,
            purpose: .inspiration,
            system: PromptTemplates.inspirationSystem,
            user: PromptTemplates.inspirationUser(seed: trimmed, constraints: constraints, memory: memory.promptBlock),
            temperature: 0.9
        )
        let directions = result.directions ?? []
        guard !directions.isEmpty else {
            throw ServiceError.aiUnavailable("AI 没有返回可用的方向方案，请重试")
        }

        let session = InspirationSession(
            id: ID.new(), seedText: trimmed,
            contextJson: AnalysisService.toJSON([
                "has_enough_data": memory.hasEnoughData,
                "knowledge_count": memory.knowledge.count,
                "persona_sample": memory.persona?.sampleSize ?? 0
            ]),
            memoryUsedJson: AnalysisService.toJSON([
                "knowledge_ids": memory.knowledge.map { $0.id },
                "work_ids": memory.topWorks.map { $0.work.id }
            ]),
            createdAt: Date()
        )
        try inspirationRepo.saveSession(session)

        let options: [InspirationOption] = directions.enumerated().map { index, d in
            let rawConfidence = d.confidence ?? 0.5
            var confidence = min(max(rawConfidence, 0.05), 0.95)
            let dataBacked = memory.hasEnoughData && !memory.knowledge.isEmpty && confidence >= 0.4
            if !dataBacked {
                confidence = min(confidence, 0.4)
            }
            let name = d.name?.trimmingCharacters(in: .whitespacesAndNewlines)
            return InspirationOption(
                id: ID.new(), sessionId: session.id,
                name: (name?.isEmpty ?? true) ? "方向 \(index + 1)" : name!,
                styleTags: d.styleTags ?? [],
                emotion: d.emotion ?? "",
                relation: d.relation ?? "",
                suggestedDurationSec: d.suggestedDurationSec ?? 30,
                rationale: d.rationale ?? "AI 未给出依据说明",
                isDataBacked: dataBacked,
                confidence: (confidence * 100).rounded() / 100,
                isSelected: false, createdScriptId: nil
            )
        }
        try inspirationRepo.insertOptions(options)
        return (session, options)
    }

    // MARK: 完整文案生成

    func generateScript(theme: String, scene: String, emotion: String, durationSec: Int,
                        relation: String, intensity: String, openingStyle: String, endingHook: String,
                        targetAudience: String, sessionId: String?, optionId: String?,
                        ai: AIService) async throws -> Script {
        let memory = try buildMemory(scene: scene, emotion: emotion, topics: [theme])

        let result = try await ai.chatJSON(
            ScriptAIResult.self,
            purpose: .scriptGenerate,
            system: PromptTemplates.scriptSystem,
            user: PromptTemplates.scriptUser(
                theme: theme, scene: scene, emotion: emotion, durationSec: durationSec,
                relation: relation, intensity: intensity, openingStyle: openingStyle,
                endingHook: endingHook, targetAudience: targetAudience, memory: memory.promptBlock
            ),
            temperature: 0.95
        )
        guard let body = result.body, !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ServiceError.aiUnavailable("AI 没有返回台词内容，请重试")
        }

        let now = Date()
        var script = Script(
            id: ID.new(),
            title: result.title?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? result.title! : theme,
            body: body,
            performanceGuide: result.performanceGuide ?? "",
            coverText: result.coverText ?? "",
            publishCopy: result.publishCopy ?? "",
            topics: result.topics ?? [],
            scene: scene, emotion: emotion, durationSec: durationSec,
            characterRelation: relation, intensity: intensity,
            openingStyle: openingStyle, endingHook: endingHook, targetAudience: targetAudience,
            category: scene.isEmpty ? "未分类" : scene,
            isFavorite: false, source: "ai", sourceWorkId: nil,
            parentScriptId: nil, inspirationSessionId: sessionId,
            createdAt: now, updatedAt: now, deletedAt: nil
        )
        // 记录本地创作依据引用（存到 performanceGuide 尾部不优雅，改为写入版本快照）
        try scriptRepo.save(script)
        try saveVersion(script: script, summary: "AI 生成", versionNo: 1)

        if let optionId = optionId, let sessionId = sessionId {
            try? inspirationRepo.markSelected(optionId: optionId)
            try? inspirationRepo.linkScript(optionId: optionId, scriptId: script.id)
        }
        _ = sessionId

        if let rationale = result.rationale, !rationale.isEmpty {
            script.performanceGuide = script.performanceGuide + "\n\n【创作依据】\(rationale)"
            script.updatedAt = Date()
            try scriptRepo.save(script)
        }
        return script
    }

    // MARK: 改写

    func rewriteScript(script: Script, request: String, ai: AIService) async throws -> Script {
        let req = request.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !req.isEmpty else { throw ServiceError.noData("请输入改写要求") }
        let memory = try buildMemory(scene: script.scene, emotion: script.emotion, topics: script.topics)

        let result = try await ai.chatJSON(
            RewriteAIResult.self,
            purpose: .scriptRewrite,
            system: PromptTemplates.rewriteSystem,
            user: PromptTemplates.rewriteUser(script: script, request: req, memory: memory.promptBlock),
            temperature: 0.9
        )
        guard let body = result.body, !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ServiceError.aiUnavailable("AI 没有返回改写后的台词，请重试")
        }

        var updated = script
        if let t = result.title, !t.isEmpty { updated.title = t }
        updated.body = body
        if let g = result.performanceGuide { updated.performanceGuide = g }
        if let c = result.coverText { updated.coverText = c }
        if let p = result.publishCopy { updated.publishCopy = p }
        if let t = result.topics, !t.isEmpty { updated.topics = t }
        updated.parentScriptId = script.id
        updated.updatedAt = Date()

        try scriptRepo.save(updated)
        let versionNo = try scriptRepo.nextVersionNo(scriptId: script.id)
        try saveVersion(script: updated, summary: result.changeSummary ?? req, versionNo: versionNo)
        return updated
    }

    private func saveVersion(script: Script, summary: String, versionNo: Int) throws {
        let version = ScriptVersion(
            id: ID.new(), scriptId: script.id, versionNo: versionNo,
            snapshotJson: JSONCoding.encode(script), changeSummary: summary,
            aiRequestId: nil, createdAt: Date()
        )
        try scriptRepo.saveVersion(version)
    }

    func versions(scriptId: String) throws -> [ScriptVersion] {
        try scriptRepo.versions(scriptId: scriptId)
    }

    func options(sessionId: String) throws -> [InspirationOption] {
        try inspirationRepo.fetchOptions(sessionId: sessionId)
    }
}
