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
    var body: some View { Text(typing.displayedText) }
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

                    if f.active_cg == nil {
                        characterLayer(chars: f.chars, width: geo.size.width)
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
                        HStack(spacing: 0) {
                            if let doc = sourceDocument, let page = insetPage(f), (1...doc.pageCount).contains(page) {
                                SourceFrame(document: doc, page: page, region: app.sourceRegion(for: f.source_cue, page: page, formula: boardFormula(f)),
                                            formula: boardFormula(f) ?? f.source_cue?.excerpt) { openSource() }
                                    .frame(width: geo.size.width * 0.43, height: geo.size.height * 0.62)
                                    .padding(.leading, 24)
                            }
                            promptOverlay(frame: f)
                        }
                        VStack { topBar(frame: f); Spacer() }
                    }
                }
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

    private func characterLayer(chars: [StageChar], width: CGFloat) -> some View {
        ZStack(alignment: .bottom) {
            ForEach(chars) { sc in
                let xOffset: CGFloat = {
                    switch sc.pos {
                    case "left": return -width * 0.24
                    case "right": return width * 0.24
                    default: return 0
                    }
                }()
                CharacterSpriteView(stageChar: sc, profile: app.character(id: sc.char))
                    .offset(x: xOffset, y: 24)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    }

    private func topBar(frame f: RenderFrame) -> some View {
        HStack(spacing: 12) {
            Button {
                local.autoPlay = false
                local.skipMode = false
                app.screen = .home
            } label: {
                Label("标题", systemImage: "house.fill")
                    .playerFont(.caption, weight: .bold)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(.black.opacity(0.45), in: Capsule())
                    .foregroundStyle(.white)
            }
            .buttonStyle(.plain)

            HStack(spacing: 10) {
                Text(f.chapter_title)
                    .playerFont(.caption, weight: .semibold)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                ProgressView(value: Double(f.progress_ratio))
                    .frame(width: 90)
                    .tint(Color(hex: "#FF8FB1"))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.black.opacity(0.42), in: Capsule())

            Spacer()

            if sourceDocument != nil {
                Button { openSource() } label: { Label("原件", systemImage: "doc.richtext") }
                    .help("查看材料原件（P）")
            }
            Button { stopPlayback(); showHelp = true } label: { Image(systemName: "keyboard") }
                .help("播放快捷键（?）")
                .accessibilityLabel("播放快捷键")

            HStack(spacing: 8) {
                ForEach(f.affection.sorted(by: { $0.value > $1.value }).prefix(3), id: \.key) { cid, val in
                    let p = app.character(id: cid)
                    HStack(spacing: 4) {
                        Circle().fill(p?.themeColor ?? .pink).frame(width: 8, height: 8)
                        Text("\(p?.name.prefix(2) ?? Substring(cid)) ♥\(val)")
                            .playerFont(.caption2, weight: .bold)
                            .foregroundStyle(.white)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.black.opacity(0.42), in: Capsule())

            Button {
                local.autoPlay = false
                app.screen = .journal(tab: 0)
            } label: {
                Label("手账 \(f.notes_count)", systemImage: "book.closed.fill")
                    .playerFont(.caption, weight: .bold)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(Color(hex: "#4C9BE8").opacity(0.85), in: Capsule())
                    .foregroundStyle(.white)
            }
            .buttonStyle(.plain)

            Button {
                local.autoPlay = false
                app.screen = .journal(tab: 1)
            } label: {
                Label("错题 \(f.wrong_count)", systemImage: "exclamationmark.bubble.fill")
                    .playerFont(.caption, weight: .bold)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(
                        (f.wrong_count > 0 ? Color(hex: "#E86F51") : Color.gray.opacity(0.55)),
                        in: Capsule()
                    )
                    .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 18)
        .padding(.top, 14)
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
        let theme = charId.flatMap { app.character(id: $0)?.themeColor } ?? Color(hex: "#FF8FB1")

        return VStack(alignment: .leading, spacing: 0) {
            if !speakerName.isEmpty {
                HStack(spacing: 8) {
                    Circle().fill(theme).frame(width: 10, height: 10)
                    Text(speakerName)
                        .playerFont(.headline, weight: .bold)
                        .foregroundStyle(.white)
                    if let arch = charId.flatMap({ app.character(id: $0)?.archetype }) {
                        Text(arch)
                            .playerFont(.caption2)
                            .foregroundStyle(.white.opacity(0.75))
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 7)
                .background(
                    LinearGradient(colors: [theme.opacity(0.9), theme.opacity(0.65)], startPoint: .leading, endPoint: .trailing),
                    in: RoundedRectangle(cornerRadius: 12)
                )
                .shadow(color: .black.opacity(0.25), radius: 6, y: 2)
                .padding(.leading, 22)
                .offset(y: 10)
                .zIndex(2)
            }

            VStack(alignment: .leading, spacing: 12) {
                TypedLine(typing: local.typing)
                    .playerFont(size: 20, weight: .regular)
                    .lineSpacing(7)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 86, alignment: .topLeading)
                    .padding(.top, speakerName.isEmpty ? 6 : 14)

                HStack(spacing: 10) {
                    QuickControlChip(label: "Auto", active: local.autoPlay) {
                        toggleAuto(f)
                    }
                    QuickControlChip(label: "Skip", active: local.skipMode) { toggleSkip(f) }
                    QuickControlChip(label: "Backlog", active: false) { openBacklog() }
                    QuickControlChip(label: "Q.Save", active: false) { app.quickSave() }
                    QuickControlChip(label: "Q.Load", active: false) { stopPlayback(); app.quickLoad() }
                    QuickControlChip(label: "Save", active: false) { openSlots(load: false) }
                    QuickControlChip(label: "Load", active: false) { openSlots(load: true) }
                    QuickControlChip(label: "导出 WebGAL", active: false) {
                        stopPlayback()
                        app.exportCurrentToWebGAL()
                    }

                    Spacer()

                    AdvanceHint(typing: local.typing)
                        .playerFont(.caption, weight: .bold)
                        .foregroundStyle(Color(hex: "#FFD6E0"))
                }
            }
            .padding(.horizontal, 26)
            .padding(.vertical, 18)
            .background(
                RoundedRectangle(cornerRadius: 20)
                    .fill(Color(hex: "#141826").opacity(0.84))
                    .overlay(
                        RoundedRectangle(cornerRadius: 20)
                            .strokeBorder(theme.opacity(0.6), lineWidth: 1.5)
                    )
            )
            .contentShape(Rectangle())
            .onTapGesture { primaryAdvanceAction(f) }
        }
        .padding(.horizontal, 36)
        .padding(.bottom, 22)
    }

    private func noteCardOverlay(title: String, content: String, page: Int) -> some View {
        ZStack {
            Color.black.opacity(0.45).ignoresSafeArea()
                .onTapGesture { app.step() }

            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Label("知识手账 · 新收录", systemImage: "bookmark.fill")
                        .playerFont(.subheadline, weight: .bold)
                        .foregroundStyle(Color(hex: "#F5C451"))
                    Spacer()
                    Text("原文第 \(page) 页")
                        .font(.caption.monospaced())
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(.white.opacity(0.14), in: Capsule())
                        .foregroundStyle(.white.opacity(0.9))
                }
                Text(title)
                    .playerFont(.title2, weight: .bold)
                    .foregroundStyle(.white)
                Divider().overlay(.white.opacity(0.2))
                Text(content)
                    .playerFont(.body)
                    .lineSpacing(6)
                    .foregroundStyle(.white.opacity(0.92))
                HStack {
                    Spacer()
                    Button("收入手账并继续（空格）") { app.step() }
                        .buttonStyle(.borderedProminent)
                        .tint(Color(hex: "#8EC9E8"))
                }
            }
            .padding(26)
            .frame(maxWidth: 620)
            .background(Color(hex: "#1A2238").opacity(0.95), in: RoundedRectangle(cornerRadius: 20))
            .overlay(
                RoundedRectangle(cornerRadius: 20)
                    .strokeBorder(Color(hex: "#8EC9E8").opacity(0.8), lineWidth: 2)
            )
            .shadow(radius: 24)
        }
    }

    private func blackboardOverlay(title: String, content: String, page: Int) -> some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
                .onTapGesture { app.step() }

            VStack(spacing: 18) {
                HStack {
                    Label("黑板板书 · \(title)", systemImage: "function")
                        .playerFont(.headline)
                        .foregroundStyle(Color(hex: "#FFE082"))
                    Spacer()
                    Text("P.\(page)")
                        .font(.caption.monospaced())
                        .foregroundStyle(.white.opacity(0.75))
                }
                Text(content)
                    .font(.system(size: 28, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .padding(.vertical, 28)
                    .frame(maxWidth: .infinity)
                Button("记下来了，继续") { app.step() }
                    .buttonStyle(.borderedProminent)
                    .tint(Color(hex: "#7BC67E"))
            }
            .padding(32)
            .frame(maxWidth: 680)
            .background(Color(hex: "#1E4631"), in: RoundedRectangle(cornerRadius: 18))
            .overlay(
                RoundedRectangle(cornerRadius: 18)
                    .strokeBorder(Color(hex: "#A67C52"), lineWidth: 8)
            )
            .shadow(radius: 28)
        }
    }

    private func quizOverlay(
        charId: String,
        speakerName: String,
        question: String,
        options: [String],
        page: Int,
        isBoss: Bool
    ) -> some View {
        let theme = app.character(id: charId)?.themeColor ?? Color.orange
        return ZStack {
            Color.black.opacity(0.42).ignoresSafeArea()

            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text(isBoss ? "⚡ BOSS 压轴题" : "✦ 知识问答")
                        .playerFont(.caption, weight: .bold)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(isBoss ? Color(hex: "#E63946") : theme, in: Capsule())
                        .foregroundStyle(.white)
                    Text("出题人：\(speakerName)")
                        .playerFont(.subheadline, weight: .semibold)
                        .foregroundStyle(.white.opacity(0.9))
                    Spacer()
                    Text("依据原文 P.\(page)")
                        .font(.caption.monospaced())
                        .foregroundStyle(.white.opacity(0.7))
                }

                Text(question)
                    .playerFont(.title3, weight: .bold)
                    .lineSpacing(5)
                    .foregroundStyle(.white)

                VStack(spacing: 10) {
                    ForEach(Array(options.enumerated()), id: \.offset) { idx, opt in
                        Button {
                            app.choose(idx)
                        } label: {
                            HStack(spacing: 12) {
                                Text("\(idx + 1)")
                                    .playerFont(.caption, weight: .bold)
                                    .frame(width: 26, height: 26)
                                    .background(theme.opacity(0.85), in: Circle())
                                    .foregroundStyle(.white)
                                Text(opt)
                                    .playerFont(.body)
                                    .foregroundStyle(.white)
                                    .multilineTextAlignment(.leading)
                                Spacer()
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                            .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .strokeBorder(.white.opacity(0.25), lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(26)
            .frame(maxWidth: 700)
            .background(Color(hex: "#15192B").opacity(0.94), in: RoundedRectangle(cornerRadius: 22))
            .overlay(
                RoundedRectangle(cornerRadius: 22)
                    .strokeBorder((isBoss ? Color(hex: "#FF6B6B") : theme).opacity(0.85), lineWidth: 2)
            )
            .shadow(radius: 26)
        }
    }

    private func choiceOverlay(prompt: String, options: [String]) -> some View {
        ZStack {
            Color.black.opacity(0.35).ignoresSafeArea()
            VStack(spacing: 14) {
                Text(prompt)
                    .playerFont(.title3, weight: .bold)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 10)
                    .background(Color.black.opacity(0.68), in: Capsule())

                ForEach(Array(options.enumerated()), id: \.offset) { idx, label in
                    Button {
                        app.choose(idx)
                    } label: {
                        HStack {
                            Text("♥ \(idx + 1)")
                                .playerFont(.caption, weight: .bold)
                                .foregroundStyle(Color(hex: "#FF8FB1"))
                            Text(label)
                                .playerFont(.headline)
                                .foregroundStyle(.white)
                            Spacer()
                        }
                        .padding(.horizontal, 24)
                        .padding(.vertical, 15)
                        .frame(maxWidth: 560)
                        .background(Color(hex: "#1B1E32").opacity(0.9), in: RoundedRectangle(cornerRadius: 14))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14)
                                .strokeBorder(Color(hex: "#FF8FB1").opacity(0.75), lineWidth: 1.5)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func endingOverlay(result: EndingResult, frame f: RenderFrame) -> some View {
        let heroine = app.character(id: result.heroine_id)
        return ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()

            VStack(spacing: 18) {
                Text(result.kind == "reading" ? "阅读完成" : result.kind == "good" ? "★ TRUE / GOOD END ★" : result.kind == "normal" ? "✦ NORMAL END ✦" : "✎ REMEDIAL END ✎")
                    .playerFont(.caption, weight: .bold)
                    .tracking(3)
                    .foregroundStyle(Color(hex: "#FFD66B"))

                Text(result.title)
                    .playerFont(size: 32, weight: .heavy, design: .rounded)
                    .foregroundStyle(.white)

                Text(result.subtitle)
                    .playerFont(.headline)
                    .foregroundStyle(heroine?.themeColor ?? Color(hex: "#FFB7CE"))

                VStack(alignment: .leading, spacing: 10) {
                    ForEach(result.epilogue, id: \.self) { line in
                        Text(line)
                            .playerFont(.body)
                            .lineSpacing(5)
                            .foregroundStyle(.white.opacity(0.92))
                    }
                }
                .padding(20)
                .frame(maxWidth: 640, alignment: .leading)
                .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))

                HStack(spacing: 24) {
                    StatBadge(title: "答题正确", value: "\(result.correct) 题")
                    StatBadge(title: "答错待刷", value: "\(result.wrong) 题")
                    StatBadge(title: "正确率", value: result.correct + result.wrong == 0 ? "未测验" : "\(Int(result.accuracy * 100))%")
                    StatBadge(title: "收录手账", value: "\(f.notes_count) 张")
                }

                HStack(spacing: 14) {
                    if f.wrong_count > 0 {
                        Button("进入错题本复仇") { app.screen = .journal(tab: 1) }
                            .buttonStyle(.borderedProminent)
                            .tint(Color(hex: "#E86F51"))
                    }
                    Button("翻阅知识手账") { app.screen = .journal(tab: 0) }
                        .buttonStyle(.borderedProminent)
                        .tint(Color(hex: "#4C9BE8"))
                    Button("导出 WebGAL 工程") { app.exportCurrentToWebGAL() }
                        .buttonStyle(.bordered)
                    Button("返回标题画面") { app.screen = .home }
                        .buttonStyle(.bordered)
                }
            }
            .padding(32)
            .frame(maxWidth: 740)
            .background(Color(hex: "#121524").opacity(0.92), in: RoundedRectangle(cornerRadius: 26))
            .overlay(
                RoundedRectangle(cornerRadius: 26)
                    .strokeBorder((heroine?.themeColor ?? .pink).opacity(0.75), lineWidth: 2)
            )
        }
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

private struct QuickControlChip: View {
    let label: String
    let active: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .playerFont(.caption2, weight: .bold)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(active ? Color(hex: "#FF7AA2") : Color.white.opacity(0.12), in: Capsule())
                .foregroundStyle(.white)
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
