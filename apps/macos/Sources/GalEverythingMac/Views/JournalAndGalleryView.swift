import SwiftUI

private final class JournalLocalState: ObservableObject {
    @Published var notes: [CollectedNote] = []
    @Published var wrongQuizzes: [WrongQuizRecord] = []
    @Published var selectedTab: Int
    @Published var retryFeedback: [String: Bool] = [:]

    init(initialTab: Int) {
        self.selectedTab = initialTab
    }
}

struct JournalAndGalleryView: View {
    @EnvironmentObject var app: AppState
    @StateObject private var local: JournalLocalState

    init(initialTab: Int) {
        _local = StateObject(wrappedValue: JournalLocalState(initialTab: initialTab))
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button {
                    app.screen = app.frame != nil ? .stage : .home
                } label: {
                    Label(app.frame != nil ? "返回剧情" : "返回标题", systemImage: "chevron.left")
                }
                .buttonStyle(.bordered)

                Spacer()

                Picker("", selection: $local.selectedTab) {
                    Text("知识手账 (\(local.notes.count))").tag(0)
                    Text("错题本 (\(local.wrongQuizzes.count))").tag(1)
                    Text("人物档案 & 鉴赏室").tag(2)
                }
                .pickerStyle(.segmented)
                .frame(width: 460)

                Spacer()
                Spacer().frame(width: 80)
            }
            .padding(18)
            .background(.ultraThinMaterial)

            Divider()

            ScrollView {
                switch local.selectedTab {
                case 0: notesTab
                case 1: wrongQuizzesTab
                default: galleryTab
                }
            }
            .padding(24)
        }
        .onAppear {
            local.notes = app.notes()
            local.wrongQuizzes = app.wrongQuizzes()
        }
    }

    private var notesTab: some View {
        let items = local.notes
        return Group {
            if items.isEmpty {
                ContentUnavailableView(
                    "知识手账还是空的",
                    systemImage: "book.closed",
                    description: Text("游玩剧情时，角色发放的重点定义、列表和易错卡片会自动收录在这里。")
                )
                .padding(.top, 80)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 340), spacing: 16)], spacing: 16) {
                    ForEach(items) { n in
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text(n.chapter_title)
                                    .playerFont(.caption, weight: .bold)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text("P.\(n.page)")
                                    .font(.caption.monospaced())
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Color(hex: "#8EC9E8").opacity(0.22), in: Capsule())
                            }
                            Text(n.title).playerFont(.headline)
                            Text(n.content)
                                .playerFont(.body)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
                    }
                }
            }
        }
    }

    private var wrongQuizzesTab: some View {
        let items = local.wrongQuizzes
        return Group {
            if items.isEmpty {
                ContentUnavailableView(
                    "目前零错题！",
                    systemImage: "checkmark.seal.fill",
                    description: Text("答错的题目会自动进入错题本，随时可以在这里重刷。")
                )
                .padding(.top, 80)
            } else {
                LazyVStack(spacing: 16) {
                    ForEach(items) { q in
                        let mastered = app.annotations.mastered.contains(q.id)
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Text(q.chapter_title).playerFont(.caption, weight: .bold).foregroundStyle(.secondary)
                                Text("原文 P.\(q.page)").font(.caption.monospaced()).foregroundStyle(.secondary)
                                Spacer()
                                if mastered {
                                    Label("已重刷掌握", systemImage: "checkmark.circle.fill")
                                        .playerFont(.caption, weight: .bold)
                                        .foregroundStyle(.green)
                                }
                            }
                            Text(q.question).playerFont(.headline)
                            VStack(spacing: 8) {
                                ForEach(Array(q.options.enumerated()), id: \.offset) { idx, opt in
                                    Button {
                                        let ok = (idx == q.answer)
                                        local.retryFeedback[q.id] = ok
                                        if ok { app.masterQuiz(q.id) }
                                    } label: {
                                        HStack {
                                            Text("\(idx + 1). \(opt)")
                                            Spacer()
                                        }
                                        .padding(10)
                                        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            if let ok = local.retryFeedback[q.id] {
                                Text(ok ? "✓ 重刷正确！\(q.explain)" : "✗ 再仔细看看：\(q.explain)")
                                    .playerFont(.subheadline)
                                    .foregroundStyle(ok ? .green : .red)
                            }
                        }
                        .padding(18)
                        .background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 16))
                    }
                }
            }
        }
    }

    private var galleryTab: some View {
        VStack(alignment: .leading, spacing: 24) {
            Text("私立星见学园 · 放课后学习部人物档案")
                .playerFont(.title2, weight: .bold)

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 16)], spacing: 16) {
                ForEach(app.characters) { c in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 12) {
                            Circle()
                                .fill(c.themeColor)
                                .frame(width: 44, height: 44)
                                .overlay(Text(String(c.name.prefix(1))).playerFont(.title3, weight: .bold).foregroundStyle(.white))
                            VStack(alignment: .leading, spacing: 2) {
                                HStack {
                                    Text(c.name).playerFont(.headline)
                                    Text(c.romanceable ? "可攻略" : "常驻配角")
                                        .playerFont(.caption2, weight: .bold)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(c.themeColor.opacity(0.2), in: Capsule())
                                }
                                Text("\(c.archetype) · \(c.grade) · \(c.height_cm)cm")
                                    .playerFont(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Text("教学职能：\(c.role_label)")
                            .playerFont(.subheadline, weight: .medium)
                        Text("「\(c.tagline)」")
                            .playerFont(.caption)
                            .foregroundStyle(.secondary)
                            .italic()
                        if !c.ending_title.isEmpty {
                            Text("Good End：\(c.ending_title)")
                                .playerFont(.caption2, weight: .bold)
                                .foregroundStyle(c.themeColor)
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.secondary.opacity(0.07), in: RoundedRectangle(cornerRadius: 16))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16)
                            .strokeBorder(c.themeColor.opacity(0.4), lineWidth: 1)
                    )
                }
            }
        }
    }
}
