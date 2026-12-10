import Foundation

enum ProjectTitle {
    static func suggest(pages: [PageInputModel], filename: String, style: StoryStyle) -> String {
        let opening = pages.prefix(5)
        let lines = opening.flatMap { $0.text.components(separatedBy: .newlines).prefix(60) }
        let headings = lines.filter { $0.trimmingCharacters(in: .whitespaces).hasPrefix("#") }
        let prominent = opening.flatMap(\.lines).filter { ($0.font_scale ?? 1) >= 1.2 }
            .sorted { ($0.font_scale ?? 0) > ($1.font_scale ?? 0) }.map(\.text)
        let terms = lines.compactMap { line in
            ["定义为", "是指", "：", ": "].compactMap { line.range(of: $0)?.lowerBound }
                .min().map { String(line[..<$0]) }
        }
        let candidates = headings + prominent + terms + Array(lines.prefix(16))
        let topic = candidates.lazy.compactMap(topicPhrase).first
            ?? topicPhrase(filename) ?? "无名课题"
        switch style {
        case .daily: return "放课后，和你读懂「\(topic)」"
        case .romcom: return "「\(topic)」与未寄出的情书"
        case .hotblood: return "放学铃响前，决胜「\(topic)」！"
        case .mystery: return "旧图书馆的「\(topic)」手记"
        }
    }

    private static func topicPhrase(_ line: String) -> String? {
        let cleaned = line.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: #"^#+\s*|^第[零一二三四五六七八九十百0-9]+[章节讲课]\s*[·：:、.\-]?\s*"#,
                                  with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let generic = ["目录", "封面", "简介", "前言", "概述", "课程目标", "讲义", "课件", "contents", "introduction"]
        guard (2...55).contains(cleaned.count), !generic.contains(cleaned.lowercased()),
              cleaned.rangeOfCharacter(from: .letters) != nil,
              cleaned.rangeOfCharacter(from: CharacterSet(charactersIn: "。！？=<>/\\|")) == nil
        else { return nil }
        return String(cleaned.prefix(30))
    }
}
