# Windows 原生端（预留）

- **UI 框架**：WinUI 3（C# / .NET 8+）。
- **Rust 内核绑定**：编译 `core/crates/gal-ffi` 为 `gal_ffi.dll`（`x86_64-pc-windows-msvc` / `aarch64-pc-windows-msvc`），C# 通过 `[LibraryImport("gal_ffi")]` 直接调用 `core/crates/gal-ffi/include/gal_core.h` 中的全部函数。
- **PDF 提取**：`pdfium`（或 `Windows.Data.Pdf` + 文本提取）。
