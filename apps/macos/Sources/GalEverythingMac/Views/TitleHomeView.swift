import SwiftUI

struct TitleHomeView: View {
    @ObservedObject private var art = AssetLoader.shared
    @EnvironmentObject var app: AppState
    @State private var showShelf = false

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let latest = app.recentEntry
            ZStack(alignment: .leading) {
                if let image = art.titleBgImage() {
                    Image(nsImage: image).resizable().scaledToFill()
                        .frame(width: w, height: h).clipped()
                } else {
                    LinearGradient(colors: [Color(hex: "#95CFF4"), .white, Academy.petal],
                                   startPoint: .top, endPoint: .bottom)
                }
                LinearGradient(stops: [
                    .init(color: Academy.paper, location: 0),
                    .init(color: Academy.paper.opacity(0.97), location: 0.26),
                    .init(color: Academy.paper.opacity(0.8), location: 0.36),
                    .init(color: Academy.paper.opacity(0), location: 0.59)
                ], startPoint: .leading, endPoint: .trailing)
                let lead = latest?.heroine ?? "chinatsu"
                let height = min(h * 1.09, w * 0.75)
                standee(lead == "mio" ? "reika" : "mio", "normal", height * 0.92)
                    .position(x: w * 0.836, y: h + height * 0.025 - height * 0.46)
                standee(lead, "happy", height)
                    .position(x: w * 0.61, y: h - height * 0.41)
                VStack(alignment: .leading, spacing: 0) {
                    Spacer()
                    brand
                    Spacer().frame(height: min(58, h * 0.067))
                    VStack(alignment: .leading, spacing: 12) {
                        if let latest {
                            MenuRow(title: "继续剧情", detail: latest.title, symbol: "play.fill", primary: true) {
                                app.openGame(latest, resume: true)
                            }
                        }
                        MenuRow(title: "导入新课题", detail: "选择文档，或直接拖入窗口", symbol: "doc.badge.plus",
                                primary: latest == nil) {
                            app.pendingImportURL = nil
                            app.showImportSheet = true
                        }
                        if !app.library.isEmpty {
                            MenuRow(title: "我的书架", detail: "\(app.library.count) 部作品", symbol: "books.vertical") {
                                showShelf = true
                            }
                        }
                        Button {
                            app.startBuiltInDemo()
                        } label: {
                            Label("试玩「微积分速通」", systemImage: "sparkles")
                                .playerFont(size: 15, weight: .medium)
                                .padding(.vertical, 9).padding(.horizontal, 15).contentShape(Rectangle())
                        }.buttonStyle(.plain).foregroundStyle(Academy.rose)
                    }.frame(maxWidth: 372)
                    Spacer()
                    HStack(spacing: 22) {
                        Button { app.screen = .journal(tab: 2) } label: {
                            Label("人物与鉴赏", systemImage: "photo.on.rectangle.angled")
                        }
                        Button { app.screen = .settings } label: {
                            Label("设置", systemImage: "gearshape")
                        }
                    }.buttonStyle(.plain).playerFont(size: 14, weight: .semibold)
                }
                .foregroundStyle(Academy.ink)
                .frame(width: min(490, w * 0.385), alignment: .leading)
                .padding(.leading, max(48, w * 0.064))
                .padding(.vertical, 42)
            }
            .frame(width: w, height: h).clipped()
        }
        .sheet(isPresented: $showShelf) { LibraryShelf() }
    }

    @ViewBuilder private func standee(_ id: String, _ expression: String, _ height: CGFloat) -> some View {
        if let image = art.spriteImage(charId: id, expr: expression) {
            Image(nsImage: image).resizable().scaledToFit().frame(height: height)
                .shadow(color: Academy.ink.opacity(0.16), radius: 14, y: 6)
                .allowsHitTesting(false).accessibilityHidden(true)
        }
    }

    private var brand: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                if let mark = art.interfaceImage("logo_mark") {
                    Image(nsImage: mark).resizable().scaledToFit().frame(width: 50, height: 50)
                }
                Text("私立星见学园").tracking(3).playerFont(size: 14, weight: .bold)
            }
            Text("Gal Everything").italic().playerFont(size: 56, weight: .heavy, design: .serif)
                .lineLimit(1).minimumScaleFactor(0.7)
            HStack(spacing: 12) {
                Rectangle().fill(Academy.gold).frame(width: 34, height: 1)
                Text("放课后学习部").tracking(6).playerFont(size: 18, weight: .bold)
                Image(systemName: "sparkle").font(.system(size: 12))
            }.foregroundStyle(Academy.rose)
        }
    }
}

private struct MenuRow: View {
    let title: String
    let detail: String
    let symbol: String
    var primary = false
    let action: () -> Void
    @State private var hovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Image(systemName: symbol).font(.system(size: 20, weight: .medium))
                    .foregroundStyle(primary ? Academy.gold : Academy.rose).frame(width: 26)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).playerFont(size: 18, weight: .bold)
                    Text(detail).playerFont(size: 13)
                        .foregroundStyle(primary ? Color.white.opacity(0.84) : Academy.muted)
                        .lineLimit(1).truncationMode(.middle)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold))
            }
            .padding(.horizontal, 22).frame(height: 76)
            .foregroundStyle(primary ? .white : Academy.ink)
            .background(primary ? Academy.ink : Academy.paper.opacity(0.92), in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(hovered ? Academy.gold : Academy.ink.opacity(0.14)))
            .shadow(color: Academy.ink.opacity(primary ? 0.16 : 0.06), radius: 9, y: 4)
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
        .offset(x: hovered && !reduceMotion ? 5 : 0)
        .animation(.easeOut(duration: 0.15), value: hovered)
        .onHover { hovered = $0 }
    }
}

private struct LibraryShelf: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @State private var pending: LibraryEntry?
    @State private var deleting = false

    private var matches: [LibraryEntry] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        if query.isEmpty { return app.library }
        return app.library.filter { entry in
            [entry.title, entry.sourceName, app.character(id: entry.heroine)?.name ?? ""]
                .contains { $0.localizedCaseInsensitiveContains(query) }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: "我的书架", back: "返回标题") { dismiss() }
            TextField("搜索作品、文件或角色", text: $search)
                .textFieldStyle(.roundedBorder).controlSize(.large).padding(20)
            let entries = matches
            if entries.isEmpty {
                ContentUnavailableView(app.library.isEmpty ? "书架空了" : "没有匹配的作品", systemImage: "books.vertical")
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(entries) { entry in
                            row(entry)
                        }
                    }.padding(.horizontal, 20).padding(.bottom, 20)
                }
            }
        }
        .frame(width: 700, height: 520)
        .alert(deleting ? "删除《\(pending?.title ?? "")》？" : "从头重玩？",
               isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
               presenting: pending) { entry in
            Button("取消", role: .cancel) {}
            Button(deleting ? "删除作品" : "从头开始", role: .destructive) {
                if deleting { app.deleteEntry(entry) }
                else { dismiss(); app.openGame(entry, resume: false) }
            }
        } message: { _ in
            Text(deleting ? "将移除作品、原件副本、存档和标记。导入时使用的源文件会保留。" : "将替换自动进度，保留手动存档和已解锁的结局。")
        }
    }

    private func row(_ entry: LibraryEntry) -> some View {
        let actor = app.character(id: entry.heroine)
        return HStack(spacing: 14) {
            if let actor { Portrait(actor: actor, size: 50) }
            VStack(alignment: .leading, spacing: 4) {
                Text(entry.title).playerFont(size: 16, weight: .bold).lineLimit(1).help(entry.title)
                Text("\(actor?.name ?? entry.heroine) · \(entry.style.displayName) · 已解锁 \(entry.unlockedEndings.count) 个结局")
                    .playerFont(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            Button("继续") { dismiss(); app.openGame(entry, resume: true) }
                .buttonStyle(.borderedProminent)
            Menu {
                Button("从头重玩…") { deleting = false; pending = entry }
                Button("删除作品…", role: .destructive) { deleting = true; pending = entry }
            } label: { Image(systemName: "ellipsis") }
                .menuStyle(.borderlessButton).frame(width: 35).accessibilityLabel("管理作品")
        }
        .padding(12)
        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
    }
}
