import Foundation
import PDFKit
import AppKit

/// 使用 macOS 原生 PDFKit 提取文本 + 字体大小线索（完美支持中文排版与学术 PDF）
enum NativeDocumentExtractor {
    struct ExtractedDocument {
        let title: String
        let sourceName: String
        let pages: [PageInputModel]
        let totalCharacters: Int
    }

    static let supportedExtensions = ["pdf", "md", "markdown", "txt"] + OfficePDF.extensions

    static func extract(from url: URL, previewURL: URL) throws -> ExtractedDocument {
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
                guard let page = doc.page(at: i) else { continue }
                let rawText = page.string ?? ""
                totalChars += rawText.count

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

                pages.append(PageInputModel(page_number: i + 1, text: rawText, lines: lines))
            }

            return ExtractedDocument(title: title, sourceName: sourceName, pages: pages, totalCharacters: totalChars)
        } else {
            let text = try String(contentsOf: url, encoding: .utf8)
            let pages = text.components(separatedBy: "\u{000C}").enumerated().map {
                PageInputModel(page_number: $0.offset + 1, text: $0.element, lines: [])
            }
            return ExtractedDocument(title: title, sourceName: sourceName, pages: pages, totalCharacters: text.count)
        }
    }
}
