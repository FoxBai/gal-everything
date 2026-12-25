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

    @MainActor
    func testLegacyLibraryMigratesToPerProjectStorageWithoutDataLoss() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let request = GenerateRequestModel(
            title: "旧版讲义",
            source_name: "legacy.pdf",
            player_name: "悠真",
            heroine: "chinatsu",
            style: .daily,
            max_chapters: 4,
            pages: [PageInputModel(page_number: 1, text: "# 第一章 导数\n导数是指函数增量与自变量增量之比的极限。", lines: [])]
        )
        let gameJSON = try XCTUnwrap(GalCoreBridge.generateGameJSON(request: request))
        let seedSession = try XCTUnwrap(GalRuntimeSession(gameJSON: gameJSON))
        _ = seedSession.step()
        let savedFrame = try XCTUnwrap(seedSession.currentFrame())
        let snapshotJSON = try XCTUnwrap(seedSession.snapshotJSON())

        let store = ProjectStorage(directory: dir)
        let legacyID = "legacy-project-1"
        let legacyEntry = LibraryEntry(
            id: legacyID,
            title: "旧版讲义",
            sourceName: "legacy.pdf",
            heroine: "chinatsu",
            style: .daily,
            createdAt: Date(),
            gameJSON: gameJSON,
            lastSnapshotJSON: snapshotJSON,
            unlockedEndings: ["end_chinatsu"]
        )
        try store.save([legacyEntry], to: store.libraryURL)
        try Data("%PDF-1.4\n".utf8).write(to: store.legacySourceURL(for: legacyID))
        let slot = SaveSlot(slot: 1, savedAt: Date(), chapterTitle: savedFrame.chapter_title,
                            previewText: "旧存档", snapshotJSON: snapshotJSON)
        try store.save([slot], to: store.legacySavesURL(for: legacyID))
        var legacyAnnotations = ProjectAnnotations()
        legacyAnnotations.mastered.insert("quiz_1")
        try store.save(legacyAnnotations, to: store.legacyAnnotationsURL(for: legacyID))

        let app = AppState(supportDirectory: dir)
        defer { app.flushProgress(waitForDisk: true) }
        XCTAssertNil(app.errorBanner)
        XCTAssertEqual(app.library.count, 1)
        XCTAssertNil(app.library[0].gameJSON)
        XCTAssertNil(app.library[0].lastSnapshotJSON)

        let fm = FileManager.default
        XCTAssertTrue(fm.fileExists(atPath: store.gameURL(for: legacyID).path))
        XCTAssertTrue(fm.fileExists(atPath: store.progressURL(for: legacyID).path))
        XCTAssertTrue(fm.fileExists(atPath: store.savesURL(for: legacyID).path))
        XCTAssertTrue(fm.fileExists(atPath: store.annotationsURL(for: legacyID).path))
        XCTAssertTrue(fm.fileExists(atPath: store.sourceURL(for: legacyID).path))
        XCTAssertFalse(fm.fileExists(atPath: store.legacySourceURL(for: legacyID).path))
        XCTAssertFalse(fm.fileExists(atPath: store.legacySavesURL(for: legacyID).path))
        XCTAssertFalse(fm.fileExists(atPath: store.legacyAnnotationsURL(for: legacyID).path))

        let indexData = try Data(contentsOf: store.libraryURL)
        let indexRows = try XCTUnwrap(JSONSerialization.jsonObject(with: indexData) as? [[String: Any]])
        XCTAssertNil(indexRows.first?["gameJSON"])
        XCTAssertNil(indexRows.first?["lastSnapshotJSON"])

        app.openGame(app.library[0], resume: true)
        try await waitForOpen(app)
        XCTAssertEqual(app.frame?.progress_ratio, savedFrame.progress_ratio)
        XCTAssertEqual(app.savesForCurrentGame.count, 1)
        XCTAssertTrue(app.annotations.mastered.contains("quiz_1"))
        XCTAssertEqual(app.materialURL?.standardizedFileURL, store.sourceURL(for: legacyID).standardizedFileURL)

        app.deleteEntry(app.library[0])
        app.flushProgress(waitForDisk: true)
        XCTAssertFalse(fm.fileExists(atPath: store.projectDirectory(for: legacyID).path))
    }
}
