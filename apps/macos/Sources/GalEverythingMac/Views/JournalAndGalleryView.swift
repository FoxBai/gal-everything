import SwiftUI

struct JournalAndGalleryView: View {
    @EnvironmentObject var app: AppState
    @State private var tab: Int
    @State private var notes: [CollectedNote] = []
    @State private var wrong: [WrongQuizRecord] = []
    @State private var feedback: [String: Bool] = [:]
    @State private var query = ""
    @State private var onlyPending = false
    @State private var artwork: GalleryItem?

    init(initialTab: Int) {
        _tab = State(initialValue: initialTab)
    }

    private var playing: Bool { app.frame != nil }
    private var needle: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private func matches(_ fields: String...) -> Bool {
        needle.isEmpty || fields.contains { $0.localizedCaseInsensitiveContains(needle) }
    }

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: playing ? "学习手账" : "星见学园", back: playing ? "返回剧情" : "返回标题") {
                app.screen = playing ? .stage : .home
            }
            HStack(spacing: 24) {
                if playing {
                    section("知识卡", index: 0, count: notes.count)
                    section("错题本", index: 1, count: wrong.count)
                }
                section("人物档案", index: 2, count: app.characters.count)
                section("结局鉴赏", index: 3, count: unlocked.count)
                Spacer()
                if tab == 1 {
                    Toggle("仅看未掌握", isOn: $onlyPending).toggleStyle(.checkbox)
                }
                if tab < 2 {
                    TextField("搜索章节、内容或页码", text: $query)
                        .textFieldStyle(.roundedBorder).frame(width: 212)
                }
            }
            .padding(.horizontal, 32).frame(height: 64)
            Divider()
            ScrollView {
                Group {
                    switch tab {
                    case 0: notebook
                    case 1: mistakes
                    case 2: profiles
                    default: gallery
                    }
                }
                .padding(.horizontal, 32).padding(.vertical, 24)
                .frame(maxWidth: 1440)
                .frame(maxWidth: .infinity)
            }.id(tab)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear {
            notes = app.notes()
            wrong = app.wrongQuizzes()
        }
        .sheet(item: $artwork) { item in
            GalleryArtwork(item: item, expanded: true)
                .frame(width: min(1000, (NSScreen.main?.visibleFrame.width ?? 1200) - 80),
                       height: min(600, (NSScreen.main?.visibleFrame.height ?? 760) - 88))
                .background(Academy.midnight)
                .overlay(alignment: .topTrailing) {
                    Button("关闭") { artwork = nil }.keyboardShortcut(.cancelAction).padding()
                }
        }
    }

    private func section(_ title: String, index: Int, count: Int) -> some View {
        Button { tab = index; query = "" } label: {
            HStack(spacing: 7) {
                Text(title).playerFont(size: 15, weight: .bold)
                Text("\(count)").monospacedDigit().foregroundStyle(.secondary)
            }
            .padding(.vertical, 12)
            .overlay(alignment: .bottom) {
                if tab == index { Capsule().fill(Color.accentColor).frame(height: 3) }
            }
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityAddTraits(tab == index ? .isSelected : [])
    }

    @ViewBuilder private var notebook: some View {
        let results = notes.filter { matches($0.title, $0.content, $0.chapter_title, String($0.page)) }
        if results.isEmpty {
            empty(notes.isEmpty ? "还没有知识卡" : "没有匹配的知识卡",
                  notes.isEmpty ? "剧情中出现的定义和易错点会自动收在这里。" : "换个关键词或页码试试。")
        } else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 304), spacing: 18, alignment: .top)], spacing: 18) {
                ForEach(results) { n in
                    VStack(alignment: .leading, spacing: 13) {
                        HStack {
                            Image(systemName: "bookmark.fill")
                            Text(n.chapter_title).lineLimit(1).truncationMode(.middle)
                            Spacer()
                            Text("P. \(n.page)").monospacedDigit()
                        }.playerFont(size: 13, weight: .medium).foregroundStyle(Academy.rose)
                        Text(n.title).playerFont(size: 19, weight: .bold)
                        Rectangle().fill(Academy.gold.opacity(0.65)).frame(height: 1)
                        Text(n.content).playerFont(size: 15).lineSpacing(6)
                            .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                    }
                    .foregroundStyle(Academy.ink)
                    .padding(21)
                    .frame(maxWidth: .infinity, minHeight: 196, alignment: .topLeading)
                    .background(Academy.paper, in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(Academy.gold.opacity(0.58)).padding(5))
                    .shadow(color: Academy.ink.opacity(0.055), radius: 6, y: 3)
                }
            }
        }
    }

    @ViewBuilder private var mistakes: some View {
        let results = wrong.filter { (!onlyPending || !app.annotations.mastered.contains($0.id)) &&
            matches($0.chapter_title, $0.question, $0.options.joined(separator: " "), $0.explain, String($0.page)) }
        if results.isEmpty {
            empty(wrong.isEmpty ? "还没有错题" : "当前筛选下没有错题",
                  wrong.isEmpty ? "答错的题会收在这里，随时可以回来练习。" : "可以关闭筛选或清空搜索。")
        } else {
            LazyVStack(spacing: 18) {
                ForEach(results) { item in
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text(item.chapter_title)
                            Text("· 原文第 \(item.page) 页")
                            Spacer()
                            if app.annotations.mastered.contains(item.id) {
                                Label("已掌握", systemImage: "checkmark.circle.fill")
                            }
                        }.playerFont(size: 13, weight: .semibold).foregroundStyle(Academy.rose)
                        Text(item.question).playerFont(size: 18, weight: .bold).lineSpacing(5)
                        ForEach(item.options.indices, id: \.self) { index in
                            AnswerRow(index: index, title: item.options[index]) {
                                let correct = index == item.answer
                                feedback[item.id] = correct
                                if correct { app.masterQuiz(item.id) }
                            }
                        }
                        if let correct = feedback[item.id] {
                            Text((correct ? "答对了。 " : "再试一次。 ") + item.explain)
                                .playerFont(size: 15, weight: .medium).lineSpacing(4)
                                .foregroundStyle(correct ? Color(hex: "#126256") : Academy.rose)
                        }
                    }
                    .foregroundStyle(Academy.ink).padding(26)
                    .background(Academy.paper, in: RoundedRectangle(cornerRadius: 16))
                }
            }.frame(maxWidth: 880)
        }
    }

    private func empty(_ title: String, _ text: String) -> some View {
        ContentUnavailableView(title, systemImage: "book.closed", description: Text(text)).padding(.top, 100)
    }

    private var profiles: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 4), spacing: 16) {
            ForEach(app.characters) { actor in
                ProfileCard(actor: actor)
            }
        }
    }

    private var unlocked: Set<String> { Set(app.library.flatMap(\.unlockedEndings)) }

    private var gallery: some View {
        let items = app.heroines.map { GalleryItem(id: $0.ending_cg, title: $0.ending_title, name: $0.name) } + [
            GalleryItem(id: "end_normal", title: "学习部全员合照", name: "普通结局"),
            GalleryItem(id: "end_remedial", title: "暑假特别强化班", name: "补习结局")
        ]
        let available = unlocked
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 275), spacing: 16)], spacing: 20) {
            ForEach(items) { item in
                let open = available.contains(item.id)
                Button { artwork = item } label: {
                    VStack(alignment: .leading, spacing: 9) {
                        Rectangle().fill(Academy.ink).aspectRatio(16 / 9, contentMode: .fit)
                            .overlay {
                                if open {
                                    GalleryArtwork(item: item, expanded: false)
                                } else {
                                    Label("尚未解锁", systemImage: "lock").foregroundStyle(Academy.gold)
                                }
                            }.clipShape(RoundedRectangle(cornerRadius: 12))
                        Text(open ? "\(item.name) · \(item.title)" : item.name)
                            .playerFont(size: 15, weight: .medium)
                    }
                }.buttonStyle(.plain).disabled(!open)
            }
        }
    }
}

private struct ProfileCard: View {
    @ObservedObject private var art = AssetLoader.shared
    let actor: CharacterProfile

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            LinearGradient(colors: [actor.themeColor.opacity(0.48), actor.themeColor.opacity(0.1)],
                           startPoint: .topTrailing, endPoint: .bottomLeading)
                .frame(height: 118)
                .overlay(alignment: .topTrailing) {
                    if let image = art.portrait(actor.id) {
                        Image(nsImage: image).resizable().scaledToFit().frame(height: 300)
                            .offset(x: 32, y: -10)
                    }
                }
                .clipped()
                .overlay(alignment: .leading) {
                    VStack(alignment: .leading, spacing: 7) {
                        Text(actor.name).playerFont(size: 18, weight: .bold)
                        Text(actor.grade).playerFont(size: 12)
                        Text("\(actor.height_cm) cm").playerFont(size: 12)
                    }.padding(.leading, 16)
                }
            VStack(alignment: .leading, spacing: 6) {
                Text(actor.archetype).playerFont(size: 14, weight: .semibold)
                Text(actor.role_label).playerFont(size: 13).foregroundStyle(Academy.muted)
                Text("「\(actor.tagline)」").playerFont(size: 13).lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }.padding(15)
        }
        .foregroundStyle(Academy.ink)
        .frame(maxWidth: .infinity, minHeight: 252, alignment: .topLeading)
        .background(Academy.paper)
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }
}

private struct GalleryItem: Identifiable {
    let id: String
    let title: String
    let name: String
}

private struct GalleryArtwork: View {
    @ObservedObject private var art = AssetLoader.shared
    let item: GalleryItem
    let expanded: Bool

    var body: some View {
        if let image = art.cgImage(id: item.id) {
            Image(nsImage: image).resizable().aspectRatio(contentMode: expanded ? .fit : .fill)
                .accessibilityLabel(item.title)
        } else {
            Text("未找到插画 · \(item.title)").foregroundStyle(.white)
        }
    }
}
