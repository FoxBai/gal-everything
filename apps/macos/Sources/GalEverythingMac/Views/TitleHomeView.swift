import SwiftUI

struct TitleHomeView: View {
    @ObservedObject private var artwork = AssetLoader.shared
    @EnvironmentObject var app: AppState

    var body: some View {
        ZStack {
            // 标题主视觉背景（优先加载 assets/pack_default/ui/title_bg.jpg）
            if let img = artwork.titleBgImage() {
                Image(nsImage: img)
                    .resizable()
                    .scaledToFill()
                    .ignoresSafeArea()
                    .overlay(
                        LinearGradient(
                            colors: [.black.opacity(0.45), .black.opacity(0.15), .black.opacity(0.65)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
            } else {
                SpringSkyBackdrop()
            }

            HStack(spacing: 36) {
                // 左侧：经典 Galgame 标题与主菜单
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Text("私立星见学园 · 放课后学习部")
                                .playerFont(.caption, weight: .semibold)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 5)
                                .background(.white.opacity(0.22), in: Capsule())
                                .foregroundStyle(.white)
                            Text("Rust Core + Native macOS")
                                .font(.caption2.monospaced())
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(.black.opacity(0.32), in: Capsule())
                                .foregroundStyle(.white.opacity(0.85))
                        }

                        Text("Gal Everything")
                            .playerFont(size: 52, weight: .heavy, design: .rounded)
                            .foregroundStyle(
                                LinearGradient(
                                    colors: [.white, Color(hex: "#FFE3EC")],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .shadow(color: .black.opacity(0.35), radius: 10, y: 4)

                        Text("把任何 PDF 学习材料变成可游玩的 Galgame")
                            .playerFont(.title3, weight: .medium)
                            .foregroundStyle(.white.opacity(0.92))
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        MenuActionButton(
                            title: "导入 PDF / 文档",
                            subtitle: "拖拽文件到窗口或点击选择，离线即可秒出剧本",
                            icon: "doc.badge.plus",
                            accent: Color(hex: "#FF7AA2")
                        ) {
                            app.pendingImportURL = nil
                            app.showImportSheet = true
                        }

                        if let latest = app.library.first {
                            MenuActionButton(
                                title: "继续学习：《\(latest.title)》",
                                subtitle: "接着上次的进度继续攻略",
                                icon: "play.fill",
                                accent: Color(hex: "#7BC67E")
                            ) {
                                app.openGame(latest, resume: true)
                            }
                        }

                        MenuActionButton(
                            title: "快速试玩内置示例（高等数学）",
                            subtitle: "无需准备 PDF，立刻体验完整演出、知识手账与问答",
                            icon: "sparkles",
                            accent: Color(hex: "#8EC9E8")
                        ) {
                            app.startBuiltInDemo(heroine: "chinatsu")
                        }

                        HStack(spacing: 12) {
                            SecondaryPillButton(title: "人物档案 · 鉴赏室", icon: "person.2.fill") {
                                app.screen = .journal(tab: 2)
                            }
                            SecondaryPillButton(title: "设置与资源包", icon: "gearshape.fill") {
                                app.screen = .settings
                            }
                        }
                    }

                    Spacer()

                    Text("提示：把按 docs/art-prompts.md 生成的 PNG/JPG 放入 assets/pack_default/ 即可自动替换为正式美术。")
                        .playerFont(.caption)
                        .foregroundStyle(.white.opacity(0.75))
                }
                .frame(maxWidth: 460, alignment: .leading)

                // 右侧：课题书架 + 6 位女主阵容预览
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Label("学习部课题书架", systemImage: "books.vertical.fill")
                            .playerFont(.headline)
                            .foregroundStyle(.white)
                        Spacer()
                        Text("共 \(app.library.count) 部")
                            .playerFont(.caption)
                            .foregroundStyle(.white.opacity(0.75))
                    }

                    if app.library.isEmpty {
                        VStack(spacing: 12) {
                            Image(systemName: "tray.and.arrow.down")
                                .font(.system(size: 36))
                                .foregroundStyle(.white.opacity(0.65))
                            Text("还没有导入过 PDF 课题")
                                .playerFont(.headline)
                                .foregroundStyle(.white)
                            Text("将 PDF、Office 文档或文本拖入窗口，或点击左侧「快速试玩」")
                                .playerFont(.caption)
                                .foregroundStyle(.white.opacity(0.75))
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity, minHeight: 200)
                        .background(.ultraThinMaterial.opacity(0.45), in: RoundedRectangle(cornerRadius: 18))
                    } else {
                        ScrollView {
                            LazyVStack(spacing: 10) {
                                ForEach(app.library) { entry in
                                    LibraryCardRow(entry: entry)
                                }
                            }
                        }
                        .frame(maxHeight: 340)
                    }

                    // 6 位经典可攻略女主预览条
                    VStack(alignment: .leading, spacing: 10) {
                        Text("星见学园 · 可攻略女主阵容")
                            .playerFont(.subheadline, weight: .semibold)
                            .foregroundStyle(.white.opacity(0.9))

                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                            ForEach(app.heroines) { h in
                                HStack(spacing: 10) {
                                    Circle()
                                        .fill(h.themeColor)
                                        .frame(width: 34, height: 34)
                                        .overlay(
                                            Text(String(h.name.prefix(1)))
                                                .playerFont(.subheadline, weight: .bold)
                                                .foregroundStyle(.white)
                                        )
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(h.name)
                                            .playerFont(.subheadline, weight: .bold)
                                            .foregroundStyle(.white)
                                        Text(h.archetype)
                                            .playerFont(.caption2)
                                            .foregroundStyle(.white.opacity(0.78))
                                    }
                                    Spacer()
                                }
                                .padding(10)
                                .background(.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 12))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12)
                                        .strokeBorder(h.themeColor.opacity(0.55), lineWidth: 1)
                                )
                            }
                        }
                    }

                    Spacer()
                }
                .padding(24)
                .background(.black.opacity(0.32), in: RoundedRectangle(cornerRadius: 24))
                .overlay(
                    RoundedRectangle(cornerRadius: 24)
                        .strokeBorder(.white.opacity(0.18), lineWidth: 1)
                )
            }
            .padding(36)
        }
    }
}

private struct MenuActionButton: View {
    let title: String
    let subtitle: String
    let icon: String
    let accent: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .playerFont(.title2)
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(accent, in: RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .playerFont(.headline)
                        .foregroundStyle(.white)
                    Text(subtitle)
                        .playerFont(.caption)
                        .foregroundStyle(.white.opacity(0.8))
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundStyle(.white.opacity(0.65))
            }
            .padding(14)
            .background(.black.opacity(0.38), in: RoundedRectangle(cornerRadius: 16))
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .strokeBorder(accent.opacity(0.65), lineWidth: 1.2)
            )
        }
        .buttonStyle(.plain)
    }
}

private struct SecondaryPillButton: View {
    let title: String
    let icon: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .playerFont(.subheadline, weight: .medium)
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.white.opacity(0.18), in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

private struct LibraryCardRow: View {
    @EnvironmentObject var app: AppState
    let entry: LibraryEntry

    var body: some View {
        let heroine = app.character(id: entry.heroine)
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 10)
                .fill(heroine?.themeColor ?? Color.pink)
                .frame(width: 8, height: 48)
            VStack(alignment: .leading, spacing: 4) {
                Text(entry.title)
                    .playerFont(.headline)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                HStack(spacing: 8) {
                    Text(heroine?.name ?? entry.heroine)
                    Text("·")
                    Text(entry.style.displayName)
                    if !entry.unlockedEndings.isEmpty {
                        Text("· 已解锁 \(entry.unlockedEndings.count) 结局")
                            .foregroundStyle(Color(hex: "#FFD66B"))
                    }
                }
                .playerFont(.caption)
                .foregroundStyle(.white.opacity(0.75))
            }
            Spacer()
            Button("继续") { app.openGame(entry, resume: true) }
                .buttonStyle(.borderedProminent)
                .tint(heroine?.themeColor ?? .pink)
            Button("重玩") { app.openGame(entry, resume: false) }
                .buttonStyle(.bordered)
            Button(role: .destructive) { app.deleteEntry(entry) } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.white.opacity(0.65))
        }
        .padding(12)
        .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 14))
    }
}

struct SpringSkyBackdrop: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(hex: "#2D3561"),
                    Color(hex: "#6B5B95"),
                    Color(hex: "#C06C84"),
                    Color(hex: "#F67280"),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            // 柔光樱花氛围光斑
            Circle()
                .fill(Color(hex: "#FFE0EB").opacity(0.22))
                .frame(width: 520, height: 520)
                .blur(radius: 90)
                .offset(x: -260, y: -180)
            Circle()
                .fill(Color(hex: "#A8D8EA").opacity(0.18))
                .frame(width: 480, height: 480)
                .blur(radius: 80)
                .offset(x: 340, y: 200)
        }
    }
}
