import Foundation
import PDFKit
import AppKit
import Vision

/// 使用 macOS 原生 PDFKit 提取文本 + 字体大小线索，对扫描页自动使用系统 Vision OCR
enum NativeDocumentExtractor {
    struct ExtractedDocument {
        let title: String
        let sourceName: String
        let pages: [PageInputModel]
        let totalCharacters: Int
    }

    static let supportedExtensions = ["pdf", "md", "markdown", "txt"] + OfficePDF.extensions
    private static let ocrCharThreshold = 15

    static func extract(
        from url: URL,
        previewURL: URL,
        onProgress: ((String) -> Void)? = nil
    ) throws -> ExtractedDocument {
        let ext = url.pathExtension.lowercased()
        let sourceName = url.lastPathComponent
        let title = url.deletingPathExtension().lastPathComponent

        if ext == "pdf" || OfficePDF.extensions.contains(ext) {
            if ext == "pdf" {
                try FileManager.default.copyItem(at: url, to: previewURL)
            } else {
                try OfficePDF.convert(url, to: previewURL)
            }
            guard let doc = PDFDocument(url: previewURL), !doc.isLocked, doc.pageCount > 0 else {
                throw NSError(domain: "GalEverything", code: 1, userInfo: [NSLocalizedDescriptionKey: "无法打开 PDF 文件"])
            }
            var pages: [PageInputModel] = []
            var totalChars = 0

            for i in 0..<doc.pageCount {
                try Task.checkCancellation()
                guard let page = doc.page(at: i) else { continue }
                var rawText = page.string ?? ""

                // 用 attributedString 估算每行平均字号，帮助 Rust 分析器更精准识别标题
                var lines: [PageLineInput] = []
                if let attr = page.attributedString, attr.length > 0 {
                    var fontSizes: [CGFloat] = []
                    attr.enumerateAttribute(.font, in: NSRange(location: 0, length: attr.length)) { val, _, _ in
                        if let font = val as? NSFont {
                            fontSizes.append(font.pointSize)
                        }
                    }
                    let sorted = fontSizes.sorted()
                    let medianFont: CGFloat = sorted.isEmpty ? 12.0 : sorted[sorted.count / 2]

                    let nsStr = attr.string as NSString
                    var pos = 0
                    while pos < nsStr.length {
                        let range = nsStr.lineRange(for: NSRange(location: pos, length: 0))
                        let lineText = nsStr.substring(with: range).trimmingCharacters(in: .whitespacesAndNewlines)
                        if !lineText.isEmpty {
                            var maxPt: CGFloat = 0
                            attr.enumerateAttribute(.font, in: range) { val, _, _ in
                                if let f = val as? NSFont, f.pointSize > maxPt {
                                    maxPt = f.pointSize
                                }
                            }
                            let scale = medianFont > 0 ? Float(maxPt / medianFont) : 1.0
                            lines.append(PageLineInput(text: lineText, font_scale: scale))
                        }
                        pos = NSMaxRange(range)
                    }
                }

                // 文字层极少时，使用 macOS 系统 Vision 框架进行离线 OCR（支持中英文）
                let existingVisible = visibleCharacterCount(rawText)
                if existingVisible < ocrCharThreshold {
                    onProgress?("正在识别扫描页 \(i + 1) / \(doc.pageCount)…")
                    if let cgImage = renderPageForOCR(page),
                       let ocr = try? recognizeImage(cgImage),
                       visibleCharacterCount(ocr.text) > existingVisible {
                        rawText = ocr.text
                        lines = ocr.lines
                    }
                }

                totalChars += rawText.count
                pages.append(PageInputModel(page_number: i + 1, text: rawText, lines: lines))
            }

            return ExtractedDocument(title: title, sourceName: sourceName, pages: pages, totalCharacters: totalChars)
        } else {
            let data = try Data(contentsOf: url)
            let text = try decodeText(data: data)
            let pages = text.components(separatedBy: "\u{000C}").enumerated().map {
                PageInputModel(page_number: $0.offset + 1, text: $0.element, lines: [])
            }
            return ExtractedDocument(title: title, sourceName: sourceName, pages: pages, totalCharacters: text.count)
        }
    }

    static func visibleCharacterCount(_ text: String) -> Int {
        text.unicodeScalars.reduce(0) { count, scalar in
            CharacterSet.whitespacesAndNewlines.contains(scalar) ? count : count + 1
        }
    }

    static func renderPageForOCR(_ page: PDFPage, maxDimension: CGFloat = 2200) -> CGImage? {
        let bounds = page.bounds(for: .mediaBox)
        guard bounds.width > 1, bounds.height > 1 else { return nil }
        let targetScale = min(2.0, maxDimension / max(bounds.width, bounds.height))
        let width = max(1, Int((bounds.width * targetScale).rounded()))
        let height = max(1, Int((bounds.height * targetScale).rounded()))
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(
                  data: nil,
                  width: width,
                  height: height,
                  bitsPerComponent: 8,
                  bytesPerRow: 0,
                  space: colorSpace,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else { return nil }
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        ctx.scaleBy(x: CGFloat(width) / bounds.width, y: CGFloat(height) / bounds.height)
        ctx.translateBy(x: -bounds.minX, y: -bounds.minY)
        page.draw(with: .mediaBox, to: ctx)
        return ctx.makeImage()
    }

    static func recognizeImage(_ cgImage: CGImage) throws -> (text: String, lines: [PageLineInput]) {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.recognitionLanguages = ["zh-Hans", "zh-Hant", "en-US"]

        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        try handler.perform([request])

        struct RawSegment {
            let text: String
            let box: CGRect
        }

        let segments: [RawSegment] = (request.results ?? []).compactMap { obs in
            guard let candidate = obs.topCandidates(1).first else { return nil }
            let trimmed = candidate.string.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return nil }
            return RawSegment(text: trimmed, box: obs.boundingBox)
        }
        guard !segments.isEmpty else { return ("", []) }

        // Vision 坐标系原点在左下角：先按 Y 从上到下排，再合并同一水平行的片段
        let sortedByY = segments.sorted { a, b in
            if abs(a.box.midY - b.box.midY) > 0.005 {
                return a.box.midY > b.box.midY
            }
            return a.box.minX < b.box.minX
        }

        var rows: [[RawSegment]] = []
        for seg in sortedByY {
            if let lastIdx = rows.indices.last,
               let anchor = rows[lastIdx].first {
                let tolerance = max(min(anchor.box.height, seg.box.height) * 0.55, 0.008)
                if abs(anchor.box.midY - seg.box.midY) <= tolerance {
                    rows[lastIdx].append(seg)
                    continue
                }
            }
            rows.append([seg])
        }

        var mergedLines: [(text: String, height: CGFloat)] = []
        for row in rows {
            let ordered = row.sorted { $0.box.minX < $1.box.minX }
            let joined = ordered.map(\.text).joined(separator: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !joined.isEmpty else { continue }
            let maxHeight = ordered.map(\.box.height).max() ?? 0
            mergedLines.append((joined, maxHeight))
        }

        let positiveHeights = mergedLines.map(\.height).filter { $0 > 0 }.sorted()
        let medianHeight: CGFloat = positiveHeights.isEmpty ? 0 : positiveHeights[positiveHeights.count / 2]

        let pageLines = mergedLines.map { item -> PageLineInput in
            let scale: Float? = medianHeight > 0 && item.height > 0 ? Float(item.height / medianHeight) : nil
            return PageLineInput(text: item.text, font_scale: scale)
        }
        let fullText = mergedLines.map(\.text).joined(separator: "\n")
        return (fullText, pageLines)
    }

    static func decodeText(data: Data) throws -> String {
        if let utf8 = String(data: data, encoding: .utf8) {
            return utf8.hasPrefix("\u{FEFF}") ? String(utf8.dropFirst()) : utf8
        }
        if data.count >= 2 {
            let b0 = data[data.startIndex]
            let b1 = data[data.index(after: data.startIndex)]
            if (b0 == 0xFF && b1 == 0xFE) || (b0 == 0xFE && b1 == 0xFF),
               let utf16 = String(data: data, encoding: .utf16) {
                return utf16
            }
        }
        let gb18030 = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(
            CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)
        ))
        if let gb = String(data: data, encoding: gb18030) {
            return gb
        }
        throw NSError(
            domain: "GalEverything",
            code: 3,
            userInfo: [NSLocalizedDescriptionKey: "无法识别文本文件编码，请另存为 UTF-8 或 GB18030 编码。"]
        )
    }
}
