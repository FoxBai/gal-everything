import AppKit

enum WriterMode: String, CaseIterable {
    case offline, api, llama, codex, claude, agy, kimi, dsh, codebuddy, doubao, manual

    var label: String {
        switch self {
        case .offline: return "离线生成"
        case .api: return "OpenAI 兼容 API"
        case .llama: return "本机离线模型 · Qwen GGUF"
        case .codex: return "ChatGPT · Codex CLI"
        case .claude: return "Claude Code CLI"
        case .agy: return "Antigravity CLI"
        case .kimi: return "Kimi Code CLI"
        case .dsh: return "DeepSeek · dsh"
        case .codebuddy: return "WorkBuddy · CodeBuddy CLI"
        case .doubao: return "豆包 CLI"
        case .manual: return "复制到聊天客户端 · 含飞书豆包工作"
        }
    }

    var runsTool: Bool { ![.offline, .api, .manual].contains(self) }

    var hint: String {
        switch self {
        case .offline: return "使用内置规则，不调用外部服务。"
        case .api: return "使用设置中的接口拟题、润色。会发送资料节选与对白。"
        case .llama: return "使用 llama-completion 和本机 Qwen Instruct 模型在 CPU 上逐章改写，不联网。"
        case .manual: return "逐章复制任务到任意聊天客户端，再粘贴 JSON 答复。仅在点击按钮时访问剪贴板。"
        case .doubao: return "需要先安装并登录 CLI。节选和台词可能上传云端，并会出现在本机进程参数中。"
        default: return "需另行安装并登录命令行工具。选择可信程序，或从 PATH 查找。节选与对白可能上传云端并计费。"
        }
    }
}

struct WriterOptions {
    var mode: WriterMode = .offline
    var executable = ""
    var model = ""

    @MainActor
    func exchange(_ job: DialogueRewriteJob, title: String) -> String? {
        let board = NSPasteboard.general
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = "复制任务，发给聊天客户端。复制它返回的完整 JSON 数组，再回到这里粘贴。保留原稿会跳过本章及余下的任务。"
        alert.addButton(withTitle: "复制本章任务")
        alert.addButton(withTitle: "粘贴并应用")
        alert.addButton(withTitle: "保留原稿")
        while true {
            switch alert.runModal() {
            case .alertFirstButtonReturn:
                board.clearContents()
                board.setString(job.system_prompt + "\n\n" + job.user_prompt, forType: .string)
                alert.informativeText = "已复制。切换到聊天客户端发送任务，再复制完整的 JSON 答复，回到这里选择「粘贴并应用」。"
            case .alertSecondButtonReturn:
                let raw = board.string(forType: .string) ?? ""
                if raw.utf8.count <= 2097152 && !raw.contains(job.system_prompt) && raw.contains("[") { return raw }
                alert.informativeText = "剪贴板里没有本章答复。请先复制客户端返回的 JSON 数组。"
            default: return nil
            }
        }
    }
}
