import AppKit
import CoreText
import SwiftUI

enum FontMode: String, Codable, CaseIterable {
    case harmony, system, imported
}

struct ImportedTypeface: Codable, Equatable {
    let file: String
    let name: String
}

struct FontPreferences: Codable {
    var mode: FontMode = .harmony
    var library: [ImportedTypeface] = []
    var selectedFile: String?
    var shareableFiles: Set<String> = []

    var imported: ImportedTypeface? { library.first { $0.file == selectedFile } }
    var embedImported: Bool { selectedFile.map(shareableFiles.contains) ?? false }
    var selection: String { mode == .imported ? selectedFile ?? FontMode.harmony.rawValue : mode.rawValue }

    mutating func select(_ id: String) {
        if id == FontMode.system.rawValue { mode = .system }
        else if id == FontMode.harmony.rawValue { mode = .harmony }
        else if library.contains(where: { $0.file == id }) {
            mode = .imported
            selectedFile = id
        }
    }
}

struct PlayerFontStore {
    static let bundledName = "HarmonyOS_Sans_SC_Regular.ttf"
    let directory: URL

    static func read(_ url: URL) throws -> CGFont {
        let ext = url.pathExtension.lowercased()
        guard ["ttf", "otf"].contains(ext),
              let provider = CGDataProvider(url: url as CFURL),
              let font = CGFont(provider), font.numberOfGlyphs > 0, font.postScriptName != nil else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return font
    }

    func importFile(_ source: URL) throws -> (ImportedTypeface, CGFont) {
        let ext = source.pathExtension.lowercased()
        guard ["ttf", "otf"].contains(ext) else { throw CocoaError(.fileReadUnsupportedScheme) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let dest = directory.appendingPathComponent(UUID().uuidString + "." + ext)
        try FileManager.default.copyItem(at: source, to: dest)
        do {
            let font = try Self.read(dest)
            let name = (font.fullName as String?) ?? source.deletingPathExtension().lastPathComponent
            return (ImportedTypeface(file: dest.lastPathComponent, name: name), font)
        } catch {
            try? FileManager.default.removeItem(at: dest)
            throw error
        }
    }

    func url(for item: ImportedTypeface) -> URL? {
        let name = item.file as NSString
        guard name.lastPathComponent == item.file,
              UUID(uuidString: name.deletingPathExtension) != nil,
              ["otf", "ttf"].contains(name.pathExtension) else { return nil }
        return directory.appendingPathComponent(item.file)
    }

    static var bundledURL: URL? {
        let rel = "pack_default/fonts/" + bundledName
        let bundle = Bundle.main.resourceURL?.appendingPathComponent(rel)
        var root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        if let bundle, FileManager.default.fileExists(atPath: bundle.path) { return bundle }
        for _ in 0..<7 {
            let file = root.appendingPathComponent("assets/" + rel)
            if FileManager.default.fileExists(atPath: file.path) { return file }
            root.deleteLastPathComponent()
        }
        return nil
    }
}

// The typewriter updates the text often. Reuse the scaled face until the user changes fonts.
final class PlayerTypeface {
    let face: CGFont
    private let sizes = NSCache<NSNumber, CTFont>()

    init(_ face: CGFont) { self.face = face }

    func at(_ size: CGFloat) -> Font {
        let key = NSNumber(value: Double(size))
        if let cached = sizes.object(forKey: key) { return Font(cached) }
        let font = CTFontCreateWithGraphicsFont(face, size, nil, nil)
        sizes.setObject(font, forKey: key)
        return Font(font)
    }
}

private struct PlayerFaceKey: EnvironmentKey {
    static let defaultValue: PlayerTypeface? = nil
}

extension EnvironmentValues {
    var playerFace: PlayerTypeface? {
        get { self[PlayerFaceKey.self] }
        set { self[PlayerFaceKey.self] = newValue }
    }
}

private struct PlayerFontModifier: ViewModifier {
    @Environment(\.playerFace) var face
    let system: Font
    let size: CGFloat
    let weight: Font.Weight

    func body(content: Content) -> some View {
        if let face {
            content.font(face.at(size).weight(weight))
        } else {
            content.font(system)
        }
    }
}

extension View {
    func playerFont(_ style: Font.TextStyle, weight: Font.Weight = .regular) -> some View {
        let native: NSFont.TextStyle
        switch style {
        case .largeTitle: native = .largeTitle
        case .title: native = .title1
        case .title2: native = .title2
        case .title3: native = .title3
        case .headline: native = .headline
        case .subheadline: native = .subheadline
        case .caption: native = .caption1
        case .caption2: native = .caption2
        case .footnote: native = .footnote
        case .callout: native = .callout
        default: native = .body
        }
        let defaultWeight: Font.Weight = style == .headline && weight == .regular ? .semibold : weight
        let size = NSFont.preferredFont(forTextStyle: native, options: [:]).pointSize
        return modifier(PlayerFontModifier(system: .system(style).weight(defaultWeight), size: size, weight: defaultWeight))
    }

    func playerFont(size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> some View {
        modifier(PlayerFontModifier(system: .system(size: size, weight: weight, design: design), size: size, weight: weight))
    }
}
