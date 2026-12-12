import Foundation
import XCTest
@testable import GalEverythingMac

final class PlayerNavigationTests: XCTestCase {
    @MainActor
    private func waitForOpen(_ app: AppState) async throws {
        for _ in 0..<250 {
            if !app.isGenerating { break }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertFalse(app.isGenerating)
        XCTAssertNil(app.errorBanner)
        XCTAssertEqual(app.screen, .stage)
    }

    @MainActor
    func testContinueUsesSuccessfulOpenAndHomeDetachesPreviousGame() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let app = AppState(supportDirectory: dir)
        XCTAssertNil(app.recentEntry)
        app.startBuiltInDemo()
        try await waitForOpen(app)
        let first = try XCTUnwrap(app.currentEntry)
        app.step()
        let firstProgress = try XCTUnwrap(app.frame?.progress_ratio)
        app.screen = .home
        XCTAssertNil(app.frame)
        XCTAssertNil(app.currentEntry)
        XCTAssertTrue(app.backlog().isEmpty)
        app.screen = .journal(tab: 2)
        XCTAssertEqual(app.windowTitle, "Gal Everything · 万物皆可 Galgame")
        app.screen = .home
        app.startBuiltInDemo(heroine: "mio")
        try await waitForOpen(app)
        let second = try XCTUnwrap(app.currentEntry)
        app.screen = .home
        XCTAssertEqual(app.recentEntry?.id, second.id)
        app.openGame(first, resume: true)
        try await waitForOpen(app)
        XCTAssertEqual(app.frame?.progress_ratio, firstProgress)
        app.screen = .journal(tab: 0)
        XCTAssertEqual(app.currentEntry?.id, first.id)
        app.screen = .stage
        app.screen = .home
        app.flushProgress(waitForDisk: true)
        let reopened = AppState(supportDirectory: dir)
        XCTAssertEqual(reopened.library.first?.id, second.id)
        XCTAssertEqual(reopened.recentEntry?.id, first.id)
        reopened.deleteEntry(first)
        XCTAssertEqual(reopened.recentEntry?.id, second.id)
    }

    @MainActor
    func testRestartPersistsFirstFrameAndPreservesManualSave() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let app = AppState(supportDirectory: dir)
        defer { app.flushProgress(waitForDisk: true) }
        app.startBuiltInDemo()
        try await waitForOpen(app)
        let entry = try XCTUnwrap(app.currentEntry)
        let opening = try XCTUnwrap(app.frame?.progress_ratio)
        app.step()
        let later = try XCTUnwrap(app.frame?.progress_ratio)
        XCTAssertGreaterThan(later, opening)
        XCTAssertTrue(app.saveToSlot(1))
        app.screen = .home
        app.openGame(entry, resume: false)
        try await waitForOpen(app)
        app.screen = .home
        app.openGame(entry, resume: true)
        try await waitForOpen(app)
        XCTAssertEqual(app.frame?.progress_ratio, opening)
        XCTAssertTrue(app.loadFromSlot(try XCTUnwrap(app.savesForCurrentGame.first)))
        XCTAssertEqual(app.frame?.progress_ratio, later)
        let bad = SaveSlot(slot: 2, savedAt: Date(), chapterTitle: "", previewText: "", snapshotJSON: "not JSON")
        XCTAssertFalse(app.loadFromSlot(bad))
        XCTAssertNotNil(app.errorBanner)
        XCTAssertEqual(app.frame?.progress_ratio, later)
    }
}
