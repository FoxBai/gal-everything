# Android 原生端（预留）

- **UI 框架**：Jetpack Compose（Kotlin）。
- **Rust 内核绑定**：通过 `cargo-ndk` 编译 `core/crates/gal-ffi` 为 `libgal_ffi.so`（`arm64-v8a` / `x86_64`），使用 JNI 或 JNA / UniFFI 对接 `gal_core.h` 接口。
- **PDF 提取**：`pdfium-android` 或 Android 15+ `PdfRenderer` 文本能力。
