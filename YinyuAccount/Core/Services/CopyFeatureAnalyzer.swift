import Foundation

/// 文案综合评估（纯本地规则，不依赖 AI，可离线运行）。
///
/// 设计目的：作品预测不再只看标题与场景标签，而是把「标题 + 完整文案 + 话题 + 时长」
/// 作为一个整体来判断。输出一个 0~100 的结构分与一个保守的区间系数（0.90~1.12），
/// 作为弱先验与历史同类样本的中位数/四分位区间相乘，并在预测依据中完整展示命中项与建议。
enum CopyFeatureAnalyzer {

    // MARK: 词表

    static let questionWords = ["？", "?", "吗", "呢", "怎么", "为什么", "是不是", "要不要", "有没有", "谁", "哪", "多少", "好不好", "行不行", "能不能"]
    static let addressWords = ["你", "姐姐", "宝宝", "宝贝", "弟弟", "妹妹", "哥哥", "亲爱的", "小朋友", "乖乖", "老公", "老婆", "宝"]
    static let curiosityWords = ["千万别", "别再", "其实", "没想到", "竟然", "居然", "秘密", "最后", "听说", "你知道", "嘘", "第一", "第1", "只有", "只许", "只对", "别走", "不准", "偷偷"]
    static let emotionWords = ["温柔", "撒娇", "委屈", "心动", "治愈", "想你", "想我", "喜欢", "黏", "粘", "抱", "晚安", "早安", "低音", "哄", "宠", "乖", "疼", "甜", "暧昧", "撩", "别怕", "不哭", "好梦", "心动"]
    static let sceneWords = ["耳机", "夜灯", "雨声", "雨", "被窝", "车窗", "厨房", "房间", "窗外", "风", "手机", "语音", "电话", "深夜", "睡前", "下班", "地铁", "咖啡", "客厅", "天台", "枕头", "星星", "月亮", "耳朵", "旁边", "身边"]
    static let interactiveWords = ["评论区", "评论", "告诉我", "你会", "选哪个", "打出来", "扣1", "扣 1", "喜欢哪", "想听", "留言", "私信", "说给我听", "你会选", "哪一句"]
    static let followWords = ["关注", "收藏", "追更", "下集", "下期", "不迷路", "点个赞", "点赞", "订阅"]
    static let endingWords = ["晚安", "明天", "下次", "等你", "叫我", "别走", "回来", "陪你", "好梦", "记得", "下集", "继续"]

    // MARK: 评估

    /// 没有填写正文时返回 nil（预测退化为旧的标题/标签模式，保持完全兼容）
    static func analyze(title: String, copyText: String?, topics: [String],
                        scene: String, emotion: String, durationSec: Int) -> CopyFeatureReport? {
        let copy = (copyText ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !copy.isEmpty else { return nil }

        let spoken = copy.filter { $0.isLetter || $0.isNumber }
        let n = spoken.count
        let combined = title + "\n" + copy
        let combinedLower = combined.lowercased()
        let opening = String(copy.prefix(28))
        let openingLower = opening.lowercased()

        let sentences = splitSentences(copy)
        let sentenceCount = max(1, sentences.count)
        let avgSentenceLength = (Double(n) / Double(sentenceCount) * 10).rounded() / 10
        let lastSentence = (sentences.last ?? copy).lowercased()
        let cps: Double? = durationSec > 0 ? (Double(n) / Double(durationSec) * 100).rounded() / 100 : nil

        var items: [CopyFeatureItem] = []

        // 1. 长度（口播稿 30~300 字）
        let lengthOK = n >= 30 && n <= 300
        let lengthDetail: String
        if n < 30 { lengthDetail = "正文仅 \(n) 字，信息量偏少" }
        else if n > 300 { lengthDetail = "正文 \(n) 字，偏长，建议精简到 300 字内" }
        else { lengthDetail = "正文 \(n) 字，长度适中" }
        items.append(CopyFeatureItem(key: "length", label: "文案长度", hit: lengthOK, weight: 17, detail: lengthDetail))

        // 2. 开头钩子（问句 / 称呼 / 悬念）
        let qHits = hits(in: openingLower, words: questionWords)
        items.append(CopyFeatureItem(key: "opening_question", label: "开头疑问", hit: !qHits.isEmpty, weight: 6,
                                     detail: qHits.isEmpty ? "开头没有提问" : "开头命中：\(qHits.prefix(3).joined(separator: "、"))"))
        let aHits = hits(in: openingLower, words: addressWords)
        items.append(CopyFeatureItem(key: "opening_address", label: "开头称呼", hit: !aHits.isEmpty, weight: 6,
                                     detail: aHits.isEmpty ? "开头没有直接称呼听众" : "开头直接对「\(aHits.prefix(2).joined(separator: "、"))」说话"))
        let cHits = hits(in: openingLower, words: curiosityWords)
        items.append(CopyFeatureItem(key: "opening_curiosity", label: "开头悬念", hit: !cHits.isEmpty, weight: 6,
                                     detail: cHits.isEmpty ? "开头缺少悬念或反差" : "开头悬念词：\(cHits.prefix(3).joined(separator: "、"))"))

        // 3. 情绪词
        let eHits = hits(in: combinedLower, words: emotionWords)
        items.append(CopyFeatureItem(key: "emotion_words", label: "情绪表达", hit: !eHits.isEmpty, weight: 8,
                                     detail: eHits.isEmpty ? "正文缺少明确情绪词" : "情绪词：\(eHits.prefix(4).joined(separator: "、"))"))

        // 4. 场景与画面感
        let sHits = hits(in: combinedLower, words: sceneWords)
        items.append(CopyFeatureItem(key: "scene_words", label: "场景画面", hit: !sHits.isEmpty, weight: 7,
                                     detail: sHits.isEmpty ? "缺少具体场景或动作" : "场景词：\(sHits.prefix(4).joined(separator: "、"))"))

        // 5. 互动引导
        let iHits = hits(in: combinedLower, words: interactiveWords)
        items.append(CopyFeatureItem(key: "interactive", label: "互动引导", hit: !iHits.isEmpty, weight: 12,
                                     detail: iHits.isEmpty ? "没有引导评论或互动" : "互动词：\(iHits.prefix(3).joined(separator: "、"))"))

        // 6. 关注 / 追更引导
        let fHits = hits(in: combinedLower, words: followWords)
        items.append(CopyFeatureItem(key: "follow_cta", label: "关注引导", hit: !fHits.isEmpty, weight: 10,
                                     detail: fHits.isEmpty ? "没有给出关注或追更理由" : "引导词：\(fHits.prefix(3).joined(separator: "、"))"))

        // 7. 结尾留存
        let endHits = hits(in: lastSentence, words: endingWords)
        items.append(CopyFeatureItem(key: "ending_hook", label: "结尾留存", hit: !endHits.isEmpty, weight: 8,
                                     detail: endHits.isEmpty ? "最后一句没有留下约定或钩子" : "结尾词：\(endHits.prefix(3).joined(separator: "、"))"))

        // 8. 口播节奏（每秒有效字数）
        let rhythmOK = cps.map { $0 >= 2.2 && $0 <= 6.0 } ?? false
        let rhythmDetail: String
        if let cps = cps {
            if rhythmOK { rhythmDetail = String(format: "每秒 %.1f 字，与 %d 秒时长匹配", cps, durationSec) }
            else if cps < 2.2 { rhythmDetail = String(format: "每秒 %.1f 字，相对 %d 秒时长偏慢，可加内容或缩短时长", cps, durationSec) }
            else { rhythmDetail = String(format: "每秒 %.1f 字，相对 %d 秒时长偏快，建议精简或延长时长", cps, durationSec) }
        } else {
            rhythmDetail = "未设置时长，无法评估口播节奏"
        }
        items.append(CopyFeatureItem(key: "rhythm", label: "口播节奏", hit: rhythmOK, weight: 8, detail: rhythmDetail))

        // 9. 句子节奏
        let paceOK = sentenceCount >= 2 && avgSentenceLength >= 4 && avgSentenceLength <= 24
        items.append(CopyFeatureItem(key: "sentence_pace", label: "句子节奏", hit: paceOK, weight: 8,
                                     detail: paceOK ? String(format: "共 %d 句，平均每句 %.1f 字，适合口播", sentenceCount, avgSentenceLength)
                                     : String(format: "共 %d 句，平均每句 %.1f 字，短句不足", sentenceCount, avgSentenceLength)))

        // 10. 话题完整度
        let topicCount = topics.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.count
        let topicOK = topicCount >= 2 || copy.contains("#")
        items.append(CopyFeatureItem(key: "topic_fit", label: "话题完整", hit: topicOK, weight: 4,
                                     detail: topicOK ? "已填写 \(max(topicCount, copy.contains("#") ? 1 : 0)) 个话题标签" : "话题标签少于 2 个"))

        let score = items.filter { $0.hit }.reduce(0) { $0 + $1.weight }
        let applied = n >= 20
        let rawFactor = 0.90 + 0.22 * Double(score) / 100.0
        let factor = applied ? (rawFactor * 1000).rounded() / 1000 : 1.0

        let suggestions = items.filter { !$0.hit }.compactMap { suggestion(for: $0.key) }
        let hitCount = items.filter { $0.hit }.count
        let summary: String
        if applied {
            summary = "文案综合分 \(score)/100（命中 \(hitCount)/\(items.count) 项结构特征），区间系数 x\(String(format: "%.3f", factor))"
        } else {
            summary = "正文仅 \(n) 字，样本不足，本次不参与区间调整（x1.000）"
        }

        return CopyFeatureReport(
            charCount: n,
            sentenceCount: sentenceCount,
            avgSentenceLength: avgSentenceLength,
            charsPerSecond: cps,
            score: score,
            factor: factor,
            items: items,
            suggestions: Array(suggestions.prefix(4)),
            summary: summary,
            applied: applied
        )
    }

    /// 给「历史作品」按标题/话题/正文文字与本次文案的相关度打分（Dice 二元组重合），用于挑选更贴近文案的同类样本
    static func similarity(text: String, title: String, topics: [String]) -> Double {
        let a = tokens(text)
        let b = tokens(title + " " + topics.joined(separator: " "))
        guard !a.isEmpty, !b.isEmpty else { return 0 }
        let inter = a.intersection(b).count
        guard inter > 0 else { return 0 }
        return 2.0 * Double(inter) / Double(a.count + b.count)
    }

    static func tokens(_ text: String) -> Set<String> {
        let filtered = text.lowercased().filter { $0.isLetter || $0.isNumber }
        let chars = Array(filtered)
        var set = Set<String>()
        if chars.count == 1 { set.insert(String(chars[0])) }
        if chars.count >= 2 {
            for i in 0..<(chars.count - 1) {
                set.insert(String(chars[i...i + 1]))
            }
        }
        return set
    }

    /// 从文本中提取指定词表中的命中词（按词表顺序去重，最长优先展示）
    static func hits(in text: String, words: [String]) -> [String] {
        var result: [String] = []
        for w in words where text.contains(w) {
            if !result.contains(w) { result.append(w) }
        }
        return result
    }

    private static func splitSentences(_ copy: String) -> [String] {
        let separators = CharacterSet(charactersIn: "。！？!?…\n；;")
        let parts = copy.components(separatedBy: separators)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.filter { $0.isLetter || $0.isNumber }.count > 0 }
        return parts
    }

    private static func suggestion(for key: String) -> String? {
        switch key {
        case "length": return "正文建议 30–300 字，把钩子、过程与结尾说完整"
        case "opening_question": return "开头加一句提问，例如「今天有没有想我？」"
        case "opening_address": return "开头直接称呼听众（你 / 姐姐 / 宝宝…），拉近距离"
        case "opening_curiosity": return "开头留一点悬念，例如「其实我只对一个人这样」"
        case "emotion_words": return "加入明确的情绪词（温柔 / 撒娇 / 想你…），与场景情绪一致"
        case "scene_words": return "补一个具体场景或动作（耳机 / 睡前 / 雨声…），画面感更强"
        case "interactive": return "中段加一句互动引导（评论区告诉我 / 你会选哪个）"
        case "follow_cta": return "结尾给出关注或追更理由（下集更… / 关注不迷路）"
        case "ending_hook": return "最后一句留钩子或约定（明天继续陪你 / 晚安）"
        case "rhythm": return "按当前时长调整字数（每秒约 2.2–6 字）"
        case "sentence_pace": return "多用短句，平均每句不超过 24 字，方便口播换气"
        case "topic_fit": return "补 2 个以上相关话题标签"
        default: return nil
        }
    }
}
