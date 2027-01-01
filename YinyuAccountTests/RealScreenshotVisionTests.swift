import XCTest
@testable import YinyuAccount

/// 真实截图（用户上传的 5 张抖音数据中心截图）的端到端识别测试：
/// 真正跑 Vision OCR（含 boundingBox）→ ScreenshotParser 本地解析，验证字段与截图内容一致。
/// 不依赖网络与 DeepSeek，模拟器即可运行。
final class RealScreenshotVisionTests: XCTestCase {

    private func fixtureURL(_ name: String) -> URL? {
        let here = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        var candidates: [URL] = [here.appendingPathComponent("Fixtures").appendingPathComponent(name)]
        if let res = Bundle(for: type(of: self)).resourceURL {
            candidates.append(res.appendingPathComponent("Fixtures").appendingPathComponent(name))
            candidates.append(res.appendingPathComponent(name))
        }
        for url in candidates where FileManager.default.fileExists(atPath: url.path) {
            return url
        }
        return nil
    }

    /// 识别并解析一张真实截图，同时把 OCR 块与解析结果写入日志便于核对
    private func recognizeAndParse(_ name: String) async throws -> ScreenshotParseResult {
        let url = try XCTUnwrap(fixtureURL(name), "缺少真实截图 fixture：\(name)")
        let data = try Data(contentsOf: url)
        let ocr = try await OCRService.recognizeText(from: data)
        let result = ScreenshotParser.parse(blocks: ocr.blocks, lines: ocr.lines)
        var dump = "\n===== REAL \(name) type=\(result.screenType) blocks=\(ocr.blocks.count) ====="
        for line in ocr.lines where !line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            dump += "\n  OCR: \(line)"
        }
        for f in result.fields {
            dump += "\n  FIELD \(f.key) = \(f.value ?? "nil")"
        }
        print(dump)
        return result
    }

    private func text(_ r: ScreenshotParseResult, _ key: String) -> String? {
        r.fields.first { $0.key == key }?.value
    }

    private func num(_ r: ScreenshotParseResult, _ key: String) -> Double? {
        text(r, key).flatMap { OCRService.parseNumber($0) }
    }

    private func assertNum(_ r: ScreenshotParseResult, _ key: String, _ expected: Double, accuracy: Double = 0.0001,
                           file: StaticString = #filePath, line: UInt = #line) {
        guard let v = num(r, key) else {
            XCTFail("缺少字段 \(key)", file: file, line: line)
            return
        }
        XCTAssertEqual(v, expected, accuracy: accuracy, "字段 \(key) 实际=\(v) 期望=\(expected)", file: file, line: line)
    }

    // MARK: 1. 单作品数据详情

    func testRealWorkDetailScreenshot() async throws {
        let r = try await recognizeAndParse("real_work_detail.png")
        XCTAssertEqual(r.screenType, "work_detail")
        let title = try XCTUnwrap(text(r, "title"))
        XCTAssertTrue(title.contains("别跑姐姐"), "标题=\(title)")
        XCTAssertTrue(title.contains("声控男友"), "标题=\(title)")
        XCTAssertEqual(text(r, "publish_time"), "2026-12-30 21:19")
        assertNum(r, "plays", 12000)
        assertNum(r, "likes", 304)
        assertNum(r, "comments", 60)
        assertNum(r, "shares", 183)
        assertNum(r, "collects", 52)
        assertNum(r, "danmaku", 0)
        assertNum(r, "completion_rate", 0.0912)
        assertNum(r, "bounce_rate_2s", 0.4131)
        assertNum(r, "traffic_incentive", 265)
        XCTAssertTrue((text(r, "play_change") ?? "").contains("1048.81"), "play_change=\(text(r, "play_change") ?? "nil")")
    }

    // MARK: 2. 数据中心 · 作品分析（前三个作品）

    func testRealWorkListScreenshot() async throws {
        let r = try await recognizeAndParse("real_work_list.png")
        XCTAssertEqual(r.screenType, "work_list")
        XCTAssertTrue((text(r, "work_title_1") ?? "").contains("新年第一吻"), "t1=\(text(r, "work_title_1") ?? "nil")")
        XCTAssertTrue((text(r, "work_title_1") ?? "").contains("声控男友"), "t1=\(text(r, "work_title_1") ?? "nil")")
        XCTAssertEqual(text(r, "work_publish_time_1"), "2027-01-01 00:34")
        assertNum(r, "work_plays_1", 483)
        assertNum(r, "work_likes_1", 15)
        assertNum(r, "work_comments_1", 2)
        assertNum(r, "work_shares_1", 2)
        assertNum(r, "work_traffic_1", 28)
        assertNum(r, "work_duration_1", 23)

        XCTAssertTrue((text(r, "work_title_2") ?? "").contains("别跑姐姐"), "t2=\(text(r, "work_title_2") ?? "nil")")
        XCTAssertEqual(text(r, "work_publish_time_2"), "2026-12-30 21:19")
        assertNum(r, "work_plays_2", 13000)
        assertNum(r, "work_likes_2", 304)
        assertNum(r, "work_comments_2", 60)
        assertNum(r, "work_shares_2", 183)
        assertNum(r, "work_duration_2", 31)

        XCTAssertTrue((text(r, "work_title_3") ?? "").contains("我也去"), "t3=\(text(r, "work_title_3") ?? "nil")")
        XCTAssertEqual(text(r, "work_publish_time_3"), "2026-12-28 21:47")
        assertNum(r, "work_plays_3", 1373)
        assertNum(r, "work_likes_3", 37)
        assertNum(r, "work_comments_3", 4)
        assertNum(r, "work_shares_3", 3)
        assertNum(r, "work_duration_3", 33)

        XCTAssertNil(text(r, "work_title_4"), "画面只有 3 个作品，不应凭空多出第 4 条")
    }

    // MARK: 3. 数据中心 · 粉丝分析

    func testRealFanDataScreenshot() async throws {
        let r = try await recognizeAndParse("real_fan_data.png")
        XCTAssertEqual(r.screenType, "fan_data")
        assertNum(r, "fan_index", 11751)
        assertNum(r, "fan_index_change_7d", 0.0003, accuracy: 0.00005)
        assertNum(r, "fan_active_30d", 267)
        assertNum(r, "fan_active_change_7d", -0.0074)
        assertNum(r, "fan_net_gain_30d", 6)
        assertNum(r, "fan_net_gain_7d", 4)
        assertNum(r, "fan_unfollow_30d", 191)
        assertNum(r, "fan_unfollow_7d", 49)
        assertNum(r, "fan_revisit_30d", 169)
        assertNum(r, "fan_revisit_7d", 51)
        XCTAssertEqual(text(r, "fan_source_top"), "视频推荐")
        assertNum(r, "fan_source_top_share", 0.767)
        XCTAssertEqual(text(r, "fan_source_top_change"), "+228.6%")
        let summary = text(r, "fan_source_summary") ?? ""
        XCTAssertTrue(summary.contains("视频推荐") && summary.contains("视频详情页"), "summary=\(summary)")
    }

    // MARK: 4. 数据中心 · 粉丝画像

    func testRealFanPortraitScreenshot() async throws {
        let r = try await recognizeAndParse("real_fan_portrait.png")
        XCTAssertEqual(r.screenType, "fan_portrait")
        XCTAssertTrue((text(r, "fan_portrait_conclusion") ?? "").contains("粉丝群体"), "conclusion=\(text(r, "fan_portrait_conclusion") ?? "nil")")
        assertNum(r, "fan_gender_male", 0.27)
        assertNum(r, "fan_gender_female", 0.73)
        XCTAssertEqual(text(r, "fan_age_top"), "<23")
        XCTAssertEqual(text(r, "fan_age_list"), "<23/24-30/31-40/41-50/>50")
        XCTAssertEqual(text(r, "fan_city_top"), "广东")
        XCTAssertEqual(text(r, "fan_city_list"), "广东/山东/江苏/河北/河南/浙江/四川")
        XCTAssertNil(text(r, "fan_age_1"), "柱状图纵轴刻度不是数据，不应生成 fan_age_1")
    }

    // MARK: 5. 数据中心 · 粉丝兴趣

    func testRealFanInterestScreenshot() async throws {
        let r = try await recognizeAndParse("real_fan_interest.png")
        XCTAssertEqual(r.screenType, "fan_interest")
        XCTAssertTrue((text(r, "fan_interest_conclusion") ?? "").contains("随拍最多"), "conclusion=\(text(r, "fan_interest_conclusion") ?? "nil")")
        XCTAssertEqual(text(r, "fan_interest_top"), "随拍")
        XCTAssertEqual(text(r, "fan_interest_list"), "随拍/二次元/游戏/剧情/明星/时尚/动物")
        XCTAssertEqual(text(r, "fan_search_1"), "民国风 568")
        XCTAssertEqual(text(r, "fan_search_2"), "少帅 478")
        XCTAssertEqual(text(r, "fan_search_3"), "民国爱情 329")
    }
}
