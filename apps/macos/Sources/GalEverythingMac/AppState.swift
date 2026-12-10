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
    @Published var screen: AppScreen = .home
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
        Task {
            isGenerating = true
            errorBanner = nil
            generationStatus = "正在使用 macOS 原生 PDFKit 解析文档…"
            do {
                let extracted = try NativeDocumentExtractor.extract(from: url)
                if extracted.totalCharacters < 20 {
                    throw NSError(
                        domain: "GalEverything",
                        code: 2,
                        userInfo: [NSLocalizedDescriptionKey: "未提取到足够文字（可能是纯扫描图片 PDF），请换一份带文字层的 PDF 或 Markdown/TXT。"]
                    )
                }
                let finalTitle = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? extracted.title
                    : title
                let req = GenerateRequestModel(
                    title: finalTitle,
                    source_name: extracted.sourceName,
                    player_name: settings.playerName,
                    heroine: heroine,
                    style: style,
                    max_chapters: maxChapters,
                    pages: extracted.pages
                )
                await generateAndOpen(request: req, useLLM: useLLM)
            } catch {
                isGenerating = false
                errorBanner = error.localizedDescription
            }
        }
    }

    private func generateAndOpen(request: GenerateRequestModel, useLLM: Bool) async {
        isGenerating = true
        generationStatus = "Rust 内核正在分析知识点并编排分镜（L0）…"

        guard var gameJSON = GalCoreBridge.generateGameJSON(request: request) else {
            isGenerating = false
            errorBanner = "Rust 内核生成剧本失败"
            return
        }

        // 若启用了可选 L2 云端大模型润色，使用 macOS 原生 URLSession 逐章润色台词
        if useLLM && !settings.llmApiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let jobs = GalCoreBridge.buildRewriteJobs(gameJSON: gameJSON)
            for (idx, job) in jobs.enumerated() {
                generationStatus = "正在用大模型润色第 \(idx + 1)/\(jobs.count) 章台词（\(job.chapter_title)）…"
                if let reply = await callOpenAICompatible(system: job.system_prompt, user: job.user_prompt) {
                    gameJSON = GalCoreBridge.applyRewrite(
                        gameJSON: gameJSON,
                        chapterIndex: job.chapter_index,
                        llmOutput: reply
                    )
                }
            }
        }

        let entry = LibraryEntry(
            id: UUID().uuidString,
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
    }

    // ============ 游玩与运行时 ============

    func openGame(_ entry: LibraryEntry, resume: Bool) {
        guard let sess = GalRuntimeSession(gameJSON: entry.gameJSON) else {
            errorBanner = "无法初始化剧本运行时"
            return
        }
        self.session = sess
        self.currentEntry = entry
        loadSaves(for: entry.id)

        if resume, let snap = entry.lastSnapshotJSON, let restored = sess.restore(snapshotJSON: snap) {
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
        AssetLoader.shared.playSFX("page", enabled: settings.sfxEnabled)
    }

    func backlog() -> [BacklogEntry] { session?.backlog() ?? [] }
    func notes() -> [CollectedNote] { session?.notes() ?? [] }
    func wrongQuizzes() -> [WrongQuizRecord] { session?.wrongQuizzes() ?? [] }

    func deleteEntry(_ entry: LibraryEntry) {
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
            try? data.write(to: url)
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
            try? data.write(to: url)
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
        guard let sess = session,
              let cur = currentEntry,
              let snap = sess.snapshotJSON(),
              let idx = library.firstIndex(where: { $0.id == cur.id }) else { return }
        library[idx].lastSnapshotJSON = snap
        currentEntry = library[idx]
        saveLibrary()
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
