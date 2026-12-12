import Foundation
import AppKit
import AVFoundation
import Combine
import ImageIO

/// 资源包加载器：优先读取用户放进 `assets/pack_default/` 的正式立绘/背景/CG/音频，
/// 文件缺失时自动回退到高颜值程序渲染占位，保证随时可玩且放入正式素材即可无缝升级。
@MainActor
final class AssetLoader: ObservableObject {
    static let shared = AssetLoader()

    var customPackPath: String = "" {
        didSet {
            if oldValue != customPackPath {
                revision += 1
                imageCache.removeAllObjects()
                loading.removeAll()
                missing.removeAll()
                packRoot = resolvedPackRoot()
                setMusic(nil, enabled: false)
                objectWillChange.send()
            }
        }
    }
    private let imageCache = NSCache<NSString, NSImage>()
    private var loading = Set<String>()
    private var missing = Set<String>()
    private var revision = 0
    private var packRoot: URL?
    private let loader = DispatchQueue(label: "GalEverything.artwork", qos: .userInitiated)
    private var sfxPlayer: AVAudioPlayer?
    private var musicPlayer: AVAudioPlayer?
    private var track: String?

    private init() {
        imageCache.totalCostLimit = 96 * 1024 * 1024
        packRoot = resolvedPackRoot()
    }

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
        loadImage(cacheKey: "sprite:\(charId):\(expr)", relativeBases: ["sprites/\(charId)/\(expr)", "sprites/\(charId)/normal"])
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

    func interfaceImage(_ name: String) -> NSImage? {
        loadImage(cacheKey: "ui:\(name)", relativeBases: ["ui/\(name)"])
    }

    // A shelf may repeat the same actor many times. Decode one small portrait per actor.
    func portrait(_ id: String) -> NSImage? {
        loadImage(cacheKey: "portrait:\(id)", relativeBases: ["sprites/\(id)/normal"], limit: 480)
    }

    private func loadImage(cacheKey: String, relativeBases: [String], limit: Int = 1280) -> NSImage? {
        let key = cacheKey as NSString
        if let cached = imageCache.object(forKey: key) { return cached }
        guard let root = packRoot, !missing.contains(cacheKey), loading.insert(cacheKey).inserted else { return nil }
        let generation = revision
        loader.async {
            var bitmap: CGImage?
            for base in relativeBases {
                for ext in ["jpg", "png", "jpeg", "webp"] {
                    let url = root.appendingPathComponent("\(base).\(ext)")
                    guard FileManager.default.fileExists(atPath: url.path),
                          let source = CGImageSourceCreateWithURL(url as CFURL, nil) else {continue}
                    if base.hasPrefix("sprites/") {
                        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                            kCGImageSourceThumbnailMaxPixelSize: limit, kCGImageSourceShouldCacheImmediately: true]
                        bitmap = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
                    } else {
                        bitmap = CGImageSourceCreateImageAtIndex(source, 0,
                            [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
                    }
                    if bitmap != nil {break}
                }
                if bitmap != nil {break}
            }
            let result = bitmap
            DispatchQueue.main.async {
                guard generation == self.revision else {return}
                self.loading.remove(cacheKey)
                if let result {
                    let image = NSImage(cgImage: result, size: .zero)
                    self.imageCache.setObject(image, forKey: cacheKey as NSString, cost: result.bytesPerRow * result.height)
                    self.objectWillChange.send()
                } else { self.missing.insert(cacheKey) }
            }
        }
        return nil
    }

    func prefetch(_ keys: [String]) {
        for key in keys {
            let parts = key.components(separatedBy: "/")
            switch (parts.first, parts.count) {
            case ("bg", 2): _ = bgImage(id: parts[1])
            case ("cg", 2): _ = cgImage(id: parts[1])
            case ("sprites", 3): _ = spriteImage(charId: parts[1], expr: parts[2])
            default: break
            }
        }
    }

    func setMusic(_ id: String?, enabled: Bool) {
        let requested = enabled && id != "none" ? id : nil
        guard requested != track else {return}
        musicPlayer?.stop()
        musicPlayer = nil
        track = requested
        guard let id = requested, let root = packRoot else {return}
        for ext in ["m4a", "mp3", "wav", "ogg", "aiff"] {
            let url = root.appendingPathComponent("audio/bgm/\(id).\(ext)")
            if FileManager.default.fileExists(atPath: url.path), let player = try? AVAudioPlayer(contentsOf: url) {
                player.numberOfLoops = -1
                player.volume = 0.45
                player.play()
                musicPlayer = player
                break
            }
        }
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
