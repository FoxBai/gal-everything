import XCTest
import AppKit
import PDFKit
import CoreText
@testable import GalEverythingMac

final class PlayerMaterialTests: XCTestCase {
    func testTitlesUseSourceAndStyleEvenWithOpaqueFilename() {
        let pages = [PageInputModel(page_number: 1, text: "# 第一章 极限与连续\n极限是指某一过程的趋势。", lines: [])]
        let styles = StoryStyle.allCases.map { ProjectTitle.suggest(pages: pages, filename: "scan_009", style: $0) }
        XCTAssertTrue(styles.allSatisfy { $0.contains("极限与连续") && !$0.contains("scan_009") })
        XCTAssertEqual(Set(styles).count, 4)
    }

    func testPDFArchiveSurvivesMovingOriginalAndKeepsPageNumbers() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let original = directory.appendingPathComponent("input.pdf")
        let archive = directory.appendingPathComponent("source.pdf")
        var box = CGRect(x: 0, y: 0, width: 440, height: 300)
        let context = try XCTUnwrap(CGContext(original as CFURL, mediaBox: &box, nil))
        for marker in ["PAGE ONE", "FIGURE TWO"] {
            context.beginPDFPage(nil)
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: marker,
                attributes: [.font: NSFont.systemFont(ofSize: 20)]) as CFAttributedString)
            context.textPosition = CGPoint(x: 30, y: 160)
            CTLineDraw(line, context)
            context.setFillColor(CGColor(gray: 0.28, alpha: 1))
            context.fill(CGRect(x: 20, y: 30, width: 160, height: 80))
            context.endPDFPage()
        }
        context.closePDF()
        let extracted = try NativeDocumentExtractor.extract(from: original, previewURL: archive)
        XCTAssertEqual(extracted.pages.map(\.page_number), [1, 2])
        XCTAssertTrue(extracted.pages[1].text.contains("FIGURE TWO"))
        XCTAssertEqual(try Data(contentsOf: original), try Data(contentsOf: archive))
        try FileManager.default.removeItem(at: original)
        let pdf = try XCTUnwrap(PDFDocument(url: archive))
        XCTAssertEqual(pdf.pageCount, 2)
        XCTAssertNotNil(pdf.page(at: 1))
    }
}
