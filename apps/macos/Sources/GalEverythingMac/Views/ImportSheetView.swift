import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct ImportSheetView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var selectedURL: URL?
    @State private var title = ""
    @State private var heroine = "chinatsu"
    @State private var style: StoryStyle = .daily
    @State private var maxChapters = 8
    @State private var writer = WriterOptions()

    init(preselectedURL: URL?) {
        _selectedURL = State(initialValue: preselectedURL)
    }

    @State private var localKey = ""

    private var localEndpoint: Bool { WriterAPI.isLocal(app.settings.llmApiBase) }
    private var configuredAPI: WriterAPI? {
        WriterAPI(base: app.settings.llmApiBase, model: app.settings.llmModel,
                  key: localEndpoint ? localKey : app.settings.llmApiKey)
    }
    private var ready: Bool { writer.mode != .api || configuredAPI != nil }
    private var hint: String {
        guard writer.mode == .api else { return writer.mode.hint }
        guard ready else { return "请在设置中填写服务地址和模型名。云端服务还需填写密钥。" }
        return "将发送材料节选与对白至 \(app.settings.llmApiBase) · \(app.settings.llmModel)"
    }

    private func chooseExecutable() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.message = "只选择信任的命令行程序。留空时从 PATH 查找。"
        guard panel.runModal() == .OK, let file = panel.url else { return }
        writer.executable = file.path
    }

    private var writerControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("转制方式").playerFont(size: 16, weight: .bold)
                Picker("转制方式", selection: $writer.mode) {
                    ForEach(WriterMode.allCases, id: \.self) { mode in Text(mode.label).tag(mode) }
                }.labelsHidden().frame(maxWidth: 292)
                    .onChange(of: writer.mode) { _, _ in writer.executable = "" }
                if writer.mode.runsTool {
                    Button(writer.executable.isEmpty ? "选择程序…" : URL(fileURLWithPath: writer.executable).lastPathComponent) { chooseExecutable() }
                        .help(writer.executable).lineLimit(1)
                    if !writer.executable.isEmpty { Button("自动查找") { writer.executable = "" } }
                }
                Spacer()
            }
            if writer.mode == .api && localEndpoint {
                SecureField("本机 API Key（可留空，仅本次使用）", text: $localKey)
                    .textFieldStyle(.roundedBorder)
            }
            Text(hint)
                .playerFont(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: "新课题", back: "取消") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    document
                    HStack(spacing: 18) {
                        TextField("作品名", text: $title, prompt: Text("留空，根据材料和风格命名"))
                            .textFieldStyle(.roundedBorder).controlSize(.large)
                        Stepper("最多 \(maxChapters) 章", value: $maxChapters, in: 2...16).fixedSize()
                    }
                    Divider()
                    VStack(alignment: .leading, spacing: 11) {
                        Text("选择学习搭档").playerFont(size: 16, weight: .bold)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                            ForEach(app.heroines) { actor in
                                partner(actor)
                            }
                        }
                    }
                    HStack(spacing: 20) {
                        Text("演出风格").playerFont(size: 16, weight: .bold)
                        Picker("演出风格", selection: $style) {
                            ForEach(StoryStyle.allCases) { item in Text(item.displayName).tag(item) }
                        }.labelsHidden().pickerStyle(.segmented)
                    }
                    Text(style.subtitle).playerFont(.callout).foregroundStyle(.secondary).padding(.top, -10)
                    Divider()
                    writerControls
                }.padding(.horizontal, 28).padding(.vertical, 20)
            }
            Divider()
            HStack {
                Label(writer.mode.label, systemImage: writer.mode.runsTool ? "terminal" : "text.book.closed")
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    guard let selectedURL else { return }
                    var options = writer
                    if writer.mode == .api { options.api = configuredAPI }
                    app.generateFromFile(url: selectedURL, title: title, heroine: heroine, style: style,
                                         maxChapters: maxChapters, writer: options)
                } label: { Label("生成并开始", systemImage: "play.fill") }
                    .buttonStyle(.borderedProminent).controlSize(.large)
                    .keyboardShortcut(.defaultAction)
                    .disabled(selectedURL == nil || app.isGenerating || !ready)
            }.padding(.horizontal, 28).padding(.vertical, 14)
        }
        .frame(width: 760, height: min(646, (NSScreen.main?.visibleFrame.height ?? 780) - 68))
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear { if app.settings.llmEnabled && configuredAPI != nil { writer.mode = .api } }
    }

    private var document: some View {
        HStack(spacing: 14) {
            Image(systemName: selectedURL == nil ? "doc.badge.plus" : "doc.text.fill")
                .font(.system(size: 26)).foregroundStyle(Color.accentColor)
            VStack(alignment: .leading, spacing: 4) {
                Text(selectedURL?.lastPathComponent ?? "选择学习材料")
                    .playerFont(size: 15, weight: .bold).lineLimit(1).truncationMode(.middle)
                Text(selectedURL?.path ?? "PDF、Markdown、TXT，Office 文档需要本机安装 LibreOffice")
                    .playerFont(.callout).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            }
            Spacer()
            Button(selectedURL == nil ? "选择文件…" : "更换文件…") { pickFile() }.controlSize(.large)
        }
        .padding(14)
        .background(Color.accentColor.opacity(0.075), in: RoundedRectangle(cornerRadius: 12))
    }

    private func partner(_ actor: CharacterProfile) -> some View {
        let selected = heroine == actor.id
        return Button { heroine = actor.id } label: {
            HStack(spacing: 9) {
                Portrait(actor: actor, size: 54)
                VStack(alignment: .leading, spacing: 4) {
                    Text(actor.name).playerFont(size: 14, weight: .bold)
                    Text(actor.role_label).playerFont(size: 11).foregroundStyle(.secondary)
                        .lineLimit(1).minimumScaleFactor(0.85)
                }
                Spacer(minLength: 0)
            }
            .padding(9)
            .background(selected ? actor.themeColor.opacity(0.16) : Color.secondary.opacity(0.07),
                        in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(selected ? actor.themeColor : .clear, lineWidth: 2))
            .overlay(alignment: .topTrailing) {
                if selected {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.primary).padding(8)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(actor.archetype + " · " + actor.tagline)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func pickFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = NativeDocumentExtractor.supportedExtensions.compactMap { UTType(filenameExtension: $0) }
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url { selectedURL = url }
    }
}
