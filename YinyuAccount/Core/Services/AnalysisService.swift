import Foundation

enum ServiceError: LocalizedError {
    case noData(String)
    case notEnoughSample(String)
    case aiUnavailable(String)
    case invalidInput(String)

    var errorDescription: String? {
        switch self {
        case .noData(let m): return m
        case .notEnoughSample(let m): return m
        case .aiUnavailable(let m): return m
        case .invalidInput(let m): return m
        }
    }
}

struct AnalysisService {
    let db: SQLiteDatabase
    private let statsService: StatsService
    private let analysisRepo: AnalysisRepo

    init(db: SQLiteDatabase) {
        self.db = db
        self.statsService = StatsService(db: db)
        self.analysisRepo = AnalysisRepo(db: db)
    }

    static func clamp(_ v: Double, _ lo: Double = 0, _ hi: Double = 100) -> Double {
        min(max(v, lo), hi)
    }

    static func confidenceForSample(_ n: Int) -> Double {
        switch n {
        case 15...: return 0.8
        case 8...14: return 0.65
        case 3...7: return 0.5
        default: return 0.3
        }
    }

    // MARK: 单作品分析

    func analyzeWork(workId: String, ai: AIService?) async throws -> WorkAnalysis {
        guard let work = try WorkRepo(db: db).fetch(id: workId),
              let snapshot = try SnapshotRepo(db: db).current(workId: workId) else {
            throw ServiceError.noData("该作品还没有指标数据，无法分析")
        }
        let all = try statsService.worksWithSnapshots(periodDays: nil)
        let avg = statsService.averages(all)
        let n = avg.sampleSize

        let plays = Double(snapshot.plays ?? 0)
        let engage = snapshot.engageRate ?? 0
        let follow = snapshot.followRate ?? 0
        let completion = snapshot.completionRate ?? 0

        func ratio(_ value: Double, _ base: Double?) -> Double {
            guard let base = base, base > 0 else { return 1.0 }
            return value / base
        }

        let playRatio = ratio(plays, avg.plays)
        let engageRatio = ratio(engage, avg.engageRate)
        let followRatio = ratio(follow, avg.followRate)
        let completionRatio = ratio(completion, avg.completionRate)

        let openingScore = AnalysisService.clamp(50 * (0.5 * playRatio + 0.5 * completionRatio))
        let emotionScore = AnalysisService.clamp(50 * (0.6 * completionRatio + 0.4 * engageRatio))
        let interactionScore = AnalysisService.clamp(50 * engageRatio)
        let followScore = AnalysisService.clamp(50 * followRatio)
        let overall = openingScore * 0.25 + emotionScore * 0.25 + interactionScore * 0.3 + followScore * 0.2
        let confidence = AnalysisService.confidenceForSample(n)

        let comparisonText = buildComparisonText(
            work: work, snapshot: snapshot, avg: avg,
            playRatio: playRatio, engageRatio: engageRatio, followRatio: followRatio, completionRatio: completionRatio
        )

        var strengths: [String] = []
        var issues: [String] = []
        var suggestions: [String] = []
        var summary = "本地统计已完成；未配置 AI，暂无 AI 点评。"
        var aiErrorNote: String? = nil

        if let ai = ai {
            do {
                let result = try await ai.chatJSON(
                    WorkAnalysisAIResult.self,
                    purpose: .workAnalysis,
                    system: PromptTemplates.workAnalysisSystem,
                    user: PromptTemplates.workAnalysisUser(work: work, snapshot: snapshot, comparisonText: comparisonText),
                    temperature: 0.4
                )
                summary = result.summary ?? summary
                strengths = result.strengths ?? []
                issues = result.issues ?? []
                suggestions = result.suggestions ?? []
            } catch {
                aiErrorNote = "AI 点评生成失败：\(error.localizedDescription)"
                issues = [aiErrorNote!]
            }
        } else {
            aiErrorNote = "未配置 AI 接口，仅展示本地评分"
        }

        let aspects: [[String: Any]] = [
            ["name": "开头吸引力", "score": openingScore, "ratio": playRatio, "hint": "综合播放与完播相对账号均值的表现"],
            ["name": "情绪感染力", "score": emotionScore, "ratio": completionRatio, "hint": "综合完播与互动相对账号均值的表现"],
            ["name": "互动表现", "score": interactionScore, "ratio": engageRatio, "hint": "互动率相对账号均值"],
            ["name": "涨粉表现", "score": followScore, "ratio": followRatio, "hint": "涨粉率相对账号均值"]
        ]
        let scoresDict: [String: Any] = [
            "summary": summary,
            "strengths": strengths,
            "issues": issues,
            "suggestions": suggestions,
            "aspects": aspects,
            "ai_error": aiErrorNote ?? ""
        ]
        let comparisonDict: [String: Any] = [
            "plays_ratio": playRatio,
            "engage_ratio": engageRatio,
            "follow_ratio": followRatio,
            "completion_ratio": completionRatio,
            "avg_plays": avg.plays ?? 0,
            "avg_engage": avg.engageRate ?? 0,
            "avg_follow": avg.followRate ?? 0,
            "avg_completion": avg.completionRate ?? 0,
            "text": comparisonText
        ]

        let analysis = WorkAnalysis(
            id: ID.new(), workId: workId, analyzedAt: Date(),
            overallScore: overall, openingScore: openingScore, emotionScore: emotionScore,
            interactionScore: interactionScore, followScore: followScore,
            scoresJson: AnalysisService.toJSON(scoresDict),
            comparisonJson: AnalysisService.toJSON(comparisonDict),
            sampleSize: n, confidence: confidence, modelVersion: "stats-v1"
        )
        try analysisRepo.saveWorkAnalysis(analysis)
        return analysis
    }

    private func buildComparisonText(work: Work, snapshot: MetricSnapshot, avg: AccountAverages,
                                     playRatio: Double, engageRatio: Double, followRatio: Double, completionRatio: Double) -> String {
        var lines: [String] = []
        lines.append("账号历史有效样本：\(avg.sampleSize) 条")
        if let avgPlays = avg.plays {
            lines.append(String(format: "播放：本作品约 %@，账号中位数约 %.0f，比值 %.2f 倍", formatNumber(snapshot.plays), avgPlays, playRatio))
        }
        if let avgEngage = avg.engageRate, let e = snapshot.engageRate {
            lines.append(String(format: "互动率：本作品 %.2f%%（比值 %.2f 倍），账号中位数 %.2f%%", e * 100, engageRatio, avgEngage * 100))
        }
        if let avgCompletion = avg.completionRate, let c = snapshot.completionRate {
            lines.append(String(format: "完播率：本作品 %.1f%%（比值 %.2f 倍），账号中位数 %.1f%%", c * 100, completionRatio, avgCompletion * 100))
        }
        if let avgFollow = avg.followRate, let f = snapshot.followRate {
            lines.append(String(format: "涨粉率：本作品 %.3f%%（比值 %.2f 倍），账号中位数 %.3f%%", f * 100, followRatio, avgFollow * 100))
        }
        if avg.sampleSize < 3 {
            lines.append("样本不足 3 条，以上对比置信度低，仅供参考。")
        }
        return lines.joined(separator: "\n")
    }

    static func toJSON(_ dict: [String: Any]) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: dict),
              let text = String(data: data, encoding: .utf8) else { return "{}" }
        return text
    }

    static func parseDict(_ json: String?) -> [String: Any] {
        guard let json = json, let data = json.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [:] }
        return obj
    }

    static func stringList(_ any: Any?) -> [String] {
        (any as? [String]) ?? []
    }

    // MARK: 账号体检

    func runCheckup(periodDays: Int?, ai: AIService?) async throws -> AccountCheckup {
        let items = try statsService.worksWithSnapshots(periodDays: periodDays)
        guard !items.isEmpty else {
            throw ServiceError.noData("所选时间范围内没有作品数据，无法体检")
        }
        let snaps = items.compactMap { $0.snapshot }
        let n = items.count
        let coverage = statsService.coverage(items)
        let avg = statsService.averages(items)

        // 各维度评分（本地可解释计算）
        let coreScenes: Set<String> = ["年下弟弟", "粘人小狗", "声控男友", "情侣日常", "撒娇互动", "温柔哄睡", "氛围感独白", "双人对话", "声优小剧场"]

        // 1. 账号定位：场景与情绪标注完整率 + 场景集中度
        let sceneFilled = items.filter { !($0.work.scene ?? "").isEmpty }.count
        let emotionFilled = items.filter { !($0.work.emotion ?? "").isEmpty }.count
        let sceneCounts = Dictionary(grouping: items.filter { !($0.work.scene ?? "").isEmpty }, by: { $0.work.scene ?? "" }).mapValues { $0.count }
        let topSceneShare = sceneCounts.values.max().map { Double($0) / Double(max(sceneFilled, 1)) } ?? 0
        let positioningScore = AnalysisService.clamp(
            50 * (Double(sceneFilled + emotionFilled) / Double(max(n * 2, 1))) + 30 * topSceneShare + 20 * (sceneFilled > 0 ? 0.3 : 0)
        )

        // 2. 内容垂直度：核心场景占比
        let coreCount = items.filter { coreScenes.contains($0.work.scene ?? "") }.count
        let verticalScore = AnalysisService.clamp(sceneFilled == 0 ? 30 : 100 * Double(coreCount) / Double(max(sceneFilled, 1)) * 0.7 + 30 * Double(sceneFilled) / Double(n))

        // 3. 作品表现：互动率相对健康区间（3%~12%）
        let avgEngage = avg.engageRate ?? 0
        let performanceScore = AnalysisService.clamp(avgEngage / 0.08 * 70 + 15)

        // 4. 标题：有标题且长度合理（6~30字）占比
        let goodTitle = items.filter { let t = $0.work.title.trimmingCharacters(in: .whitespaces); return t.count >= 6 && t.count <= 30 }.count
        let titleScore = AnalysisService.clamp(100 * Double(goodTitle) / Double(n))

        // 5. 话题匹配：至少 1 个话题的占比
        let topicFilled = items.filter { !$0.work.topics.isEmpty }.count
        let topicScore = AnalysisService.clamp(100 * Double(topicFilled) / Double(n))

        // 6. 粉丝互动：平均评论率与互动率
        let avgComment = avg.commentRate ?? 0
        let interactionScore = AnalysisService.clamp((avgEngage / 0.08 * 50) + (avgComment / 0.01 * 30) + 15)

        // 7. 播放稳定性：变异系数（CV）越低越好
        let playsValues = snaps.compactMap { $0.plays.map(Double.init) }
        var stabilityScore = 50.0
        var cvText = "待录入"
        if let meanPlays = StatsService.mean(playsValues), meanPlays > 0, playsValues.count >= 2 {
            let variance = playsValues.reduce(0) { $0 + pow($1 - meanPlays, 2) } / Double(playsValues.count)
            let cv = sqrt(variance) / meanPlays
            cvText = String(format: "%.2f", cv)
            stabilityScore = AnalysisService.clamp(100 - cv * 60, 20, 95)
        }

        // 8. 粉丝转化：涨粉率相对（0.1%~1%）
        let avgFollow = avg.followRate ?? 0
        let followScore = AnalysisService.clamp(avgFollow / 0.005 * 60 + 20)

        let dimensions: [CheckupDimension] = [
            CheckupDimension(name: "账号定位", score: positioningScore, evidence: "场景标注率 \(sceneFilled)/\(n)，情绪标注率 \(emotionFilled)/\(n)，主场景集中度 \(String(format: "%.0f%%", topSceneShare * 100))"),
            CheckupDimension(name: "内容垂直度", score: verticalScore, evidence: "核心配音场景作品 \(coreCount)/\(sceneFilled) 条"),
            CheckupDimension(name: "作品表现", score: performanceScore, evidence: String(format: "账号互动率中位数 %.2f%%（健康参考 3%%~12%%）", avgEngage * 100)),
            CheckupDimension(name: "标题", score: titleScore, evidence: "标题长度在 6~30 字的作品 \(goodTitle)/\(n) 条"),
            CheckupDimension(name: "话题匹配", score: topicScore, evidence: "填写了话题的作品 \(topicFilled)/\(n) 条"),
            CheckupDimension(name: "粉丝互动", score: interactionScore, evidence: String(format: "评论率中位数 %.3f%%，互动率中位数 %.2f%%", avgComment * 100, avgEngage * 100)),
            CheckupDimension(name: "播放稳定性", score: stabilityScore, evidence: "播放量变异系数 CV=\(cvText)（越低越稳定）"),
            CheckupDimension(name: "粉丝转化", score: followScore, evidence: String(format: "涨粉率中位数 %.3f%%（健康参考 0.1%%~0.5%%）", avgFollow * 100))
        ]
        let overall = dimensions.map { $0.score }.reduce(0, +) / Double(dimensions.count)
        let coverageAvg = coverage.values.isEmpty ? 0 : coverage.values.reduce(0, +) / Double(coverage.values.count)
        let confidence = min(AnalysisService.confidenceForSample(n) + (coverageAvg > 0.8 ? 0.1 : 0), 0.9)

        // 本地事实性结论（始终可展示）
        var localStrengths: [String] = []
        var localIssues: [String] = []
        var localSuggestions: [String] = []
        if topSceneShare >= 0.5 && sceneFilled > 0 {
            localStrengths.append("主场景集中度较高，垂直定位清晰")
        }
        if avgEngage >= 0.05 { localStrengths.append(String(format: "互动率中位数 %.2f%%，高于常见健康区间下限", avgEngage * 100)) }
        if stabilityScore >= 70 { localStrengths.append("播放波动较小，账号基础盘较稳定") }
        if sceneFilled < n { localIssues.append("有 \(n - sceneFilled) 条作品未标注场景，影响场景维度分析") }
        if topicFilled < n { localIssues.append("有 \(n - topicFilled) 条作品未填写话题") }
        if avgEngage < 0.03 { localIssues.append("互动率中位数低于 3%，互动偏弱") }
        if avgCompletion(avg) < 0.25 { localIssues.append("完播率数据偏低，开头吸引力有提升空间") }
        if !localIssues.isEmpty { localSuggestions.append("优先补齐缺失的场景、话题、指标数据，再复检一次") }
        if avgEngage < 0.03 { localSuggestions.append("尝试对话式开头和结尾互动提问，提升评论与互动") }
        if stabilityScore < 50 { localSuggestions.append("固定发布节奏与时长，降低播放波动") }

        var strengths = localStrengths
        var issues = localIssues
        var risks: [String] = []
        var suggestions = localSuggestions

        if confidence < 0.5 {
            risks.append("当前样本量 \(n) 条、覆盖率 \(String(format: "%.0f%%", coverageAvg * 100))，体检结论置信度偏低")
        }

        if let ai = ai {
            let statsText = dimensions.map { "\($0.name)：\(String(format: "%.0f", $0.score))分（\($0.evidence)）" }.joined(separator: "\n") + "\n样本量：\(n) 条；数据覆盖率：\(String(format: "%.0f%%", coverageAvg * 100))；置信度：\(String(format: "%.2f", confidence))"
            do {
                let res = try await ai.chatJSON(
                    CheckupAIResult.self,
                    purpose: .checkup,
                    system: PromptTemplates.checkupSystem,
                    user: PromptTemplates.checkupUser(statsText: statsText),
                    temperature: 0.4
                )
                if let s = res.strengths, !s.isEmpty { strengths = s }
                if let i = res.issues, !i.isEmpty { issues = i }
                if let r = res.risks { risks = r }
                if let s = res.suggestions, !s.isEmpty { suggestions = s }
            } catch {
                issues.insert("AI 点评生成失败：\(error.localizedDescription)", at: 0)
            }
        }

        let checkup = AccountCheckup(
            id: ID.new(), createdAt: Date(), periodDays: periodDays,
            overallScore: overall, dimensions: dimensions,
            strengths: strengths, issues: issues, risks: risks, suggestions: suggestions,
            sampleSize: n, dataCoverage: coverage, confidence: confidence
        )
        try analysisRepo.saveCheckup(checkup)
        return checkup
    }

    private func avgCompletion(_ avg: AccountAverages) -> Double {
        avg.completionRate ?? 1.0
    }

    // MARK: 粉丝画像

    func runPersona(ai: AIService?) async throws -> FanPersonaSnapshot {
        let comments = try analysisRepo.fetchComments(limit: 200)
        let fieldStrings = try personaSourceFields()

        let sampleCount = comments.count + fieldStrings.count
        guard sampleCount > 0 else {
            throw ServiceError.noData("还没有评论样本或粉丝截图，请先导入评论区或粉丝分析 / 粉丝画像 / 粉丝兴趣截图并确认")
        }
        guard let ai = ai else {
            throw ServiceError.aiUnavailable("粉丝画像需要调用 AI 归纳，请先配置 DeepSeek 接口")
        }

        let res = try await ai.chatJSON(
            PersonaAIResult.self,
            purpose: .persona,
            system: PromptTemplates.personaSystem,
            user: PromptTemplates.personaUser(comments: comments.map { $0.content }, screenshotFields: fieldStrings, sampleCount: sampleCount),
            temperature: 0.4
        )

        var caveats = res.caveats ?? []
        if sampleCount < 20 {
            caveats.insert("样本仅 \(sampleCount) 条，不足以代表全体粉丝，仅作参考", at: 0)
        }
        let confidence: Double
        if sampleCount >= 50 { confidence = 0.75 }
        else if sampleCount >= 20 { confidence = 0.6 }
        else if sampleCount >= 5 { confidence = 0.45 }
        else { confidence = 0.3 }

        let persona = FanPersonaSnapshot(
            id: ID.new(), capturedAt: Date(), source: comments.isEmpty ? "screenshot" : "comment",
            screenshotId: nil, sampleSize: sampleCount,
            interests: res.interests ?? [],
            voicePrefs: res.voicePrefs ?? [],
            emotionPrefs: res.emotionPrefs ?? [],
            titleStyles: res.titleStyles ?? [],
            keywords: res.keywords ?? [],
            habits: res.habits ?? [],
            confidence: confidence,
            caveats: caveats
        )
        try analysisRepo.savePersona(persona)
        return persona
    }

    private func personaSourceFields() throws -> [String] {
        let shots = try ScreenshotRepo(db: db).fetchAll()
        let repo = ScreenshotRepo(db: db)
        var lines: [String] = []
        for shot in shots where shot.screenType == "fan_data" || shot.screenType == "fan_portrait"
            || shot.screenType == "fan_interest" || shot.screenType == "profile" {
            for f in try repo.fields(screenshotId: shot.id) {
                let value = f.confirmedValue ?? f.parsedValue ?? ""
                if !value.isEmpty && f.ambiguity != 2 {
                    lines.append("\(OCRService.fieldLabel(f.fieldKey))：\(value)")
                }
            }
        }
        // 已保存的粉丝截图汇总（粉丝分析 / 粉丝画像 / 粉丝兴趣）
        let store = FanInsightStore(db: db)
        if let a = store.latestAnalysis() {
            var parts: [String] = []
            if let v = a.fanIndex { parts.append("粉丝指数 \(v)") }
            if let v = a.active30d { parts.append("30日互动粉丝 \(v)") }
            if let v = a.netGain30d { parts.append("30日净增粉丝 \(v)") }
            if let v = a.unfollow30d { parts.append("30日取关粉丝 \(v)") }
            if let v = a.revisit30d { parts.append("30日回访粉丝 \(v)") }
            if let v = a.sourceTop {
                var src = "关注来源首位 \(v)"
                if let s = a.sourceTopShare { src += String(format: " 占比 %.1f%%", s * 100) }
                if let c = a.sourceTopChange { src += " 较7日 \(c)" }
                parts.append(src)
            }
            if !parts.isEmpty { lines.append("粉丝分析截图汇总：" + parts.joined(separator: "，")) }
        }
        if let p = store.latestPortrait() {
            var parts: [String] = []
            if let m = p.genderMale, let f = p.genderFemale {
                parts.append(String(format: "性别 男 %.0f%% / 女 %.0f%%", m * 100, f * 100))
            }
            if let v = p.ageTop { parts.append("人数最多年龄段 \(v)") }
            if let v = p.cityTop { parts.append("人数最多城市 \(v)") }
            if !p.cityList.isEmpty { parts.append("城市顺序 " + p.cityList.joined(separator: "/")) }
            if let v = p.conclusion { parts.append("核心结论：\(v)") }
            if !parts.isEmpty { lines.append("粉丝画像截图汇总：" + parts.joined(separator: "，")) }
        }
        if let it = store.latestInterest() {
            var parts: [String] = []
            if let v = it.top { parts.append("最感兴趣 \(v)") }
            if !it.list.isEmpty { parts.append("兴趣顺序 " + it.list.joined(separator: "/")) }
            if !it.searches.isEmpty { parts.append("常搜词 " + it.searches.joined(separator: "、")) }
            if !parts.isEmpty { lines.append("粉丝兴趣截图汇总：" + parts.joined(separator: "，")) }
        }
        return lines
    }
}
