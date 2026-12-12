import SwiftUI
import PDFKit

@MainActor
private final class StageLocalState: ObservableObject {
    @Published var displayedText: String = ""
    var fullText: String = ""
    @Published var isTyping: Bool = false
}

private struct TypedLine: View {
    @ObservedObject var typing: StageLocalState
    var body: some View {
        ViewThatFits(in: .vertical) {
            Text(typing.displayedText).fixedSize(horizontal: false, vertical: true)
            ScrollView {
                Text(typing.displayedText).frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }.id(typing.fullText)
        }
    }
}

private struct AdvanceHint: View {
    @ObservedObject var typing: StageLocalState
    var body: some View { Text(typing.isTyping ? "点击补全" : "继续 ▾") }
}

@MainActor
private final class StageControls: ObservableObject {
    let typing = StageLocalState()
    @Published var autoPlay: Bool = false
    @Published var skipMode: Bool = false
    @Published var shakeOffset: CGFloat = 0
    @Published var flashOpacity: Double = 0
    @Published var showSparkle: Bool = false

    @Published var showBacklog: Bool = false
    @Published var showSaveLoad: Bool = false
    @Published var saveModalIsLoad: Bool = false
    @Published var showToast: AffectionToast?

    var typingTask: Task<Void, Never>?
    var autoTask: Task<Void, Never>?
}

struct StagePlayerView: View {
    @EnvironmentObject var app: AppState
    @StateObject private var local = StageControls()
    @State private var sourceDocument: PDFDocument?
    @State private var lastPage = 1
    @State private var showSource = false
    @State private var showHelp = false
    @State private var hideInterface = false
    @State private var holdingControl = false

    var body: some View {
        GeometryReader { geo in
            if let f = app.frame {
                ZStack {
                    SceneBackdropView(bgId: f.bg, activeCg: f.active_cg)
                        .frame(width: geo.size.width, height: geo.size.height)

                    let page = insetPage(f)
                    let paired = page.map { $0 > 0 && $0 <= (sourceDocument?.pageCount ?? 0) } ?? false
                    if f.active_cg == nil {
                        characterLayer(chars: f.chars, size: geo.size, paired: paired && !hideInterface)
                            .allowsHitTesting(false)
                    }

                    if local.showSparkle {
                        SparkleEffectOverlay()
                            .allowsHitTesting(false)
                    }
                    Color.white
                        .opacity(local.flashOpacity)
                        .ignoresSafeArea()
                        .allowsHitTesting(false)

                    if let toast = local.showToast {
                        VStack {
                            HStack(spacing: 8) {
                                Image(systemName: "heart.fill")
                                    .foregroundStyle(Color(hex: "#FF6B9D"))
                                Text("\(toast.name) 好感度 +\(toast.delta)（当前 \(toast.total)）")
                                    .playerFont(.subheadline, weight: .bold)
                                    .foregroundStyle(.white)
                            }
                            .padding(.horizontal, 18)
                            .padding(.vertical, 10)
                            .background(Color.black.opacity(0.75), in: Capsule())
                            .overlay(Capsule().strokeBorder(Color(hex: "#FF8FB1"), lineWidth: 1.5))
                            .padding(.top, 64)
                            Spacer()
                        }
                        .transition(.move(edge: .top).combined(with: .opacity))
                        .allowsHitTesting(false)
                    }

                    if hideInterface {
                        Color.clear.contentShape(Rectangle()).onTapGesture { hideInterface = false }
                    } else {
                        if paired, let doc = sourceDocument, let page {
                            let inset = SourceFrame(document: doc, page: page,
                                region: app.sourceRegion(for: f.source_cue, page: page, formula: boardFormula(f)),
                                formula: boardFormula(f) ?? f.source_cue?.excerpt) { openSource() }
                            if case .say = f.prompt {
                                promptOverlay(frame: f)
                                inset.frame(width: geo.size.width * 0.42, height: geo.size.height - 320)
                                    .position(x: geo.size.width * 0.235, y: (geo.size.height - 320) / 2 + 68)
                            } else {
                                HStack(spacing: 12) {
                                    inset.frame(width: geo.size.width * 0.42, height: geo.size.height * 0.72)
                                        .padding(.leading, 22)
                                    promptOverlay(frame: f)
                                }
                            }
                        } else {
                            promptOverlay(frame: f)
                        }
                        VStack { topBar(frame: f); Spacer() }
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height).clipped()
                .offset(x: local.shakeOffset)
                .onChange(of: frameSignature(f)) { _, _ in
                    handleFrameChange(f)
                }
                .onAppear {
                    handleFrameChange(f)
                }
                .onDisappear {
                    local.typingTask?.cancel()
                    local.autoTask?.cancel()
                }
                .task(id: f.upcoming_art) {
                    try? await Task.sleep(nanoseconds: 32_000_000)
                    if !Task.isCancelled { AssetLoader.shared.prefetch(f.upcoming_art ?? []) }
                }
                .background(StageKeys(handle: { handleKey($0, frame: f) }, releaseControl: releaseControl))
            } else {
                Text("未加载剧本").foregroundStyle(.secondary)
            }
        }
        .onChange(of: app.showImportSheet) { _, opened in
            if opened { stopPlayback() }
        }
        .task(id: app.materialURL) {
            sourceDocument = nil
            lastPage = app.frame.flatMap(insetPage) ?? app.frame?.chapter_source_page ?? 1
            guard let url = app.materialURL else { return }
            let doc = await Task.detached(priority: .utility) { PDFDocument(url: url) }.value
            guard !Task.isCancelled else { return }
            if let doc, doc.pageCount > 0 { sourceDocument = doc }
        }
        .sheet(isPresented: $showSource) {
            if let doc = sourceDocument {
                SourceReader(document: doc, name: app.currentEntry?.sourceName ?? "资料原件", page: lastPage, cue: app.frame?.source_cue,
                             setFrame: { app.setSourceFrame($0, page: $1, cue: app.frame?.source_cue) })
            }
        }
        .sheet(isPresented: $showHelp) {
            VStack(alignment: .leading, spacing: 16) {
                Text("播放快捷键").playerFont(.title2, weight: .bold)
                Grid(alignment: .leading, horizontalSpacing: 26, verticalSpacing: 9) {
                    ForEach(Self.keyGuide, id: \.0) { item in
                        GridRow { Text(item.0).monospaced(); Text(item.1) }
                    }
                }
                Button("关闭") { showHelp = false }.keyboardShortcut(.cancelAction)
            }.padding(24)
        }
        .sheet(isPresented: $local.showBacklog) {
            BacklogModalView(entries: app.backlog())
        }
        .sheet(isPresented: $local.showSaveLoad) {
            SaveLoadModalView(isLoadMode: local.saveModalIsLoad)
                .environmentObject(app)
        }
    }

    private func characterLayer(chars: [StageChar], size: CGSize, paired: Bool) -> some View {
        let width = size.width * (paired ? 0.54 : 1)
        let base = min(size.height * 0.94, width * (chars.count >= 3 ? 0.73 : 0.94))
        return ZStack(alignment: .bottom) {
            ForEach(chars) { actor in
                let lane: CGFloat = actor.pos == "left" ? -1 : actor.pos == "right" ? 1 : 0
                let spread: CGFloat = chars.count >= 3 ? 0.295 : 0.212
                CharacterSpriteView(stageChar: actor, profile: app.character(id: actor.char), baseHeight: base)
                    .offset(x: lane * spread * width, y: 20)
                    .zIndex(actor.speaking ? 1 : 0)
                    .transition(.opacity)
            }
        }
        .frame(width: width, height: size.height, alignment: .bottom)
        .frame(width: size.width, alignment: .trailing)
    }

    private func topBar(frame f: RenderFrame) -> some View {
        HStack(spacing: 18) {
            Button { stopPlayback(); app.screen = .home } label: { Label("标题", systemImage: "house") }
            Divider().overlay(Color.white.opacity(0.35)).frame(height: 16)
            Text(f.chapter_title).lineLimit(1).truncationMode(.middle)
            ProgressView(value: Double(f.progress_ratio)).frame(width: 88).tint(Academy.gold)
            Spacer(minLength: 0)
            ForEach(f.affection.sorted(by: {
                $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value
            }).prefix(3), id: \.key) { id, value in
                if let actor = app.character(id: id) {
                    HStack(spacing: 4) {
                        Text(actor.name.split(separator: " ").last.map(String.init) ?? actor.name)
                        Image(systemName: "heart.fill").foregroundStyle(actor.themeColor).font(.system(size: 10))
                        Text("\(value)").monospacedDigit()
                    }.fixedSize()
                }
            }
            Divider().overlay(Color.white.opacity(0.35)).frame(height: 16)
            if sourceDocument != nil {
                Button { openSource() } label: { Label("原件", systemImage: "doc.richtext") }.help("查看原件（P）")
            }
            Button { stopPlayback(); app.screen = .journal(tab: 0) } label: {
                Label("手账 \(f.notes_count)", systemImage: "book.closed")
            }
            Button { stopPlayback(); app.screen = .journal(tab: 1) } label: {
                Label("错题 \(f.wrong_count)", systemImage: "bookmark")
            }
            Button { stopPlayback(); showHelp = true } label: { Image(systemName: "keyboard").font(.system(size: 18)) }
                .help("播放快捷键（?）").accessibilityLabel("播放快捷键")
        }
        .playerFont(size: 13, weight: .medium).lineLimit(1)
        .buttonStyle(.plain).foregroundStyle(.white)
        .padding(.horizontal, 26).frame(height: 50)
        .background(Academy.midnight.opacity(0.84))
        .overlay(alignment: .bottom) { Academy.gold.opacity(0.66).frame(height: 1) }
    }

    @ViewBuilder
    private func promptOverlay(frame f: RenderFrame) -> some View {
        switch f.prompt {
        case .chapter(let title, let subtitle):
            chapterCardOverlay(title: title, subtitle: subtitle)

        case .say(let charId, let speakerName, _):
            VStack {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { primaryAdvanceAction(f) }
                dialogueBox(charId: charId, speakerName: speakerName, frame: f)
            }

        case .note(_, let title, let content, let page):
            noteCardOverlay(title: title, content: content, page: page)

        case .board(let title, let content, let page):
            blackboardOverlay(title: title, content: content, page: page)

        case .quiz(_, let charId, let speakerName, let question, let options, let page, let isBoss):
            quizOverlay(charId: charId, speakerName: speakerName, question: question, options: options, page: page, isBoss: isBoss)

        case .choice(let prompt, let options):
            choiceOverlay(prompt: prompt, options: options)

        case .ending(let result):
            endingOverlay(result: result, frame: f)
        }
    }

    private func chapterCardOverlay(title: String, subtitle: String) -> some View {
        ZStack {
            Color.black.opacity(0.68).ignoresSafeArea()
            VStack(spacing: 14) {
                Text("CHAPTER")
                    .playerFont(.caption, weight: .bold)
                    .tracking(4)
                    .foregroundStyle(Color(hex: "#FFB7CE"))
                Text(title)
                    .playerFont(size: 36, weight: .bold, design: .rounded)
                    .foregroundStyle(.white)
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .playerFont(.title3)
                        .foregroundStyle(.white.opacity(0.82))
                }
                Text("点击任意处或按空格继续")
                    .playerFont(.caption)
                    .foregroundStyle(.white.opacity(0.55))
                    .padding(.top, 16)
            }
            .padding(44)
        }
        .contentShape(Rectangle())
        .onTapGesture { app.step() }
    }

    private func dialogueBox(charId: String?, speakerName: String, frame f: RenderFrame) -> some View {
        let actor = charId.flatMap { app.character(id: $0) }
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Circle().fill(actor?.themeColor ?? Academy.gold).frame(width: 8, height: 8)
                Text(speakerName.isEmpty ? "旁白" : speakerName)
                    .playerFont(size: 18, weight: .bold).foregroundStyle(Academy.gold)
                if let actor {
                    Text(actor.archetype).playerFont(size: 12).foregroundStyle(.white.opacity(0.75))
                }
                Spacer()
                Button { primaryAdvanceAction(f) } label: {
                    AdvanceHint(typing: local.typing)
                        .playerFont(size: 13, weight: .medium).foregroundStyle(Academy.petal)
                }.buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            TypedLine(typing: local.typing)
                .playerFont(size: 20).lineSpacing(6).foregroundStyle(.white)
                .frame(maxWidth: .infinity, alignment: .topLeading).frame(height: 85, alignment: .topLeading)
                .contentShape(Rectangle()).onTapGesture { primaryAdvanceAction(f) }

            HStack(spacing: 6) {
                QuickControlChip(label: "自动", active: local.autoPlay) { toggleAuto(f) }.help("A")
                QuickControlChip(label: "快进", active: local.skipMode) { toggleSkip(f) }.help("Tab")
                QuickControlChip(label: "履历", active: false) { openBacklog() }.help("B")
                QuickControlChip(label: "隐藏", active: false) { stopPlayback(); hideInterface = true }.help("H")
                Spacer()
                QuickControlChip(label: "快存", active: false) { app.quickSave() }.help("F5")
                QuickControlChip(label: "快读", active: false) { stopPlayback(); app.quickLoad() }.help("F9")
                QuickControlChip(label: "存档", active: false) { openSlots(load: false) }.help("S")
                QuickControlChip(label: "读档", active: false) { openSlots(load: true) }.help("L")
                QuickControlChip(label: "导出作品", active: false) { stopPlayback(); app.exportCurrentToWebGAL() }
                    .help("导出 WebGAL 和 Ren’Py 工程")
            }
            .padding(.top, 6)
            .overlay(alignment: .top) { Academy.gold.opacity(0.32).frame(height: 1) }
        }
        .padding(.horizontal, 53).padding(.vertical, 28)
        .background(StoryPanel().opacity(0.94))
        .frame(maxWidth: 1220)
        .padding(.horizontal, 32).padding(.bottom, 18)
    }

    private func noteCardOverlay(title: String, content: String, page: Int) -> some View {
        ZStack {
            Academy.midnight.opacity(0.32).onTapGesture { app.step() }
            ReadingPanel {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Label("已收入手账", systemImage: "bookmark.fill")
                        Spacer()
                        Text("原文第 \(page) 页")
                    }.foregroundStyle(Academy.rose).playerFont(.headline)
                    Text(title).playerFont(size: 24, weight: .bold)
                    Divider().overlay(Academy.gold)
                    Text(content).playerFont(size: 17).lineSpacing(7).textSelection(.enabled)
                    HStack {
                        Spacer()
                        Button("继续剧情") { app.step() }.buttonStyle(AcademyButton(primary: true))
                    }
                }
                .foregroundStyle(Academy.ink)
                .padding(30).background(Academy.paper, in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(Academy.gold).padding(6))
            }
            .frame(maxWidth: 600).padding(.horizontal, 18)
        }
    }

    private func blackboardOverlay(title: String, content: String, page: Int) -> some View {
        ZStack {
            Academy.midnight.opacity(0.4).onTapGesture { app.step() }
            ReadingPanel {
                VStack(spacing: 20) {
                    HStack {
                        Label(title, systemImage: "function").playerFont(.headline)
                        Spacer()
                        Text("原文第 \(page) 页").playerFont(.callout)
                    }.foregroundStyle(Academy.gold)
                    Text(content).font(.system(size: 25, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.white).multilineTextAlignment(.center)
                        .textSelection(.enabled).padding(.vertical, 24)
                    Button("记下来了，继续") { app.step() }.buttonStyle(.borderedProminent)
                }
                .padding(32)
                .background(Color(hex: "#184740"), in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color(hex: "#B78356"), lineWidth: 6))
            }
            .frame(maxWidth: 680).padding(.horizontal, 18)
        }
    }

    private func quizOverlay(
        charId: String, speakerName: String, question: String, options: [String], page: Int, isBoss: Bool
    ) -> some View {
        ZStack {
            Academy.midnight.opacity(0.38)
            ReadingPanel {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 12) {
                        if let actor = app.character(id: charId) { Portrait(actor: actor, size: 46) }
                        VStack(alignment: .leading, spacing: 3) {
                            Text(isBoss ? "章末挑战" : "随堂问答").playerFont(size: 18, weight: .bold)
                            Text(speakerName).playerFont(size: 13).foregroundStyle(Academy.muted)
                        }
                        Spacer()
                        Text("原文第 \(page) 页").foregroundStyle(Academy.rose).playerFont(size: 13, weight: .medium)
                    }
                    Divider().overlay(Academy.gold)
                    Text(question).playerFont(size: 18, weight: .semibold).lineSpacing(5)
                        .fixedSize(horizontal: false, vertical: true)
                    VStack(spacing: 9) {
                        ForEach(options.indices, id: \.self) { index in
                            AnswerRow(index: index, title: options[index]) { app.choose(index) }
                        }
                    }
                }
                .padding(26)
                .foregroundStyle(Academy.ink)
                .background(Academy.paper, in: RoundedRectangle(cornerRadius: 18))
            }
            .frame(maxWidth: 648).padding(.horizontal, 18)
        }
    }

    private func choiceOverlay(prompt: String, options: [String]) -> some View {
        ZStack {
            LinearGradient(colors: [.clear, Academy.midnight.opacity(0.64)], startPoint: .top, endPoint: .bottom)
            ReadingPanel {
                VStack(spacing: 10) {
                    Text(prompt).playerFont(size: 18, weight: .bold)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 22).padding(.vertical, 11)
                        .background(Academy.ink.opacity(0.88), in: RoundedRectangle(cornerRadius: 10))
                        .padding(.bottom, 6)
                    ForEach(options.indices, id: \.self) { idx in
                        Button { app.choose(idx) } label: {
                            HStack(spacing: 15) {
                                Text("0\(idx + 1)").monospacedDigit().foregroundStyle(Academy.gold)
                                Text(options[idx]).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(Academy.gold)
                            }
                            .playerFont(size: 16, weight: .medium)
                            .padding(.horizontal, 54).padding(.vertical, 26)
                            .background(StoryPanel(choice: true).scaleEffect(x: 1, y: 1.16))
                            .contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                }.foregroundStyle(.white)
            }
            .frame(maxWidth: 576).frame(maxHeight: .infinity, alignment: .bottom)
        }
    }

    private func endingOverlay(result: EndingResult, frame f: RenderFrame) -> some View {
        HStack {
            Spacer()
            ReadingPanel {
                VStack(alignment: .leading, spacing: 18) {
                    HStack {
                        Text(result.kind == "reading" ? "阅读完成" : "放课后学习部  /  结局")
                            .playerFont(size: 14, weight: .bold).foregroundStyle(Academy.gold)
                        Spacer()
                        Button { hideInterface = true } label: {
                            Label("看原画", systemImage: "photo")
                        }.buttonStyle(.plain).help("点击画面恢复界面")
                    }
                    Text(result.title).playerFont(size: 25, weight: .bold)
                    Text(result.subtitle).playerFont(size: 16, weight: .medium).foregroundStyle(Academy.petal)
                    Divider().overlay(Academy.gold)
                    ForEach(result.epilogue.indices, id: \.self) { i in
                        Text(result.epilogue[i]).playerFont(size: 15).lineSpacing(4)
                    }
                    HStack(spacing: 12) {
                        StatBadge(title: "答对", value: "\(result.correct) 题")
                        StatBadge(title: "答错", value: "\(result.wrong) 题")
                        StatBadge(title: "正确率", value: result.correct + result.wrong == 0 ? "未测验" : "\(Int((result.accuracy * 100).rounded()))%")
                        StatBadge(title: "手账", value: "\(f.notes_count) 张")
                    }
                    HStack(spacing: 14) {
                        if f.wrong_count > 0 {
                            Button("复习错题") { app.screen = .journal(tab: 1) }
                        }
                        Button("翻阅手账") { app.screen = .journal(tab: 0) }
                        Button("导出作品") { app.exportCurrentToWebGAL() }
                        Button("返回标题") { app.screen = .home }
                    }.buttonStyle(.bordered).controlSize(.large).environment(\.colorScheme, .dark)
                }
                .foregroundStyle(.white).padding(30)
                .background(Academy.midnight.opacity(0.92), in: RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Academy.gold.opacity(0.75)))
            }.frame(maxWidth: 550)
        }.padding(.horizontal, 46)
    }

    private static let keyGuide = [
        ("Space / Return / →", "补全台词或继续"), ("1–9", "选择对应选项"),
        ("A", "自动播放"), ("Tab / 按住 Control", "切换快进 / 临时快进"),
        ("B / Page Up", "对话履历"), ("H", "隐藏或显示界面"),
        ("S / L", "存档 / 读档"), ("F5 / F9", "快速存档 / 读档"),
        ("P", "查看资料原件"), ("?", "播放快捷键")
    ]

    private func boardFormula(_ f: RenderFrame) -> String? {
        if case .board(_, let content, _) = f.prompt { return content }
        return nil
    }

    private func insetPage(_ f: RenderFrame) -> Int? {
        if let cue = f.source_cue { return cue.page }
        switch f.prompt {
        case .chapter: return f.chapter_source_page
        case .board(_, _, let page), .note(_, _, _, let page): return page
        default: return nil
        }
    }

    private func stopPlayback() {
        local.autoTask?.cancel()
        local.autoPlay = false
        local.skipMode = false
        holdingControl = false
    }

    private func openSource() {
        guard sourceDocument != nil else { return }
        stopPlayback()
        showSource = true
    }

    private func openBacklog() { stopPlayback(); local.showBacklog = true }

    private func openSlots(load: Bool) {
        stopPlayback()
        local.saveModalIsLoad = load
        local.showSaveLoad = true
    }

    private func canAdvance(_ f: RenderFrame) -> Bool {
        switch f.prompt {
        case .quiz, .choice, .ending: return false
        default: return true
        }
    }

    private func toggleAuto(_ f: RenderFrame) {
        guard canAdvance(f) else { return }
        let start = !local.autoPlay
        stopPlayback()
        local.autoPlay = start
        if start { scheduleAutoIfNeeded(f) }
    }

    private func toggleSkip(_ f: RenderFrame) {
        guard canAdvance(f) else { return }
        let start = !local.skipMode
        stopPlayback()
        local.skipMode = start
        if start { triggerSkipStep(f) }
    }

    private func releaseControl() {
        if holdingControl { stopPlayback() }
    }

    private func handleKey(_ event: NSEvent, frame f: RenderFrame) -> Bool {
        guard !local.showBacklog, !local.showSaveLoad, !showSource, !showHelp,
              !app.showImportSheet, !app.isGenerating else { return false }
        let flags = event.modifierFlags
        if event.type == .flagsChanged {
            if !flags.contains(.control) { releaseControl() }
            else if [59, 62].contains(event.keyCode), !hideInterface, !local.skipMode,
                    flags.intersection([.command, .option, .shift]).isEmpty, canAdvance(f) {
                toggleSkip(f)
                holdingControl = true
            }
            return false
        }
        guard flags.intersection([.command, .option, .control]).isEmpty else { return false }
        let key = event.charactersIgnoringModifiers?.lowercased() ?? ""
        if event.isARepeat { return false }
        if hideInterface {
            if key == "h" || [49, 53, 36].contains(event.keyCode) { hideInterface = false; return true }
            return false
        }
        switch event.keyCode {
        case 36, 49, 76, 124: primaryAdvanceAction(f)
        case 48: toggleSkip(f)
        case 96: app.quickSave()
        case 101: stopPlayback(); app.quickLoad()
        case 116: openBacklog()
        default:
            switch key {
            case "a": toggleAuto(f)
            case "b": openBacklog()
            case "h": stopPlayback(); hideInterface = true
            case "s": openSlots(load: false)
            case "l": openSlots(load: true)
            case "p": openSource()
            case "?": stopPlayback(); showHelp = true
            default:
                guard let n = Int(key), (1...9).contains(n) else { return false }
                pickOptionIfInteractive(f, n - 1)
            }
        }
        return true
    }

    private func frameSignature(_ f: RenderFrame) -> String {
        switch f.prompt {
        case .say(let c, _, let t): return "say:\(c ?? ""):\(t):\(f.progress_ratio)"
        case .chapter(let t, _): return "ch:\(t):\(f.progress_ratio)"
        case .note(let id, _, _, _): return "note:\(id)"
        case .board(let t, let c, _): return "board:\(t):\(c)"
        case .quiz(let id, _, _, _, _, _, _): return "quiz:\(id)"
        case .choice(let p, _): return "choice:\(p):\(f.progress_ratio)"
        case .ending(let r): return "end:\(r.title)"
        }
    }

    private func handleFrameChange(_ f: RenderFrame) {
        local.typingTask?.cancel()
        local.autoTask?.cancel()

        if let page = insetPage(f) { lastPage = page }
        if case .quiz(_, _, _, _, _, let page, _) = f.prompt { lastPage = page }
        if case .say = f.prompt, lastPage == 1, let start = f.chapter_source_page { lastPage = start }
        local.typing.isTyping = false

        if let eff = f.effect {
            switch eff {
            case "shake": triggerShake()
            case "flash": triggerFlash()
            case "sparkle": triggerSparkle()
            default: break
            }
        }

        if let toast = f.affection_toast {
            withAnimation { local.showToast = toast }
            Task {
                try? await Task.sleep(nanoseconds: 1_800_000_000)
                withAnimation { local.showToast = nil }
            }
        }

        switch f.prompt {
        case .say(_, _, let text):
            local.typing.fullText = text
            if local.skipMode {
                local.typing.displayedText = text
                local.typing.isTyping = false
                triggerSkipStep(f)
            } else {
                startTypewriter(text: text, frame: f)
            }
        case .quiz, .choice, .ending:
            stopPlayback()
        default:
            if local.skipMode {
                triggerSkipStep(f)
            } else { scheduleAutoIfNeeded(f) }
        }
    }

    private func startTypewriter(text: String, frame f: RenderFrame) {
        local.typing.displayedText = ""
        local.typing.isTyping = true
        let chars = Array(text)
        let cps = max(12.0, app.settings.textSpeed)
        let nsPerChar = UInt64(1_000_000_000.0 / cps)

        local.typingTask = Task {
            for idx in 0..<chars.count {
                if Task.isCancelled { return }
                local.typing.displayedText.append(chars[idx])
                try? await Task.sleep(nanoseconds: nsPerChar)
            }
            guard !Task.isCancelled else { return }
            local.typing.isTyping = false
            scheduleAutoIfNeeded(f)
        }
    }

    private func scheduleAutoIfNeeded(_ f: RenderFrame) {
        guard local.autoPlay else { return }
        if canAdvance(f), !local.typing.isTyping {
            local.autoTask?.cancel()
            let delayNs = UInt64(max(0.6, app.settings.autoDelay) * 1_000_000_000.0)
            local.autoTask = Task {
                try? await Task.sleep(nanoseconds: delayNs)
                if !Task.isCancelled && local.autoPlay {
                    app.step()
                }
            }
        }
    }

    private func triggerSkipStep(_ f: RenderFrame) {
        guard local.skipMode else { return }
        local.autoTask = Task {
            try? await Task.sleep(nanoseconds: 95_000_000)
            if !Task.isCancelled && local.skipMode {
                app.step()
            }
        }
    }

    private func primaryAdvanceAction(_ f: RenderFrame) {
        switch f.prompt {
        case .say:
            if local.typing.isTyping {
                local.typingTask?.cancel()
                local.typing.displayedText = local.typing.fullText
                local.typing.isTyping = false
                scheduleAutoIfNeeded(f)
            } else {
                app.step()
            }
        case .chapter, .note, .board:
            app.step()
        default:
            break
        }
    }

    private func pickOptionIfInteractive(_ f: RenderFrame, _ idx: Int) {
        switch f.prompt {
        case .quiz(_, _, _, _, let opts, _, _) where idx < opts.count:
            app.choose(idx)
        case .choice(_, let opts) where idx < opts.count:
            app.choose(idx)
        default:
            break
        }
    }

    private func triggerShake() {
        Task {
            for dx in [-14.0, 14.0, -9.0, 9.0, -4.0, 0.0] {
                withAnimation(.linear(duration: 0.045)) { local.shakeOffset = CGFloat(dx) }
                try? await Task.sleep(nanoseconds: 45_000_000)
            }
        }
    }

    private func triggerFlash() {
        local.flashOpacity = 0.75
        withAnimation(.easeOut(duration: 0.45)) { local.flashOpacity = 0 }
    }

    private func triggerSparkle() {
        local.showSparkle = true
        Task {
            try? await Task.sleep(nanoseconds: 850_000_000)
            local.showSparkle = false
        }
    }
}

/// Keep short prompts centered, with scrolling reserved for overflowing source material.
private struct ReadingPanel<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        ViewThatFits(in: .vertical) {
            content().fixedSize(horizontal: false, vertical: true)
            ScrollView { content().fixedSize(horizontal: false, vertical: true) }
        }
        .padding(.top, 68).padding(.bottom, 28)
    }
}

private struct QuickControlChip: View {
    let label: String
    let active: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .playerFont(size: 13, weight: .semibold)
                .padding(.horizontal, 11)
                .padding(.vertical, 4)
                .background(active ? Academy.gold : Color.white.opacity(0.075), in: RoundedRectangle(cornerRadius: 6))
                .foregroundStyle(active ? Academy.midnight : Color.white)
        }
        .buttonStyle(.plain)
    }
}

private struct StatBadge: View {
    let title: String
    let value: String
    var body: some View {
        VStack(spacing: 4) {
            Text(value).playerFont(.title3, weight: .bold).foregroundStyle(.white)
            Text(title).playerFont(.caption2).foregroundStyle(.white.opacity(0.7))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
    }
}

private struct SparkleEffectOverlay: View {
    var body: some View {
        ZStack {
            ForEach(0..<12, id: \.self) { i in
                Image(systemName: "sparkle")
                    .font(.system(size: CGFloat(14 + (i % 4) * 8)))
                    .foregroundStyle(Color(hex: "#FFE699").opacity(0.85))
                    .offset(
                        x: CGFloat((i * 97 % 620) - 310),
                        y: CGFloat((i * 61 % 340) - 200)
                    )
            }
        }
        .transition(.opacity)
    }
}
