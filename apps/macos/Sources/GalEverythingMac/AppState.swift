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
    @Published var settings: AppSettings = AppSettings()

    @Published var currentEntry: LibraryEntry?
    @Published var frame: RenderFrame?
    @Published var isGenerating: Bool = false
    @Published var generationStatus: String = ""
    @Published var errorBanner: String?

    @Published var showImportSheet: Bool = false
    @Published var pendingImportURL: URL?

    // 玩家运行期 UI 辅助状态
    @Published var savesForCurrentGame: [SaveSlot] = []
    @Published var masteredWrongIds: Set<String> = []

    private var session: GalRuntimeSession?

    private let supportDir: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = base.appendingPathComponent("GalEverything", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    init() {
        self.characters = GalCoreBridge.loadCharacters()
        loadSettings()
        AssetLoader.shared.customPackPath = settings.resourcePackPath
        loadLibrary()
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
        useLLM: Bool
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
                    if useLLM && !settings.llmApiKey.isEmpty {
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
                completed = await generateAndOpen(request: req, useLLM: useLLM, id: id)
            } catch {
                isGenerating = false
                errorBanner = error.localizedDescription
            }
        }
    }

    @discardableResult
    private func generateAndOpen(request: GenerateRequestModel, useLLM: Bool, id: String = UUID().uuidString) async -> Bool {
        isGenerating = true
        generationStatus = "Rust 内核正在分析知识点并编排分镜（L0）…"

        let generated = await Task.detached(priority: .userInitiated) {
            GalCoreBridge.generateGameJSON(request: request)
        }.value
        guard var gameJSON = generated else {
            isGenerating = false
            errorBanner = "Rust 内核生成剧本失败"
            return false
        }

        // 若启用了可选 L2 云端大模型润色，使用 macOS 原生 URLSession 逐章润色台词
        if useLLM && !settings.llmApiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let jobs = await Task.detached(priority: .userInitiated) { [gameJSON] in
                GalCoreBridge.buildRewriteJobs(gameJSON: gameJSON)
            }.value
            for (idx, job) in jobs.enumerated() {
                generationStatus = "正在用大模型润色第 \(idx + 1)/\(jobs.count) 章台词（\(job.chapter_title)）…"
                if let reply = await callOpenAICompatible(system: job.system_prompt, user: job.user_prompt) {
                    gameJSON = await Task.detached(priority: .userInitiated) { [gameJSON] in
                        GalCoreBridge.applyRewrite(gameJSON: gameJSON, chapterIndex: job.chapter_index, llmOutput: reply)
                    }.value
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

        library.insert(entry, at: 0)
        saveLibrary()
        isGenerating = false
        showImportSheet = false
        openGame(entry, resume: false)
        return true
    }

    // ============ 游玩与运行时 ============

    func openGame(_ entry: LibraryEntry, resume: Bool) {
        guard let sess = GalRuntimeSession(gameJSON: entry.gameJSON) else {
            errorBanner = "无法初始化剧本运行时"
            return
        }
        flushProgress()
        self.session = sess
        let preview = sourceURL(for: entry.id)
        materialURL = FileManager.default.fileExists(atPath: preview.path) ? preview : nil
        self.currentEntry = entry
        loadSaves(for: entry.id)

        let progressURL = self.progressURL(for: entry.id)
        let saved = resume ? progressQueue.sync { try? String(contentsOf: progressURL, encoding: .utf8) } : nil
        if resume, let snap = saved ?? entry.lastSnapshotJSON, let restored = sess.restore(snapshotJSON: snap) {
            self.frame = restored
        } else {
            self.frame = sess.currentFrame()
        }
        self.screen = .stage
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
        if next.affection_toast != nil {
            AssetLoader.shared.playSFX("heart", enabled: settings.sfxEnabled)
        }
        if case .note = next.prompt {
            AssetLoader.shared.playSFX("page", enabled: settings.sfxEnabled)
        }
        if case .ending(let result) = next.prompt {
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
        }
    }

    func saveToSlot(_ slotNum: Int) {
        guard let sess = session,
              let entry = currentEntry,
              let snap = sess.snapshotJSON(),
              let f = frame else { return }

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
        savesForCurrentGame.removeAll(where: { $0.slot == slotNum })
        savesForCurrentGame.append(item)
        savesForCurrentGame.sort(by: { $0.slot < $1.slot })
        persistSaves(for: entry.id)
        AssetLoader.shared.playSFX("page", enabled: settings.sfxEnabled)
    }

    func loadFromSlot(_ slot: SaveSlot) {
        guard let sess = session, let restored = sess.restore(snapshotJSON: slot.snapshotJSON) else { return }
        self.frame = restored
        persistAutoProgress()
        AssetLoader.shared.playSFX("page", enabled: settings.sfxEnabled)
    }

    func backlog() -> [BacklogEntry] { session?.backlog() ?? [] }
    func notes() -> [CollectedNote] { session?.notes() ?? [] }
    func wrongQuizzes() -> [WrongQuizRecord] { session?.wrongQuizzes() ?? [] }

    func deleteEntry(_ entry: LibraryEntry) {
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
        library.removeAll(where: { $0.id == entry.id })
        saveLibrary()
    }

    // ============ 导出 WebGAL / Ren'Py ============

    func exportCurrentToWebGAL() {
        guard let entry = currentEntry,
              let files = GalCoreBridge.exportWebGAL(gameJSON: entry.gameJSON) else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.prompt = "导出到该文件夹"
        panel.message = "选择导出 WebGAL 工程与 Ren'Py 脚本的目标目录"
        guard panel.runModal() == .OK, let dir = panel.url else { return }

        let targetDir = dir.appendingPathComponent("GalExport-\(entry.title)", isDirectory: true)
        let webgalDir = targetDir.appendingPathComponent("webgal", isDirectory: true)
        do {
            for (rel, content) in files {
                let fileURL = webgalDir.appendingPathComponent(rel)
                try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                try content.write(to: fileURL, atomically: true, encoding: .utf8)
            }
            if let rpy = GalCoreBridge.exportRenPy(gameJSON: entry.gameJSON) {
                try rpy.write(to: targetDir.appendingPathComponent("script.rpy"), atomically: true, encoding: .utf8)
            }
            NSWorkspace.shared.activateFileViewerSelecting([targetDir])
        } catch {
            errorBanner = "导出失败：\(error.localizedDescription)"
        }
    }

    // ============ 持久化与设置 ============

    func saveSettings() {
        AssetLoader.shared.customPackPath = settings.resourcePackPath
        AssetLoader.shared.clearCache()
        let url = supportDir.appendingPathComponent("settings.json")
        if let data = try? JSONEncoder().encode(settings) {
            try? data.write(to: url, options: .atomic)
        }
    }

    private func loadSettings() {
        let url = supportDir.appendingPathComponent("settings.json")
        if let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode(AppSettings.self, from: data) {
            self.settings = decoded
        }
    }

    private func saveLibrary() {
        let url = supportDir.appendingPathComponent("library.json")
        if let data = try? JSONEncoder().encode(library) {
            try? data.write(to: url, options: .atomic)
        }
    }

    private func loadLibrary() {
        let url = supportDir.appendingPathComponent("library.json")
        if let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode([LibraryEntry].self, from: data) {
            self.library = decoded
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
            if let cur = currentEntry, let snapshot = session?.snapshotJSON() {
                let url = progressURL(for: cur.id)
                progressQueue.async {
                    try? snapshot.write(to: url, atomically: true, encoding: .utf8)
                }
            }
        }
        if waitForDisk { progressQueue.sync {} }
    }

    private func progressURL(for id: String) -> URL {
        supportDir.appendingPathComponent("progress_\(id).json")
    }

    func setSourceFrame(_ rect: CGRect?, page: Int) {
        guard let id = currentEntry?.id, let i = library.firstIndex(where: { $0.id == id }) else { return }
        var frames = library[i].sourceFrames ?? [:]
        frames[page] = rect
        library[i].sourceFrames = frames
        currentEntry = library[i]
        saveLibrary()
    }

    private func sourceURL(for id: String) -> URL {
        supportDir.appendingPathComponent("source_\(id).pdf")
    }

    private func recordUnlockedEnding(_ cgId: String) {
        guard let cur = currentEntry,
              let idx = library.firstIndex(where: { $0.id == cur.id }) else { return }
        if !library[idx].unlockedEndings.contains(cgId) {
            library[idx].unlockedEndings.append(cgId)
            currentEntry = library[idx]
            saveLibrary()
        }
    }

    private func savesURL(for gameId: String) -> URL {
        supportDir.appendingPathComponent("saves_\(gameId).json")
    }

    private func loadSaves(for gameId: String) {
        if let data = try? Data(contentsOf: savesURL(for: gameId)),
           let decoded = try? JSONDecoder().decode([SaveSlot].self, from: data) {
            savesForCurrentGame = decoded
        } else {
            savesForCurrentGame = []
        }
    }

    private func persistSaves(for gameId: String) {
        if let data = try? JSONEncoder().encode(savesForCurrentGame) {
            try? data.write(to: savesURL(for: gameId))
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
        req.setValue("Bearer \(settings.llmApiKey)", forHTTPHeaderField: "Authorization")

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
