import Foundation
import CGalCore

/// 对 Rust `gal-ffi` C ABI 的安全 Swift 封装（未来 iOS 端可直接原样复用）
enum GalCoreBridge {
    private static func takeOwnedString(_ ptr: UnsafeMutablePointer<CChar>?) -> String? {
        guard let ptr else { return nil }
        defer { gal_string_free(ptr) }
        return String(cString: ptr)
    }

    static func loadCharacters() -> [CharacterProfile] {
        guard let json = takeOwnedString(gal_characters_json()),
              let data = json.data(using: .utf8),
              let list = try? JSONDecoder().decode([CharacterProfile].self, from: data) else {
            return []
        }
        return list
    }

    static func generateGameJSON(request: GenerateRequestModel) -> String? {
        guard let data = try? JSONEncoder().encode(request),
              let reqStr = String(data: data, encoding: .utf8) else {
            return nil
        }
        return reqStr.withCString { cstr in
            takeOwnedString(gal_generate_game_json(cstr))
        }
    }

    static func buildRewriteJobs(gameJSON: String) -> [DialogueRewriteJob] {
        guard let raw = gameJSON.withCString({ takeOwnedString(gal_build_rewrite_jobs_json($0)) }),
              let data = raw.data(using: .utf8),
              let jobs = try? JSONDecoder().decode([DialogueRewriteJob].self, from: data) else {
            return []
        }
        return jobs
    }

    static func applyRewrite(gameJSON: String, chapterIndex: Int, llmOutput: String) -> String {
        let updated = gameJSON.withCString { gPtr in
            llmOutput.withCString { lPtr in
                takeOwnedString(gal_apply_rewrite_json(gPtr, UInt32(chapterIndex), lPtr))
            }
        }
        return updated ?? gameJSON
    }

    static func coverTopic(_ text: String) -> String? {
        guard let title = text.withCString({ takeOwnedString(gal_cover_topic($0)) }), !title.isEmpty else { return nil }
        return title
    }

    static func cancelWriter() { gal_cancel_writer() }

    static func localReply(provider: String, executable: String, model: String, job: DialogueRewriteJob) throws -> String {
        struct Request: Encodable {
            let provider, executable, model: String
            let job: DialogueRewriteJob
        }
        struct Reply: Decodable { let text, error: String? }
        let data = try JSONEncoder().encode(Request(provider: provider, executable: executable, model: model, job: job))
        let raw = String(decoding: data, as: UTF8.self).withCString { takeOwnedString(gal_local_writer_json($0)) }
        let reply = try JSONDecoder().decode(Reply.self, from: Data((raw ?? "{}").utf8))
        guard let answer = reply.text else {
            throw NSError(domain: "Writer", code: 1, userInfo: [NSLocalizedDescriptionKey: reply.error ?? "无法读取本机工具的回复。"])
        }
        return answer
    }

    struct ExportFont: Encodable {
        let mode: String
        var path: String? = nil
    }
    private struct ExportSources: Encodable {
        let packs: [String]
        let font: ExportFont
    }

    static func packageExport(game: String, packs: [String], directory: URL, font: ExportFont) throws {
        let data = try JSONEncoder().encode(ExportSources(packs: packs, font: font))
        let paths = String(decoding: data, as: UTF8.self)
        let error = game.withCString { gamePtr in
            paths.withCString { packPtr in
                directory.path.withCString { takeOwnedString(gal_package_export(gamePtr, packPtr, $0)) }
            }
        }
        guard error == "" else {
            throw NSError(domain: "GalExport", code: 1, userInfo: [NSLocalizedDescriptionKey: error ?? "无法生成导出项目"])
        }
    }

    static func exportWebGAL(gameJSON: String) -> [String: String]? {
        guard let raw = gameJSON.withCString({ takeOwnedString(gal_export_webgal_json($0)) }),
              let data = raw.data(using: .utf8),
              let map = try? JSONDecoder().decode([String: String].self, from: data) else {
            return nil
        }
        return map
    }

    static func exportRenPy(gameJSON: String) -> String? {
        gameJSON.withCString { takeOwnedString(gal_export_renpy($0)) }
    }
}

// The progress writer can snapshot between player actions. All FFI access to this handle shares one lock.
final class GalRuntimeSession: @unchecked Sendable {
    private let lock = NSLock()
    private var handle: OpaquePointer?

    init?(gameJSON: String) {
        self.handle = gameJSON.withCString { gal_session_new($0) }
        if self.handle == nil { return nil }
    }

    deinit {
        if let h = handle {
            gal_session_free(h)
        }
    }

    private func decode<T: Decodable>(_ ptr: UnsafeMutablePointer<CChar>?) -> T? {
        guard let ptr else { return nil }
        defer { gal_string_free(ptr) }
        let data = Data(bytesNoCopy: UnsafeMutableRawPointer(ptr), count: strlen(ptr), deallocator: .none)
        return try? JSONDecoder().decode(T.self, from: data)
    }

    func currentFrame() -> RenderFrame? {
        lock.lock(); defer { lock.unlock() }
        guard let h = handle else { return nil }
        return decode(gal_session_current_frame_json(h))
    }

    func step() -> RenderFrame? {
        lock.lock(); defer { lock.unlock() }
        guard let h = handle else { return nil }
        return decode(gal_session_step_json(h))
    }

    func choose(_ optionIndex: Int) -> RenderFrame? {
        lock.lock(); defer { lock.unlock() }
        guard let h = handle else { return nil }
        return decode(gal_session_choose_json(h, UInt32(max(0, optionIndex))))
    }

    func snapshotJSON() -> String? {
        lock.lock(); defer { lock.unlock() }
        guard let h = handle, let ptr = gal_session_snapshot_json(h) else { return nil }
        defer { gal_string_free(ptr) }
        return String(cString: ptr)
    }

    func restore(snapshotJSON: String) -> RenderFrame? {
        lock.lock(); defer { lock.unlock() }
        guard let h = handle else { return nil }
        return snapshotJSON.withCString { ptr in
            decode(gal_session_restore_json(h, ptr))
        }
    }

    func backlog() -> [BacklogEntry] {
        lock.lock(); defer { lock.unlock() }
        guard let h = handle else { return [] }
        return decode(gal_session_backlog_json(h)) ?? []
    }

    func notes() -> [CollectedNote] {
        lock.lock(); defer { lock.unlock() }
        guard let h = handle else { return [] }
        return decode(gal_session_notes_json(h)) ?? []
    }

    func wrongQuizzes() -> [WrongQuizRecord] {
        lock.lock(); defer { lock.unlock() }
        guard let h = handle else { return [] }
        return decode(gal_session_wrong_quizzes_json(h)) ?? []
    }
}
