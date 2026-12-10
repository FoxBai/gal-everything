import Foundation
import AppKit
import AVFoundation

/// 资源包加载器：优先读取用户放进 `assets/pack_default/` 的正式立绘/背景/CG/音频，
/// 文件缺失时自动回退到高颜值程序渲染占位，保证随时可玩且放入正式素材即可无缝升级。
final class AssetLoader {
    static let shared = AssetLoader()

    var customPackPath: String = ""

    private var imageCache: [String: NSImage] = [:]
    private var sfxPlayer: AVAudioPlayer?

    func resolvedPackRoot() -> URL? {
        if !customPackPath.isEmpty {
            let url = URL(fileURLWithPath: customPackPath)
            if FileManager.default.fileExists(atPath: url.path) {
                return url
            }
        }
        if let resPack = Bundle.main.resourceURL?.appendingPathComponent("pack_default"),
           FileManager.default.fileExists(atPath: resPack.path) {
            return resPack
        }
        // 自动探测仓库内的 assets/pack_default
        var dir = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        for _ in 0..<5 {
            let candidate = dir.appendingPathComponent("assets/pack_default")
            if FileManager.default.fileExists(atPath: candidate.path) {
                return candidate
            }
            dir.deleteLastPathComponent()
        }
        // 相对于可执行文件路径向上查找
        if let execURL = Bundle.main.executableURL {
            var eDir = execURL.deletingLastPathComponent()
            for _ in 0..<6 {
                let candidate = eDir.appendingPathComponent("assets/pack_default")
                if FileManager.default.fileExists(atPath: candidate.path) {
                    return candidate
                }
                eDir.deleteLastPathComponent()
            }
        }
        return nil
    }

    func spriteImage(charId: String, expr: String) -> NSImage? {
        let key = "sprite:\(charId):\(expr)"
        if let cached = imageCache[key] { return cached }
        guard let root = resolvedPackRoot() else { return nil }
        for candidateExpr in [expr, "normal"] {
            for ext in ["png", "webp", "jpg"] {
                let url = root.appendingPathComponent("sprites/\(charId)/\(candidateExpr).\(ext)")
                if let img = NSImage(contentsOf: url) {
                    imageCache[key] = img
                    return img
                }
            }
        }
        return nil
    }

    func bgImage(id: String) -> NSImage? {
        loadImage(cacheKey: "bg:\(id)", relativeBases: ["bg/\(id)"])
    }

    func cgImage(id: String) -> NSImage? {
        loadImage(cacheKey: "cg:\(id)", relativeBases: ["cg/\(id)"])
    }

    func titleBgImage() -> NSImage? {
        loadImage(cacheKey: "ui:title_bg", relativeBases: ["ui/title_bg"])
    }

    private func loadImage(cacheKey: String, relativeBases: [String]) -> NSImage? {
        if let cached = imageCache[cacheKey] { return cached }
        guard let root = resolvedPackRoot() else { return nil }
        for base in relativeBases {
            for ext in ["jpg", "png", "jpeg", "webp"] {
                let url = root.appendingPathComponent("\(base).\(ext)")
                if let img = NSImage(contentsOf: url) {
                    imageCache[cacheKey] = img
                    return img
                }
            }
        }
        return nil
    }

    func clearCache() {
        imageCache.removeAll()
    }

    func playSFX(_ name: String, enabled: Bool) {
        guard enabled else { return }
        if let root = resolvedPackRoot() {
            for ext in ["wav", "m4a", "mp3", "aiff"] {
                let url = root.appendingPathComponent("audio/sfx/\(name).\(ext)")
                if FileManager.default.fileExists(atPath: url.path) {
                    if let p = try? AVAudioPlayer(contentsOf: url) {
                        p.volume = 0.5
                        p.play()
                        sfxPlayer = p
                        return
                    }
                }
            }
        }
        // 没有正式音效包时使用 macOS 系统轻音兜底
        let sysName: NSSound.Name? = {
            switch name {
            case "correct", "heart", "sparkle": return NSSound.Name("Glass")
            case "wrong": return NSSound.Name("Basso")
            case "page": return NSSound.Name("Pop")
            default: return nil
            }
        }()
        if let n = sysName {
            NSSound(named: n)?.play()
        }
    }
}
