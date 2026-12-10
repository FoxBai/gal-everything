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
                            Text("松手导入 PDF / Markdown / TXT，立即生成 Galgame 剧本")
                                .font(.title2.bold())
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
                        Text("放课后学习部 · 剧本编排中")
                            .font(.title3.bold())
                            .foregroundStyle(.white)
                        Text(app.generationStatus)
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.85))
                    }
                    .padding(32)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20))
                }
            }

            if let err = app.errorBanner {
                VStack {
                    HStack(spacing: 12) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.yellow)
                        Text(err)
                            .foregroundStyle(.white)
                            .font(.subheadline)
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
        .sheet(isPresented: $app.showImportSheet) {
            ImportSheetView(preselectedURL: app.pendingImportURL)
                .environmentObject(app)
        }
        .onDrop(of: [.fileURL], isTargeted: $local.isDropTargeted) { providers in
            guard let item = providers.first else { return false }
            item.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { data, _ in
                guard let data = data as? Data,
                      let url = URL(dataRepresentation: data, relativeTo: nil) else { return }
                let ext = url.pathExtension.lowercased()
                if ["pdf", "md", "txt", "markdown"].contains(ext) {
                    Task { @MainActor in
                        app.pendingImportURL = url
                        app.showImportSheet = true
                    }
                }
            }
            return true
        }
    }
}
