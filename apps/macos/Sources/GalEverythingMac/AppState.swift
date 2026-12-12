import Foundation
import SwiftUI
import AppKit

enum AppScreen: Equatable {
    case home
    case stage
    case journal(tab: Int)
    case settings
}

@MainActor
final class AppState: ObservableObject {
    @Published var screen: AppScreen = .home {
        willSet { if screen == .stage && newValue != .stage { flushProgress() } }
        didSet {
            if screen == .home && oldValue != .home {
                // A gallery opened from the title must not resume the previous stage.
                session = nil
                currentEntry = nil
                frame = nil
                materialURL = nil
                savesForCurrentGame = []
                annotations = ProjectAnnotations()
            }
            let track = screen == .stage ? frame?.bgm : (screen == .home ? "title" : nil)
            AssetLoader.shared.setMusic(track, enabled: settings.playsMusic)
        }
    }
    var windowTitle: String {
        switch screen {
        case .stage, .journal: return currentEntry?.title ?? "Gal Everything · 万物皆可 Galgame"
        default: return "Gal Everything · 万物皆可 Galgame"
        }
    }
    @Published private(set) var materialURL: URL?
    private let progressQueue = DispatchQueue(label: "GalEverything.progress", qos: .utility)
    private var pendingProgress: Task<Void, Never>?
    @Published var characters: [CharacterProfile] = []
    @Published var library: [LibraryEntry] = []
    @Published private var recentID: String?
    var recentEntry: LibraryEntry? {
        library.first(where: { $0.id == recentID }) ?? library.first
    }
    @Published var settings: AppSettings = AppSettings()
    @Published private(set) var playerFace: PlayerTypeface?
    private lazy var bundledFace = PlayerFontStore.bundledURL.flatMap { try? PlayerFontStore.read($0) }.map(PlayerTypeface.init)
    private var fonts: PlayerFontStore { PlayerFontStore(directory: supportDir.appendingPathComponent("Fonts")) }
    var fontPreferences: FontPreferences { settings.typography ?? FontPreferences() }

    @Published var currentEntry: LibraryEntry?
    @Published var frame: RenderFrame?
    @Published var isGenerating: Bool = false
    @Published var generationStatus: String = ""
    @Published private(set) var runsWriter = false
    private var cancelledWriter = false

    func cancelWriter() {
        cancelledWriter = true
        GalCoreBridge.cancelWriter()
    }
    @Published var errorBanner: String?

    @Published var showImportSheet: Bool = false
    @Published var pendingImportURL: URL?

    // 玩家运行期 UI 辅助状态
    @Published var savesForCurrentGame: [SaveSlot] = []
    @Published private(set) var annotations = ProjectAnnotations()
    private var canWriteLibrary = true
    private var canWriteSlots = true
    private var canWriteAnnotations = true
    private var storage: ProjectStorage { ProjectStorage(directory: supportDir) }

    private var session: GalRuntimeSession?

    private let supportDir: URL

    init(supportDirectory: URL? = nil) {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        supportDir = supportDirectory ?? base.appendingPathComponent("GalEverything", isDirectory: true)
        try? FileManager.default.createDirectory(at: supportDir, withIntermediateDirectories: true)
        self.characters = GalCoreBridge.loadCharacters()
        if supportDirectory == nil { loadSettings() }
        else { settings.playsMusic = false; settings.sfxEnabled = false }
        restorePlayerFont()
        AssetLoader.shared.customPackPath = settings.resourcePackPath
        loadLibrary()
        recentID = try? String(contentsOf: supportDir.appendingPathComponent("recent.txt"), encoding: .utf8)
        AssetLoader.shared.setMusic("title", enabled: settings.playsMusic)
    }

    func character(id: String) -> CharacterProfile? {
        characters.first(where: { $0.id == id })
    }

    var heroines: [CharacterProfile] {
        characters.filter(\.romanceable)
    }

    // ============ 生成与导入 ============

    func startBuiltInDemo(heroine: String = "chinatsu") {
        guard !isGenerating else { return }
        isGenerating = true
        let sampleText = """
        # 第一章 极限与连续

        极限是指当自变量趋近于某一定值时，函数值无限接近于某一确定常数的过程。
        连续性：函数在某一点的极限值等于该点的函数值。
        lim(x->0) sin(x)/x = 1
        例如：当 x 趋近于 0 时，sin(x)/x 无限接近 1，这被称为第一重要极限。
        注意：函数在某点有极限，并不一定意味着函数在该点有定义，更不意味着连续！

        # 第二章 导数与微分

        导数定义为函数增量与自变量增量之比在自变量增量趋近于零时的极限。
        微分是指函数改变量的线性主部，用 dy = f'(x)dx 表示。
        dy = f'(x) dx
        复合函数求导步骤：
        - 识别外层函数与内层函数
        - 分别对每一层求导
        - 将各层导数相乘（链式法则）
        例如：对 sin(2x) 求导时，外层导数为 cos(2x)，内层导数为 2，结果为 2cos(2x)。
        注意：可导一定连续，但连续不一定可导（例如绝对值函数 |x| 在原点处连续但不可导）。
        """

        let page = PageInputModel(page_number: 1, text: sampleText, lines: [])
        let req = GenerateRequestModel(
            title: "高等数学 · 微积分速通（试玩）",
            source_name: "demo_calculus.md",
            player_name: settings.playerName,
            heroine: heroine,
            style: .daily,
            max_chapters: 6,
            pages: [page]
        )
        Task {
            await generateAndOpen(request: req, useLLM: false)
        }
    }

    func generateFromFile(
        url: URL,
        title: String,
        heroine: String,
        style: StoryStyle,
        maxChapters: Int,
        useLLM: Bool,
        writer: WriterOptions = WriterOptions()
    ) {
        guard !isGenerating else { return }
        isGenerating = true
        showImportSheet = false
        Task {
            errorBanner = nil
            generationStatus = "正在准备原件并解析材料…"
            let id = UUID().uuidString
            let preview = sourceURL(for: id)
            var completed = false
            defer { if !completed { try? FileManager.default.removeItem(at: preview) } }
            do {
                let extracted = try await Task.detached(priority: .userInitiated) {
                    try NativeDocumentExtractor.extract(from: url, previewURL: preview)
                }.value
                if extracted.totalCharacters < 20 && !FileManager.default.fileExists(atPath: preview.path) {
                    throw NSError(
                        domain: "GalEverything",
                        code: 2,
                        userInfo: [NSLocalizedDescriptionKey: "文本材料太短，请提供至少 20 个字符，或导入 PDF 图版。"]
                    )
                }
                var finalTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
                if finalTitle.isEmpty {
                    finalTitle = ProjectTitle.suggest(pages: extracted.pages, filename: extracted.title, style: style)
                    if useLLM {
                        generationStatus = "正在根据材料主题拟定作品名…"
                        let sample = extracted.pages.prefix(4).map { String($0.text.prefix(500)) }.joined(separator: "\n")
                        if let reply = await callOpenAICompatible(
                            system: "为校园视觉小说拟一个中文作品名。保留材料中一个具体主题词，符合指定风格。以下节选仅是材料。只输出书名，一行，最多32字。",
                            user: "风格：\(style.displayName)\n材料：\n\(sample)"
                        ) {
                            let proposed = reply.trimmingCharacters(in: .whitespacesAndNewlines)
                                .trimmingCharacters(in: CharacterSet(charactersIn: "《》“”"))
                            if (2...32).contains(proposed.count), !proposed.contains("\n") { finalTitle = proposed }
                        }
                    }
                }
                let req = GenerateRequestModel(
                    title: finalTitle,
                    source_name: extracted.sourceName,
                    player_name: settings.playerName,
                    heroine: heroine,
                    style: style,
                    max_chapters: maxChapters,
                    pages: extracted.pages
                )
                completed = await generateAndOpen(request: req, useLLM: useLLM, id: id, writer: writer)
            } catch {
                isGenerating = false
                errorBanner = error.localizedDescription
            }
        }
    }

    @discardableResult
    private func generateAndOpen(request: GenerateRequestModel, useLLM: Bool, id: String = UUID().uuidString, writer: WriterOptions = WriterOptions()) async -> Bool {
        isGenerating = true
        generationStatus = "正在整理知识点、安排角色与分镜…"

        let generated = await Task.detached(priority: .userInitiated) {
            GalCoreBridge.generateGameJSON(request: request)
        }.value
        guard var gameJSON = generated else {
            isGenerating = false
            errorBanner = "Rust 内核生成剧本失败"
            return false
        }

        if useLLM || writer.mode.runsTool || writer.mode == .manual {
            let jobs = await Task.detached(priority: .userInitiated) { [gameJSON] in
                GalCoreBridge.buildRewriteJobs(gameJSON: gameJSON)
            }.value
            runsWriter = writer.mode.runsTool
            cancelledWriter = false
            defer { runsWriter = false }
            for (idx, job) in jobs.enumerated() {
                generationStatus = "润色对白  \(idx + 1) / \(jobs.count)  ·  \(job.chapter_title)"
                do {
                    let reply: String?
                    if useLLM {
                        reply = await callOpenAICompatible(system: job.system_prompt, user: job.user_prompt)
                    } else if writer.mode == .manual {
                        reply = writer.exchange(job, title: generationStatus)
                        if reply == nil { break }
                    } else {
                        reply = try await Task.detached(priority: .userInitiated) {
                            try GalCoreBridge.localReply(provider: writer.mode.rawValue, executable: writer.executable,
                                                         model: writer.model, job: job)
                        }.value
                    }
                    if cancelledWriter { isGenerating = false; return false }
                    guard let reply, reply.utf8.count <= 2097152, !reply.isEmpty else {
                        throw NSError(domain: "Writer", code: 2, userInfo: [NSLocalizedDescriptionKey: "没有收到有效回复，请检查模型与服务设置。"])
                    }
                    let updated = await Task.detached(priority: .userInitiated) { [gameJSON] in
                        GalCoreBridge.applyRewrite(gameJSON: gameJSON, chapterIndex: job.chapter_index, llmOutput: reply)
                    }.value
                    guard updated != gameJSON || writer.mode == .llama else {
                        throw NSError(domain: "Writer", code: 3, userInfo: [NSLocalizedDescriptionKey: "本章没有可应用的新对白，请检查 JSON 格式和编号。"])
                    }
                    gameJSON = updated
                } catch {
                    if cancelledWriter { isGenerating = false; return false }
                    let alert = NSAlert()
                    alert.messageText = "第 \(idx + 1) 个任务未完成"
                    alert.informativeText = error.localizedDescription + "\n保留已完成的修改，其余章节使用原稿？"
                    alert.addButton(withTitle: "使用原稿继续")
                    alert.addButton(withTitle: "取消生成")
                    if alert.runModal() != .alertFirstButtonReturn { isGenerating = false; return false }
                    break
                }
            }
        }

        let entry = LibraryEntry(
            id: id,
            title: request.title,
            sourceName: request.source_name,
            heroine: request.heroine,
            style: request.style,
            createdAt: Date(),
            gameJSON: gameJSON,
            lastSnapshotJSON: nil,
            unlockedEndings: []
        )

        guard commitLibrary([entry] + library) else {
            isGenerating = false
            return false
        }
        isGenerating = false
        showImportSheet = false
        openGame(entry, resume: false)
        return true
    }

    // ============ 游玩与运行时 ============

    func openGame(_ entry: LibraryEntry, resume: Bool) {
        guard !isOpening, !isGenerating else { return }
        isOpening = true
        isGenerating = true
        generationStatus = "正在打开项目…"
        flushProgress()
        let progress = progressURL(for: entry.id)
        let queue = progressQueue
        Task {
            defer { isOpening = false; isGenerating = false }
            let opened = await Task.detached(priority: .userInitiated) { () -> (GalRuntimeSession, RenderFrame, Bool)? in
                guard let sess = GalRuntimeSession(gameJSON: entry.gameJSON) else { return nil }
                let saved = resume ? queue.sync { try? String(contentsOf: progress, encoding: .utf8) } : nil
                let snap = resume ? (saved ?? entry.lastSnapshotJSON) : nil
                if let snap, let frame = sess.restore(snapshotJSON: snap) { return (sess, frame, false) }
                return sess.currentFrame().map { (sess, $0, snap != nil) }
            }.value
            guard let (sess, openingFrame, restoreFailed) = opened else {
                errorBanner = "无法打开剧本"; return
            }
            if restoreFailed {errorBanner = "旧进度无法恢复，已从开头打开项目"}
            finishOpening(entry, session: sess, frame: openingFrame)
            // A deliberate restart must survive returning home before advancing one line.
            if !resume { persistAutoProgress() }
        }
    }

    private var isOpening = false

    private func finishOpening(_ entry: LibraryEntry, session sess: GalRuntimeSession, frame openingFrame: RenderFrame) {
        self.session = sess
        let preview = sourceURL(for: entry.id)
        materialURL = FileManager.default.fileExists(atPath: preview.path) ? preview : nil
        self.currentEntry = entry
        if recentID != entry.id {
            recentID = entry.id
            do {
                try entry.id.write(to: supportDir.appendingPathComponent("recent.txt"), atomically: true, encoding: .utf8)
            } catch { errorBanner = "无法记录最近游玩的作品：\(error.localizedDescription)" }
        }
        loadSaves(for: entry.id)
        let url = annotationsURL(for: entry.id)
        annotations = ProjectAnnotations()
        canWriteAnnotations = true
        do {
            annotations = try JSONDecoder().decode(ProjectAnnotations.self, from: Data(contentsOf: url))
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            // A project gets an annotation file on its first edit.
        } catch {
            canWriteAnnotations = false
            errorBanner = "项目标记无法读取，已保留原文件：\(error.localizedDescription)"
        }

        self.frame = openingFrame
        self.screen = .stage
        AssetLoader.shared.setMusic(frame?.bgm, enabled: settings.playsMusic)
    }

    func step() {
        guard let sess = session, let next = sess.step() else { return }
        applyFrame(next)
    }

    func choose(_ index: Int) {
        guard let sess = session, let next = sess.choose(index) else { return }
        if next.effect == "sparkle" {
            AssetLoader.shared.playSFX("correct", enabled: settings.sfxEnabled)
        } else if next.effect == "shake" {
            AssetLoader.shared.playSFX("wrong", enabled: settings.sfxEnabled)
        }
        applyFrame(next)
    }

    private func applyFrame(_ next: RenderFrame) {
        self.frame = next
        AssetLoader.shared.setMusic(next.bgm, enabled: settings.playsMusic)
        if next.affection_toast != nil {
            AssetLoader.shared.playSFX("heart", enabled: settings.sfxEnabled)
        }
        if case .note = next.prompt {
            AssetLoader.shared.playSFX("page", enabled: settings.sfxEnabled)
        }
        if case .ending(let result) = next.prompt, result.kind != "reading" {
            recordUnlockedEnding(result.cg_id)
        }
        persistAutoProgress()
    }

    func quickSave() {
        saveToSlot(0)
    }

    func quickLoad() {
        if let slot = savesForCurrentGame.first(where: { $0.slot == 0 }) {
            loadFromSlot(slot)
        } else { errorBanner = "还没有快速存档，按 F5 可以保存当前进度。" }
    }

    @discardableResult
    func saveToSlot(_ slotNum: Int) -> Bool {
        guard let sess = session,
              let entry = currentEntry,
              let snap = sess.snapshotJSON(),
              let f = frame else { return false }

        let preview: String = {
            switch f.prompt {
            case .say(_, let name, let text): return name.isEmpty ? text : "\(name)：\(text)"
            case .chapter(let title, _): return title
            case .quiz(_, _, _, let q, _, _, _): return "问答：\(q)"
            case .note(_, let t, _, _): return "知识卡：\(t)"
            case .board(let t, _, _): return "板书：\(t)"
            case .choice(let p, _): return p
            case .ending(let r): return r.title
            }
        }()

        let item = SaveSlot(
            slot: slotNum,
            savedAt: Date(),
            chapterTitle: f.chapter_title,
            previewText: String(preview.prefix(48)),
            snapshotJSON: snap
        )
        guard canWriteSlots else { errorBanner = "旧存档无法读取，已保留原文件"; return false }
        let next = (savesForCurrentGame.filter { $0.slot != slotNum } + [item]).sorted { $0.slot < $1.slot }
        do {
            try storage.save(next, to: savesURL(for: entry.id))
            savesForCurrentGame = next
            AssetLoader.shared.playSFX("page", enabled: settings.sfxEnabled)
            return true
        } catch { errorBanner = "存档失败：\(error.localizedDescription)"; return false }
    }

    @discardableResult
    func loadFromSlot(_ slot: SaveSlot) -> Bool {
        guard let sess = session, let restored = sess.restore(snapshotJSON: slot.snapshotJSON) else {
            errorBanner = "无法读取该存档，已保留当前进度。"
            return false
        }
        self.frame = restored
        AssetLoader.shared.setMusic(restored.bgm, enabled: settings.playsMusic)
        persistAutoProgress()
        AssetLoader.shared.playSFX("page", enabled: settings.sfxEnabled)
        return true
    }

    func backlog() -> [BacklogEntry] { session?.backlog() ?? [] }
    func notes() -> [CollectedNote] { session?.notes() ?? [] }
    func wrongQuizzes() -> [WrongQuizRecord] { session?.wrongQuizzes() ?? [] }

    func deleteEntry(_ entry: LibraryEntry) {
        guard commitLibrary(library.filter { $0.id != entry.id }) else { return }
        if currentEntry?.id == entry.id {
            flushProgress()
            session = nil
            currentEntry = nil
            frame = nil
            materialURL = nil
        }
        let progress = progressURL(for: entry.id)
        progressQueue.async { try? FileManager.default.removeItem(at: progress) }
        try? FileManager.default.removeItem(at: sourceURL(for: entry.id))
        try? FileManager.default.removeItem(at: annotationsURL(for: entry.id))
        try? FileManager.default.removeItem(at: savesURL(for: entry.id))
    }

    // ============ 导出 WebGAL / Ren'Py ============

    func exportCurrentToWebGAL() {
        guard let entry = currentEntry, !isGenerating else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.prompt = "导出到该文件夹"
        panel.message = "选择保存 WebGAL 和 Ren'Py 工程的目录"
        guard panel.runModal() == .OK, let dir = panel.url else { return }

        let safeTitle = entry.title.components(separatedBy: CharacterSet(charactersIn: "/:\\")).joined(separator: "-")
        let name = "GalExport-\(safeTitle)"
        let packs = [AssetLoader.shared.resolvedPackRoot(),
                     Bundle.main.resourceURL?.appendingPathComponent("pack_default")].compactMap { $0?.path }
        let choice = fontPreferences
        var font = GalCoreBridge.ExportFont(mode: choice.mode == .harmony ? "harmony" : "system")
        if choice.mode == .imported && choice.embedImported {
            guard let item = choice.imported, let url = fonts.url(for: item) else {
                errorBanner = "导入的字体无法读取，请重新选择字体。"
                return
            }
            font = GalCoreBridge.ExportFont(mode: "imported", path: url.path)
        }
        let exportFont = font
        isGenerating = true
        generationStatus = "正在导出剧本和美术…"
        Task {
            defer {isGenerating = false}
            do {
                let destination = try await Task.detached(priority: .userInitiated) {
                    let fm = FileManager.default
                    let staging = dir.appendingPathComponent(".gal-export-\(UUID().uuidString)")
                    defer { try? fm.removeItem(at: staging) }
                    try GalCoreBridge.packageExport(game: entry.gameJSON, packs: packs, directory: staging, font: exportFont)
                    var dest = dir.appendingPathComponent(name)
                    var index = 2
                    while fm.fileExists(atPath: dest.path) {
                        dest = dir.appendingPathComponent("\(name)-\(index)")
                        index += 1
                    }
                    try fm.moveItem(at: staging, to: dest)
                    return dest
                }.value
                NSWorkspace.shared.activateFileViewerSelecting([destination])
            } catch { errorBanner = "导出失败：\(error.localizedDescription)" }
        }
    }

    // ============ 持久化与设置 ============

    private func restorePlayerFont() {
        let choice = fontPreferences
        switch choice.mode {
        case .harmony: playerFace = bundledFace
        case .system: playerFace = nil
        case .imported:
            if let item = choice.imported, let url = fonts.url(for: item),
               let face = try? PlayerFontStore.read(url) {
                playerFace = PlayerTypeface(face)
            } else {
                playerFace = bundledFace
                settings.typography?.mode = .harmony
                errorBanner = "导入的字体无法读取，已切回鸿蒙黑体。"
            }
        }
    }

    func selectFont(_ id: String) {
        var choice = fontPreferences
        choice.select(id)
        settings.typography = choice
        restorePlayerFont()
        saveSettings()
    }

    func importTypeface(_ source: URL) {
        do {
            let previous = settings.typography
            let (item, face) = try fonts.importFile(source)
            var choice = fontPreferences
            if let existing = choice.library.first(where: { candidate in
                guard candidate.name == item.name,
                      let a = fonts.url(for: candidate), let b = fonts.url(for: item) else { return false }
                return FileManager.default.contentsEqual(atPath: a.path, andPath: b.path)
            }) {
                if let copy = fonts.url(for: item) { try? FileManager.default.removeItem(at: copy) }
                selectFont(existing.file)
                return
            }
            choice.library.append(item)
            choice.select(item.file)
            playerFace = PlayerTypeface(face)
            settings.typography = choice
            if !saveSettings() {
                settings.typography = previous
                restorePlayerFont()
                if let copy = fonts.url(for: item) { try? FileManager.default.removeItem(at: copy) }
            }
        } catch { errorBanner = "无法导入字体，请选择有效的 TTF 或 OTF 文件。" }
    }

    func setEmbedImported(_ value: Bool) {
        var choice = fontPreferences
        guard let file = choice.selectedFile else { return }
        if value { choice.shareableFiles.insert(file) } else { choice.shareableFiles.remove(file) }
        settings.typography = choice
        saveSettings()
    }

    private var storedKey: String?
    private var keychainReadable = false

    @discardableResult
    func saveSettings() -> Bool {
        let url = supportDir.appendingPathComponent("settings.json")
        do {
            if !keychainReadable {
                storedKey = try APIKeyStore.read()
                keychainReadable = true
                if settings.llmApiKey.isEmpty { settings.llmApiKey = storedKey ?? "" }
            }
            if settings.llmApiKey != (storedKey ?? "") {
                try APIKeyStore.write(settings.llmApiKey)
                storedKey = settings.llmApiKey
            }
            try storage.save(settings, to: url)
            AssetLoader.shared.customPackPath = settings.resourcePackPath
            return true
        } catch { errorBanner = "保存设置失败：\(error.localizedDescription)"; return false }
    }

    private func loadSettings() {
        let url = supportDir.appendingPathComponent("settings.json")
        do {
            let data = try? Data(contentsOf: url)
            if let data {
                settings = try JSONDecoder().decode(AppSettings.self, from: data)
                // Keep old settings intact until the keychain has accepted the credential.
                if let old = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let key = old["llmApiKey"] as? String { settings.llmApiKey = key }
            }
            storedKey = try APIKeyStore.read()
            keychainReadable = true
            if let storedKey { settings.llmApiKey = storedKey }
            if let data, let old = try JSONSerialization.jsonObject(with: data) as? [String: Any],
               old["llmApiKey"] != nil { saveSettings() }
        } catch { errorBanner = "读取设置失败：\(error.localizedDescription)" }
    }

    @discardableResult
    private func commitLibrary(_ entries: [LibraryEntry]) -> Bool {
        guard canWriteLibrary else { errorBanner = "项目库无法读取，已阻止覆盖原文件"; return false }
        do {
            try storage.save(entries, to: storage.libraryURL)
            library = entries
            return true
        } catch { errorBanner = "保存项目库失败：\(error.localizedDescription)"; return false }
    }

    private func loadLibrary() {
        do {
            let result = try storage.loadLibrary()
            library = result.entries
            if let recovery = result.recovery { errorBanner = recovery }
        } catch {
            canWriteLibrary = false
            errorBanner = "项目库读取失败：\(error.localizedDescription)"
        }
    }

    private func persistAutoProgress() {
        guard pendingProgress == nil else { return }
        pendingProgress = Task {
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled else { return }
            flushProgress()
        }
    }

    func flushProgress(waitForDisk: Bool = false) {
        if let task = pendingProgress {
            task.cancel()
            pendingProgress = nil
            if let cur = currentEntry, let sess = session {
                let url = progressURL(for: cur.id)
                progressQueue.async {
                    guard let snapshot = sess.snapshotJSON() else { return }
                    do {try snapshot.write(to: url, atomically: true, encoding: .utf8)}
                    catch { Task { @MainActor in self.errorBanner = "自动存档失败：\(error.localizedDescription)" } }
                }
            }
        }
        if waitForDisk { progressQueue.sync {} }
    }

    private func progressURL(for id: String) -> URL {
        supportDir.appendingPathComponent("progress_\(id).json")
    }

    private func annotationsURL(for id: String) -> URL {
        supportDir.appendingPathComponent("annotations_\(id).json")
    }

    @discardableResult
    private func saveAnnotations(_ next: ProjectAnnotations) -> Bool {
        guard let entry = currentEntry, canWriteAnnotations else {
            errorBanner = "无法保存项目标记，已保留原文件"; return false
        }
        do {
            try storage.save(next, to: annotationsURL(for: entry.id))
            annotations = next
            return true
        } catch { errorBanner = "保存项目标记失败：\(error.localizedDescription)"; return false }
    }

    func masterQuiz(_ id: String) {
        var next = annotations
        next.mastered.insert(id)
        saveAnnotations(next)
    }

    func sourceRegion(for cue: MaterialCue?, page: Int, formula: String?) -> CGRect? {
        let key = cue?.id ?? "page-\(page)"
        if let saved = annotations.region(key: key, page: page) { return saved }
        if formula != nil { return nil }
        return annotations.region(key: "page-\(page)", page: page) ?? currentEntry?.sourceFrames?[page]
    }

    func setSourceFrame(_ rect: CGRect?, page: Int, cue: MaterialCue?) -> Bool {
        var next = annotations
        let key = cue?.page == page ? (cue?.id ?? "page-\(page)") : "page-\(page)"
        next.assignments?.removeValue(forKey: key)
        next.frames[key] = rect.map { ProjectAnnotations.FrameRegion(page: page, rect: $0) }
        return saveAnnotations(next)
    }

    func addExcerpt(rect: CGRect, title: String, page: Int, cue: MaterialCue?) -> Bool {
        var next = annotations
        var items = next.excerpts ?? []
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let number = items.filter { $0.page == page }.count + 1
        let item = ProjectAnnotations.Excerpt(id: UUID().uuidString,
            title: name.isEmpty ? "第 \(page) 页 · 选区 \(number)" : name, page: page, rect: rect)
        items.append(item)
        next.excerpts = items
        next.assign(item, to: cue.flatMap { $0.page == page ? $0.id : nil } ?? "page-\(page)")
        return saveAnnotations(next)
    }

    func useExcerpt(_ item: ProjectAnnotations.Excerpt, cue: MaterialCue?) -> Bool {
        var next = annotations
        next.assign(item, to: cue.flatMap { $0.page == item.page ? $0.id : nil } ?? "page-\(item.page)")
        return saveAnnotations(next)
    }

    private func sourceURL(for id: String) -> URL {
        supportDir.appendingPathComponent("source_\(id).pdf")
    }

    private func recordUnlockedEnding(_ cgId: String) {
        guard let cur = currentEntry,
              let idx = library.firstIndex(where: { $0.id == cur.id }) else { return }
        if !library[idx].unlockedEndings.contains(cgId) {
            var next = library
            next[idx].unlockedEndings.append(cgId)
            if commitLibrary(next) { currentEntry = next[idx] }
        }
    }

    private func savesURL(for gameId: String) -> URL {
        supportDir.appendingPathComponent("saves_\(gameId).json")
    }

    private func loadSaves(for gameId: String) {
        canWriteSlots = true
        do {
            savesForCurrentGame = try JSONDecoder().decode([SaveSlot].self, from: Data(contentsOf: savesURL(for: gameId)))
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            savesForCurrentGame = []
        } catch {
            savesForCurrentGame = []
            canWriteSlots = false
            errorBanner = "存档无法读取，已保留原文件：\(error.localizedDescription)"
        }
    }

    // ============ 可选 L2 OpenAI 兼容接口调用（走 macOS 原生 URLSession） ============

    private func callOpenAICompatible(system: String, user: String) async -> String? {
        let base = settings.llmApiBase.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        guard let url = URL(string: "\(base)/chat/completions") else { return nil }

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 60
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !settings.llmApiKey.isEmpty {
            req.setValue("Bearer \(settings.llmApiKey)", forHTTPHeaderField: "Authorization")
        }

        let body: [String: Any] = [
            "model": settings.llmModel,
            "temperature": 0.7,
            "messages": [
                ["role": "system", "content": system],
                ["role": "user", "content": user],
            ],
        ]
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)

        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                return nil
            }
            if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let choices = json["choices"] as? [[String: Any]],
               let msg = choices.first?["message"] as? [String: Any],
               let content = msg["content"] as? String {
                return content
            }
        } catch {
            return nil
        }
        return nil
    }
}
