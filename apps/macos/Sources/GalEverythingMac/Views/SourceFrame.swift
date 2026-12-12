import PDFKit
import SwiftUI

/// The same archived PDF supplies the script's page numbers, the inset and the zoomable reader.
struct SourceFrame: View {
    let document: PDFDocument
    let page: Int
    let region: CGRect?
    let formula: String?
    let expand: () -> Void

    // A static preview avoids hosting a second tiled PDFView under the dialogue.
    // Re-render only when the selected page or crop changes, never on each typed letter.
    private struct PreviewID: Equatable {
        let document: ObjectIdentifier
        let page: Int
        let region: CGRect?
        let formula: String?
    }
    @State private var preview: NSImage?

    private func updatePreview() {
        guard let original = document.page(at: page - 1) else { preview = nil; return }
        let crop = region ?? formula.flatMap { PDFExcerptLocator.bounds(for: $0, on: original) }
        let source: PDFPage
        if let crop = crop?.intersection(original.bounds(for: .cropBox)), !crop.isEmpty,
           let copy = original.copy() as? PDFPage {
            copy.setBounds(crop, for: .cropBox)
            source = copy
        } else {
            source = original
        }
        preview = source.thumbnail(of: CGSize(width: 1280, height: 1280), for: .cropBox)
    }

    var body: some View {
        Button(action: expand) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("资料原件", systemImage: "photo.on.rectangle")
                    Spacer()
                    Text("P.\(page)").monospacedDigit()
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                }
                .playerFont(.caption, weight: .semibold)
                ZStack {
                    Color.black.opacity(0.28)
                    if let preview {
                        Image(nsImage: preview).resizable().scaledToFit().accessibilityHidden(true)
                    } else {
                        Text("打开原件查看本页").playerFont(.caption)
                    }
                }
                .clipped()
                .task(id: PreviewID(document: ObjectIdentifier(document), page: page, region: region, formula: formula)) {
                    updatePreview()
                }
            }
            .foregroundStyle(.white)
            .padding(12)
            .background(Color(red: 0.12, green: 0.14, blue: 0.19), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.4)))
            .shadow(radius: 8)
        }
        .buttonStyle(.plain)
        .help("放大原件，可查看图片、表格、公式和相邻页面")
    }
}

struct SourceReader: View {
    @Environment(\.dismiss) private var dismiss
    let document: PDFDocument
    let name: String
    @EnvironmentObject private var app: AppState
    @State private var excerptName = ""
    let cue: MaterialCue?
    let setFrame: (CGRect?, Int) -> Bool
    @StateObject private var viewport = SourceViewport()
    @State private var confirmation = ""
    @State private var page: Int
    @State private var zoom = 1.0

    init(document: PDFDocument, name: String, page: Int, cue: MaterialCue?, setFrame: @escaping (CGRect?, Int) -> Bool) {
        self.cue = cue
        self.setFrame = setFrame
        self.document = document
        self.name = name
        _page = State(initialValue: min(max(1, page), max(1, document.pageCount)))
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(name).lineLimit(1)
                Spacer()
                Button { page -= 1 } label: { Image(systemName: "chevron.left") }
                    .disabled(page <= 1).accessibilityLabel("上一页")
                Text("\(page) / \(document.pageCount)").monospacedDigit()
                Button { page += 1 } label: { Image(systemName: "chevron.right") }
                    .disabled(page >= document.pageCount).accessibilityLabel("下一页")
                Divider().frame(height: 16)
                Button { zoom = max(0.5, zoom / 1.5) } label: { Image(systemName: "minus.magnifyingglass") }
                    .accessibilityLabel("缩小")
                Button("适合页面") { zoom = 1 }
                Button { zoom = min(8, zoom * 1.5) } label: { Image(systemName: "plus.magnifyingglass") }
                    .accessibilityLabel("放大")
                Button("关闭") { dismiss() }.keyboardShortcut(.cancelAction)
            }.padding(12)
            Divider()
            NativePDFView(document: document, page: page, zoom: zoom, viewport: viewport) { newPage in page = newPage }
            HStack {
                let items = (app.annotations.excerpts ?? []).filter { $0.page == page }
                if !items.isEmpty {
                    Menu("本页选区（\(items.count)）") {
                        ForEach(items) { item in
                            Button(item.title) {
                                if app.useExcerpt(item, cue: cue) { confirmation = "已选用：\(item.title)" }
                            }
                        }
                    }
                }
                TextField("选区名称", text: $excerptName).frame(maxWidth: 140)
                Button("保存当前选区") {
                    if let rect = viewport.visibleRegion(), app.addExcerpt(rect: rect, title: excerptName, page: page, cue: cue) {
                        excerptName = ""
                        confirmation = "已保存第 \(page) 页画框"
                    }
                }.help("放大并滚动到图片、表格或公式，再保存取景")
                Button("恢复整页画框") {
                    if let fullPage = document.page(at: page - 1), setFrame(fullPage.bounds(for: .cropBox), page) {
                        confirmation = "已恢复整页"
                    }
                }
                Spacer()
                Text(confirmation).playerFont(.caption).foregroundStyle(.secondary)
            }.padding(10)

        }
        .frame(minWidth: 740, idealWidth: 930, minHeight: 480, idealHeight: 620)
    }
}

private final class SourceViewport: ObservableObject {
    weak var view: PDFView?

    func visibleRegion() -> CGRect? {
        guard let view, let page = view.currentPage else { return nil }
        let rect = view.convert(view.bounds, to: page).intersection(page.bounds(for: .cropBox))
        return rect.isEmpty ? nil : rect
    }
}

private struct NativePDFView: NSViewRepresentable {
    let document: PDFDocument
    let page: Int
    let zoom: Double
    var viewport: SourceViewport? = nil
    var onNavigate: ((Int) -> Void)? = nil

    final class Coordinator {
        weak var original: PDFDocument?
        var lastPage: Int?
        var lastZoom: Double?
        var observer: NSObjectProtocol?
        var onNavigate: ((Int) -> Void)?
        var updating = false
        deinit { if let observer { NotificationCenter.default.removeObserver(observer) } }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> PDFView {
        let view = PDFView()
        view.displayMode = .singlePage
        view.displaysPageBreaks = false
        view.autoScales = true
        let state = context.coordinator
        state.observer = NotificationCenter.default.addObserver(forName: .PDFViewPageChanged, object: view, queue: .main) {
            [weak view, weak state] _ in
            guard let state, state.onNavigate != nil, !state.updating, let view, let doc = view.document,
                  let current = view.currentPage else { return }
            let index = doc.index(for: current)
            guard index != NSNotFound, state.lastPage != index + 1 else { return }
            state.lastPage = index + 1
            state.onNavigate?(index + 1)
        }
        return view
    }

    func updateNSView(_ view: PDFView, context: Context) {
        let state = context.coordinator
        state.updating = true
        defer { state.updating = false }
        state.onNavigate = onNavigate
        viewport?.view = view
        if state.original !== document || state.lastPage != page {
            guard let target = document.page(at: page - 1) else { return }
            if view.document !== document { view.document = document }
            view.go(to: target)
            state.original = document
            state.lastPage = page
            state.lastZoom = nil
        }
        if state.lastZoom != zoom || (zoom == 1 && !view.autoScales) {
            view.autoScales = zoom == 1
            if zoom != 1 { view.scaleFactor = view.scaleFactorForSizeToFit * CGFloat(zoom) }
            state.lastZoom = zoom
        }
    }

}

enum PDFExcerptLocator {
    private static func captionKind(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        for (pattern, kind) in [(#"^(图|圖|fig(?:ure)?\.?)\s*[0-9一二三四五六七八九十]"#, "figure"),
                                (#"^(表|table)\s*[0-9一二三四五六七八九十]"#, "table")] {
            if trimmed.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil { return kind }
        }
        return nil
    }

    static func bounds(for text: String, on page: PDFPage) -> CGRect? {
        guard !text.isEmpty, let raw = page.string else { return nil }
        let source = raw as NSString
        var range = source.range(of: text)
        if range.location == NSNotFound {
            let pattern = text.split(whereSeparator: \.isWhitespace).map {NSRegularExpression.escapedPattern(for: String($0))}.joined(separator: #"\s+"#)
            guard !pattern.isEmpty else { return nil }
            range = source.range(of: pattern, options: .regularExpression)
        }
        guard range.location != NSNotFound, let selection = page.selection(for: range) else { return nil }
        let line = selection.bounds(for: page)
        guard !line.isEmpty else { return nil }
        if let kind = captionKind(text) {
            let box = page.bounds(for: .cropBox)
            guard page.rotation % 360 == 0 else { return box }
            var low = box.minY, high = box.maxY
            var cursor = 0
            while cursor < source.length {
                let range = source.lineRange(for: NSRange(location: cursor, length: 0))
                cursor = NSMaxRange(range)
                let boundary = source.substring(with: range)
                let isFormula = boundary.count < 100 && boundary.rangeOfCharacter(from: CharacterSet(charactersIn: "=≈∑∫")) != nil
                guard captionKind(boundary) != nil || isFormula,
                      let bounds = page.selection(for: range)?.bounds(for: page) else { continue }
                if bounds.maxY < line.minY { low = max(low, bounds.maxY + 2) }
                if bounds.minY > line.maxY { high = min(high, bounds.minY - 2) }
            }
            if kind == "figure" {low = max(low, line.minY - line.height)}
            else {high = min(high, line.maxY + line.height)}
            return CGRect(x: box.minX, y: low, width: box.width, height: max(line.height, high-low)).intersection(box)
        }
        return line.insetBy(dx: -32, dy: -max(24, line.height))
            .intersection(page.bounds(for: .cropBox))
    }

}
