import Foundation

// MARK: - 作品

struct WorkRepo {
    let db: SQLiteDatabase

    func fetchAll(includeDeleted: Bool = false) throws -> [Work] {
        let sql = includeDeleted
            ? "SELECT * FROM works ORDER BY COALESCE(publish_time, created_at) DESC"
            : "SELECT * FROM works WHERE deleted_at IS NULL ORDER BY COALESCE(publish_time, created_at) DESC"
        return try db.query(sql).map(WorkRepo.map)
    }

    func fetch(id: String) throws -> Work? {
        try db.query("SELECT * FROM works WHERE id = ?", [id]).first.map(WorkRepo.map)
    }

    func fetchByDedupe(_ key: String) throws -> Work? {
        try db.query("SELECT * FROM works WHERE dedupe_key = ?", [key]).first.map(WorkRepo.map)
    }

    func save(_ w: Work) throws {
        // 必须用 UPSERT 而不是 INSERT OR REPLACE：REPLACE 会先删掉旧作品行，
        // 在 work_metric_snapshots / work_analyses 的 ON DELETE CASCADE 下会把历史快照与分析一起删掉
        try db.run("""
        INSERT INTO works
        (id, platform_work_id, title, dedupe_key, publish_time, duration_sec, topics_json,
         scene, emotion, opening_style, cover_text, script_id, source, created_at, updated_at, deleted_at)
        VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
        ON CONFLICT(id) DO UPDATE SET
          platform_work_id = excluded.platform_work_id,
          title = excluded.title,
          dedupe_key = excluded.dedupe_key,
          publish_time = excluded.publish_time,
          duration_sec = excluded.duration_sec,
          topics_json = excluded.topics_json,
          scene = excluded.scene,
          emotion = excluded.emotion,
          opening_style = excluded.opening_style,
          cover_text = excluded.cover_text,
          script_id = excluded.script_id,
          source = excluded.source,
          created_at = excluded.created_at,
          updated_at = excluded.updated_at,
          deleted_at = excluded.deleted_at
        """, [
            w.id, w.platformWorkId, w.title, w.dedupeKey, w.publishTime, w.durationSec,
            JSONCoding.encode(w.topics), w.scene, w.emotion, w.openingStyle, w.coverText,
            w.scriptId, w.source, w.createdAt, w.updatedAt, w.deletedAt
        ])
        db.notifyChanged()
    }

    func softDelete(id: String) throws {
        try db.run("UPDATE works SET deleted_at = ?, updated_at = ? WHERE id = ?", [Date(), Date(), id])
        db.notifyChanged()
    }

    func restore(id: String) throws {
        try db.run("UPDATE works SET deleted_at = NULL, updated_at = ? WHERE id = ?", [Date(), id])
        db.notifyChanged()
    }

    func hardDelete(id: String) throws {
        try db.run("DELETE FROM works WHERE id = ?", [id])
        db.notifyChanged()
    }

    static func map(_ r: DBRow) -> Work {
        Work(
            id: r.string("id") ?? "",
            platformWorkId: r.string("platform_work_id"),
            title: r.string("title") ?? "",
            dedupeKey: r.string("dedupe_key") ?? "",
            publishTime: r.date("publish_time"),
            durationSec: r.int("duration_sec"),
            topics: r.stringArray("topics_json"),
            scene: r.string("scene"),
            emotion: r.string("emotion"),
            openingStyle: r.string("opening_style"),
            coverText: r.string("cover_text"),
            scriptId: r.string("script_id"),
            source: r.string("source") ?? "manual",
            createdAt: r.date("created_at") ?? Date(),
            updatedAt: r.date("updated_at") ?? Date(),
            deletedAt: r.date("deleted_at")
        )
    }
}

// MARK: - 指标快照

struct SnapshotRepo {
    let db: SQLiteDatabase

    func currentAll() throws -> [String: MetricSnapshot] {
        var dict: [String: MetricSnapshot] = [:]
        for row in try db.query("SELECT * FROM work_metric_snapshots WHERE is_current = 1 ORDER BY captured_at DESC") {
            let m = SnapshotRepo.map(row)
            if dict[m.workId] == nil { dict[m.workId] = m }
        }
        return dict
    }

    func current(workId: String) throws -> MetricSnapshot? {
        try db.query("SELECT * FROM work_metric_snapshots WHERE work_id = ? AND is_current = 1 ORDER BY captured_at DESC LIMIT 1", [workId])
            .first.map(SnapshotRepo.map)
    }

    func history(workId: String) throws -> [MetricSnapshot] {
        try db.query("SELECT * FROM work_metric_snapshots WHERE work_id = ? ORDER BY captured_at ASC", [workId])
            .map(SnapshotRepo.map)
    }

    func insert(_ s: MetricSnapshot, markPreviousOutdated: Bool = true) throws {
        if markPreviousOutdated {
            try db.run("UPDATE work_metric_snapshots SET is_current = 0 WHERE work_id = ?", [s.workId])
        }
        try db.run("""
        INSERT OR REPLACE INTO work_metric_snapshots
        (id, work_id, captured_at, plays, likes, comments, shares, collects, followers_gained,
         followers_lost, completion_rate, avg_watch_sec, source, screenshot_id, field_confidence, is_current, created_at)
        VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
        """, [
            s.id, s.workId, s.capturedAt, s.plays, s.likes, s.comments, s.shares, s.collects,
            s.followersGained, s.followersLost, s.completionRate, s.avgWatchSec, s.source,
            s.screenshotId, s.fieldConfidence, s.isCurrent ? 1 : 0, Date()
        ])
        db.notifyChanged()
    }

    func deleteHistory(workId: String) throws {
        try db.run("DELETE FROM work_metric_snapshots WHERE work_id = ?", [workId])
        db.notifyChanged()
    }

    static func map(_ r: DBRow) -> MetricSnapshot {
        MetricSnapshot(
            id: r.string("id") ?? "",
            workId: r.string("work_id") ?? "",
            capturedAt: r.date("captured_at") ?? Date(),
            plays: r.int("plays"),
            likes: r.int("likes"),
            comments: r.int("comments"),
            shares: r.int("shares"),
            collects: r.int("collects"),
            followersGained: r.int("followers_gained"),
            followersLost: r.int("followers_lost"),
            completionRate: r.double("completion_rate"),
            avgWatchSec: r.double("avg_watch_sec"),
            source: r.string("source") ?? "manual",
            screenshotId: r.string("screenshot_id"),
            fieldConfidence: r.double("field_confidence") ?? 1.0,
            isCurrent: r.bool("is_current")
        )
    }
}

// MARK: - 截图

struct ScreenshotRepo {
    let db: SQLiteDatabase

    func insert(_ s: ScreenshotRecord) throws {
        try db.run("""
        INSERT INTO screenshots
        (id, file_name, local_path, file_sha256, screen_type, imported_at, ocr_status,
         ocr_text, parsed_json, parser_engine, parser_ver, linked_work_id, review_status)
        VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?)
        """, [
            s.id, s.fileName, s.localPath, s.fileSha256, s.screenType, s.importedAt,
            s.ocrStatus, s.ocrText, s.parsedJson, s.parserEngine, s.parserVer,
            s.linkedWorkId, s.reviewStatus
        ])
        db.notifyChanged()
    }

    func fetchBySha(_ sha: String) throws -> ScreenshotRecord? {
        try db.query("SELECT * FROM screenshots WHERE file_sha256 = ?", [sha]).first.map(ScreenshotRepo.map)
    }

    func fetch(id: String) throws -> ScreenshotRecord? {
        try db.query("SELECT * FROM screenshots WHERE id = ?", [id]).first.map(ScreenshotRepo.map)
    }

    func fetchAll() throws -> [ScreenshotRecord] {
        try db.query("SELECT * FROM screenshots ORDER BY imported_at DESC").map(ScreenshotRepo.map)
    }

    func updateParsed(id: String, screenType: String?, ocrText: String?, parsedJson: String?,
                      ocrStatus: String, engine: String, ver: String) throws {
        try db.run("""
        UPDATE screenshots SET screen_type = ?, ocr_text = ?, parsed_json = ?, ocr_status = ?,
        parser_engine = ?, parser_ver = ? WHERE id = ?
        """, [screenType, ocrText, parsedJson, ocrStatus, engine, ver, id])
    }

    func updateReview(id: String, status: String, linkedWorkId: String? = nil) throws {
        if let workId = linkedWorkId {
            try db.run("UPDATE screenshots SET review_status = ?, linked_work_id = ? WHERE id = ?", [status, workId, id])
        } else {
            try db.run("UPDATE screenshots SET review_status = ? WHERE id = ?", [status, id])
        }
        db.notifyChanged()
    }

    func delete(id: String) throws {
        try db.run("DELETE FROM screenshots WHERE id = ?", [id])
        db.notifyChanged()
    }

    func replaceFields(screenshotId: String, fields: [ScreenshotField]) throws {
        try db.run("DELETE FROM screenshot_fields WHERE screenshot_id = ?", [screenshotId])
        for f in fields {
            try db.run("""
            INSERT INTO screenshot_fields
            (id, screenshot_id, field_key, raw_value, parsed_value, normalized_num, confidence,
             ambiguity, issue_note, confirmed_value, is_confirmed, bbox_json)
            VALUES (?,?,?,?,?,?,?,?,?,?,?,?)
            """, [
                f.id, screenshotId, f.fieldKey, f.rawValue, f.parsedValue, f.normalizedNum,
                f.confidence, f.ambiguity, f.issueNote, f.confirmedValue, f.isConfirmed ? 1 : 0, f.bboxJson
            ])
        }
    }

    func fields(screenshotId: String) throws -> [ScreenshotField] {
        try db.query("SELECT * FROM screenshot_fields WHERE screenshot_id = ?", [screenshotId]).map { r in
            ScreenshotField(
                id: r.string("id") ?? "",
                screenshotId: r.string("screenshot_id") ?? "",
                fieldKey: r.string("field_key") ?? "",
                rawValue: r.string("raw_value"),
                parsedValue: r.string("parsed_value"),
                normalizedNum: r.double("normalized_num"),
                confidence: r.double("confidence") ?? 0,
                ambiguity: r.int("ambiguity") ?? 0,
                issueNote: r.string("issue_note"),
                confirmedValue: r.string("confirmed_value"),
                isConfirmed: r.bool("is_confirmed"),
                bboxJson: r.string("bbox_json")
            )
        }
    }

    static func map(_ r: DBRow) -> ScreenshotRecord {
        ScreenshotRecord(
            id: r.string("id") ?? "",
            fileName: r.string("file_name"),
            localPath: r.string("local_path") ?? "",
            fileSha256: r.string("file_sha256") ?? "",
            screenType: r.string("screen_type"),
            importedAt: r.date("imported_at") ?? Date(),
            ocrStatus: r.string("ocr_status") ?? "pending",
            ocrText: r.string("ocr_text"),
            parsedJson: r.string("parsed_json"),
            parserEngine: r.string("parser_engine"),
            parserVer: r.string("parser_ver"),
            linkedWorkId: r.string("linked_work_id"),
            reviewStatus: r.string("review_status") ?? "draft"
        )
    }
}

// MARK: - 分析 / 体检 / 画像 / 评论

struct AnalysisRepo {
    let db: SQLiteDatabase

    func saveWorkAnalysis(_ a: WorkAnalysis) throws {
        try db.run("""
        INSERT OR REPLACE INTO work_analyses
        (id, work_id, analyzed_at, overall_score, opening_score, emotion_score, interaction_score,
         follow_score, scores_json, comparison_json, sample_size, confidence, model_version, ai_request_id)
        VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?)
        """, [
            a.id, a.workId, a.analyzedAt, a.overallScore, a.openingScore, a.emotionScore,
            a.interactionScore, a.followScore, a.scoresJson, a.comparisonJson,
            a.sampleSize, a.confidence, a.modelVersion, nil
        ])
        db.notifyChanged()
    }

    func latestWorkAnalysis(workId: String) throws -> WorkAnalysis? {
        guard let r = try db.query("SELECT * FROM work_analyses WHERE work_id = ? ORDER BY analyzed_at DESC LIMIT 1", [workId]).first else { return nil }
        return WorkAnalysis(
            id: r.string("id") ?? "", workId: r.string("work_id") ?? "",
            analyzedAt: r.date("analyzed_at") ?? Date(),
            overallScore: r.double("overall_score") ?? 0, openingScore: r.double("opening_score") ?? 0,
            emotionScore: r.double("emotion_score") ?? 0, interactionScore: r.double("interaction_score") ?? 0,
            followScore: r.double("follow_score") ?? 0, scoresJson: r.string("scores_json") ?? "{}",
            comparisonJson: r.string("comparison_json") ?? "{}", sampleSize: r.int("sample_size") ?? 0,
            confidence: r.double("confidence") ?? 0, modelVersion: r.string("model_version")
        )
    }

    func saveCheckup(_ c: AccountCheckup) throws {
        try db.run("""
        INSERT OR REPLACE INTO account_checkups
        (id, created_at, period_days, overall_score, dimensions_json, strengths_json, issues_json,
         risks_json, suggestions_json, sample_size, data_coverage_json, confidence, model_version, ai_request_id)
        VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?)
        """, [
            c.id, c.createdAt, c.periodDays, c.overallScore, JSONCoding.encode(c.dimensions),
            JSONCoding.encode(c.strengths), JSONCoding.encode(c.issues), JSONCoding.encode(c.risks),
            JSONCoding.encode(c.suggestions), c.sampleSize, JSONCoding.encode(c.dataCoverage),
            c.confidence, nil, nil
        ])
        db.notifyChanged()
    }

    func latestCheckup() throws -> AccountCheckup? {
        guard let r = try db.query("SELECT * FROM account_checkups ORDER BY created_at DESC LIMIT 1").first else { return nil }
        return AccountCheckup(
            id: r.string("id") ?? "", createdAt: r.date("created_at") ?? Date(),
            periodDays: r.int("period_days"), overallScore: r.double("overall_score") ?? 0,
            dimensions: JSONCoding.decode([CheckupDimension].self, from: r.string("dimensions_json")) ?? [],
            strengths: r.stringArray("strengths_json"), issues: r.stringArray("issues_json"),
            risks: r.stringArray("risks_json"), suggestions: r.stringArray("suggestions_json"),
            sampleSize: r.int("sample_size") ?? 0,
            dataCoverage: JSONCoding.decode([String: Double].self, from: r.string("data_coverage_json")) ?? [:],
            confidence: r.double("confidence") ?? 0
        )
    }

    func savePersona(_ p: FanPersonaSnapshot) throws {
        try db.run("""
        INSERT OR REPLACE INTO fan_persona_snapshots
        (id, captured_at, source, screenshot_id, sample_size, interests_json, voice_pref_json,
         emotion_pref_json, title_style_json, keywords_json, habits_json, confidence, caveats_json)
        VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?)
        """, [
            p.id, p.capturedAt, p.source, p.screenshotId, p.sampleSize,
            JSONCoding.encode(p.interests), JSONCoding.encode(p.voicePrefs), JSONCoding.encode(p.emotionPrefs),
            JSONCoding.encode(p.titleStyles), JSONCoding.encode(p.keywords), JSONCoding.encode(p.habits),
            p.confidence, JSONCoding.encode(p.caveats)
        ])
        db.notifyChanged()
    }

    func latestPersona() throws -> FanPersonaSnapshot? {
        guard let r = try db.query("SELECT * FROM fan_persona_snapshots ORDER BY captured_at DESC LIMIT 1").first else { return nil }
        return FanPersonaSnapshot(
            id: r.string("id") ?? "", capturedAt: r.date("captured_at") ?? Date(),
            source: r.string("source") ?? "comment", screenshotId: r.string("screenshot_id"),
            sampleSize: r.int("sample_size") ?? 0,
            interests: r.stringArray("interests_json"),
            voicePrefs: r.stringArray("voice_pref_json"),
            emotionPrefs: r.stringArray("emotion_pref_json"),
            titleStyles: r.stringArray("title_style_json"),
            keywords: r.stringArray("keywords_json"),
            habits: r.stringArray("habits_json"),
            confidence: r.double("confidence") ?? 0,
            caveats: r.stringArray("caveats_json")
        )
    }

    func insertComments(_ items: [CommentSample]) throws {
        for c in items {
            try db.run("""
            INSERT OR REPLACE INTO comments
            (id, work_id, content, sentiment, keywords_json, like_count, source_screenshot_id, created_at)
            VALUES (?,?,?,?,?,?,?,?)
            """, [
                c.id, c.workId, c.content, c.sentiment, JSONCoding.encode(c.keywords),
                c.likeCount, c.sourceScreenshotId, c.createdAt
            ])
        }
        db.notifyChanged()
    }

    func fetchComments(limit: Int = 500) throws -> [CommentSample] {
        try db.query("SELECT * FROM comments ORDER BY created_at DESC LIMIT ?", [limit]).map { r in
            CommentSample(
                id: r.string("id") ?? "", workId: r.string("work_id"),
                content: r.string("content") ?? "", sentiment: r.string("sentiment"),
                keywords: r.stringArray("keywords_json"), likeCount: r.int("like_count"),
                sourceScreenshotId: r.string("source_screenshot_id"),
                createdAt: r.date("created_at") ?? Date()
            )
        }
    }

    func commentCount() throws -> Int {
        try db.scalarInt("SELECT COUNT(*) FROM comments")
    }
}

// MARK: - 知识库

struct KnowledgeRepo {
    let db: SQLiteDatabase

    func fetchAll() throws -> [KnowledgeItem] {
        try db.query("SELECT * FROM knowledge_items ORDER BY confidence DESC, sample_size DESC").map(KnowledgeRepo.map)
    }

    func fetchActive() throws -> [KnowledgeItem] {
        try db.query("SELECT * FROM knowledge_items WHERE status IN ('active','weakening') AND confidence >= 0.35 ORDER BY confidence * ABS(effect_size) DESC").map(KnowledgeRepo.map)
    }

    func upsert(_ k: KnowledgeItem) throws {
        try db.run("""
        INSERT INTO knowledge_items
        (id, category, item_key, statement, effect_metric, effect_size, direction, sample_size,
         support_works_json, confidence, status, valid_from, last_confirmed_at, half_life_days,
         generated_by, created_at, updated_at)
        VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
        ON CONFLICT(category, item_key, effect_metric) DO UPDATE SET
          statement = excluded.statement,
          effect_size = excluded.effect_size,
          direction = excluded.direction,
          sample_size = excluded.sample_size,
          support_works_json = excluded.support_works_json,
          confidence = excluded.confidence,
          status = excluded.status,
          last_confirmed_at = excluded.last_confirmed_at,
          updated_at = excluded.updated_at
        """, [
            k.id, k.category, k.itemKey, k.statement, k.effectMetric, k.effectSize, k.direction,
            k.sampleSize, JSONCoding.encode(k.supportWorks), k.confidence, k.status,
            k.validFrom, k.lastConfirmedAt, k.halfLifeDays, k.generatedBy, k.validFrom, Date()
        ])
        db.notifyChanged()
    }

    func setStatus(id: String, status: String) throws {
        try db.run("UPDATE knowledge_items SET status = ?, updated_at = ? WHERE id = ?", [status, Date(), id])
        db.notifyChanged()
    }

    func delete(id: String) throws {
        try db.run("DELETE FROM knowledge_items WHERE id = ?", [id])
        db.notifyChanged()
    }

    func replaceEvidence(knowledgeId: String, workIds: [String]) throws {
        try db.run("DELETE FROM knowledge_evidence WHERE knowledge_id = ?", [knowledgeId])
        for wid in workIds {
            try db.run("INSERT INTO knowledge_evidence (id, knowledge_id, work_id, snapshot_id, contribution, note) VALUES (?,?,?,?,?,?)",
                       [ID.new(), knowledgeId, wid, nil, 1.0, nil])
        }
    }

    func evidenceWorkIds(knowledgeId: String) throws -> [String] {
        try db.query("SELECT work_id FROM knowledge_evidence WHERE knowledge_id = ?", [knowledgeId]).compactMap { $0.string("work_id") }
    }

    func archiveMissing(keeping ids: [String]) throws {
        guard !ids.isEmpty else {
            try db.run("UPDATE knowledge_items SET status = 'archived' WHERE generated_by = 'stats' AND status != 'archived' AND category != 'manual'")
            return
        }
        let placeholders = ids.map { _ in "?" }.joined(separator: ",")
        try db.run("UPDATE knowledge_items SET status = 'archived' WHERE generated_by = 'stats' AND status != 'archived' AND id NOT IN (\(placeholders))",
                   ids.map { Optional($0) })
    }

    static func map(_ r: DBRow) -> KnowledgeItem {
        KnowledgeItem(
            id: r.string("id") ?? "",
            category: r.string("category") ?? "",
            itemKey: r.string("item_key") ?? "",
            statement: r.string("statement") ?? "",
            effectMetric: r.string("effect_metric") ?? "plays",
            effectSize: r.double("effect_size") ?? 1.0,
            direction: r.string("direction") ?? "neutral",
            sampleSize: r.int("sample_size") ?? 0,
            supportWorks: r.stringArray("support_works_json"),
            confidence: r.double("confidence") ?? 0,
            status: r.string("status") ?? "observing",
            validFrom: r.date("valid_from") ?? Date(),
            lastConfirmedAt: r.date("last_confirmed_at") ?? Date(),
            halfLifeDays: r.double("half_life_days") ?? 90,
            generatedBy: r.string("generated_by") ?? "stats"
        )
    }
}

// MARK: - 文案库

struct ScriptRepo {
    let db: SQLiteDatabase

    func fetchAll(includeDeleted: Bool = false) throws -> [Script] {
        let sql = includeDeleted
            ? "SELECT * FROM scripts ORDER BY updated_at DESC"
            : "SELECT * FROM scripts WHERE deleted_at IS NULL ORDER BY updated_at DESC"
        return try db.query(sql).map(ScriptRepo.map)
    }

    func fetch(id: String) throws -> Script? {
        try db.query("SELECT * FROM scripts WHERE id = ?", [id]).first.map(ScriptRepo.map)
    }

    func save(_ s: Script) throws {
        try db.run("""
        INSERT OR REPLACE INTO scripts
        (id, title, body, performance_guide, cover_text, publish_copy, topics_json, scene, emotion,
         duration_sec, character_relation, intensity, opening_style, ending_hook, target_audience,
         category, is_favorite, source, source_work_id, parent_script_id, inspiration_session_id,
         created_at, updated_at, deleted_at)
        VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
        """, [
            s.id, s.title, s.body, s.performanceGuide, s.coverText, s.publishCopy,
            JSONCoding.encode(s.topics), s.scene, s.emotion, s.durationSec, s.characterRelation,
            s.intensity, s.openingStyle, s.endingHook, s.targetAudience, s.category,
            s.isFavorite ? 1 : 0, s.source, s.sourceWorkId, s.parentScriptId, s.inspirationSessionId,
            s.createdAt, s.updatedAt, s.deletedAt
        ])
        db.notifyChanged()
    }

    func softDelete(id: String) throws {
        try db.run("UPDATE scripts SET deleted_at = ?, updated_at = ? WHERE id = ?", [Date(), Date(), id])
        db.notifyChanged()
    }

    func hardDelete(id: String) throws {
        try db.run("DELETE FROM scripts WHERE id = ?", [id])
        db.notifyChanged()
    }

    func setFavorite(id: String, value: Bool) throws {
        try db.run("UPDATE scripts SET is_favorite = ?, updated_at = ? WHERE id = ?", [value ? 1 : 0, Date(), id])
        db.notifyChanged()
    }

    func saveVersion(_ v: ScriptVersion) throws {
        try db.run("""
        INSERT INTO script_versions (id, script_id, version_no, snapshot_json, change_summary, ai_request_id, created_at)
        VALUES (?,?,?,?,?,?,?)
        """, [v.id, v.scriptId, v.versionNo, v.snapshotJson, v.changeSummary, v.aiRequestId, v.createdAt])
    }

    func versions(scriptId: String) throws -> [ScriptVersion] {
        try db.query("SELECT * FROM script_versions WHERE script_id = ? ORDER BY version_no DESC", [scriptId]).map { r in
            ScriptVersion(
                id: r.string("id") ?? "", scriptId: r.string("script_id") ?? "",
                versionNo: r.int("version_no") ?? 1, snapshotJson: r.string("snapshot_json") ?? "{}",
                changeSummary: r.string("change_summary") ?? "", aiRequestId: r.string("ai_request_id"),
                createdAt: r.date("created_at") ?? Date()
            )
        }
    }

    func nextVersionNo(scriptId: String) throws -> Int {
        try db.scalarInt("SELECT COALESCE(MAX(version_no), 0) FROM script_versions WHERE script_id = ?", [scriptId]) + 1
    }

    static func map(_ r: DBRow) -> Script {
        Script(
            id: r.string("id") ?? "",
            title: r.string("title") ?? "",
            body: r.string("body") ?? "",
            performanceGuide: r.string("performance_guide") ?? "",
            coverText: r.string("cover_text") ?? "",
            publishCopy: r.string("publish_copy") ?? "",
            topics: r.stringArray("topics_json"),
            scene: r.string("scene") ?? "",
            emotion: r.string("emotion") ?? "",
            durationSec: r.int("duration_sec") ?? 30,
            characterRelation: r.string("character_relation") ?? "",
            intensity: r.string("intensity") ?? "中等",
            openingStyle: r.string("opening_style") ?? "",
            endingHook: r.string("ending_hook") ?? "",
            targetAudience: r.string("target_audience") ?? "",
            category: r.string("category") ?? "未分类",
            isFavorite: r.bool("is_favorite"),
            source: r.string("source") ?? "manual",
            sourceWorkId: r.string("source_work_id"),
            parentScriptId: r.string("parent_script_id"),
            inspirationSessionId: r.string("inspiration_session_id"),
            createdAt: r.date("created_at") ?? Date(),
            updatedAt: r.date("updated_at") ?? Date(),
            deletedAt: r.date("deleted_at")
        )
    }
}

// MARK: - 灵感扩展

struct InspirationRepo {
    let db: SQLiteDatabase

    func saveSession(_ s: InspirationSession) throws {
        try db.run("""
        INSERT OR REPLACE INTO inspiration_sessions
        (id, seed_text, seed_keywords_json, context_json, memory_used_json, ai_request_id, created_at)
        VALUES (?,?,?,?,?,?,?)
        """, [s.id, s.seedText, "[]", s.contextJson, s.memoryUsedJson, nil, s.createdAt])
    }

    func insertOptions(_ options: [InspirationOption]) throws {
        for o in options {
            try db.run("""
            INSERT OR REPLACE INTO inspiration_options
            (id, session_id, direction_name, style_tags_json, emotion, relation, suggested_duration_sec,
             rationale, grounding_json, confidence, is_selected, created_script_id)
            VALUES (?,?,?,?,?,?,?,?,?,?,?,?)
            """, [
                o.id, o.sessionId, o.name, JSONCoding.encode(o.styleTags), o.emotion, o.relation,
                o.suggestedDurationSec, o.rationale,
                JSONCoding.encode(["is_data_backed": o.isDataBacked]),
                o.confidence, o.isSelected ? 1 : 0, o.createdScriptId
            ])
        }
        db.notifyChanged()
    }

    func fetchOptions(sessionId: String) throws -> [InspirationOption] {
        try db.query("SELECT * FROM inspiration_options WHERE session_id = ?", [sessionId]).map { r in
            let grounding = JSONCoding.decode([String: Bool].self, from: r.string("grounding_json"))
            return InspirationOption(
                id: r.string("id") ?? "", sessionId: r.string("session_id") ?? "",
                name: r.string("direction_name") ?? "",
                styleTags: r.stringArray("style_tags_json"),
                emotion: r.string("emotion") ?? "", relation: r.string("relation") ?? "",
                suggestedDurationSec: r.int("suggested_duration_sec") ?? 30,
                rationale: r.string("rationale") ?? "",
                isDataBacked: grounding?["is_data_backed"] ?? false,
                confidence: r.double("confidence") ?? 0,
                isSelected: r.bool("is_selected"),
                createdScriptId: r.string("created_script_id")
            )
        }
    }

    func markSelected(optionId: String) throws {
        try db.run("UPDATE inspiration_options SET is_selected = 1 WHERE id = ?", [optionId])
    }

    func linkScript(optionId: String, scriptId: String) throws {
        try db.run("UPDATE inspiration_options SET created_script_id = ? WHERE id = ?", [scriptId, optionId])
    }

    func delete(sessionId: String) throws {
        try db.run("DELETE FROM inspiration_sessions WHERE id = ?", [sessionId])
        db.notifyChanged()
    }
}

// MARK: - 预测

struct PredictionRepo {
    let db: SQLiteDatabase

    func save(_ p: PredictionRecord) throws {
        try db.run("""
        INSERT OR REPLACE INTO predictions
        (id, draft_json, created_at, horizon, plays_low, plays_high, likes_low, likes_high,
         comments_low, comments_high, shares_low, shares_high, followers_low, followers_high,
         expected_plays, basis_json, sample_size, confidence, confidence_level, model_version, status)
        VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
        """, [
            p.id, p.draftJson, p.createdAt, p.horizon, p.playsLow, p.playsHigh,
            p.likesLow, p.likesHigh, p.commentsLow, p.commentsHigh, p.sharesLow, p.sharesHigh,
            p.followersLow, p.followersHigh, p.expectedPlays, p.basisJson, p.sampleSize,
            p.confidence, p.confidenceLevel, p.modelVersion, p.status
        ])
        db.notifyChanged()
    }

    func fetchAll() throws -> [PredictionRecord] {
        try db.query("SELECT * FROM predictions ORDER BY created_at DESC").map(PredictionRepo.map)
    }

    func fetch(id: String) throws -> PredictionRecord? {
        try db.query("SELECT * FROM predictions WHERE id = ?", [id]).first.map(PredictionRepo.map)
    }

    func updateStatus(id: String, status: String) throws {
        try db.run("UPDATE predictions SET status = ? WHERE id = ?", [status, id])
        db.notifyChanged()
    }

    func saveActual(_ a: PredictionActual) throws {
        try db.run("""
        INSERT OR REPLACE INTO prediction_actuals
        (id, prediction_id, work_id, settled_at, actual_json, hit_in_range_json, pct_error_json, bias_direction, note)
        VALUES (?,?,?,?,?,?,?,?,?)
        """, [a.id, a.predictionId, a.workId, a.settledAt, a.actualJson, a.hitInRangeJson, a.pctErrorJson, a.biasDirection, nil])
        db.notifyChanged()
    }

    func fetchAllActuals() throws -> [PredictionActual] {
        try db.query("SELECT * FROM prediction_actuals ORDER BY settled_at DESC").map { r in
            PredictionActual(
                id: r.string("id") ?? "", predictionId: r.string("prediction_id") ?? "",
                workId: r.string("work_id") ?? "", settledAt: r.date("settled_at") ?? Date(),
                actualJson: r.string("actual_json") ?? "{}",
                hitInRangeJson: r.string("hit_in_range_json") ?? "{}",
                pctErrorJson: r.string("pct_error_json") ?? "{}",
                biasDirection: r.string("bias_direction") ?? "close"
            )
        }
    }

    func actual(predictionId: String) throws -> PredictionActual? {
        try fetchAllActuals().first { $0.predictionId == predictionId }
    }

    static func map(_ r: DBRow) -> PredictionRecord {
        PredictionRecord(
            id: r.string("id") ?? "",
            draftJson: r.string("draft_json") ?? "{}",
            createdAt: r.date("created_at") ?? Date(),
            horizon: r.string("horizon") ?? "72h",
            playsLow: r.int("plays_low"), playsHigh: r.int("plays_high"),
            likesLow: r.int("likes_low"), likesHigh: r.int("likes_high"),
            commentsLow: r.int("comments_low"), commentsHigh: r.int("comments_high"),
            sharesLow: r.int("shares_low"), sharesHigh: r.int("shares_high"),
            followersLow: r.int("followers_low"), followersHigh: r.int("followers_high"),
            expectedPlays: r.double("expected_plays"),
            basisJson: r.string("basis_json") ?? "{}",
            sampleSize: r.int("sample_size") ?? 0,
            confidence: r.double("confidence") ?? 0,
            confidenceLevel: r.string("confidence_level") ?? "insufficient",
            modelVersion: r.string("model_version") ?? "v1",
            status: r.string("status") ?? "pending"
        )
    }
}

// MARK: - 增长报告

struct GrowthRepo {
    let db: SQLiteDatabase

    func save(_ r: GrowthReport) throws {
        try db.run("""
        INSERT OR REPLACE INTO growth_reports
        (id, created_at, period_days, local_json, ai_json, confidence, sample_size, model_version, ai_used)
        VALUES (?,?,?,?,?,?,?,?,?)
        """, [
            r.id, r.createdAt, r.periodDays, r.localJson, r.aiJson, r.confidence,
            r.sampleSize, r.modelVersion, r.aiUsed ? 1 : 0
        ])
        db.notifyChanged()
    }

    func latest() throws -> GrowthReport? {
        try db.query("SELECT * FROM growth_reports ORDER BY created_at DESC LIMIT 1").first.map(GrowthRepo.map)
    }

    func latestAIReport() throws -> GrowthReport? {
        try db.query("SELECT * FROM growth_reports WHERE ai_used = 1 ORDER BY created_at DESC LIMIT 1").first.map(GrowthRepo.map)
    }

    func fetchAll(limit: Int = 20) throws -> [GrowthReport] {
        try db.query("SELECT * FROM growth_reports ORDER BY created_at DESC LIMIT ?", [limit]).map(GrowthRepo.map)
    }

    func deleteAll() throws {
        try db.run("DELETE FROM growth_reports")
        db.notifyChanged()
    }

    static func map(_ r: DBRow) -> GrowthReport {
        GrowthReport(
            id: r.string("id") ?? "",
            createdAt: r.date("created_at") ?? Date(),
            periodDays: r.int("period_days"),
            localJson: r.string("local_json") ?? "{}",
            aiJson: r.string("ai_json"),
            confidence: r.double("confidence") ?? 0,
            sampleSize: r.int("sample_size") ?? 0,
            modelVersion: r.string("model_version"),
            aiUsed: r.bool("ai_used")
        )
    }
}

// MARK: - 高低作品对比报告

struct ComparisonRepo {
    let db: SQLiteDatabase

    func save(_ r: ComparisonReport) throws {
        try db.run("""
        INSERT OR REPLACE INTO work_comparisons
        (id, created_at, period_days, pool_size, high_work_id, low_work_id, local_json, ai_json,
         confidence, sample_size, model_version, ai_used)
        VALUES (?,?,?,?,?,?,?,?,?,?,?,?)
        """, [
            r.id, r.createdAt, r.periodDays, r.poolSize, r.highWorkId, r.lowWorkId,
            r.localJson, r.aiJson, r.confidence, r.sampleSize, r.modelVersion, r.aiUsed ? 1 : 0
        ])
        db.notifyChanged()
    }

    func latest() throws -> ComparisonReport? {
        try db.query("SELECT * FROM work_comparisons ORDER BY created_at DESC LIMIT 1").first.map(ComparisonRepo.map)
    }

    func latestAIReport() throws -> ComparisonReport? {
        try db.query("SELECT * FROM work_comparisons WHERE ai_used = 1 ORDER BY created_at DESC LIMIT 1").first.map(ComparisonRepo.map)
    }

    func fetchAll(limit: Int = 20) throws -> [ComparisonReport] {
        try db.query("SELECT * FROM work_comparisons ORDER BY created_at DESC LIMIT ?", [limit]).map(ComparisonRepo.map)
    }

    func deleteAll() throws {
        try db.run("DELETE FROM work_comparisons")
        db.notifyChanged()
    }

    static func map(_ r: DBRow) -> ComparisonReport {
        ComparisonReport(
            id: r.string("id") ?? "",
            createdAt: r.date("created_at") ?? Date(),
            periodDays: r.int("period_days") ?? 30,
            poolSize: r.int("pool_size") ?? 0,
            highWorkId: r.string("high_work_id") ?? "",
            lowWorkId: r.string("low_work_id") ?? "",
            localJson: r.string("local_json") ?? "{}",
            aiJson: r.string("ai_json"),
            confidence: r.double("confidence") ?? 0,
            sampleSize: r.int("sample_size") ?? 0,
            modelVersion: r.string("model_version"),
            aiUsed: r.bool("ai_used")
        )
    }
}

// MARK: - AI 日志

struct LogRepo {
    let db: SQLiteDatabase

    func insert(_ l: AIRequestLog) throws {
        try db.run("""
        INSERT INTO ai_requests
        (id, provider, model, purpose, endpoint, request_summary, prompt_tokens, completion_tokens,
         latency_ms, status, http_code, error_message, created_at)
        VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?)
        """, [
            l.id, l.provider, l.model, l.purpose, nil, l.requestSummary, nil, nil,
            l.latencyMs, l.status, nil, l.errorMessage, l.createdAt
        ])
    }

    func fetchRecent(limit: Int = 50) throws -> [AIRequestLog] {
        try db.query("SELECT * FROM ai_requests ORDER BY created_at DESC LIMIT ?", [limit]).map { r in
            AIRequestLog(
                id: r.string("id") ?? "", provider: r.string("provider") ?? "",
                model: r.string("model"), purpose: r.string("purpose") ?? "",
                requestSummary: r.string("request_summary"), latencyMs: r.int("latency_ms") ?? 0,
                status: r.string("status") ?? "", errorMessage: r.string("error_message"),
                createdAt: r.date("created_at") ?? Date()
            )
        }
    }

    func clear() throws {
        try db.run("DELETE FROM ai_requests")
        db.notifyChanged()
    }
}

// MARK: - AI 文案库（参考文案草稿）

struct CopyDraftRepo {
    let db: SQLiteDatabase

    func fetchAll(includeDeleted: Bool = false) throws -> [CopyDraft] {
        let sql = includeDeleted
            ? "SELECT * FROM copy_drafts ORDER BY updated_at DESC"
            : "SELECT * FROM copy_drafts WHERE deleted_at IS NULL ORDER BY updated_at DESC"
        return try db.query(sql).map(CopyDraftRepo.map)
    }

    func fetch(id: String) throws -> CopyDraft? {
        try db.query("SELECT * FROM copy_drafts WHERE id = ?", [id]).first.map(CopyDraftRepo.map)
    }

    func save(_ d: CopyDraft) throws {
        try db.run("""
        INSERT OR REPLACE INTO copy_drafts
        (id, title, body, topics_json, direction, rationale, scene, emotion, duration_sec,
         status, source, is_favorite, batch_id, created_at, updated_at, deleted_at)
        VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
        """, [
            d.id, d.title, d.body, JSONCoding.encode(d.topics), d.direction, d.rationale,
            d.scene, d.emotion, d.durationSec, d.status, d.source, d.isFavorite ? 1 : 0,
            d.batchId, d.createdAt, d.updatedAt, d.deletedAt
        ])
        db.notifyChanged()
    }

    func setFavorite(id: String, value: Bool) throws {
        try db.run("UPDATE copy_drafts SET is_favorite = ?, updated_at = ? WHERE id = ?", [value ? 1 : 0, Date(), id])
        db.notifyChanged()
    }

    func softDelete(id: String) throws {
        try db.run("UPDATE copy_drafts SET deleted_at = ?, updated_at = ? WHERE id = ?", [Date(), Date(), id])
        db.notifyChanged()
    }

    func hardDelete(id: String) throws {
        try db.run("DELETE FROM copy_drafts WHERE id = ?", [id])
        db.notifyChanged()
    }

    static func map(_ r: DBRow) -> CopyDraft {
        CopyDraft(
            id: r.string("id") ?? "",
            title: r.string("title") ?? "",
            body: r.string("body") ?? "",
            topics: r.stringArray("topics_json"),
            direction: r.string("direction") ?? "",
            rationale: r.string("rationale") ?? "",
            scene: r.string("scene") ?? "",
            emotion: r.string("emotion") ?? "",
            durationSec: r.int("duration_sec") ?? 30,
            status: r.string("status") ?? "draft",
            source: r.string("source") ?? "ai",
            isFavorite: r.bool("is_favorite"),
            batchId: r.string("batch_id"),
            createdAt: r.date("created_at") ?? Date(),
            updatedAt: r.date("updated_at") ?? Date(),
            deletedAt: r.date("deleted_at")
        )
    }
}
