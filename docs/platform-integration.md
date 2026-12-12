# 多平台原生接入指南（Platform Integration）

`gal-core` 采用 **单一 Rust 内核 + 极薄原生渲染壳** 架构，通过 `core/crates/gal-ffi/include/gal_core.h` 暴露统一的 C ABI（JSON-in / JSON-out + 不透明会话句柄 `GalSessionHandle`）。

## 五端对接一览

| 平台 | UI 框架 | Rust 产物 | 绑定方式 | PDF 提取器 | 状态 |
|---|---|---|---|---|---|
| **macOS** | SwiftUI + AppKit | `libgal_ffi.a` (`aarch64-apple-darwin`) | Swift `module.modulemap` 直连 `gal_core.h` | 系统 `PDFKit` | ✅ 已实现 (`apps/macos`) |
| **iOS** | SwiftUI | `GalCore.xcframework` | 复用 `GalCoreBridge.swift` 与 `Models.swift` | 系统 `PDFKit` | 预留 (`apps/ios`) |
| **Windows** | WPF（C# / .NET 10） | `gal_ffi.dll`（x64、ARM64） | `LibraryImport` / `SafeHandle` | PdfPig 提取文字，Windows.Data.Pdf 渲染 | ✅ [已实现](../apps/windows/README.md) |
| **Android** | Jetpack Compose (Kotlin) | `libgal_ffi.so` (`cargo-ndk`) | JNI / JNA 或 UniFFI | `pdfium-android` | 预留 (`apps/android`) |
| **HarmonyOS NEXT** | ArkUI (ArkTS) | `libgal_ohos.so` (`aarch64-unknown-linux-ohos`) | `ohos-rs` (`napi-ohos`) 封装 `gal-core` | 鸿蒙 PDF Kit / `pdfium` | 预留 (`apps/harmonyos`) |

## 核心生命周期（各端统一）

1. **提取文档**：调用平台原生 PDF 库提取每页文字与可选行字号比例 `font_scale`，拼装 `GenerateRequest` JSON。
2. **生成剧本（L0 离线）**：调用 `gal_generate_game_json(req_json)`，毫秒级得到完整可玩的 `Game` JSON。
3. **可选润色（L2 大模型）**：若用户配置了 API Key，调用 `gal_build_rewrite_jobs_json(game_json)`，通过各端原生 HTTP 栈请求 OpenAI 兼容接口，再调 `gal_apply_rewrite_json` 回写。
4. **运行演出**：
   - `handle = gal_session_new(game_json)`
   - 循环渲染 `RenderFrame`（背景、立绘站位/表情/高亮、特效、对话框/知识卡/黑板/问答/路线选择/结局）
   - 玩家点击继续 → `gal_session_step_json(handle)`；选择选项 → `gal_session_choose_json(handle, idx)`
5. **存读档与复习**：`gal_session_snapshot_json` / `gal_session_restore_json` / `gal_session_notes_json` / `gal_session_wrong_quizzes_json`。
6. **导出开源引擎**：`gal_export_webgal_json` / `gal_export_renpy`。
