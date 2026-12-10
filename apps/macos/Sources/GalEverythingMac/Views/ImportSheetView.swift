import SwiftUI
import AppKit
import UniformTypeIdentifiers

private final class ImportFormState: ObservableObject {
    @Published var selectedURL: URL?
    @Published var title: String = ""
    @Published var heroine: String = "chinatsu"
    @Published var style: StoryStyle = .daily
    @Published var maxChapters: Int = 8
    @Published var useLLM: Bool = false
}

struct ImportSheetView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss

    let preselectedURL: URL?
    @StateObject private var form = ImportFormState()

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("导入学习材料 → 生成 Galgame")
                        .font(.title2.bold())
                    Text("支持 PDF（macOS 原生 PDFKit 解析）、Markdown、TXT")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("取消") { dismiss() }
            }

            HStack(spacing: 14) {
                Image(systemName: form.selectedURL == nil ? "doc.badge.plus" : "doc.text.fill")
                    .font(.largeTitle)
                    .foregroundStyle(Color(hex: "#FF7AA2"))
                VStack(alignment: .leading, spacing: 3) {
                    Text(form.selectedURL?.lastPathComponent ?? "尚未选择文件")
                        .font(.headline)
                    Text(form.selectedURL?.path ?? "点击右侧按钮选择本地 PDF / MD / TXT")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Button("选择文件…") { pickFile() }
                    .buttonStyle(.borderedProminent)
            }
            .padding(14)
            .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))

            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("本作标题").font(.subheadline.weight(.medium))
                    TextField("留空自动使用文件名", text: $form.title)
                        .textFieldStyle(.roundedBorder)
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("最大章节数：\(form.maxChapters) 章").font(.subheadline.weight(.medium))
                    Stepper("", value: $form.maxChapters, in: 2...16)
                        .labelsHidden()
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("选择本作主攻女主（决定主线剧情与专属结局）")
                    .font(.subheadline.weight(.medium))
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: 10)], spacing: 10) {
                    ForEach(app.heroines) { h in
                        let selected = form.heroine == h.id
                        Button {
                            form.heroine = h.id
                        } label: {
                            HStack(spacing: 10) {
                                Circle()
                                    .fill(h.themeColor)
                                    .frame(width: 32, height: 32)
                                    .overlay(Text(String(h.name.prefix(1))).bold().foregroundStyle(.white))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(h.name).font(.subheadline.bold())
                                    Text("\(h.archetype) · \(h.role_label)")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                                if selected {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(h.themeColor)
                                }
                            }
                            .padding(10)
                            .background(
                                RoundedRectangle(cornerRadius: 10)
                                    .fill(selected ? h.themeColor.opacity(0.16) : Color.secondary.opacity(0.06))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 10)
                                    .strokeBorder(selected ? h.themeColor : Color.clear, lineWidth: 1.8)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("演出风格").font(.subheadline.weight(.medium))
                Picker("风格", selection: $form.style) {
                    ForEach(StoryStyle.allCases) { st in
                        Text(st.displayName).tag(st)
                    }
                }
                .pickerStyle(.segmented)
                Text(form.style.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Toggle(isOn: $form.useLLM) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("启用 L2 大模型台词润色（可选）")
                        .font(.subheadline.weight(.medium))
                    Text(
                        app.settings.llmApiKey.isEmpty
                            ? "未配置 API Key，将自动使用 L0 纯程序离线导演直出（免费、秒出、零幻觉）"
                            : "已配置模型 \(app.settings.llmModel)，将在 L0 结构基础上润色角色台词"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
            .disabled(app.settings.llmApiKey.isEmpty)

            HStack {
                Spacer()
                Button("开始生成并进入学习部") {
                    guard let url = form.selectedURL else { return }
                    app.generateFromFile(
                        url: url,
                        title: form.title,
                        heroine: form.heroine,
                        style: form.style,
                        maxChapters: form.maxChapters,
                        useLLM: form.useLLM
                    )
                }
                .buttonStyle(.borderedProminent)
                .tint(Color(hex: "#FF7AA2"))
                .disabled(form.selectedURL == nil)
            }
        }
        .padding(24)
        .frame(width: 680)
        .onAppear {
            if let pre = preselectedURL {
                form.selectedURL = pre
                form.title = pre.deletingPathExtension().lastPathComponent
            }
            form.useLLM = app.settings.llmEnabled && !app.settings.llmApiKey.isEmpty
        }
    }

    private func pickFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.pdf, .plainText, UTType(filenameExtension: "md") ?? .plainText]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url {
            form.selectedURL = url
            if form.title.isEmpty {
                form.title = url.deletingPathExtension().lastPathComponent
            }
        }
    }
}
