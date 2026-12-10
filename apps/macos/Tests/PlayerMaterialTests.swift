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

    func testLibraryRecoversReadableRowsAndPreservesOriginalBytes() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = ProjectStorage(directory: dir)
        XCTAssertTrue(try store.loadLibrary().entries.isEmpty)
        let entry = LibraryEntry(id: "first", title: "几何", sourceName: "geometry.pdf", heroine: "mio",
                                 style: .daily, createdAt: Date(), gameJSON: "{}", unlockedEndings: [])
        let item = try JSONSerialization.jsonObject(with: JSONEncoder().encode(entry))
        let bytes = try JSONSerialization.data(withJSONObject: [item, ["bad": true]])
        try bytes.write(to: store.libraryURL)
        let recovered = try store.loadLibrary()
        XCTAssertEqual(recovered.entries.map(\.id), ["first"])
        XCTAssertNotNil(recovered.recovery)
        let files = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
        let backup = try XCTUnwrap(files.first { $0.lastPathComponent.hasPrefix("library-recovery") })
        XCTAssertEqual(try Data(contentsOf: backup), bytes)
        XCTAssertEqual(try Data(contentsOf: store.libraryURL), bytes)
        XCTAssertThrowsError(try store.save([entry], to: dir.appendingPathComponent("missing/slots.json")))
    }

    func testCueRegionsKeepThreeObjectsOnOnePage() throws {
        var annotations = ProjectAnnotations()
        for (i,id) in ["figure","table","formula"].enumerated() {
            annotations.frames[id] = .init(page: 2, rect: CGRect(x: i * 30, y: 30, width: 20, height: 12))
        }
        let saved = try JSONDecoder().decode(ProjectAnnotations.self, from: JSONEncoder().encode(annotations))
        XCTAssertEqual(saved.frames.count, 3)
        XCTAssertEqual(saved.frames["table"]?.rect.minX, 30)
        XCTAssertEqual(saved.frames["formula"]?.rect.minX, 60)
    }

    func testMetadataIsNotUsedAsTheOfflineTitleOrStoredCredential() throws {
        let pages = [PageInputModel(page_number: 1, text: "作者：张三\n光合作用是指植物将光能转换为化学能。", lines: [])]
        XCTAssertTrue(ProjectTitle.suggest(pages: pages, filename: "test", style: .daily).contains("光合作用"))
        var settings = AppSettings()
        settings.llmApiKey = "test-credential"
        let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(settings)) as? [String: Any]
        XCTAssertNil(object?["llmApiKey"])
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
