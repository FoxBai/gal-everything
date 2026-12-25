import Foundation
import SwiftUI

struct CharacterProfile: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let romaji: String
    let archetype: String
    let grade: String
    let height_cm: Int
    let height_scale: Double
    let theme_hex: String
    let role_label: String
    let tagline: String
    let romanceable: Bool
    let ending_title: String
    let ending_bg: String
    let ending_cg: String

    var themeColor: Color { Color(hex: theme_hex) }
}

struct PageLineInput: Codable {
    let text: String
    let font_scale: Float?
}

struct PageInputModel: Codable {
    let page_number: Int
    let text: String
    let lines: [PageLineInput]
}

enum StoryStyle: String, Codable, CaseIterable, Identifiable {
    case daily
    case romcom
    case hotblood
    case mystery

    var id: String { rawValue }
    var displayName: String {
        switch self {
        case .daily: return "学园日常"
        case .romcom: return "恋爱喜剧"
        case .hotblood: return "热血决战"
        case .mystery: return "轻推理悬疑"
        }
    }
    var subtitle: String {
        switch self {
        case .daily: return "温馨放课后部室，节奏轻松"
        case .romcom: return "咖啡馆与夕阳约会，甜蜜吐槽"
        case .hotblood: return "把知识点当成对决，燃起来学"
        case .mystery: return "知识点变成线索，层层推理"
        }
    }
}

struct GenerateRequestModel: Codable {
    let title: String
    let source_name: String
    let player_name: String
    let heroine: String
    let style: StoryStyle
    let max_chapters: Int
    let pages: [PageInputModel]
}

struct DialogueLineRef: Codable {
    let cmd_index: Int
    let char_id: String?
    let char_name: String
    let text: String
}

struct DialogueRewriteJob: Codable {
    let chapter_index: Int
    let chapter_title: String
    let system_prompt: String
    let user_prompt: String
    let lines: [DialogueLineRef]
}

struct StageChar: Codable, Identifiable {
    let char: String
    let expr: String
    let pos: String
    let speaking: Bool
    var id: String { char }
}

struct AffectionToast: Codable {
    let char: String
    let name: String
    let delta: Int
    let total: Int
}

struct EndingResult: Codable {
    let kind: String
    let heroine_id: String
    let title: String
    let subtitle: String
    let cg_id: String
    let epilogue: [String]
    let accuracy: Float
    let correct: Int
    let wrong: Int
}

enum PromptViewModel: Codable {
    case chapter(title: String, subtitle: String)
    case say(char: String?, speakerName: String, text: String)
    case note(id: String, title: String, content: String, page: Int)
    case board(title: String, content: String, page: Int)
    case quiz(id: String, char: String, speakerName: String, question: String, options: [String], page: Int, isBoss: Bool)
    case choice(prompt: String, options: [String])
    case ending(result: EndingResult)

    enum CodingKeys: String, CodingKey {
        case kind, title, subtitle, char, speaker_name, text, id, content, page, question, options, is_boss, prompt, result
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let kind = try c.decode(String.self, forKey: .kind)
        switch kind {
        case "chapter":
            self = .chapter(
                title: try c.decode(String.self, forKey: .title),
                subtitle: try c.decodeIfPresent(String.self, forKey: .subtitle) ?? ""
            )
        case "say":
            self = .say(
                char: try c.decodeIfPresent(String.self, forKey: .char),
                speakerName: try c.decodeIfPresent(String.self, forKey: .speaker_name) ?? "",
                text: try c.decode(String.self, forKey: .text)
            )
        case "note":
            self = .note(
                id: try c.decode(String.self, forKey: .id),
                title: try c.decode(String.self, forKey: .title),
                content: try c.decode(String.self, forKey: .content),
                page: try c.decode(Int.self, forKey: .page)
            )
        case "board":
            self = .board(
                title: try c.decode(String.self, forKey: .title),
                content: try c.decode(String.self, forKey: .content),
                page: try c.decode(Int.self, forKey: .page)
            )
        case "quiz":
            self = .quiz(
                id: try c.decode(String.self, forKey: .id),
                char: try c.decode(String.self, forKey: .char),
                speakerName: try c.decode(String.self, forKey: .speaker_name),
                question: try c.decode(String.self, forKey: .question),
                options: try c.decode([String].self, forKey: .options),
                page: try c.decode(Int.self, forKey: .page),
                isBoss: try c.decodeIfPresent(Bool.self, forKey: .is_boss) ?? false
            )
        case "choice":
            self = .choice(
                prompt: try c.decode(String.self, forKey: .prompt),
                options: try c.decode([String].self, forKey: .options)
            )
        case "ending":
            self = .ending(result: try c.decode(EndingResult.self, forKey: .result))
        default:
            self = .say(char: nil, speakerName: "", text: "")
        }
    }

    func encode(to encoder: Encoder) throws {}
}

struct MaterialCue: Codable {
    let id: String
    let page: Int
    let excerpt: String
}

struct RenderFrame: Codable {
    let bg: String
    let bgm: String
    let chars: [StageChar]
    let active_cg: String?
    let effect: String?
    let affection_toast: AffectionToast?
    let chapter_index: Int
    let upcoming_art: [String]?
    let source_cue: MaterialCue?
    let chapter_source_page: Int?
    let chapter_count: Int
    let chapter_title: String
    let progress_ratio: Float
    let prompt: PromptViewModel
    let affection: [String: Int]
    let correct: Int
    let wrong: Int
    let notes_count: Int
    let wrong_count: Int
    let finished: Bool
}

struct BacklogEntry: Codable, Identifiable {
    let char: String?
    let speaker_name: String
    let text: String
    var id: String { "\(speaker_name)-\(text.prefix(24))-\(text.count)" }
}

struct CollectedNote: Codable, Identifiable {
    let id: String
    let chapter_title: String
    let title: String
    let content: String
    let page: Int
}

struct WrongQuizRecord: Codable, Identifiable {
    let id: String
    let chapter_title: String
    let question: String
    let options: [String]
    let answer: Int
    let chosen: Int
    let explain: String
    let page: Int
}

struct LibraryEntry: Codable, Identifiable {
    let id: String
    let title: String
    let sourceName: String
    let heroine: String
    let style: StoryStyle
    let createdAt: Date
    var gameJSON: String? = nil
    var lastSnapshotJSON: String? = nil
    var unlockedEndings: [String]
    var sourceFrames: [Int: CGRect]? = nil

    func strippedForIndex() -> LibraryEntry {
        var copy = self
        copy.gameJSON = nil
        copy.lastSnapshotJSON = nil
        return copy
    }
}

struct SaveSlot: Codable, Identifiable {
    let slot: Int
    let savedAt: Date
    let chapterTitle: String
    let previewText: String
    let snapshotJSON: String
    var id: Int { slot }
}

struct AppSettings: Codable {
    enum CodingKeys: String, CodingKey {
        case typography, playerName, textSpeed, autoDelay, sfxEnabled, musicEnabled, resourcePackPath, llmEnabled, llmApiBase, llmModel
    }
    var typography: FontPreferences?
    var playerName: String = "悠真"
    var textSpeed: Double = 36.0 // chars/sec
    var autoDelay: Double = 2.2
    var sfxEnabled: Bool = true
    var musicEnabled: Bool?
    var playsMusic: Bool {
        get { musicEnabled ?? true }
        set { musicEnabled = newValue }
    }
    var resourcePackPath: String = ""
    // 可选 L2 云端大模型润色（留空即使用 L0 纯程序离线直出）
    var llmEnabled: Bool = false
    var llmApiBase: String = "https://api.openai.com/v1"
    var llmApiKey: String = ""
    var llmModel: String = "gpt-4o-mini"
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r = Double((int >> 16) & 0xFF) / 255.0
        let g = Double((int >> 8) & 0xFF) / 255.0
        let b = Double(int & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }
}
