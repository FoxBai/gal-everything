import SwiftUI
import AppKit

@main
struct GalEverythingApp: App {
    @StateObject private var appState = AppState()

    init() {
        // 确保直接从 SwiftPM 命令行启动时也能作为正规前台 macOS App 激活窗口与菜单栏
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    var body: some Scene {
        WindowGroup("Gal Everything · 万物皆可 Galgame") {
            MainRootView()
                .environmentObject(appState)
                .frame(minWidth: 1080, minHeight: 680)
        }
        .windowStyle(.titleBar)
        .defaultSize(width: 1280, height: 780)
    }
}
