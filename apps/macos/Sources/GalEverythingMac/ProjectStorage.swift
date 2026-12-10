import Foundation

struct ProjectStorage {
    let directory: URL

    var libraryURL: URL { directory.appendingPathComponent("library.json") }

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
