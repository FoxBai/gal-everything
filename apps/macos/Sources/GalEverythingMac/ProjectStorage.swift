import Foundation

struct ProjectStorage {
    let directory: URL

    var libraryURL: URL { directory.appendingPathComponent("library.json") }
    var projectsDirectory: URL { directory.appendingPathComponent("projects", isDirectory: true) }

    func isValidProjectID(_ id: String) -> Bool {
        !id.isEmpty && !id.contains("/") && !id.contains("\\") && id != "." && id != ".."
    }

    func projectDirectory(for id: String) -> URL {
        precondition(isValidProjectID(id), "Invalid project identifier")
        return projectsDirectory.appendingPathComponent(id, isDirectory: true)
    }

    func ensureProjectDirectory(for id: String) throws -> URL {
        guard isValidProjectID(id) else {
            throw CocoaError(.fileWriteInvalidFileName, userInfo: [NSLocalizedDescriptionKey: "无效的项目编号"])
        }
        let folder = projectsDirectory.appendingPathComponent(id, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    func gameURL(for id: String) -> URL {
        projectDirectory(for: id).appendingPathComponent("game.json")
    }

    func progressURL(for id: String) -> URL {
        projectDirectory(for: id).appendingPathComponent("progress.json")
    }

    func savesURL(for id: String) -> URL {
        projectDirectory(for: id).appendingPathComponent("saves.json")
    }

    func annotationsURL(for id: String) -> URL {
        projectDirectory(for: id).appendingPathComponent("annotations.json")
    }

    func sourceURL(for id: String) -> URL {
        projectDirectory(for: id).appendingPathComponent("source.pdf")
    }

    func legacyProgressURL(for id: String) -> URL {
        directory.appendingPathComponent("progress_\(id).json")
    }

    func legacySavesURL(for id: String) -> URL {
        directory.appendingPathComponent("saves_\(id).json")
    }

    func legacyAnnotationsURL(for id: String) -> URL {
        directory.appendingPathComponent("annotations_\(id).json")
    }

    func legacySourceURL(for id: String) -> URL {
        directory.appendingPathComponent("source_\(id).pdf")
    }

    func existingProgressURL(for id: String) -> URL {
        let modern = progressURL(for: id)
        if FileManager.default.fileExists(atPath: modern.path) { return modern }
        let legacy = legacyProgressURL(for: id)
        return FileManager.default.fileExists(atPath: legacy.path) ? legacy : modern
    }

    func existingSavesURL(for id: String) -> URL {
        let modern = savesURL(for: id)
        if FileManager.default.fileExists(atPath: modern.path) { return modern }
        let legacy = legacySavesURL(for: id)
        return FileManager.default.fileExists(atPath: legacy.path) ? legacy : modern
    }

    func existingAnnotationsURL(for id: String) -> URL {
        let modern = annotationsURL(for: id)
        if FileManager.default.fileExists(atPath: modern.path) { return modern }
        let legacy = legacyAnnotationsURL(for: id)
        return FileManager.default.fileExists(atPath: legacy.path) ? legacy : modern
    }

    func existingSourceURL(for id: String) -> URL? {
        let modern = sourceURL(for: id)
        if FileManager.default.fileExists(atPath: modern.path) { return modern }
        let legacy = legacySourceURL(for: id)
        return FileManager.default.fileExists(atPath: legacy.path) ? legacy : nil
    }

    func saveGameJSON(_ gameJSON: String, for id: String) throws {
        _ = try ensureProjectDirectory(for: id)
        try Data(gameJSON.utf8).write(to: gameURL(for: id), options: .atomic)
    }

    func loadGameJSON(for entry: LibraryEntry) -> String? {
        if isValidProjectID(entry.id),
           let disk = try? String(contentsOf: gameURL(for: entry.id), encoding: .utf8) {
            return disk
        }
        return entry.gameJSON
    }

    /// Migrate inline `gameJSON` / `lastSnapshotJSON` and flat legacy files into `projects/<id>/`.
    /// Returns the lightweight index entries and whether `library.json` should be rewritten.
    func migrateLegacyEntries(_ entries: [LibraryEntry]) throws -> (entries: [LibraryEntry], needsIndexRewrite: Bool) {
        let fm = FileManager.default
        var migrated: [LibraryEntry] = []
        var needsRewrite = false

        for entry in entries {
            guard isValidProjectID(entry.id) else {
                migrated.append(entry)
                continue
            }
            let legacyFiles: [(URL, URL)] = [
                (legacySourceURL(for: entry.id), sourceURL(for: entry.id)),
                (legacyProgressURL(for: entry.id), progressURL(for: entry.id)),
                (legacySavesURL(for: entry.id), savesURL(for: entry.id)),
                (legacyAnnotationsURL(for: entry.id), annotationsURL(for: entry.id)),
            ]
            let hasLegacyFile = legacyFiles.contains { fm.fileExists(atPath: $0.0.path) }
            let hasInlinePayload = entry.gameJSON != nil || entry.lastSnapshotJSON != nil

            guard hasLegacyFile || hasInlinePayload else {
                migrated.append(entry)
                continue
            }

            _ = try ensureProjectDirectory(for: entry.id)

            if let inlineGame = entry.gameJSON, !fm.fileExists(atPath: gameURL(for: entry.id).path) {
                try Data(inlineGame.utf8).write(to: gameURL(for: entry.id), options: .atomic)
            }
            for (oldURL, newURL) in legacyFiles where fm.fileExists(atPath: oldURL.path) {
                if fm.fileExists(atPath: newURL.path) {
                    try? fm.removeItem(at: oldURL)
                } else {
                    try fm.moveItem(at: oldURL, to: newURL)
                }
            }
            if let inlineSnap = entry.lastSnapshotJSON, !fm.fileExists(atPath: progressURL(for: entry.id).path) {
                try Data(inlineSnap.utf8).write(to: progressURL(for: entry.id), options: .atomic)
            }

            if hasInlinePayload && fm.fileExists(atPath: gameURL(for: entry.id).path) {
                migrated.append(entry.strippedForIndex())
                needsRewrite = true
            } else {
                migrated.append(entry)
            }
        }
        return (migrated, needsRewrite)
    }

    func removeProjectFiles(for id: String) {
        let fm = FileManager.default
        if isValidProjectID(id) {
            try? fm.removeItem(at: projectDirectory(for: id))
        }
        try? fm.removeItem(at: legacyProgressURL(for: id))
        try? fm.removeItem(at: legacySourceURL(for: id))
        try? fm.removeItem(at: legacyAnnotationsURL(for: id))
        try? fm.removeItem(at: legacySavesURL(for: id))
    }

    func loadLibrary() throws -> (entries: [LibraryEntry], recovery: String?) {
        let data: Data
        do { data = try Data(contentsOf: libraryURL) }
        catch let error as CocoaError where error.code == .fileReadNoSuchFile { return ([], nil) }
        if let entries = try? JSONDecoder().decode([LibraryEntry].self, from: data) {
            return (entries, nil)
        }
        let backup = directory.appendingPathComponent("library-recovery-\(UUID().uuidString).json")
        try data.write(to: backup, options: .withoutOverwriting)
        guard let rows = try? JSONSerialization.jsonObject(with: data) as? [Any] else {
            throw CocoaError(.fileReadCorruptFile, userInfo: [NSLocalizedDescriptionKey:
                "项目库无法解析，原文件已保留。恢复副本：\(backup.lastPathComponent)"])
        }
        let entries = rows.compactMap { row -> LibraryEntry? in
            guard let bytes = try? JSONSerialization.data(withJSONObject: row, options: .fragmentsAllowed) else { return nil }
            return try? JSONDecoder().decode(LibraryEntry.self, from: bytes)
        }
        return (entries, "已恢复 \(entries.count)/\(rows.count) 个项目，完整原件保存在 \(backup.lastPathComponent)")
    }

    func save<T: Encodable>(_ item: T, to url: URL) throws {
        try JSONEncoder().encode(item).write(to: url, options: .atomic)
    }
}

struct ProjectAnnotations: Codable {
    var mastered: Set<String> = []
    var frames: [String: FrameRegion] = [:]

    var excerpts: [Excerpt]?
    var assignments: [String: String]?

    struct Excerpt: Codable, Identifiable {
        let id: String
        let title: String
        let page: Int
        let rect: CGRect
    }

    mutating func assign(_ excerpt: Excerpt, to key: String) {
        var bindings = assignments ?? [:]
        bindings[key] = excerpt.id
        assignments = bindings
        frames.removeValue(forKey: key)
    }

    func region(key: String, page: Int) -> CGRect? {
        if let id = assignments?[key], let item = excerpts?.first(where: { $0.id == id && $0.page == page }) {
            return item.rect
        }
        guard let saved = frames[key], saved.page == page else { return nil }
        return saved.rect
    }

    struct FrameRegion: Codable {
        let page: Int
        let rect: CGRect
    }
}
