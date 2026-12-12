import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: "设置与资源包", back: "保存并返回") {
                if app.saveSettings() { app.screen = .home }
            }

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

                Section("字体") {
                    Picker("界面与游戏字体", selection: Binding(
                        get: { app.fontPreferences.selection },
                        set: { app.selectFont($0) }
                    )) {
                        Text("鸿蒙黑体（默认）").tag(FontMode.harmony.rawValue)
                        Text("跟随系统").tag(FontMode.system.rawValue)
                        ForEach(app.fontPreferences.library, id: \.file) { item in
                            Text(item.name).tag(item.file)
                        }
                    }
                    Button("导入字体…") { pickFont() }
                    Text("放课后的第一道题，留给今天的你。 012345")
                        .playerFont(.title3)
                    if app.fontPreferences.mode == .imported {
                        Toggle("将已获授权的字体随游戏导出", isOn: Binding(
                            get: { app.fontPreferences.embedImported },
                            set: { app.setEmbedImported($0) }
                        ))
                        if !app.fontPreferences.embedImported {
                            Text("导出的作品将使用玩家设备的系统字体。").playerFont(.caption)
                        }
                    }
                    Text("内置鸿蒙黑体 HarmonyOS Sans · © 2021 Huawei Device Co., Ltd.")
                        .playerFont(.caption)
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
                            .playerFont(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Text("留空使用内置资源。选择自定义目录后，会优先加载其中的角色、背景和音乐。")
                        .playerFont(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("大模型润色 · 本机或云端") {
                    Toggle("导入时默认启用大模型台词润色", isOn: $app.settings.llmEnabled)
                    TextField("OpenAI 兼容 Base URL", text: $app.settings.llmApiBase)
                    TextField("模型名称（服务提供的模型 ID）", text: $app.settings.llmModel)
                    if !WriterAPI.isLocal(app.settings.llmApiBase) {
                        SecureField("云端 API Key（保存在钥匙串）", text: $app.settings.llmApiKey)
                    }
                    Text("本机服务可填 http://127.0.0.1:1234/v1，端口以实际配置为准。密钥可在导入时选填，云端密钥不会发给本机服务。")
                        .playerFont(.caption).foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
        }
    }

    private func pickFont() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = ["ttf", "otf"].compactMap { UTType(filenameExtension: $0) }
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url { app.importTypeface(url) }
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
