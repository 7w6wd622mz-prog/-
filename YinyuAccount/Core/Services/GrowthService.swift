import Foundation

/// 增长引擎：全部指标基于本机已录入的作品快照计算，不编造外部数据。
/// 所有比例都附带样本量与置信度，样本不足时在结论中明确标注。
struct GrowthService {
    let db: SQLiteDatabase
    private let statsService: StatsService

    init(db: SQLiteDatabase) {
        self.db = db
        self.statsService = StatsService(db: db)
    }

    // MARK: - 主入口

    func analyze(periodDays: Int?) throws -> GrowthAnalysis {
        let items = try statsService.worksWithSnapshots(periodDays: periodDays)
        guard !items.isEmpty else {
            throw ServiceError.noData("所选时间范围内还没有作品数据。先导入作品截图或手动录入，再来生成增长分析。")
        }
        let funnel = GrowthService.buildFunnel(items)
        var comparison: GrowthComparison? = nil
        if let days = periodDays, days > 0 {
            comparison = try buildComparison(periodDays: days)
        }
        let playGenes = GrowthService.buildGenes(items, metric: .plays)
        let followGenes = GrowthService.buildGenes(items, metric: .followRate)
        let engageGenes = GrowthService.buildGenes(items, metric: .engageRate)
        let heatmap = GrowthService.buildHeatmap(items)
        let matrix = GrowthService.buildMatrix(items)
        let goal = try? goalProgress()
        let plan = GrowthService.buildLocalPlan(
            items: items, funnel: funnel, comparison: comparison,
            followGenes: followGenes, playGenes: playGenes, heatmap: heatmap,
            matrix: matrix, goal: goal, periodDays: periodDays
        )
        let coverage = statsService.coverage(items)
        let coverageAvg = coverage.values.isEmpty ? 0 : coverage.values.reduce(0, +) / Double(coverage.values.count)
        let confidence = min(AnalysisService.confidenceForSample(items.count) + (coverageAvg > 0.8 ? 0.08 : 0), 0.9)
        return GrowthAnalysis(
            items: items, funnel: funnel, comparison: comparison,
            playGenes: playGenes, followGenes: followGenes, engageGenes: engageGenes,
            heatmap: heatmap, matrix: matrix, plan: plan,
            confidence: confidence, sampleSize: items.count
        )
    }

    // MARK: - 涨粉漏斗

    static func buildFunnel(_ items: [WorkWithSnapshot]) -> GrowthFunnel {
        let snaps = items.compactMap { $0.snapshot }
        let plays = snaps.compactMap { $0.plays }.reduce(0, +)
        let likes = snaps.compactMap { $0.likes }.reduce(0, +)
        let comments = snaps.compactMap { $0.comments }.reduce(0, +)
        let shares = snaps.compactMap { $0.shares }.reduce(0, +)
        let collects = snaps.compactMap { $0.collects }.reduce(0, +)
        let gained = snaps.compactMap { $0.followersGained }.reduce(0, +)
        let lost = snaps.compactMap { $0.followersLost }.reduce(0, +)
        let interactions = likes + comments + shares + collects
        let net = gained - lost

        let dPlays = Double(plays)
        let hasGained = snaps.contains { $0.followersGained != nil }
        let hasAnyFollow = snaps.contains { $0.followersGained != nil || $0.followersLost != nil }

        let engageRate: Double? = plays > 0 ? Double(interactions) / dPlays : nil
        let followRate: Double? = (plays > 0 && hasGained) ? Double(gained) / dPlays : nil
        let netRate: Double? = (plays > 0 && hasAnyFollow) ? Double(net) / dPlays : nil

        let engageStatus: String
        if let r = engageRate {
            engageStatus = r < 0.03 ? "weak" : (r > 0.12 ? "great" : "good")
        } else { engageStatus = "unknown" }

        let followStatus: String
        if let r = followRate {
            followStatus = r < 0.001 ? "weak" : (r > 0.005 ? "great" : "good")
        } else { followStatus = "unknown" }

        let netStatus: String
        if let _ = netRate {
            netStatus = net < 0 ? "weak" : (net == 0 ? "unknown" : "good")
        } else { netStatus = "unknown" }

        let stages: [FunnelStage] = [
            FunnelStage(key: "plays", name: "播放曝光", value: Double(plays), rate: nil,
                        benchmarkLow: nil, benchmarkHigh: nil, status: plays > 0 ? "neutral" : "unknown",
                        note: "\(items.count) 条作品累计播放"),
            FunnelStage(key: "engage", name: "互动", value: Double(interactions), rate: engageRate,
                        benchmarkLow: 0.03, benchmarkHigh: 0.12, status: engageStatus,
                        note: "赞 \(likes) · 评 \(comments) · 藏 \(collects) · 转 \(shares)"),
            FunnelStage(key: "follow", name: "涨粉", value: Double(gained), rate: followRate,
                        benchmarkLow: 0.001, benchmarkHigh: 0.005, status: followStatus,
                        note: "新增关注 / 播放，健康参考 0.1%~0.5%"),
            FunnelStage(key: "net", name: "净增留存", value: Double(net), rate: netRate,
                        benchmarkLow: nil, benchmarkHigh: nil, status: netStatus,
                        note: "新增 \(gained) − 脱粉 \(lost)")
        ]

        // 找出相对参考区间最弱的环节
        var bottleneckKey: String? = nil
        var bottleneckTitle = "转化链路健康"
        var bottleneckAdvice = "互动率与涨粉率都处于健康参考区间：优先复制表现最好的场景与发布时段，把精力放在放大已验证的结构上，并持续回填数据。"
        var worstSeverity = 0.0

        if plays == 0 {
            bottleneckKey = "plays"
            bottleneckTitle = "缺少播放数据"
            bottleneckAdvice = "先导入带播放数据的作品快照，才能判断互动与涨粉转化环节。"
        } else {
            if let r = engageRate, r < 0.03 {
                let sev = (0.03 - r) / 0.03
                if sev > worstSeverity {
                    worstSeverity = sev; bottleneckKey = "engage"; bottleneckTitle = "互动率偏低"
                    bottleneckAdvice = "评论区互动是最容易补的一环：结尾加一个明确的选择题或提问，发布后 30 分钟内回复前 5 条评论，并把高赞评论改写成下一条作品的开头。"
                }
            }
            if let r = followRate, r < 0.001 {
                let sev = (0.001 - r) / 0.001
                if sev > worstSeverity {
                    worstSeverity = sev; bottleneckKey = "follow"; bottleneckTitle = "涨粉转化偏低"
                    bottleneckAdvice = "涨粉卡在「看完不关注」：结尾给出固定的关注理由与下一条预告，主页简介写清更新频率和内容定位，让每条作品都回答「为什么值得关注你」。"
                }
            }
            if netRate != nil, net < 0 {
                if 1.5 > worstSeverity {
                    worstSeverity = 1.5; bottleneckKey = "net"; bottleneckTitle = "掉粉吃掉新增"
                    bottleneckAdvice = "新增与脱粉几乎抵消：先检查近期是否偏离主场景或发布过于频繁，把内容收回最擅长的场景，再观察一周净涨粉变化。"
                }
            }
        }

        let gainedCoverage = items.isEmpty ? 0 : Double(items.filter { $0.snapshot?.followersGained != nil }.count) / Double(items.count)
        let confidence = AnalysisService.confidenceForSample(items.count) * (0.65 + 0.35 * gainedCoverage)

        return GrowthFunnel(
            stages: stages, bottleneckKey: bottleneckKey,
            bottleneckTitle: bottleneckTitle, bottleneckAdvice: bottleneckAdvice,
            sampleSize: items.count, confidence: confidence
        )
    }

    // MARK: - 周期对比

    private func buildComparison(periodDays: Int) throws -> GrowthComparison {
        let all = try statsService.worksWithSnapshots(periodDays: nil)
        let now = Date()
        let currentStart = now.addingTimeInterval(-Double(periodDays) * 86400)
        let previousStart = now.addingTimeInterval(-Double(periodDays) * 2 * 86400)

        func slice(_ list: [WorkWithSnapshot]) -> PeriodSlice {
            let snaps = list.compactMap { $0.snapshot }
            return PeriodSlice(
                workCount: list.count,
                totalPlays: snaps.compactMap { $0.plays }.reduce(0, +),
                netFollowers: snaps.compactMap { $0.netFollowers }.reduce(0, +),
                avgEngageRate: StatsService.mean(snaps.compactMap { $0.engageRate }),
                avgFollowRate: StatsService.mean(snaps.compactMap { $0.followRate })
            )
        }

        let current = all.filter { item in
            guard let t = item.work.publishTime else { return false }
            return t >= currentStart
        }
        let previous = all.filter { item in
            guard let t = item.work.publishTime else { return false }
            return t >= previousStart && t < currentStart
        }
        return GrowthComparison(periodDays: periodDays, current: slice(current), previous: slice(previous))
    }

    // MARK: - 爆款基因

    static func buildGenes(_ items: [WorkWithSnapshot], metric: GrowthMetric) -> GeneAnalysis {
        func metricValue(_ s: MetricSnapshot) -> Double? {
            switch metric {
            case .plays: return s.plays.map(Double.init)
            case .followRate: return s.followRate
            case .engageRate: return s.engageRate
            }
        }

        var pairs: [(work: Work, value: Double)] = []
        for item in items {
            guard let snap = item.snapshot, let v = metricValue(snap) else { continue }
            pairs.append((item.work, v))
        }
        let values = pairs.map { $0.value }
        guard let overall = StatsService.median(values), overall > 0 else {
            return GeneAnalysis(metric: metric, overallMedian: nil, sampleSize: values.count,
                                factors: [], highlights: [], lowlights: [], confidence: 0)
        }

        let dims: [(String, (Work) -> String?)] = [
            ("场景", { w in
                let s = (w.scene ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                return s.isEmpty ? nil : s
            }),
            ("情绪", { w in
                let s = (w.emotion ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                return s.isEmpty ? nil : s
            }),
            ("开头方式", { w in
                let s = (w.openingStyle ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                return s.isEmpty ? nil : s
            }),
            ("发布时段", { w in
                guard let t = w.publishTime else { return nil }
                let hour = Calendar.current.component(.hour, from: t)
                return TimeBucket.from(hour: hour).rawValue
            }),
            ("发布日类型", { w in
                guard let t = w.publishTime else { return nil }
                let wd = Calendar.current.component(.weekday, from: t)
                return (wd == 1 || wd == 7) ? "周末" : "工作日"
            }),
            ("作品时长", { w in
                guard let d = w.durationSec else { return nil }
                if d <= 15 { return "15秒以内" }
                if d <= 30 { return "16-30秒" }
                if d <= 45 { return "31-45秒" }
                if d <= 60 { return "46-60秒" }
                return "60秒以上"
            }),
            ("标题长度", { w in
                let n = w.title.trimmingCharacters(in: .whitespacesAndNewlines).count
                if n <= 8 { return "8字以内" }
                if n <= 16 { return "9-16字" }
                if n <= 24 { return "17-24字" }
                return "25字以上"
            }),
            ("话题数量", { w in
                let c = w.topics.count
                if c == 0 { return "未带话题" }
                if c <= 2 { return "1-2个话题" }
                return "3个及以上话题"
            })
        ]

        var factors: [GeneFactor] = []
        for (dimName, extract) in dims {
            var groups: [String: [Double]] = [:]
            for pair in pairs {
                guard let key = extract(pair.work), !key.isEmpty else { continue }
                groups[key, default: []].append(pair.value)
            }
            for (value, vals) in groups {
                guard let med = StatsService.median(vals) else { continue }
                let n = vals.count
                let lift = med / overall
                let conf: Double
                if n >= 8 { conf = 0.75 }
                else if n >= 5 { conf = 0.62 }
                else if n >= 3 { conf = 0.5 }
                else if n == 2 { conf = 0.35 }
                else { conf = 0.22 }
                let medText: String
                switch metric {
                case .plays: medText = formatNumber(Int(med))
                case .followRate, .engageRate: medText = String(format: "%.3f%%", med * 100)
                }
                var statement = "\(dimName)「\(value)」的\(metric.label)中位数为 \(medText)，约为账号均值的 \(String(format: "%.2f", lift)) 倍（n=\(n)）"
                if n < 3 { statement += "，样本较少仅供参考" }
                factors.append(GeneFactor(
                    dimension: dimName, value: value, sampleSize: n, medianValue: med,
                    lift: lift, confidence: conf, statement: statement
                ))
            }
        }
        factors.sort {
            if abs($0.lift - $1.lift) > 0.001 { return $0.lift > $1.lift }
            if $0.sampleSize != $1.sampleSize { return $0.sampleSize > $1.sampleSize }
            return $0.dimension < $1.dimension
        }
        let highlights = Array(factors.filter { $0.lift >= 1.15 && $0.sampleSize >= 2 }.prefix(4))
        let lowlights = Array(factors.filter { $0.lift <= 0.85 && $0.sampleSize >= 2 }.sorted { $0.lift < $1.lift }.prefix(3))
        let conf: Double
        if values.count >= 15 { conf = 0.75 }
        else if values.count >= 8 { conf = 0.62 }
        else if values.count >= 3 { conf = 0.45 }
        else { conf = 0.25 }

        return GeneAnalysis(
            metric: metric, overallMedian: overall, sampleSize: values.count,
            factors: factors, highlights: highlights, lowlights: lowlights, confidence: conf
        )
    }

    // MARK: - 发布热力图

    static func buildHeatmap(_ items: [WorkWithSnapshot]) -> PublishHeatmap {
        let withSnap = items.filter { $0.snapshot != nil }
        let allSnaps = withSnap.compactMap { $0.snapshot }
        let overallPlays = StatsService.median(allSnaps.compactMap { $0.plays.map(Double.init) })
        let overallEngage = StatsService.median(allSnaps.compactMap { $0.engageRate })
        let overallFollow = StatsService.median(allSnaps.compactMap { $0.followRate })

        var groups: [String: [WorkWithSnapshot]] = [:]
        for item in withSnap {
            guard let t = item.work.publishTime else { continue }
            let cal = Calendar.current
            let wd = cal.component(.weekday, from: t)
            let bucket = TimeBucket.from(hour: cal.component(.hour, from: t))
            groups["\(wd)-\(bucket.rawValue)", default: []].append(item)
        }

        var provisional: [PublishSlot] = []
        for wd in 1...7 {
            for bucket in TimeBucket.allCases {
                let key = "\(wd)-\(bucket.rawValue)"
                let arr = groups[key] ?? []
                let snaps = arr.compactMap { $0.snapshot }
                let mp = StatsService.median(snaps.compactMap { $0.plays.map(Double.init) })
                let me = StatsService.median(snaps.compactMap { $0.engageRate })
                let mf = StatsService.median(snaps.compactMap { $0.followRate })
                let score = GrowthService.compositeScore(
                    plays: mp, engage: me, follow: mf,
                    overallPlays: overallPlays, overallEngage: overallEngage, overallFollow: overallFollow
                )
                let intensity: Double
                if let s = score {
                    intensity = min(1.0, max(0.12, (s - 0.35) / 1.15))
                } else { intensity = 0 }
                provisional.append(PublishSlot(
                    weekday: wd, bucket: bucket, count: arr.count,
                    medianPlays: mp, medianEngageRate: me, medianFollowRate: mf,
                    score: score, intensity: intensity, isBest: false
                ))
            }
        }
        let ranked = provisional
            .filter { $0.count > 0 && $0.score != nil }
            .sorted { ($0.score ?? 0) > ($1.score ?? 0) }
        let bestId = ranked.first?.id
        let cells = provisional.map { slot -> PublishSlot in
            PublishSlot(weekday: slot.weekday, bucket: slot.bucket, count: slot.count,
                        medianPlays: slot.medianPlays, medianEngageRate: slot.medianEngageRate,
                        medianFollowRate: slot.medianFollowRate, score: slot.score,
                        intensity: slot.intensity, isBest: slot.id == bestId)
        }
        let bestSlots = Array(cells.filter { $0.count > 0 && $0.score != nil }
            .sorted { ($0.score ?? 0) > ($1.score ?? 0) }.prefix(4))

        var statements: [String] = []
        if let top = bestSlots.first, let score = top.score {
            var line = "「\(weekdayName(top.weekday)) · \(top.bucket.rawValue)」发布的作品综合表现约为账号均值的 \(String(format: "%.2f", score)) 倍（n=\(top.count)"
            if let mp = top.medianPlays { line += "，播放中位数 \(formatNumber(Int(mp)))" }
            line += "）"
            if top.count < 3 { line += "，该时段样本仅 \(top.count) 条，波动可能较大，建议先小范围尝试" }
            statements.append(line)
            statements.append("如果本周排期灵活，可优先把主推作品安排在 \(weekdayName(top.weekday)) \(top.bucket.recommendedClock) 左右，再回填数据验证。")
        } else {
            statements.append("暂无带发布时间的有效作品，无法生成时段热力图。")
        }

        let datedCount = withSnap.filter { $0.work.publishTime != nil }.count
        let conf: Double
        if datedCount >= 15 { conf = 0.7 }
        else if datedCount >= 8 { conf = 0.55 }
        else if datedCount >= 3 { conf = 0.4 }
        else { conf = 0.2 }
        let maxCellCount = cells.map { $0.count }.max() ?? 0
        let adjusted = maxCellCount <= 1 && datedCount > 0 ? conf * 0.7 : conf

        return PublishHeatmap(
            cells: cells, bestSlots: bestSlots,
            overallMedianPlays: overallPlays, overallMedianFollowRate: overallFollow,
            statements: statements, sampleSize: datedCount, confidence: adjusted
        )
    }

    // MARK: - 选题机会矩阵

    static func buildMatrix(_ items: [WorkWithSnapshot]) -> OpportunityMatrix {
        let withSnap = items.filter { $0.snapshot != nil }
        let allSnaps = withSnap.compactMap { $0.snapshot }
        let op = StatsService.median(allSnaps.compactMap { $0.plays.map(Double.init) })
        let oe = StatsService.median(allSnaps.compactMap { $0.engageRate })
        let of = StatsService.median(allSnaps.compactMap { $0.followRate })

        // 场景 × 情绪
        var groups: [String: [WorkWithSnapshot]] = [:]
        for item in withSnap {
            let scene = (item.work.scene ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let emotion = (item.work.emotion ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !scene.isEmpty, !emotion.isEmpty else { continue }
            groups["\(scene)|\(emotion)", default: []].append(item)
        }
        let avgCount = groups.isEmpty ? 0 : Double(groups.values.map { $0.count }.reduce(0, +)) / Double(groups.count)
        let lowThreshold = max(2, Int(floor(avgCount * 0.6)))

        func makeCell(scene: String, emotion: String, arr: [WorkWithSnapshot], lowThreshold: Int) -> OpportunityCell {
            let snaps = arr.compactMap { $0.snapshot }
            let mp = StatsService.median(snaps.compactMap { $0.plays.map(Double.init) })
            let me = StatsService.median(snaps.compactMap { $0.engageRate })
            let mf = StatsService.median(snaps.compactMap { $0.followRate })
            let index = GrowthService.performanceIndex(
                plays: mp, engage: me, follow: mf,
                overallPlays: op, overallEngage: oe, overallFollow: of
            )
            let count = arr.count
            let tag: String
            let rationale: String
            if index >= 105 && count <= lowThreshold {
                tag = "高潜机会"
                rationale = "表现指数 \(String(format: "%.0f", index))（100=账号均值），但目前只有 \(count) 条作品，属于「高表现、低产量」的补位机会。"
            } else if index >= 105 {
                tag = "已验证主力"
                rationale = "表现指数 \(String(format: "%.0f", index))，已有 \(count) 条作品验证，可继续稳定产出并小幅迭代。"
            } else if index < 85 {
                tag = "待优化"
                rationale = "表现指数 \(String(format: "%.0f", index)) 低于账号均值，建议调整开头方式或情绪强度，或减少投入。"
            } else {
                tag = "常规"
                rationale = "表现指数 \(String(format: "%.0f", index)) 接近账号均值，可作为常规选题稳定更新。"
            }
            let conf: Double
            if count >= 8 { conf = 0.75 }
            else if count >= 5 { conf = 0.62 }
            else if count >= 3 { conf = 0.48 }
            else if count == 2 { conf = 0.35 }
            else { conf = 0.22 }
            return OpportunityCell(
                scene: scene, emotion: emotion, count: count,
                medianPlays: mp, medianEngageRate: me, medianFollowRate: mf,
                performanceIndex: index, tag: tag, rationale: rationale, confidence: conf
            )
        }

        var cells: [OpportunityCell] = []
        for (key, arr) in groups {
            let parts = key.components(separatedBy: "|")
            guard parts.count == 2 else { continue }
            cells.append(makeCell(scene: parts[0], emotion: parts[1], arr: arr, lowThreshold: lowThreshold))
        }
        let priority: (String) -> Int = { tag in
            switch tag {
            case "高潜机会": return 0
            case "已验证主力": return 1
            case "常规": return 2
            default: return 3
            }
        }
        cells.sort {
            if priority($0.tag) != priority($1.tag) { return priority($0.tag) < priority($1.tag) }
            if abs($0.performanceIndex - $1.performanceIndex) > 0.01 { return $0.performanceIndex > $1.performanceIndex }
            return $0.count < $1.count
        }

        // 场景汇总（查看整体场景主力）
        var sceneGroups: [String: [WorkWithSnapshot]] = [:]
        for item in withSnap {
            let scene = (item.work.scene ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !scene.isEmpty else { continue }
            sceneGroups[scene, default: []].append(item)
        }
        let avgSceneCount = sceneGroups.isEmpty ? 0 : Double(sceneGroups.values.map { $0.count }.reduce(0, +)) / Double(sceneGroups.count)
        let sceneLow = max(2, Int(floor(avgSceneCount * 0.6)))
        var sceneSummary: [OpportunityCell] = []
        for (scene, arr) in sceneGroups {
            sceneSummary.append(makeCell(scene: scene, emotion: "全部", arr: arr, lowThreshold: sceneLow))
        }
        sceneSummary.sort {
            if priority($0.tag) != priority($1.tag) { return priority($0.tag) < priority($1.tag) }
            return $0.performanceIndex > $1.performanceIndex
        }

        // 话题机会
        var topicGroups: [String: [WorkWithSnapshot]] = [:]
        for item in withSnap {
            for t in item.work.topics {
                let key = t.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
                if key.isEmpty { continue }
                topicGroups[key, default: []].append(item)
            }
        }
        let avgTopicCount = topicGroups.isEmpty ? 0 : Double(topicGroups.values.map { $0.count }.reduce(0, +)) / Double(topicGroups.count)
        let topicLow = max(2, Int(floor(avgTopicCount * 0.6)))
        var topics: [TopicOpportunity] = []
        for (topic, arr) in topicGroups {
            let snaps = arr.compactMap { $0.snapshot }
            let mp = StatsService.median(snaps.compactMap { $0.plays.map(Double.init) })
            let me = StatsService.median(snaps.compactMap { $0.engageRate })
            let mf = StatsService.median(snaps.compactMap { $0.followRate })
            let index = GrowthService.performanceIndex(
                plays: mp, engage: me, follow: mf,
                overallPlays: op, overallEngage: oe, overallFollow: of
            )
            let tag: String
            if index >= 105 && arr.count <= topicLow { tag = "高潜机会" }
            else if index >= 105 { tag = "已验证主力" }
            else if index < 85 { tag = "待优化" }
            else { tag = "常规" }
            topics.append(TopicOpportunity(
                topic: topic, count: arr.count, medianPlays: mp, medianEngageRate: me,
                medianFollowRate: mf, performanceIndex: index, tag: tag
            ))
        }
        topics.sort {
            if priority($0.tag) != priority($1.tag) { return priority($0.tag) < priority($1.tag) }
            if abs($0.performanceIndex - $1.performanceIndex) > 0.01 { return $0.performanceIndex > $1.performanceIndex }
            return $0.count > $1.count
        }

        let labeled = items.filter {
            !($0.work.scene ?? "").trimmingCharacters(in: .whitespaces).isEmpty &&
            !($0.work.emotion ?? "").trimmingCharacters(in: .whitespaces).isEmpty
        }.count
        let labelRatio = items.isEmpty ? 0 : Double(labeled) / Double(items.count)
        let conf: Double
        let base = AnalysisService.confidenceForSample(items.count)
        conf = min(0.85, base * (0.55 + 0.45 * labelRatio))

        var note: String
        if cells.isEmpty {
            note = "还没有同时标注「场景」和「情绪」的作品，先补齐标注再来看选题矩阵。"
        } else if items.count < 5 {
            note = "样本仅 \(items.count) 条，矩阵里的表现指数容易受单条作品影响，建议当作待验证假设。"
        } else {
            note = "表现指数综合播放、互动率、涨粉率相对账号均值计算（100=均值）；作品数少的格子波动较大，请结合样本量判断。"
        }
        if labelRatio < 1 && !cells.isEmpty {
            note += " 当前有 \(items.count - labeled) 条作品缺少场景或情绪标注，未计入矩阵。"
        }

        return OpportunityMatrix(
            cells: cells, sceneSummary: sceneSummary, topics: topics,
            overallMedianPlays: op, sampleSize: items.count,
            confidence: conf, note: note
        )
    }

    // MARK: - 涨粉目标

    func loadGoal() throws -> GrowthGoal? {
        guard let row = try db.query("SELECT value FROM app_settings WHERE key = 'growth_goal_json'").first,
              let value = row.string("value"), let data = value.data(using: .utf8) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return try? decoder.decode(GrowthGoal.self, from: data)
    }

    func saveGoal(_ goal: GrowthGoal?) throws {
        if let goal = goal {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .secondsSince1970
            let data = try encoder.encode(goal)
            let text = String(data: data, encoding: .utf8) ?? "{}"
            try db.run("INSERT OR REPLACE INTO app_settings (key, value, updated_at) VALUES ('growth_goal_json', ?, ?)", [text, Date()])
        } else {
            try db.run("DELETE FROM app_settings WHERE key = 'growth_goal_json'")
        }
        db.notifyChanged()
    }

    func goalProgress(_ explicitGoal: GrowthGoal? = nil) throws -> GrowthGoalProgress? {
        guard let goal = try explicitGoal ?? loadGoal() else { return nil }
        let current = try? statsService.accountFollowers()
        var gained: Int? = nil
        if let current = current, let base = goal.baseFollowers {
            gained = current - base
        }
        let target = max(goal.targetFollowersGain, 1)
        let progress = gained.map { Double($0) / Double(target) }
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let deadlineDay = cal.startOfDay(for: goal.deadline)
        let daysLeft = max(0, cal.dateComponents([.day], from: today, to: deadlineDay).day ?? 0)
        let remaining = max(0, target - (gained ?? 0))
        let requiredDaily: Double?
        if remaining == 0 {
            requiredDaily = 0
        } else if daysLeft > 0 {
            requiredDaily = Double(remaining) / Double(daysLeft)
        } else {
            requiredDaily = nil
        }

        let actualDaily: Double?
        do {
            actualDaily = try recentNetFollowersPerDay()
        } catch {
            actualDaily = nil
        }
        let rate = actualDaily
        var projected: Date? = nil
        if let rate = rate, rate > 0, remaining > 0 {
            let days = Double(remaining) / rate
            if days.isFinite && days < 3650 {
                projected = Date().addingTimeInterval(days * 86400)
            }
        }
        var statusText: String
        var caveat: String? = "日均涨粉基于近 28 天作品快照的净涨粉折算（新账号至少按 7 天摊薄），仅作节奏参考。"
        if gained == nil {
            statusText = "先录入当前粉丝数，才能计算目标进度"
            caveat = "在总览页点击「录入粉丝数」，或从账号主页截图导入后再查看目标进度。"
        } else if remaining == 0 {
            statusText = "目标已达成"
            caveat = nil
        } else if daysLeft == 0 {
            statusText = "已到截止日，还差 \(remaining) 粉"
            caveat = "可以调整截止日或目标值，按当前节奏重新规划。"
        } else if let p = projected {
            statusText = "按当前节奏预计 \(formatDate(p, format: "M月d日")) 达成"
        } else if daysLeft > 0 {
            statusText = "距截止还有 \(daysLeft) 天，还差 \(remaining) 粉"
        } else {
            statusText = "还差 \(remaining) 粉"
        }
        if rate == nil && gained != nil && remaining > 0 {
            caveat = "最近 28 天缺少涨粉数据，无法估算达成时间；先回填作品涨粉数据。"
        }
        if let rate = rate, rate <= 0, remaining > 0 {
            caveat = "最近 28 天净涨粉为 \(String(format: "%.1f", rate)) 粉/天，按当前节奏无法达成目标，需要先提升涨粉率。"
        }

        return GrowthGoalProgress(
            goal: goal, currentFollowers: current, gainedSinceStart: gained,
            progress: progress, daysLeft: daysLeft, requiredDaily: requiredDaily,
            actualDaily: rate, projectedDate: projected, statusText: statusText, caveat: caveat
        )
    }

    private func recentNetFollowersPerDay() throws -> Double? {
        let recent = try statsService.worksWithSnapshots(periodDays: 28)
        let values = recent.compactMap { $0.snapshot?.netFollowers }
        guard !values.isEmpty else { return nil }
        let dates = recent.compactMap { $0.work.publishTime }
        let earliest = dates.min() ?? Date()
        let span = Date().timeIntervalSince(earliest) / 86400.0
        let denom = min(28.0, max(7.0, span))
        return Double(values.reduce(0, +)) / denom
    }

    // MARK: - AI 增长方案

    func generateAIReport(analysis: GrowthAnalysis, periodDays: Int?, ai: AIService) async throws -> GrowthReport {
        guard analysis.sampleSize >= 3 else {
            throw ServiceError.notEnoughSample("有效样本仅 \(analysis.sampleSize) 条，至少需要 3 条带指标的作品才能生成增长方案；请先补充作品数据。")
        }
        let context = aiContext(analysis)
        let result = try await ai.chatJSON(
            GrowthAIResult.self,
            purpose: .growth,
            system: PromptTemplates.growthSystem,
            user: PromptTemplates.growthUser(context: context),
            temperature: 0.55
        )
        let hasSummary = !(result.summary ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let hasActions = !(result.actions ?? []).isEmpty
        let hasIdeas = !(result.ideas ?? []).isEmpty
        guard hasSummary || hasActions || hasIdeas else { throw AIError.emptyResponse }
        let report = GrowthReport(
            id: ID.new(), createdAt: Date(), periodDays: periodDays,
            localJson: JSONCoding.encode(analysis.plan),
            aiJson: JSONCoding.encode(result),
            confidence: analysis.confidence, sampleSize: analysis.sampleSize,
            modelVersion: ai.settings.model, aiUsed: true
        )
        try GrowthRepo(db: db).save(report)
        return report
    }

    func latestReport() throws -> GrowthReport? {
        try GrowthRepo(db: db).latestAIReport()
    }

    func aiContext(_ a: GrowthAnalysis) -> String {
        var lines: [String] = []
        lines.append("样本量：\(a.sampleSize) 条；数据置信度：\(String(format: "%.2f", a.confidence))")
        lines.append("\n【涨粉漏斗】")
        for s in a.funnel.stages {
            var line = "- \(s.name)：\(s.valueText) "
            if let r = s.rate { line += "转化率 \(String(format: "%.3f%%", r * 100))" }
            line += "（\(s.note)，状态：\(GrowthService.statusText(s.status))）"
            lines.append(line)
        }
        lines.append("最大流失环节：\(a.funnel.bottleneckTitle)；建议：\(a.funnel.bottleneckAdvice)")

        if let c = a.comparison {
            lines.append("\n【周期对比】近 \(c.periodDays) 天 vs 上一个 \(c.periodDays) 天：\(GrowthService.comparisonSummary(c))")
        }

        lines.append("\n【爆款基因 · 按涨粉率】")
        if a.followGenes.highlights.isEmpty {
            lines.append("暂无明显高于均值 1.15 倍且样本 ≥2 的因子。")
        } else {
            for f in a.followGenes.highlights { lines.append("- \(f.statement)") }
        }
        for f in a.followGenes.lowlights { lines.append("- 低于均值：\(f.statement)") }

        lines.append("\n【发布时段热力图】")
        if a.heatmap.bestSlots.isEmpty {
            lines.append("暂无带发布时间的有效作品。")
        } else {
            for s in a.heatmap.statements { lines.append("- \(s)") }
            for s in a.heatmap.bestSlots.prefix(3) {
                lines.append("- 候选时段：\(GrowthService.weekdayName(s.weekday)) \(s.bucket.rawValue)，n=\(s.count)，综合表现 \(String(format: "%.2f", s.score ?? 0)) 倍")
            }
        }

        lines.append("\n【选题机会矩阵】（表现指数 100=账号均值）")
        if a.matrix.cells.isEmpty {
            lines.append(a.matrix.note)
        } else {
            for c in a.matrix.cells.prefix(8) {
                lines.append("- \(c.scene) × \(c.emotion)：\(c.tag)，表现指数 \(String(format: "%.0f", c.performanceIndex))，n=\(c.count)")
            }
        }
        if !a.matrix.topics.isEmpty {
            let topicText = a.matrix.topics.prefix(6).map {
                "#\($0.topic)（\($0.tag)，指数 \(String(format: "%.0f", $0.performanceIndex))，n=\($0.count)）"
            }.joined(separator: "；")
            lines.append("话题：\(topicText)")
        }

        if let goal = try? goalProgress() {
            lines.append("\n【涨粉目标】目标新增 \(goal.goal.targetFollowersGain) 粉，截止 \(formatDate(goal.goal.deadline, format: "yyyy-MM-dd"))；\(goal.statusText)")
        }

        lines.append("\n【本地规则生成的 7 天方案（供参考，可优化但不要编造数据）】")
        lines.append("标题：\(a.plan.headline)")
        for action in a.plan.actions {
            lines.append("第\(action.day)天 [\(action.focus)] \(action.task)（观察：\(action.metric)）")
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - 本地规则增长方案

    static func buildLocalPlan(
        items: [WorkWithSnapshot], funnel: GrowthFunnel, comparison: GrowthComparison?,
        followGenes: GeneAnalysis, playGenes: GeneAnalysis, heatmap: PublishHeatmap,
        matrix: OpportunityMatrix, goal: GrowthGoalProgress?, periodDays: Int?
    ) -> LocalGrowthPlan {
        let n = items.count
        let conf = AnalysisService.confidenceForSample(n)
        var diagnosis: [String] = []
        diagnosis.append("有效样本 \(n) 条，统计置信度 \(String(format: "%.2f", conf))" + (periodDays.map { "，统计窗口近 \($0) 天" } ?? "，统计窗口为全部作品") + "。")
        if funnel.bottleneckKey != nil {
            diagnosis.append("最大流失环节是「\(funnel.bottleneckTitle)」：\(funnel.bottleneckAdvice)")
        } else {
            diagnosis.append("转化链路：\(funnel.bottleneckTitle)。\(funnel.bottleneckAdvice)")
        }
        if let c = comparison, let line = comparisonLine(c) {
            diagnosis.append(line)
        }
        if let top = followGenes.highlights.first {
            diagnosis.append("爆款基因：\(top.statement)。")
        } else if let top = playGenes.highlights.first {
            diagnosis.append("爆款基因：\(top.statement)。")
        }
        if let best = heatmap.bestSlots.first, let score = best.score {
            var line = "发布时段：「\(weekdayName(best.weekday)) · \(best.bucket.rawValue)」综合表现约为账号均值的 \(String(format: "%.2f", score)) 倍（n=\(best.count)"
            if let mp = best.medianPlays { line += "，播放中位数 \(formatNumber(Int(mp)))" }
            line += "）"
            if best.count < 3 { line += "，样本较少，先当作小范围尝试" }
            diagnosis.append(line + "。")
        }
        if let cell = matrix.cells.first(where: { $0.tag == "高潜机会" }) ?? matrix.sceneSummary.first(where: { $0.tag == "高潜机会" }) {
            diagnosis.append("选题机会：\(cell.scene) × \(cell.emotion) \(cell.rationale)")
        }
        if let goal = goal {
            var line = "涨粉目标：\(goal.statusText)"
            if let req = goal.requiredDaily { line += String(format: "，截止前日均需约 %.1f 粉", req) }
            diagnosis.append(line + "。")
        }

        // 主力场景 / 情绪 / 开头 / 时长
        let bestSceneCell = matrix.sceneSummary.first
        let bestCell = matrix.cells.first
        let bestScene = bestSceneCell?.scene ?? mostCommon(items.compactMap { $0.work.scene }, fallback: "声控男友")
        var bestEmotion = "温柔"
        if let e = bestCell?.emotion, e != "全部" { bestEmotion = e }
        else if let cell = matrix.cells.first {
            bestEmotion = cell.emotion
        } else {
            bestEmotion = mostCommon(items.compactMap { $0.work.emotion }, fallback: "温柔")
        }
        let topOpening = playGenes.factors.first(where: { $0.dimension == "开头方式" && $0.sampleSize >= 2 && $0.lift >= 1.0 })?.value
            ?? mostCommon(items.compactMap { $0.work.openingStyle }, fallback: "对话开场")
        let topDurationGene = playGenes.factors.first(where: { $0.dimension == "作品时长" && $0.sampleSize >= 2 && $0.lift >= 1.0 })?.value
            ?? "30秒左右"
        let topOpeningLift = playGenes.factors.first(where: { $0.dimension == "开头方式" && $0.value == topOpening && $0.sampleSize >= 2 })?.lift
        let topSceneLift = bestSceneCell?.performanceIndex

        // 7 天行动
        var actions: [GrowthPlanAction] = []
        switch funnel.bottleneckKey {
        case "engage":
            actions.append(GrowthPlanAction(day: 1, focus: "修复互动", task: "给下一条作品加一个明确的互动钩子（结尾提问或二选一），发布后 30 分钟内回复前 5 条评论，并记录评论率变化。", metric: "互动率"))
        case "follow":
            actions.append(GrowthPlanAction(day: 1, focus: "修复涨粉", task: "在结尾加入固定的关注理由与下一条预告，主页简介写清更新频率和内容定位；发布后 48 小时回填涨粉率并与账号中位数对比。", metric: "涨粉率"))
        case "net":
            actions.append(GrowthPlanAction(day: 1, focus: "止住脱粉", task: "检查近 7 天的掉粉与内容偏差，把作品收回最擅长的场景，暂停与主场景无关的题材，连续观察 3 条作品的净涨粉。", metric: "净涨粉"))
        case "plays":
            actions.append(GrowthPlanAction(day: 1, focus: "补齐数据", task: "为最近 5 条作品回填播放、点赞、评论、涨粉数据，至少补到 3 条带播放的作品再做增长分析。", metric: "数据完整度"))
        default:
            actions.append(GrowthPlanAction(day: 1, focus: "放大优势", task: "把表现最好的场景与开头方式固定成模板，下一条作品只改一个变量做对照，观察涨粉率是否稳定。", metric: "涨粉率"))
        }
        actions.append(GrowthPlanAction(
            day: 2, focus: "复制爆款",
            task: "按「\(bestScene) × \(bestEmotion)」录制并发布一条，沿用「\(topOpening)」开场，时长参考 \(topDurationGene)，发布 48 小时后回填数据。",
            metric: "涨粉率"
        ))
        if let opp = matrix.cells.first(where: { $0.tag == "高潜机会" }) {
            actions.append(GrowthPlanAction(
                day: 3, focus: "选题补位",
                task: "测试高潜组合「\(opp.scene) × \(opp.emotion)」一条，保持其余变量不变，验证它是否复制高表现。",
                metric: "涨粉率"
            ))
        } else {
            actions.append(GrowthPlanAction(
                day: 3, focus: "选题补位",
                task: "从「\(bestScene)」换一个相邻情绪再做一条，例如把情绪强度降低或提高一档，观察互动与涨粉是否变化。",
                metric: "互动率"
            ))
        }
        if let slot = heatmap.bestSlots.first {
            actions.append(GrowthPlanAction(
                day: 4, focus: "时段验证",
                task: "把下一条主推作品排在\(weekdayName(slot.weekday)) \(slot.bucket.rawValue)（建议 \(slot.bucket.recommendedClock) 左右）发布，与其他时段对比播放与涨粉率。",
                metric: "播放中位数"
            ))
        } else {
            actions.append(GrowthPlanAction(
                day: 4, focus: "时段基线",
                task: "固定晚间 20:30 左右发布一条作为时段测试基线；连续 3 条有发布时间的数据后，热力图就能给出时段结论。",
                metric: "发布时间完整度"
            ))
        }
        actions.append(GrowthPlanAction(day: 5, focus: "标题封面", task: "为下一条作品准备 3 个 8~16 字、口语化、带情绪钩子的标题，选最像账号高表现作品风格的一个发布，并记录播放中位数变化。", metric: "播放中位数"))
        actions.append(GrowthPlanAction(day: 6, focus: "评论区运营", task: "整理评论区高频问题与高赞评论，把最高赞的一条改写成下一条作品的开头或结尾互动，观察评论率。", metric: "评论率"))
        actions.append(GrowthPlanAction(day: 7, focus: "复盘回填", task: "回填本周所有作品数据，重跑增长引擎与作品预测，对比预测区间与实际，把被验证的经验保留到知识库。", metric: "数据完整度"))

        // 选题想法
        var ideas: [GrowthPlanIdea] = []
        let sceneReason: String
        if let lift = topSceneLift, lift >= 105, let cell = bestSceneCell {
            sceneReason = "「\(cell.scene)」历史表现指数 \(String(format: "%.0f", lift))，已有 \(cell.count) 条作品样本。"
        } else {
            sceneReason = "当前作品样本中「\(bestScene)」是主力场景，先沿用已验证结构。"
        }
        let openingReason: String
        if let lift = topOpeningLift, lift >= 1.0 {
            openingReason = "「\(topOpening)」开头的播放约为账号均值的 \(String(format: "%.2f", lift)) 倍（样本 n=\(playGenes.factors.first(where: { $0.dimension == "开头方式" && $0.value == topOpening })?.sampleSize ?? 1)）。"
        } else {
            openingReason = "样本较少，先用账号常用开头方式作为对照基线。"
        }
        ideas.append(GrowthPlanIdea(
            title: "\(bestScene) × \(bestEmotion)：复刻高表现结构",
            angle: "沿用「\(topOpening)」开场，时长 \(topDurationGene)",
            scene: bestScene, emotion: bestEmotion,
            hook: "用「\(topOpening)」在前 3 秒抛出情绪钩子",
            reason: sceneReason + openingReason
        ))
        if let opp = matrix.cells.first(where: { $0.tag == "高潜机会" }) {
            ideas.append(GrowthPlanIdea(
                title: "\(opp.scene) × \(opp.emotion)：高潜补位测试",
                angle: "低产量高表现组合，优先补一条",
                scene: opp.scene, emotion: opp.emotion,
                hook: "沿用账号已验证的「\(topOpening)」开场，结尾加关注引导",
                reason: opp.rationale
            ))
        }
        if let second = matrix.sceneSummary.first(where: { $0.scene != bestScene }) {
            ideas.append(GrowthPlanIdea(
                title: "\(second.scene) 新一条：\(second.rationale.contains("待优化") ? "换情绪重构" : "\(bestEmotion)向延伸")",
                angle: "第二个场景的差异化尝试",
                scene: second.scene, emotion: bestEmotion,
                hook: "把同样的情绪主题换一个关系视角来写",
                reason: "「\(second.scene)」表现指数 \(String(format: "%.0f", second.performanceIndex))，n=\(second.count)，可作为第二增长曲线测试。"
            ))
        }
        ideas.append(GrowthPlanIdea(
            title: "开头方式对照：同场景只换开场",
            angle: "A/B 验证「\(topOpening)」是否稳定有效",
            scene: bestScene, emotion: bestEmotion,
            hook: "保持场景、情绪、时长不变，只替换开头方式",
            reason: "把统计相关变成可验证的因果：两条作品只差开头，48 小时后对比完播与涨粉率。"
        ))

        // 发布排期
        var schedule: [GrowthPlanSchedule] = []
        let slots = Array(heatmap.bestSlots.prefix(2))
        let cal = Calendar.current
        let now = Date()
        if slots.isEmpty {
            for offset in [1, 3, 5] {
                if let date = cal.date(byAdding: .day, value: offset, to: now) {
                    schedule.append(GrowthPlanSchedule(
                        day: formatDate(date, format: "M月d日 EEE"),
                        time: "20:30 左右（测试基线）",
                        scene: bestScene, emotion: bestEmotion,
                        note: "暂无历史时段数据，先固定晚间测试并回填；3 条后可判断时段差异"
                    ))
                }
            }
        } else {
            var offset = 1
            while schedule.count < 3 && offset <= 14 {
                if let date = cal.date(byAdding: .day, value: offset, to: now) {
                    let wd = cal.component(.weekday, from: date)
                    if let slot = slots.first(where: { $0.weekday == wd }) {
                        var note = "历史 \(weekdayName(slot.weekday)) \(slot.bucket.shortLabel) 综合表现 \(String(format: "%.2f", slot.score ?? 0)) 倍（n=\(slot.count)）"
                        if slot.count < 3 { note += "，样本较少，先当作小范围尝试" }
                        schedule.append(GrowthPlanSchedule(
                            day: formatDate(date, format: "M月d日 EEE"),
                            time: "\(slot.bucket.recommendedClock) 左右（\(slot.bucket.shortLabel)）",
                            scene: bestScene, emotion: bestEmotion, note: note
                        ))
                    }
                }
                offset += 1
            }
            if schedule.isEmpty {
                for offset in [1, 3, 5] {
                    if let date = cal.date(byAdding: .day, value: offset, to: now) {
                        schedule.append(GrowthPlanSchedule(
                            day: formatDate(date, format: "M月d日 EEE"),
                            time: "20:30 左右（测试基线）",
                            scene: bestScene, emotion: bestEmotion,
                            note: "先固定晚间发布并回填数据"
                        ))
                    }
                }
            }
        }

        // 实验
        var experiments: [String] = []
        experiments.append("对照实验：接下来 3 条作品固定「\(bestScene) × \(bestEmotion)」，只改变开头方式，比较发布后 48 小时的涨粉率与互动率差异。")
        if let goal = goal, let actual = goal.actualDaily, let req = goal.requiredDaily {
            experiments.append(String(format: "目标校准：当前节奏约 %.1f 粉/天，目标需要 %.1f 粉/天；本周复盘时对照真实日均调整发布频率或目标。", actual, req))
        }
        experiments.append("时段实验：把主推作品安排在推荐时段，其他作品保持原时段，记录 48 小时数据后再判断时段是否真的有效。")

        // 风险与诚实提示
        var risks: [String] = []
        if n < 5 {
            risks.append("当前仅 \(n) 条样本，所有比例与倍数都容易被单条爆款影响，建议先按最小成本测试 3~5 条再下结论。")
        }
        if let best = heatmap.bestSlots.first, best.count < 3 {
            risks.append("最推荐时段的样本仅 \(best.count) 条，先小范围尝试，不要一次性把全部作品都压到同一个时段。")
        }
        if matrix.note.contains("缺少场景或情绪标注") {
            risks.append("部分作品缺少场景或情绪标注，选题矩阵不完整；补齐标注后结论会更稳。")
        }
        risks.append("平台推荐机制会放大单条作品的波动，本方案只基于本账号历史数据，不保证结果，也不预测未发布作品的播放量。")
        risks.append("每次尽量只改一个变量，避免同时更换场景、时长与发布时段导致无法归因。")

        // 结论标题
        let headline: String
        if let key = funnel.bottleneckKey, key != "plays" {
            headline = "先修复「\(funnel.bottleneckTitle)」，再用「\(bestScene) × \(bestEmotion)」放大涨粉"
        } else if healthyFunnel(funnel) {
            headline = "转化链路健康：把「\(bestScene) × \(bestEmotion)」与最佳时段做成固定节奏"
        } else {
            headline = "先补齐数据，再用「\(bestScene) × \(bestEmotion)」验证涨粉结构"
        }
        let metricFocus: String
        switch funnel.bottleneckKey {
        case "engage": metricFocus = "互动率"
        case "follow": metricFocus = "涨粉率"
        case "net": metricFocus = "净涨粉"
        case "plays": metricFocus = "数据完整度"
        default: metricFocus = "涨粉率"
        }

        return LocalGrowthPlan(
            headline: headline, diagnosis: diagnosis, actions: actions, ideas: ideas,
            schedule: schedule, experiments: experiments, risks: risks, metricFocus: metricFocus
        )
    }

    // MARK: - 工具

    static func performanceIndex(plays: Double?, engage: Double?, follow: Double?,
                                 overallPlays: Double?, overallEngage: Double?, overallFollow: Double?) -> Double {
        var weighted = 0.0
        var totalWeight = 0.0
        if let p = plays, let op = overallPlays, op > 0, p > 0 {
            weighted += 0.5 * (p / op); totalWeight += 0.5
        }
        if let e = engage, let oe = overallEngage, oe > 0, e > 0 {
            weighted += 0.25 * (e / oe); totalWeight += 0.25
        }
        if let f = follow, let of = overallFollow, of > 0, f > 0 {
            weighted += 0.25 * (f / of); totalWeight += 0.25
        }
        guard totalWeight > 0 else { return 100 }
        let index = 100.0 * weighted / totalWeight
        return min(max(index, 0), 200)
    }

    private static func compositeScore(plays: Double?, engage: Double?, follow: Double?,
                                       overallPlays: Double?, overallEngage: Double?, overallFollow: Double?) -> Double? {
        var weighted = 0.0
        var totalWeight = 0.0
        if let p = plays, let op = overallPlays, op > 0 {
            weighted += 0.5 * (p / op); totalWeight += 0.5
        }
        if let e = engage, let oe = overallEngage, oe > 0 {
            weighted += 0.25 * (e / oe); totalWeight += 0.25
        }
        if let f = follow, let of = overallFollow, of > 0 {
            weighted += 0.25 * (f / of); totalWeight += 0.25
        }
        guard totalWeight > 0 else { return nil }
        return weighted / totalWeight
    }

    static func weekdayName(_ weekday: Int) -> String {
        let names = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]
        let idx = min(max(weekday - 1, 0), 6)
        return names[idx]
    }

    static func statusText(_ status: String) -> String {
        switch status {
        case "great": return "优秀"
        case "good": return "健康"
        case "weak": return "偏低"
        case "neutral": return "基准"
        default: return "待录入"
        }
    }

    static func comparisonSummary(_ c: GrowthComparison) -> String {
        let playsDelta = deltaText(current: Double(c.current.totalPlays), previous: Double(c.previous.totalPlays))
        let followDelta = deltaText(current: Double(c.current.netFollowers), previous: Double(c.previous.netFollowers))
        return "播放 \(formatNumber(c.current.totalPlays))（较上期 \(playsDelta)），净涨粉 \(c.current.netFollowers)（较上期 \(followDelta)），发布 \(c.current.workCount) 条（上期 \(c.previous.workCount) 条）"
    }

    private static func comparisonLine(_ c: GrowthComparison) -> String? {
        guard c.previous.workCount > 0 || c.previous.totalPlays > 0 || c.previous.netFollowers != 0 else {
            return "周期对比：上一个 \(c.periodDays) 天没有作品数据，暂时无法环比。"
        }
        return "周期对比（近 \(c.periodDays) 天 vs 上一个 \(c.periodDays) 天）：\(comparisonSummary(c))。"
    }

    static func deltaText(current: Double, previous: Double) -> String {
        if previous == 0 {
            return current == 0 ? "持平" : (current > 0 ? "新增" : "下降")
        }
        let pct = (current - previous) / abs(previous) * 100
        let sign = pct > 0 ? "+" : ""
        return "\(sign)\(String(format: "%.1f", pct))%"
    }

    private static func healthyFunnel(_ f: GrowthFunnel) -> Bool {
        guard let engage = f.stages.first(where: { $0.key == "engage" }),
              let follow = f.stages.first(where: { $0.key == "follow" }) else { return false }
        return engage.status == "good" || engage.status == "great" ? (follow.status == "good" || follow.status == "great") : false
    }

    private static func mostCommon(_ values: [String], fallback: String) -> String {
        let cleaned = values.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        guard !cleaned.isEmpty else { return fallback }
        var counts: [String: Int] = [:]
        for v in cleaned { counts[v, default: 0] += 1 }
        let sorted = counts.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }
        return sorted.first?.key ?? fallback
    }
}

extension FunnelStage {
    var valueText: String {
        switch key {
        case "engage", "follow":
            return "\(Int(value))"
        case "net":
            return value >= 0 ? "+\(Int(value))" : "\(Int(value))"
        default:
            return formatNumber(Int(value))
        }
    }
}
