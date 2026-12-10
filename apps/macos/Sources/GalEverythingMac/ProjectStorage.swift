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

    struct FrameRegion: Codable {
        let page: Int
        let rect: CGRect
    }
}
