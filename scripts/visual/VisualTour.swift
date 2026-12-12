import AppKit
import SwiftUI
import XCTest
@testable import GalEverythingMac

/// Render native views on a disposable Mac, using the offline demo only.
/// Installed by the comparison workflow in both checkouts, never bundled in the app.
final class VisualTour: XCTestCase {
    @MainActor
    func testOfflineTour() async throws {
        let env = ProcessInfo.processInfo.environment
        guard env["GITHUB_ACTIONS"] == "true", let target = env["GAL_TOUR_DIR"],
              let pack = env["GAL_TOUR_PACK"] else { throw XCTSkip("Run on an isolated Actions runner.") }
        let fm = FileManager.default
        let support = try XCTUnwrap(fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first)
            .appendingPathComponent("GalEverything")
        guard !fm.fileExists(atPath: support.path) else { throw XCTSkip("Requires an empty player library.") }
        let output = URL(fileURLWithPath: target, isDirectory: true)
        try fm.createDirectory(at: output, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: support) }

        _ = NSApplication.shared
        let app = AppState()
        app.settings.playsMusic = false
        app.settings.sfxEnabled = false
        app.settings.textSpeed = 300
        AssetLoader.shared.customPackPath = pack
        XCTAssertEqual(app.heroines.count, 6)
        defer { app.flushProgress(waitForDisk: true) }

        func capture<V: View>(_ name: String, _ content: V, width: CGFloat = 1280,
                              height: CGFloat = 780, dark: Bool = false) async throws {
            let rect = NSRect(x: 0, y: 0, width: width, height: height)
            let window = NSWindow(contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            let view = NSHostingView(rootView: content
                .environmentObject(app).environment(\.playerFace, app.playerFace)
                .environment(\.colorScheme, dark ? .dark : .light)
                .environment(\.locale, Locale(identifier: "zh_CN"))
                .frame(width: width, height: height))
            view.sizingOptions = []
            window.contentView = view
            window.orderFrontRegardless()
            defer { window.orderOut(nil); window.contentView = nil; window.close() }
            view.layoutSubtreeIfNeeded()
            try await Task.sleep(nanoseconds: 950_000_000)
            view.layoutSubtreeIfNeeded()
            XCTAssertEqual(view.bounds.size, rect.size)
            let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: rect))
            view.cacheDisplay(in: rect, to: bitmap)
            let data = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
            XCTAssertGreaterThan(data.count, 12_000, "Blank render: \(name)")
            try data.write(to: output.appendingPathComponent(name + ".png"))
        }

        try await capture("01-home", TitleHomeView())
        try await capture("02-import", ImportSheetView(preselectedURL: URL(fileURLWithPath: "/Documents/高等数学讲义.pdf")))
        app.startBuiltInDemo()
        for _ in 0..<150 where app.isGenerating { try await Task.sleep(nanoseconds: 20_000_000) }
        XCTAssertFalse(app.isGenerating)
        var dialogue = false, quiz = false, choice = false
        for _ in 0..<260 {
            let frame = try XCTUnwrap(app.frame)
            if frame.finished { break }
            switch frame.prompt {
            case .say where frame.chars.count >= 2 && !dialogue:
                try await capture("03-dialogue", StagePlayerView())
                try await capture("04-small", StagePlayerView(), width: 1080, height: 680, dark: true)
                dialogue = true
                app.step()
            case .choice:
                if !choice { try await capture("05-choice", StagePlayerView()); choice = true }
                app.choose(0)
            case .quiz:
                if !quiz { try await capture("06-quiz", StagePlayerView()); quiz = true }
                app.choose(0)
            default: app.step()
            }
        }
        XCTAssertTrue(dialogue && choice && quiz)
        XCTAssertTrue(app.frame?.finished == true)
        XCTAssertFalse(app.notes().isEmpty)
        try await capture("07-end", StagePlayerView())
        app.screen = .journal(tab: 0)
        try await capture("08-journal", JournalAndGalleryView(initialTab: 0))
        try await capture("09-gallery", JournalAndGalleryView(initialTab: 2), width: 1080, height: 680, dark: true)
        try await capture("11-endings", JournalAndGalleryView(initialTab: 3))
        try await capture("12-review", JournalAndGalleryView(initialTab: 1))
        app.screen = .home
        try await capture("10-shelf", TitleHomeView(), width: 1080, height: 680)
        let fixture = URL(fileURLWithPath: pack).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("core/crates/gal-cli/tests/fixtures/mixed-pages.pdf")
        app.generateFromFile(url: fixture, title: "分页讲义", heroine: "mio",
                             style: .daily, maxChapters: 4, useLLM: false)
        for _ in 0..<250 where app.isGenerating { try await Task.sleep(nanoseconds: 20_000_000) }
        XCTAssertNotNil(app.materialURL)
        var paired = false
        for _ in 0..<120 {
            let frame = try XCTUnwrap(app.frame)
            if frame.finished { break }
            if case .say = frame.prompt, frame.source_cue != nil {
                try await capture("13-pdf", StagePlayerView(), width: 1080, height: 680)
                paired = true
                break
            }
            switch frame.prompt {
            case .quiz, .choice: app.choose(0)
            default: app.step()
            }
        }
        XCTAssertTrue(paired)
    }
}
