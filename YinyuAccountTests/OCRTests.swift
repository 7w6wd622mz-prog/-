import XCTest
import UIKit
@testable import YinyuAccount

final class OCRTests: XCTestCase {

    func testParseNumber() throws {
        XCTAssertEqual(OCRService.parseNumber("1.2万"), 12000)
        XCTAssertEqual(try XCTUnwrap(OCRService.parseNumber("12.5%")), 0.125, accuracy: 0.0001)
        XCTAssertEqual(OCRService.parseNumber("3,456"), 3456)
        XCTAssertEqual(OCRService.parseNumber("1.5w"), 15000)
        XCTAssertEqual(OCRService.parseNumber("播放 8.8万 次"), 88000)
        XCTAssertNil(OCRService.parseNumber("暂无"))
        XCTAssertNil(OCRService.parseNumber(""))
    }

    func testParseDate() {
        let d = OCRService.parseDate("2026-12-30 21:15")
        XCTAssertNotNil(d)
        XCTAssertNil(OCRService.parseDate("不是日期"))
    }

    /// 真实 Vision OCR：把已知文字渲染成图片，再走 App 内 OCRService.recognizeText 识别。
    func testVisionRecognizesRenderedWorkDetail() async throws {
        let lines = ["作品播放 12.3万", "点赞 4567", "评论 321"]
        let size = CGSize(width: 900, height: 420)
        let renderer = UIGraphicsImageRenderer(size: size)
        let image = renderer.image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 62, weight: .bold),
                .foregroundColor: UIColor.black
            ]
            for (i, line) in lines.enumerated() {
                (line as NSString).draw(at: CGPoint(x: 50, y: 40 + CGFloat(i) * 120), withAttributes: attrs)
            }
        }
        let data = try XCTUnwrap(image.pngData())
        let result = try await OCRService.recognizeText(from: data)
        print("OCR_TEXT>>> \(result.text.replacingOccurrences(of: "\n", with: " | "))")
        XCTAssertFalse(result.text.isEmpty, "Vision 应识别出文字")
        let compact = result.text.replacingOccurrences(of: " ", with: "")
        XCTAssertTrue(compact.contains("12.3") || compact.contains("123"),
                      "应识别到播放数字，实际：\(result.text)")
        XCTAssertTrue(compact.contains("4567") || compact.contains("456"),
                      "应识别到点赞数字，实际：\(result.text)")
        // 用 App 自己的解析器把识别结果变成数值
        let parsedPlays = OCRService.parseNumber(result.lines.first { $0.contains("播放") || $0.contains("12") })
        XCTAssertNotNil(parsedPlays, "OCR 结果应能被 parseNumber 解析")
    }
}
