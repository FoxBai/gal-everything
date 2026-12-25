import XCTest
import AppKit
import PDFKit
import CoreText
@testable import GalEverythingMac

final class PlayerMaterialTests: XCTestCase {
    func testLocalAndRemoteWriters() throws {
        for host in ["127.0.0.1", "localhost", "[::1]"] {
            let base = "http://\(host):1234/v1/"
            let api = try XCTUnwrap(WriterAPI(base: base, model: " private-model ", key: ""))
            XCTAssertEqual(api.url.path, "/v1/chat/completions")
            XCTAssertEqual(api.model, "private-model")
        }
        XCTAssertNil(WriterAPI(base: "http://localhost.example/v1", model: "m", key: ""))
        XCTAssertNil(WriterAPI(base: "http://127.0.0.1:1234/v1", model: " ", key: ""))
        XCTAssertNotNil(WriterAPI(base: "https://example.com/v1", model: "m", key: "example"))
    }

    func testOldSettingsUseHarmonyAndKeepImportedChoiceAcrossSystemMode() throws {
        let data = try JSONEncoder().encode(AppSettings())
        var prefs = try JSONDecoder().decode(AppSettings.self, from: data)
        XCTAssertEqual((prefs.typography ?? FontPreferences()).mode, .harmony)
        let item = ImportedTypeface(file: UUID().uuidString + ".otf", name: "Test")
        let other = ImportedTypeface(file: UUID().uuidString + ".ttf", name: "Second")
        var selection = FontPreferences()
        selection.library = [item, other]
        selection.shareableFiles.insert(other.file)
        selection.select(other.file)
        XCTAssertTrue(selection.embedImported)
        selection.select(item.file)
        XCTAssertFalse(selection.embedImported)
        selection.select("system")
        prefs.typography = selection
        let saved = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(prefs))
        XCTAssertEqual(saved.typography?.mode, .system)
        XCTAssertEqual(saved.typography?.imported, item)
        XCTAssertEqual(saved.typography?.embedImported, false)
    }

    func testImportedFontIsValidatedAndSurvivesMovingTheOriginal() throws {
        guard let bundled = PlayerFontStore.bundledURL else {
            if ProcessInfo.processInfo.environment["CI"] == "true" { return XCTFail("missing bundled HarmonyOS font") }
            throw XCTSkip("Run make prepare-font before testing the bundled font")
        }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = PlayerFontStore(directory: dir.appendingPathComponent("Fonts"))
        let original = dir.appendingPathComponent("original.ttf")
        try FileManager.default.copyItem(at: bundled, to: original)
        let (item, _) = try store.importFile(original)
        try FileManager.default.removeItem(at: original)
        let face = try PlayerFontStore.read(XCTUnwrap(store.url(for: item)))
        XCTAssertTrue((face.postScriptName as String?)?.contains("HarmonyOS") == true)
        let ct = CTFontCreateWithGraphicsFont(face, 18, nil, nil)
        var character: UniChar = 0x9ed1
        var glyph: CGGlyph = 0
        XCTAssertTrue(CTFontGetGlyphsForCharacters(ct, &character, &glyph, 1))
        try Data("invalid".utf8).write(to: original)
        XCTAssertThrowsError(try store.importFile(original))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: store.directory.path), [item.file])
        XCTAssertNil(store.url(for: ImportedTypeface(file: "../outside.ttf", name: "x")))
    }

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
        let objects = ["曲线", "表格", "公式"].enumerated().map { i,title in
            ProjectAnnotations.Excerpt(id: UUID().uuidString, title: title, page: 2,
                                       rect: CGRect(x: CGFloat(i * 30), y: 30, width: 20, height: 12))
        }
        annotations.excerpts = objects
        for (i,item) in objects.enumerated() { annotations.assign(item, to: "cue-\(i)") }
        let saved = try JSONDecoder().decode(ProjectAnnotations.self, from: JSONEncoder().encode(annotations))
        XCTAssertEqual(saved.excerpts?.count, 3)
        XCTAssertEqual(saved.region(key: "cue-0", page: 2)?.minX, 0)
        XCTAssertEqual(saved.region(key: "cue-1", page: 2)?.minX, 30)
        XCTAssertEqual(saved.region(key: "cue-2", page: 2)?.minX, 60)
        XCTAssertNil(saved.region(key: "cue-2", page: 3))
    }

    func testMetadataIsNotUsedAsTheOfflineTitleOrStoredCredential() throws {
        let pages = [PageInputModel(page_number: 1, text: "作者：张三\n光合作用是指植物将光能转换为化学能。", lines: [])]
        XCTAssertTrue(ProjectTitle.suggest(pages: pages, filename: "test", style: .daily).contains("光合作用"))
        var settings = AppSettings()
        settings.llmApiKey = "test-credential"
        let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(settings)) as? [String: Any]
        XCTAssertNil(object?["llmApiKey"])
    }

    func testFigureTableAndFormulaSelectDifferentPartsOfOnePDFPage() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".pdf")
        defer {try? FileManager.default.removeItem(at: url)}
        var box = CGRect(x: 0, y: 0, width: 400, height: 650)
        let context = try XCTUnwrap(CGContext(url as CFURL, mediaBox: &box, nil))
        context.beginPDFPage(nil)
        context.move(to: CGPoint(x: 30, y: 480))
        context.addLine(to: CGPoint(x: 210, y: 580))
        context.strokePath()
        for (y,text) in [(450,"Figure 1. Measured curve"),(300,"Table 1. Measurements"),(80,"y = 2x")] {
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: text,
                attributes: [.font: NSFont.systemFont(ofSize: 15)]) as CFAttributedString)
            context.textPosition = CGPoint(x: 25, y: CGFloat(y))
            CTLineDraw(line,context)
        }
        context.stroke(CGRect(x: 25,y: 185,width: 165,height: 60))
        context.endPDFPage()
        context.closePDF()
        let doc = try XCTUnwrap(PDFDocument(url: url))
        let page = try XCTUnwrap(doc.page(at: 0))
        let figure = try XCTUnwrap(PDFExcerptLocator.bounds(for: "Figure 1. Measured curve", on: page))
        let table = try XCTUnwrap(PDFExcerptLocator.bounds(for: "Table 1. Measurements", on: page))
        let formula = try XCTUnwrap(PDFExcerptLocator.bounds(for: "y = 2x", on: page))
        XCTAssertTrue(figure.contains(CGPoint(x: 110,y: 540)))
        XCTAssertFalse(figure.contains(CGPoint(x: 110,y: 215)))
        XCTAssertTrue(table.contains(CGPoint(x: 110,y: 215)))
        XCTAssertFalse(table.contains(CGPoint(x: 35,y: 80)))
        XCTAssertFalse(formula.contains(CGPoint(x: 110,y: 215)))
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

    func testTextExtractorDecodesUTF8BOMUTF16AndGB18030() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let sample = "# 第一章 极限\n极限是指函数值无限接近常数的过程。"
        let utf8BOM = Data([0xEF, 0xBB, 0xBF]) + Data(sample.utf8)
        XCTAssertEqual(try NativeDocumentExtractor.decodeText(data: utf8BOM), sample)

        let utf16Data = try XCTUnwrap(sample.data(using: .utf16))
        XCTAssertEqual(try NativeDocumentExtractor.decodeText(data: utf16Data), sample)

        let gb18030 = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(
            CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)
        ))
        let gbData = try XCTUnwrap(sample.data(using: gb18030))
        let gbURL = dir.appendingPathComponent("notes_gb18030.txt")
        try gbData.write(to: gbURL)
        let extracted = try NativeDocumentExtractor.extract(from: gbURL, previewURL: dir.appendingPathComponent("unused.pdf"))
        XCTAssertEqual(extracted.pages.count, 1)
        XCTAssertTrue(extracted.pages[0].text.contains("极限是指函数值无限接近常数的过程"))
    }

    func testProjectStorageRejectsInvalidProjectIDs() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = ProjectStorage(directory: dir)
        for bad in ["", ".", "..", "../escape", "a/b", "a\\b"] {
            XCTAssertFalse(store.isValidProjectID(bad))
            XCTAssertThrowsError(try store.ensureProjectDirectory(for: bad))
        }
    }

    func testScannedImageOnlyPDFUsesVisionOCRAndGeneratesQuiz() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let width = 900, height = 600
        let colorSpace = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        let bmp = try XCTUnwrap(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        bmp.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        bmp.fill(CGRect(x: 0, y: 0, width: width, height: height))

        let lines: [(CGFloat, CGFloat, String)] = [
            (480, 44, "第一章 极限与连续"),
            (370, 26, "极限是指函数值无限接近确定常数的过程。"),
            (300, 26, "连续性是指函数在该点的极限值等于函数值。"),
            (230, 26, "注意：函数有极限不一定连续。"),
        ]
        for (y, size, text) in lines {
            let attr = NSAttributedString(string: text, attributes: [
                .font: NSFont.systemFont(ofSize: size, weight: size > 30 ? .bold : .regular),
                .foregroundColor: NSColor.black,
            ])
            bmp.textPosition = CGPoint(x: 60, y: y)
            CTLineDraw(CTLineCreateWithAttributedString(attr as CFAttributedString), bmp)
        }
        let raster = try XCTUnwrap(bmp.makeImage())

        let scannedURL = dir.appendingPathComponent("scanned.pdf")
        let archiveURL = dir.appendingPathComponent("source.pdf")
        var box = CGRect(x: 0, y: 0, width: width, height: height)
        let pdfCtx = try XCTUnwrap(CGContext(scannedURL as CFURL, mediaBox: &box, nil))
        pdfCtx.beginPDFPage(nil)
        pdfCtx.draw(raster, in: box)
        pdfCtx.endPDFPage()
        // Page 2 intentionally blank to verify blank pages remain empty.
        pdfCtx.beginPDFPage(nil)
        pdfCtx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        pdfCtx.fill(box)
        pdfCtx.endPDFPage()
        pdfCtx.closePDF()

        let rawDoc = try XCTUnwrap(PDFDocument(url: scannedURL))
        XCTAssertTrue((rawDoc.page(at: 0)?.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

        var progressMessages: [String] = []
        let extracted = try NativeDocumentExtractor.extract(from: scannedURL, previewURL: archiveURL) { msg in
            progressMessages.append(msg)
        }
        XCTAssertEqual(extracted.pages.count, 2)
        XCTAssertTrue(progressMessages.contains { $0.contains("1 / 2") })
        XCTAssertTrue(extracted.pages[0].text.contains("极限"))
        XCTAssertTrue(extracted.pages[0].lines.contains { ($0.font_scale ?? 0) > 1.2 })
        XCTAssertTrue(extracted.pages[1].text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

        let req = GenerateRequestModel(
            title: "扫描讲义测试",
            source_name: "scanned.pdf",
            player_name: "悠真",
            heroine: "chinatsu",
            style: .daily,
            max_chapters: 4,
            pages: extracted.pages
        )
        let gameJSON = try XCTUnwrap(GalCoreBridge.generateGameJSON(request: req))
        XCTAssertTrue(gameJSON.contains("\"op\":\"quiz\""))
    }
}
