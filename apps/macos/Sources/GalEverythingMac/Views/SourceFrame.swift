import PDFKit
import SwiftUI

/// The same archived PDF supplies the script's page numbers, the inset and the zoomable reader.
struct SourceFrame: View {
    let document: PDFDocument
    let page: Int
    let expand: () -> Void

    var body: some View {
        Button(action: expand) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("资料原件", systemImage: "photo.on.rectangle")
                    Spacer()
                    Text("P.\(page)").monospacedDigit()
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                }
                .font(.caption.weight(.semibold))
                NativePDFView(document: document, page: page, zoom: 1)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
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
    @State private var page: Int
    @State private var zoom = 1.0

    init(document: PDFDocument, name: String, page: Int) {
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
            NativePDFView(document: document, page: page, zoom: zoom) { newPage in page = newPage }
        }
        .frame(minWidth: 740, idealWidth: 930, minHeight: 480, idealHeight: 620)
    }
}

private struct NativePDFView: NSViewRepresentable {
    let document: PDFDocument
    let page: Int
    let zoom: Double
    var onNavigate: ((Int) -> Void)? = nil

    final class Coordinator {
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
            guard let state, !state.updating, let view, let doc = view.document,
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
        if view.document !== document {
            view.document = document
            state.lastPage = nil
            state.lastZoom = nil
        }
        if state.lastPage != page, let target = document.page(at: page - 1) {
            view.go(to: target)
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
