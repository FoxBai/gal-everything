# HarmonyOS NEXT 原生端（预留）

- **UI 框架**：ArkUI（ArkTS）。
- **Rust 内核绑定**：
  1. 添加 Rust Tier 2 目标：`rustup target add aarch64-unknown-linux-ohos`
  2. 在 `core/crates/` 下新增极薄的 `gal-ohos`（基于 `ohos-rs` / `napi-ohos`），将 `gal-core` 暴露为 `libgal_ohos.so` 与 `index.d.ts`；
  3. 放入鸿蒙工程 `libs/arm64-v8a/`，ArkTS 直接调用 `generateGameJson`、`GameSession` 等接口。
- **PDF 提取**：鸿蒙系统 PDF Kit 或交叉编译 `pdfium`。
