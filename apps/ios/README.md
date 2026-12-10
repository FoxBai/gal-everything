# iOS 原生端（预留）

- **UI 框架**：SwiftUI（可直接复用 `apps/macos/Sources/GalEverythingMac/` 中的 `GalCoreBridge.swift`、`Models.swift`、`PDFExtractor.swift` 和绝大部分 Views，仅适配 iOS 触控与横竖屏布局）。
- **Rust 内核绑定**：交叉编译 `core/crates/gal-ffi` 至 `aarch64-apple-ios` / `aarch64-apple-ios-sim`，打成 `GalCore.xcframework`，导入 `core/crates/gal-ffi/include/gal_core.h`。
- **PDF 提取**：系统原生 `PDFKit`。
