import Foundation

/// 高/低质量作品对比诊断。
/// 从近期有指标的作品中自动选出综合表现最高与最低各一条，
/// 只基于本机已录入的指标做对比与归因，不抓取外部数据、不预测未发布作品。
struct ComparisonService {
    let db: SQLiteDatabase
    private let stats: StatsService

    /// 默认观察窗口（天）
    static let defaultPeriodDays = 30
    /// 自动对比至少需要的带播放量作品数
    static let minPoolSize = 4
    /// 发布不足该小时数的作品不参与「低质量」判定，避免刚发布数据未稳定被误判
    static let minAgeHours: Double = 24

    init(db: SQLiteDatabase) {
        self.db = db
        self.stats = StatsService(db: db)
    }

    // MARK: - 主入口

    func analyze(periodDays: Int = 30) throws -> WorkComparison {
        let all = try stats.worksWithSnapshots(periodDays: periodDays > 0 ? periodDays : nil)
        let played = all.filter { ($0.snapshot?.plays ?? 0) > 0 }
        let scopeText = periodDays > 0 ? "近 \(periodDays) 天" : "全部时间"
        guard played.count >= ComparisonService.minPoolSize else {
            throw ServiceError.notEnoughSample("\(scopeText)带播放量的作品只有 \(played.count) 条，至少需要 \(ComparisonService.minPoolSize) 条才能自动选出高质量与低质量作品对比；请先补充作品数据或切换到更长周期。")
        }

        let cutoff = Date().addingTimeInterval(-ComparisonService.minAgeHours * 3600)
        let stable = played.filter { item in
            guard let t = item.work.publishTime else { return true }
            return t <= cutoff
        }
        let pool: [WorkWithSnapshot]
        let excluded: Int
        if stable.count >= ComparisonService.minPoolSize {
            pool = stable
            excluded = played.count - stable.count
        } else {
            pool = played
            excluded = 0
        }

        let snaps = pool.compactMap { $0.snapshot }
        let medPlays = StatsService.median(snaps.compactMap { $0.plays.map(Double.init) })
        let medEngage = StatsService.median(snaps.compactMap { $0.engageRate })
        let medFollow = StatsService.median(snaps.compactMap { $0.followRate })

        func score(_ s: MetricSnapshot) -> WorkQualityScore {
            let p = s.plays.map(Double.init)
            let e = s.engageRate
            let f = s.followRate
            var weighted = 0.0
            var totalWeight = 0.0
            if let p = p, let m = medPlays, m > 0, p > 0 { weighted += 0.5 * (p / m); totalWeight += 0.5 }
            if let e = e, let m = medEngage, m > 0, e > 0 { weighted += 0.25 * (e / m); totalWeight += 0.25 }
            if let f = f, let m = medFollow, m > 0, f > 0 { weighted += 0.25 * (f / m); totalWeight += 0.25 }
            let index = totalWeight > 0 ? min(max(100 * weighted / totalWeight, 0), 200) : 100
            return WorkQualityScore(
                index: index,
                playsRatio: (p != nil && (medPlays ?? 0) > 0) ? p! / medPlays! : nil,
                engageRatio: (e != nil && (medEngage ?? 0) > 0) ? e! / medEngage! : nil,
                followRatio: (f != nil && (medFollow ?? 0) > 0) ? f! / medFollow! : nil
            )
        }

        let scored: [(item: WorkWithSnapshot, score: WorkQualityScore)] = pool.compactMap { item in
            guard let snap = item.snapshot else { return nil }
            return (item, score(snap))
        }.sorted { a, b in
            if abs(a.score.index - b.score.index) > 0.0001 { return a.score.index > b.score.index }
            return (a.item.snapshot?.plays ?? 0) > (b.item.snapshot?.plays ?? 0)
        }
        guard let high = scored.first, let low = scored.last, high.item.id != low.item.id else {
            throw ServiceError.notEnoughSample("有效作品不足，无法形成高质量与低质量作品对比。")
        }

        let hs = high.item.snapshot!
        let ls = low.item.snapshot!
        let highWork = ComparisonService.compared(high.item.work, hs)
        let lowWork = ComparisonService.compared(low.item.work, ls)

        // MARK: 指标对比行

        var metrics: [ComparisonMetric] = []

        func addCount(_ key: String, _ label: String, _ icon: String, _ hv: Int?, _ lv: Int?) {
            guard hv != nil || lv != nil else { return }
            let h = Double(hv ?? 0)
            let l = Double(lv ?? 0)
            let maxV = max(h, l)
            metrics.append(ComparisonMetric(
                key: key, label: label, icon: icon,
                highText: hv.map { formatNumber($0) } ?? "未录入",
                lowText: lv.map { formatNumber($0) } ?? "未录入",
                verdict: ComparisonService.ratioVerdict(high: hv.map(Double.init), low: lv.map(Double.init)),
                highFraction: maxV > 0 ? h / maxV : nil,
                lowFraction: maxV > 0 ? l / maxV : nil,
                note: nil
            ))
        }
        addCount("plays", "播放量", "play.circle.fill", hs.plays, ls.plays)
        addCount("likes", "点赞", "heart.fill", hs.likes, ls.likes)
        addCount("comments", "评论", "bubble.left.fill", hs.comments, ls.comments)
        addCount("shares", "分享", "arrowshape.turn.up.right.fill", hs.shares, ls.shares)
        addCount("collects", "收藏", "bookmark.fill", hs.collects, ls.collects)

        func addRate(_ key: String, _ label: String, _ icon: String, _ hv: Double?, _ lv: Double?, note: String? = nil) {
            guard hv != nil || lv != nil else { return }
            let maxV = max(hv ?? 0, lv ?? 0)
            let verdict: String
            if let h = hv, let l = lv {
                if l > 0 {
                    let r = h / l
                    verdict = abs(r - 1) < 0.05 ? "基本持平" : String(format: "%.1f 倍", r)
                } else if h > 0 {
                    verdict = "低质量为 0"
                } else {
                    verdict = "持平"
                }
            } else {
                verdict = "数据不全"
            }
            metrics.append(ComparisonMetric(
                key: key, label: label, icon: icon,
                highText: ComparisonService.pct(hv), lowText: ComparisonService.pct(lv),
                verdict: verdict,
                highFraction: maxV > 0 ? (hv ?? 0) / maxV : nil,
                lowFraction: maxV > 0 ? (lv ?? 0) / maxV : nil,
                note: note
            ))
        }
        addRate("engage_rate", "互动率", "bolt.fill", hs.engageRate, ls.engageRate, note: "点赞+评论+分享+收藏 除以 播放")
        addRate("follow_rate", "涨粉率", "person.badge.plus", hs.followRate, ls.followRate)
        addRate("completion_rate", "完播率", "checkmark.circle.fill", hs.completionRate, ls.completionRate)

        if let hd = high.item.work.durationSec, let ld = low.item.work.durationSec, hd > 0 || ld > 0 {
            let maxV = Double(max(hd, ld))
            metrics.append(ComparisonMetric(
                key: "duration", label: "作品时长", icon: "clock.fill",
                highText: "\(hd) 秒", lowText: "\(ld) 秒",
                verdict: hd == ld ? "相同" : (hd < ld ? "高作品短 \(ld - hd) 秒" : "高作品长 \(hd - ld) 秒"),
                highFraction: maxV > 0 ? Double(hd) / maxV : nil,
                lowFraction: maxV > 0 ? Double(ld) / maxV : nil,
                note: nil
            ))
        }

        // MARK: 内容特征差异

        let playGenes = GrowthService.buildGenes(pool, metric: .plays)
        let engageGenes = GrowthService.buildGenes(pool, metric: .engageRate)
        let followGenes = GrowthService.buildGenes(pool, metric: .followRate)

        let highBucket = ComparisonService.timeBucketValue(high.item.work)
        let lowBucket = ComparisonService.timeBucketValue(low.item.work)
        let highDayType = ComparisonService.dayType(high.item.work.publishTime)
        let lowDayType = ComparisonService.dayType(low.item.work.publishTime)
        let highDurationBucket = ComparisonService.durationBucket(high.item.work.durationSec)
        let lowDurationBucket = ComparisonService.durationBucket(low.item.work.durationSec)
        let highTitleBucket = ComparisonService.titleBucket(high.item.work.title)
        let lowTitleBucket = ComparisonService.titleBucket(low.item.work.title)
        let highTopicBucket = ComparisonService.topicBucket(high.item.work.topics.count)
        let lowTopicBucket = ComparisonService.topicBucket(low.item.work.topics.count)

        struct DimSpec {
            let name: String
            let highDisplay: String
            let lowDisplay: String
            let highGene: String?
            let lowGene: String?
        }

        let dims: [DimSpec] = [
            DimSpec(name: "场景",
                    highDisplay: ComparisonService.nonEmpty(highWork.scene) ?? "未标注",
                    lowDisplay: ComparisonService.nonEmpty(lowWork.scene) ?? "未标注",
                    highGene: ComparisonService.nonEmpty(highWork.scene),
                    lowGene: ComparisonService.nonEmpty(lowWork.scene)),
            DimSpec(name: "情绪",
                    highDisplay: ComparisonService.nonEmpty(highWork.emotion) ?? "未标注",
                    lowDisplay: ComparisonService.nonEmpty(lowWork.emotion) ?? "未标注",
                    highGene: ComparisonService.nonEmpty(highWork.emotion),
                    lowGene: ComparisonService.nonEmpty(lowWork.emotion)),
            DimSpec(name: "开头方式",
                    highDisplay: ComparisonService.nonEmpty(highWork.openingStyle) ?? "未标注",
                    lowDisplay: ComparisonService.nonEmpty(lowWork.openingStyle) ?? "未标注",
                    highGene: ComparisonService.nonEmpty(highWork.openingStyle),
                    lowGene: ComparisonService.nonEmpty(lowWork.openingStyle)),
            DimSpec(name: "发布时段",
                    highDisplay: ComparisonService.timeDisplay(high.item.work),
                    lowDisplay: ComparisonService.timeDisplay(low.item.work),
                    highGene: highBucket, lowGene: lowBucket),
            DimSpec(name: "发布日类型",
                    highDisplay: highDayType ?? "未标注",
                    lowDisplay: lowDayType ?? "未标注",
                    highGene: highDayType, lowGene: lowDayType),
            DimSpec(name: "作品时长",
                    highDisplay: highDurationBucket.map { "\($0)（\(high.item.work.durationSec ?? 0) 秒）" } ?? "未标注",
                    lowDisplay: lowDurationBucket.map { "\($0)（\(low.item.work.durationSec ?? 0) 秒）" } ?? "未标注",
                    highGene: highDurationBucket, lowGene: lowDurationBucket),
            DimSpec(name: "标题长度",
                    highDisplay: "\(highTitleBucket)（\(high.item.work.title.count) 字）",
                    lowDisplay: "\(lowTitleBucket)（\(low.item.work.title.count) 字）",
                    highGene: highTitleBucket, lowGene: lowTitleBucket),
            DimSpec(name: "话题数量",
                    highDisplay: "\(highTopicBucket)（\(high.item.work.topics.count) 个）",
                    lowDisplay: "\(lowTopicBucket)（\(low.item.work.topics.count) 个）",
                    highGene: highTopicBucket, lowGene: lowTopicBucket)
        ]

        var factors: [ComparisonFactor] = []
        var reasons: [ComparisonReason] = []

        for dim in dims {
            let different = dim.highDisplay != dim.lowDisplay
            var evidenceLines: [String] = []
            var highLifts: [(metric: String, lift: Double, n: Int)] = []
            var lowLifts: [(metric: String, lift: Double, n: Int)] = []

            if different, let hv = dim.highGene, let lv = dim.lowGene, hv != lv {
                for (name, genes) in [("播放", playGenes), ("互动率", engageGenes), ("涨粉率", followGenes)] {
                    if let f = genes.factors.first(where: { $0.dimension == dim.name && $0.value == hv }) {
                        evidenceLines.append("高质量「\(hv)」\(name)约为账号均值 \(String(format: "%.2f", f.lift)) 倍（n=\(f.sampleSize)）")
                        highLifts.append((name, f.lift, f.sampleSize))
                    }
                    if let f = genes.factors.first(where: { $0.dimension == dim.name && $0.value == lv }) {
                        evidenceLines.append("低质量「\(lv)」\(name)约为账号均值 \(String(format: "%.2f", f.lift)) 倍（n=\(f.sampleSize)）")
                        lowLifts.append((name, f.lift, f.sampleSize))
                    }
                }
            }

            let note: String
            if different {
                note = dim.name == "发布时段"
                    ? "高质量 \(dim.highDisplay) · 低质量 \(dim.lowDisplay)"
                    : "高质量「\(dim.highDisplay)」· 低质量「\(dim.lowDisplay)」"
            } else {
                note = dim.name == "发布时段"
                    ? "两条作品时段接近（\(dim.highDisplay)），不是差距来源"
                    : "两条作品相同（\(dim.highDisplay)），不是差距来源"
            }

            factors.append(ComparisonFactor(
                dimension: dim.name,
                highValue: dim.highDisplay,
                lowValue: dim.lowDisplay,
                different: different,
                note: note,
                evidence: evidenceLines.isEmpty ? nil : evidenceLines.joined(separator: "\n")
            ))

            if different, let h = highLifts.first(where: { $0.lift >= 1.15 }),
               let l = lowLifts.first(where: { $0.lift <= 0.85 }) {
                let gap = h.lift / max(l.lift, 0.01)
                guard gap >= 1.5 else { continue }
                let minN = min(h.n, l.n)
                let contentWeight = min(0.26, 0.10 + min((gap - 1.5) / 6.0, 1.0) * 0.14)
                reasons.append(ComparisonReason(
                    category: "内容",
                    text: "\(dim.name)不同：高质量为「\(dim.highDisplay)」，低质量为「\(dim.lowDisplay)」；近 \(periodDays > 0 ? "\(periodDays) 天" : "全部")同维度统计中，高质量一侧的\(h.metric)约为低质量一侧的 \(String(format: "%.1f", gap)) 倍（样本 n=\(h.n) / \(l.n)\(minN < 2 ? "，样本过少仅供验证" : "")）。",
                    supported: minN >= 2,
                    weight: contentWeight
                ))
            }
        }

        // MARK: 指标归因（流量 / 互动 / 涨粉 / 完播）

        if let hp = hs.plays, let lp = ls.plays, hp > 0, lp > 0 {
            let ratio = Double(hp) / Double(lp)
            if abs(ratio - 1) >= 0.15 {
                let w = min(0.38, 0.16 + min(abs(log(ratio)), 2.2) * 0.1)
                let direction = ratio >= 1 ? "是" : "不是"
                reasons.append(ComparisonReason(
                    category: "流量",
                    text: "播放量：高质量 \(formatNumber(hp)) vs 低质量 \(formatNumber(lp))（\(String(format: "%.1f", max(ratio, 1 / ratio))) 倍\(ratio >= 1 ? "" : "，高质量更低")）。播放差距\(direction)综合指数差距的主要来源。",
                    supported: true,
                    weight: w
                ))
            }
        }

        if let he = hs.engageRate, let le = ls.engageRate, he > 0, le > 0 {
            let ratio = he / le
            if abs(ratio - 1) >= 0.15 {
                let detail = ComparisonService.interactionDetail(high: hs, low: ls)
                let w = min(0.30, 0.12 + min(abs(log(ratio)), 1.6) * 0.1)
                reasons.append(ComparisonReason(
                    category: "互动",
                    text: "互动率：高质量 \(ComparisonService.pct(he)) vs 低质量 \(ComparisonService.pct(le))（\(String(format: "%.1f", max(ratio, 1 / ratio))) 倍）。\(detail)",
                    supported: true,
                    weight: w
                ))
            }
        }

        if let hf = hs.followRate, let lf = ls.followRate, hf > 0, lf > 0 {
            let ratio = hf / lf
            if abs(ratio - 1) >= 0.15 {
                let w = min(0.28, 0.10 + min(abs(log(ratio)), 1.6) * 0.1)
                reasons.append(ComparisonReason(
                    category: "涨粉",
                    text: "涨粉率：高质量 \(ComparisonService.pct(hf))（涨粉 \(formatNumber(hs.followersGained))）vs 低质量 \(ComparisonService.pct(lf))（涨粉 \(formatNumber(ls.followersGained))），相差 \(String(format: "%.1f", max(ratio, 1 / ratio))) 倍。",
                    supported: true,
                    weight: w
                ))
            }
        }

        if let hc = hs.completionRate, let lc = ls.completionRate, hc > 0, lc > 0 {
            let diff = abs(hc - lc)
            if diff >= 0.03 {
                let w = min(0.22, 0.08 + min(diff / 0.4, 1.0) * 0.12)
                reasons.append(ComparisonReason(
                    category: "完播",
                    text: "完播率：高质量 \(ComparisonService.pct(hc, digits: 1)) vs 低质量 \(ComparisonService.pct(lc, digits: 1))，相差 \(String(format: "%.1f", diff * 100)) 个百分点。",
                    supported: true,
                    weight: w
                ))
            }
        }

        if reasons.isEmpty {
            reasons.append(ComparisonReason(
                category: "差异",
                text: "两条作品的播放、互动率与涨粉率非常接近（综合指数 \(String(format: "%.0f", high.score.index)) vs \(String(format: "%.0f", low.score.index))），没有发现明显的指标差距来源；可换更长周期或补充更多指标再看。",
                supported: true,
                weight: 0.1
            ))
        }
        // 内容维度最多保留 2 条最强差异，避免挤占指标类归因
        let contentReasons = reasons.filter { $0.category == "内容" }.sorted { $0.weight > $1.weight }
        if contentReasons.count > 2 {
            let keep = Set(contentReasons.prefix(2).map { $0.id })
            reasons = reasons.filter { $0.category != "内容" || keep.contains($0.id) }
        }
        reasons.sort { $0.weight > $1.weight }
        if reasons.count > 7 { reasons = Array(reasons.prefix(7)) }

        // MARK: 可执行建议

        var actions: [String] = []

        var templateParts: [String] = []
        if let s = ComparisonService.nonEmpty(highWork.scene) { templateParts.append("场景「\(s)」") }
        if let e = ComparisonService.nonEmpty(highWork.emotion) { templateParts.append("情绪「\(e)」") }
        if let o = ComparisonService.nonEmpty(highWork.openingStyle) { templateParts.append("开头「\(o)」") }
        if let d = highWork.durationSec { templateParts.append("时长约 \(d) 秒") }
        let tpl = templateParts.isEmpty ? "标题、话题与结构" : templateParts.joined(separator: "、")
        actions.append("把高质量作品《\(ComparisonService.shortTitle(highWork.title))》当作下一条的模板：沿用\(tpl)；标题与话题保留它有效的 # 标签，不要只换文案不改结构。")

        if highBucket != nil, lowBucket != nil, highBucket != lowBucket || highDayType != lowDayType {
            let clock = TimeBucket.from(hour: high.item.work.publishTime.map { Calendar.current.component(.hour, from: $0) } ?? 20).recommendedClock
            actions.append("发布时间优先放在\(ComparisonService.timeDisplay(high.item.work))（如 \(clock) 前后），避开低质量作品所在的\(ComparisonService.timeDisplay(low.item.work))；如要测试新时段，先小范围发 1~2 条验证。")
        }

        if let lsShares = ls.shares, let lp = ls.plays, lp > 0, let hsShares = hs.shares, let hp = hs.plays, hp > 0 {
            let lowRate = Double(lsShares) / Double(lp)
            let highRate = Double(hsShares) / Double(hp)
            if lowRate < highRate * 0.7 {
                actions.append("提升分享：低质量作品分享率 \(ComparisonService.pct(lowRate))（\(lsShares) 次）明显低于高质量的 \(ComparisonService.pct(highRate))；在结尾加入一句适合转发的台词或「名场面」提示，并在文案里给出收藏理由。")
            }
        }

        if let lc = ls.comments, let lp = ls.plays, lp > 0, let hc = hs.comments, let hp = hs.plays, hp > 0 {
            let lowRate = Double(lc) / Double(lp)
            let highRate = Double(hc) / Double(hp)
            if lowRate < highRate * 0.7 {
                actions.append("提升评论：低质量作品评论率 \(ComparisonService.pct(lowRate))（\(lc) 条）低于高质量的 \(ComparisonService.pct(highRate))；在结尾抛一个二选一或可回答的问题，并在置顶评论补一句引导。")
            }
        }

        if let hComp = hs.completionRate, let lComp = ls.completionRate, hComp - lComp >= 0.03 {
            let target = highWork.durationSec.map { "\($0) 秒以内" } ?? "更短"
            let hint = lowWork.durationSec.map { "把时长从 \($0) 秒压到 \(target)" } ?? "压缩时长到 \(target)"
            actions.append("提升完播：低质量作品完播率 \(ComparisonService.pct(lComp, digits: 1))，比高质量低 \(String(format: "%.1f", (hComp - lComp) * 100)) 个百分点；\(hint)，并把开头 3 秒换成更直接的钩子（低质量当前开头：\(ComparisonService.nonEmpty(lowWork.openingStyle) ?? "未标注")）。")
        }

        if let lf = ls.followRate, let hf = hs.followRate, hf > lf * 1.3 {
            actions.append("提升涨粉：低质量作品涨粉率 \(ComparisonService.pct(lf)) 只有高质量的 \(String(format: "%.1f", hf / max(lf, 0.00001))) 分之一；结尾加入明确的追更/关注引导，并把「\(ComparisonService.nonEmpty(highWork.scene) ?? "高表现场景")」的人设标签前置到标题与封面。")
        }

        actions.append("先小范围验证再固化：按上面的模板连续发 2 条同场景、同时段作品，48 小时后对比播放、互动率、涨粉率与高质量作品；2 条只能当假设，样本达到 3 条以上再确认规律。")

        // MARK: 样本与局限

        var caveats: [String] = []
        let rule = "近 \(periodDays > 0 ? "\(periodDays) 天" : "全部时间") \(played.count) 条带播放量的作品中\(excluded > 0 ? "（已排除发布不足 24 小时的 \(excluded) 条，避免数据未稳定）" : "")，按综合表现指数（0.5×播放 + 0.25×互动率 + 0.25×涨粉率，100=这些作品的中位数）自动取最高与最低各 1 条。"
        caveats.append(rule)
        if high.score.index - low.score.index < 10 {
            caveats.append("两条作品综合指数仅相差 \(String(format: "%.0f", high.score.index - low.score.index)) 分，差距较小，可能只是正常波动。")
        }
        caveats.append("这是 2 条作品的个案对比（n=1 vs n=1）：只能说明差距体现在哪些指标与内容特征上，不能证明场景/时段/时长导致了差距；内容维度结论需发 3 条以上同类作品验证。")
        if hs.followRate == nil || ls.followRate == nil || hs.completionRate == nil || ls.completionRate == nil {
            caveats.append("部分作品缺少涨粉率或完播率数据，评分与对比按已录入的指标计算。")
        }
        caveats.append("所有数字来自本机已录入的作品快照，不含平台实时数据与未发布作品的预测。")

        var confidence = AnalysisService.confidenceForSample(pool.count)
        confidence = min(confidence, 0.60)
        if pool.count < 6 { confidence = min(confidence, 0.40) }
        confidence = (confidence * 100).rounded() / 100

        // MARK: 标题句

        var headlineParts: [String] = []
        if let hp = hs.plays, let lp = ls.plays, hp > 0, lp > 0 {
            headlineParts.append("播放 \(formatNumber(hp)) vs \(formatNumber(lp))（\(String(format: "%.1f", Double(hp) / Double(lp))) 倍）")
        }
        if let he = hs.engageRate, let le = ls.engageRate, he > 0, le > 0 {
            headlineParts.append("互动率 \(ComparisonService.pct(he)) vs \(ComparisonService.pct(le))")
        }
        if let hf = hs.followRate, let lf = ls.followRate, hf > 0, lf > 0 {
            headlineParts.append("涨粉率 \(ComparisonService.pct(hf)) vs \(ComparisonService.pct(lf))")
        }
        let scoreText = "综合指数最高 \(Int(high.score.index.rounded())) vs 最低 \(Int(low.score.index.rounded()))"
        let headline = scoreText + (headlineParts.isEmpty ? "" : "：" + headlineParts.joined(separator: "，"))

        return WorkComparison(
            periodDays: periodDays,
            poolSize: pool.count,
            excludedRecentCount: excluded,
            high: highWork,
            low: lowWork,
            highScore: high.score,
            lowScore: low.score,
            metrics: metrics,
            factors: factors,
            reasons: reasons,
            actions: actions,
            caveats: caveats,
            headline: headline,
            rule: rule,
            confidence: confidence,
            sampleSize: pool.count
        )
    }

    // MARK: - AI 深度归因

    func generateAIReport(comparison: WorkComparison, ai: AIService) async throws -> ComparisonReport {
        guard comparison.sampleSize >= ComparisonService.minPoolSize else {
            throw ServiceError.notEnoughSample("有效样本仅 \(comparison.sampleSize) 条，至少需要 \(ComparisonService.minPoolSize) 条带指标的作品才能生成对比分析。")
        }
        let context = aiContext(comparison)
        let result = try await ai.chatJSON(
            ComparisonAIResult.self,
            purpose: .compare,
            system: PromptTemplates.comparisonSystem,
            user: PromptTemplates.comparisonUser(context: context),
            temperature: 0.5
        )
        let hasSummary = !(result.summary ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let hasReasons = !(result.reasons ?? []).isEmpty
        let hasActions = !(result.actions ?? []).isEmpty
        guard hasSummary || hasReasons || hasActions else { throw AIError.emptyResponse }
        let report = ComparisonReport(
            id: ID.new(), createdAt: Date(),
            periodDays: comparison.periodDays, poolSize: comparison.poolSize,
            highWorkId: comparison.high.workId, lowWorkId: comparison.low.workId,
            localJson: JSONCoding.encode(comparison),
            aiJson: JSONCoding.encode(result),
            confidence: comparison.confidence, sampleSize: comparison.sampleSize,
            modelVersion: ai.settings.model, aiUsed: true
        )
        try ComparisonRepo(db: db).save(report)
        return report
    }

    func latestReport() throws -> ComparisonReport? {
        try ComparisonRepo(db: db).latestAIReport()
    }

    /// 提供给 DeepSeek 的事实上下文（只有文字，不含任何图片）
    func aiContext(_ c: WorkComparison) -> String {
        var lines: [String] = []
        lines.append("观察窗口：\(c.periodDays > 0 ? "近 \(c.periodDays) 天" : "全部时间")；参与自动挑选的作品 \(c.poolSize) 条（排除发布不足 24 小时的 \(c.excludedRecentCount) 条）；置信度 \(String(format: "%.2f", c.confidence))")
        lines.append("自动挑选规则：\(c.rule)")
        lines.append("\n【高质量作品】《\(c.high.title)》")
        lines.append("综合指数 \(String(format: "%.0f", c.highScore.index))（100=近期中位数）")
        lines.append("发布时间：\(ComparisonService.timeDisplayText(c.high.publishTime))；时长：\(c.high.durationSec.map { "\($0)秒" } ?? "未录入")；场景：\(c.high.scene ?? "未标注")；情绪：\(c.high.emotion ?? "未标注")；开头：\(c.high.openingStyle ?? "未标注")；话题：\(c.high.topics.joined(separator: " "))（\(c.high.topics.count) 个）")
        lines.append(ComparisonService.workedLine(c.high))
        lines.append("\n【低质量作品】《\(c.low.title)》")
        lines.append("综合指数 \(String(format: "%.0f", c.lowScore.index))（100=近期中位数）")
        lines.append("发布时间：\(ComparisonService.timeDisplayText(c.low.publishTime))；时长：\(c.low.durationSec.map { "\($0)秒" } ?? "未录入")；场景：\(c.low.scene ?? "未标注")；情绪：\(c.low.emotion ?? "未标注")；开头：\(c.low.openingStyle ?? "未标注")；话题：\(c.low.topics.joined(separator: " "))（\(c.low.topics.count) 个）")
        lines.append(ComparisonService.workedLine(c.low))

        lines.append("\n【指标对比】")
        for m in c.metrics {
            lines.append("- \(m.label)：高质量 \(m.highText) vs 低质量 \(m.lowText)（\(m.verdict)）")
        }

        lines.append("\n【内容特征差异】")
        for f in c.factors where f.different {
            var line = "- \(f.dimension)：高质量「\(f.highValue)」vs 低质量「\(f.lowValue)」"
            if let ev = f.evidence { line += "；账号历史统计：\(ev.replacingOccurrences(of: "\n", with: "；"))" }
            lines.append(line)
        }

        lines.append("\n【本地规则归因（供参考，可按数据重新排序或补充）】")
        for r in c.reasons {
            lines.append("- [\(r.category)] \(r.text)（\(r.supported ? "有数据支持" : "待验证假设")，权重 \(String(format: "%.2f", r.weight))）")
        }

        lines.append("\n【样本与局限】")
        for caveat in c.caveats { lines.append("- \(caveat)") }
        return lines.joined(separator: "\n")
    }

    // MARK: - 格式化与辅助

    static func compared(_ w: Work, _ s: MetricSnapshot) -> ComparedWork {
        ComparedWork(
            workId: w.id, title: w.title, publishTime: w.publishTime, durationSec: w.durationSec,
            scene: w.scene, emotion: w.emotion, openingStyle: w.openingStyle, topics: w.topics,
            plays: s.plays, likes: s.likes, comments: s.comments, shares: s.shares, collects: s.collects,
            followersGained: s.followersGained, completionRate: s.completionRate,
            engageRate: s.engageRate, followRate: s.followRate
        )
    }

    static func nonEmpty(_ s: String?) -> String? {
        guard let s = s?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return nil }
        return s
    }

    static func pct(_ v: Double?, digits: Int = 2) -> String {
        guard let v = v else { return "未录入" }
        return String(format: "%.\(digits)f%%", v * 100)
    }

    static func ratioVerdict(high: Double?, low: Double?) -> String {
        guard let h = high, let l = low else { return "数据不全" }
        if l > 0 {
            let r = h / l
            if abs(r - 1) < 0.05 { return "基本持平" }
            return r >= 1 ? String(format: "%.1f 倍", r) : String(format: "%.2f 倍", r)
        }
        if h > 0 { return "低质量为 0" }
        return "持平"
    }

    static func shortTitle(_ s: String) -> String {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.count <= 14 { return t }
        return String(t.prefix(13)) + "…"
    }

    static func timeBucketValue(_ w: Work) -> String? {
        guard let t = w.publishTime else { return nil }
        return TimeBucket.from(hour: Calendar.current.component(.hour, from: t)).rawValue
    }

    static func dayType(_ date: Date?) -> String? {
        guard let t = date else { return nil }
        let wd = Calendar.current.component(.weekday, from: t)
        return (wd == 1 || wd == 7) ? "周末" : "工作日"
    }

    static func durationBucket(_ d: Int?) -> String? {
        guard let d = d else { return nil }
        if d <= 15 { return "15秒以内" }
        if d <= 30 { return "16-30秒" }
        if d <= 45 { return "31-45秒" }
        if d <= 60 { return "46-60秒" }
        return "60秒以上"
    }

    static func titleBucket(_ title: String) -> String {
        let n = title.trimmingCharacters(in: .whitespacesAndNewlines).count
        if n <= 8 { return "8字以内" }
        if n <= 16 { return "9-16字" }
        if n <= 24 { return "17-24字" }
        return "25字以上"
    }

    static func topicBucket(_ n: Int) -> String {
        if n == 0 { return "未带话题" }
        if n <= 2 { return "1-2个话题" }
        return "3个及以上话题"
    }

    static func timeDisplay(_ w: Work) -> String {
        guard let t = w.publishTime else { return "未标注" }
        let hour = Calendar.current.component(.hour, from: t)
        let minute = Calendar.current.component(.minute, from: t)
        let bucket = TimeBucket.from(hour: hour)
        let wd = GrowthService.weekdayName(Calendar.current.component(.weekday, from: t))
        return String(format: "%@（%@ %02d:%02d）", bucket.shortLabel, wd, hour, minute)
    }

    static func timeDisplayText(_ date: Date?) -> String {
        guard let t = date else { return "未标注" }
        let hour = Calendar.current.component(.hour, from: t)
        let minute = Calendar.current.component(.minute, from: t)
        let bucket = TimeBucket.from(hour: hour)
        let wd = GrowthService.weekdayName(Calendar.current.component(.weekday, from: t))
        return String(format: "%@ %04d-%02d-%02d %02d:%02d", bucket.shortLabel, Calendar.current.component(.year, from: t), Calendar.current.component(.month, from: t), Calendar.current.component(.day, from: t), hour, minute) + "（\(wd)）"
    }

    /// 描述互动率差距主要来自哪一项（点赞/评论/分享/收藏率）
    static func interactionDetail(high: MetricSnapshot, low: MetricSnapshot) -> String {
        func rate(_ n: Int?, _ plays: Int?) -> Double? {
            guard let n = n, let p = plays, p > 0 else { return nil }
            return Double(n) / Double(p)
        }
        let items: [(String, Double?, Double?)] = [
            ("点赞率", rate(high.likes, high.plays), rate(low.likes, low.plays)),
            ("评论率", rate(high.comments, high.plays), rate(low.comments, low.plays)),
            ("分享率", rate(high.shares, high.plays), rate(low.shares, low.plays)),
            ("收藏率", rate(high.collects, high.plays), rate(low.collects, low.plays))
        ]
        var parts: [String] = []
        for (name, h, l) in items {
            guard let h = h, let l = l else { continue }
            parts.append("\(name) \(pct(h)) vs \(pct(l))")
        }
        return parts.isEmpty ? "" : parts.joined(separator: "，")
    }

    static func workedLine(_ w: ComparedWork) -> String {
        var parts: [String] = []
        parts.append("播放 \(w.plays.map { formatNumber($0) } ?? "未录入")")
        if let l = w.likes { parts.append("点赞 \(l)") }
        if let c = w.comments { parts.append("评论 \(c)") }
        if let s = w.shares { parts.append("分享 \(s)") }
        if let c = w.collects { parts.append("收藏 \(c)") }
        if let g = w.followersGained { parts.append("涨粉 \(g)") }
        if let e = w.engageRate { parts.append("互动率 \(ComparisonService.pct(e))") }
        if let f = w.followRate { parts.append("涨粉率 \(ComparisonService.pct(f))") }
        if let c = w.completionRate { parts.append("完播率 \(ComparisonService.pct(c))") }
        return parts.joined(separator: "，")
    }
}
