import SwiftUI
import UniformTypeIdentifiers

private final class RootDropState: ObservableObject {
    @Published var isDropTargeted = false
}

struct MainRootView: View {
    @EnvironmentObject var app: AppState
    @StateObject private var local = RootDropState()

    var body: some View {
        ZStack {
            switch app.screen {
            case .home:
                TitleHomeView()
            case .stage:
                StagePlayerView()
            case .journal(let tab):
                JournalAndGalleryView(initialTab: tab)
            case .settings:
                SettingsView()
            }

            if local.isDropTargeted {
                RoundedRectangle(cornerRadius: 20)
                    .strokeBorder(Color(hex: "#FF8FB1"), style: StrokeStyle(lineWidth: 4, dash: [12, 8]))
                    .background(Color.black.opacity(0.45).cornerRadius(20))
                    .overlay(
                        VStack(spacing: 12) {
                            Image(systemName: "doc.text.fill.badge.plus")
                                .font(.system(size: 56))
                                .foregroundStyle(Color(hex: "#FFB7CE"))
                            Text("松手导入学习材料")
                                .playerFont(.title2, weight: .bold)
                                .foregroundStyle(.white)
                        }
                    )
                    .padding(24)
                    .transition(.opacity)
            }

            if app.isGenerating {
                ZStack {
                    Color.black.opacity(0.6).ignoresSafeArea()
                    VStack(spacing: 18) {
                        ProgressView()
                            .scaleEffect(1.3)
                            .tint(.white)
                        Text("放课后学习部")
                            .playerFont(.title3, weight: .bold)
                            .foregroundStyle(.white)
                        Text(app.generationStatus)
                            .playerFont(.subheadline)
                            .foregroundStyle(.white.opacity(0.85))
                        if app.runsWriter {
                            Button("取消生成") { app.cancelWriter() }.buttonStyle(.bordered)
                        }
                    }
                    .padding(32)
                    .background(Academy.midnight.opacity(0.95), in: RoundedRectangle(cornerRadius: 20))
                }
            }

            if let err = app.errorBanner {
                VStack {
                    HStack(spacing: 12) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.yellow)
                        Text(err)
                            .foregroundStyle(.white)
                            .playerFont(.subheadline)
                        Button("关闭") { app.errorBanner = nil }
                            .buttonStyle(.bordered)
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .background(Color.red.opacity(0.88), in: Capsule())
                    .padding(.top, 16)
                    Spacer()
                }
            }
        }
        .playerFont(.body)
        .environment(\.playerFace, app.playerFace)
        .navigationTitle(app.windowTitle)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
            app.flushProgress(waitForDisk: true)
        }
        .sheet(isPresented: $app.showImportSheet) {
            ImportSheetView(preselectedURL: app.pendingImportURL)
                .playerFont(.body)
                .environment(\.playerFace, app.playerFace)
                .environmentObject(app)
        }
        .onDrop(of: [.fileURL], isTargeted: $local.isDropTargeted) { providers in
            guard !app.isGenerating, !app.showImportSheet, let item = providers.first else { return false }
            item.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { data, _ in
                guard let data = data as? Data,
                      let url = URL(dataRepresentation: data, relativeTo: nil) else { return }
                let ext = url.pathExtension.lowercased()
                if NativeDocumentExtractor.supportedExtensions.contains(ext) {
                    Task { @MainActor in
                        guard !app.isGenerating, !app.showImportSheet else { return }
                        app.pendingImportURL = url
                        app.showImportSheet = true
                    }
                } else {
                    Task { @MainActor in app.errorBanner = "请拖入 PDF、Markdown、TXT 或 Office 文档。" }
                }
            }
            return true
        }
    }
}
