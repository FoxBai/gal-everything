import SwiftUI
import AppKit

struct SettingsView: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button {
                    app.saveSettings()
                    app.screen = app.frame != nil ? .stage : .home
                } label: {
                    Label("保存并返回", systemImage: "chevron.left")
                }
                .buttonStyle(.borderedProminent)
                Spacer()
                Text("设置与资源包").font(.headline)
                Spacer()
                Spacer().frame(width: 100)
            }
            .padding(16)
            .background(.ultraThinMaterial)

            Divider()

            Form {
                Section("主角与演出设置") {
                    TextField("主角名称（默认男主视角）", text: $app.settings.playerName)
                    HStack {
                        Text("打字机速度：\(Int(app.settings.textSpeed)) 字/秒")
                        Slider(value: $app.settings.textSpeed, in: 15...90, step: 3)
                    }
                    HStack {
                        Text("Auto 自动翻页间隔：\(String(format: "%.1f", app.settings.autoDelay)) 秒")
                        Slider(value: $app.settings.autoDelay, in: 0.8...5.0, step: 0.2)
                    }
                    Toggle("播放背景音乐", isOn: $app.settings.playsMusic)
                    Toggle("启用音效反馈", isOn: $app.settings.sfxEnabled)
                }

                Section("美术与音频资源包（替换正式立绘/背景/CG）") {
                    HStack {
                        TextField(
                            "留空自动使用仓库内 assets/pack_default",
                            text: $app.settings.resourcePackPath
                        )
                        Button("选择目录…") { pickPackFolder() }
                    }
                    if let resolved = AssetLoader.shared.resolvedPackRoot() {
                        Text("当前生效路径：\(resolved.path)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Text("将按 docs/art-prompts.md 生成的立绘 PNG、背景 JPG 放入对应目录即可自动生效。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("可选：L2 云端大模型润色（不配置也可 100% 离线游玩）") {
                    Toggle("导入时默认启用大模型台词润色", isOn: $app.settings.llmEnabled)
                    TextField("OpenAI 兼容 Base URL", text: $app.settings.llmApiBase)
                    SecureField("API Key（保存在本地）", text: $app.settings.llmApiKey)
                    TextField("模型名称（如 gpt-4o-mini / deepseek-chat / gemini-2.5-flash）", text: $app.settings.llmModel)
                }
            }
            .formStyle(.grouped)
        }
    }

    private func pickPackFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        if panel.runModal() == .OK, let url = panel.url {
            app.settings.resourcePackPath = url.path
            app.saveSettings()
        }
    }
}
