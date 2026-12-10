#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
CARGO="${CARGO:-$(command -v cargo || echo "$HOME/.cargo/bin/cargo")}"

echo "==> 1/3 构建 Rust 共享内核 (libgal_ffi.a)..."
"$CARGO" build --release --manifest-path "$ROOT_DIR/core/Cargo.toml"

echo "==> 2/3 编译 macOS 原生 SwiftUI 客户端..."
cd "$ROOT_DIR/apps/macos"
swift build -c release

echo "==> 3/3 打包为可双击运行的 Gal Everything.app..."
APP_DIR="$ROOT_DIR/dist/Gal Everything.app"
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"
cp "$ROOT_DIR/apps/macos/.build/release/GalEverythingMac" "$APP_DIR/Contents/MacOS/GalEverythingMac"
cp "$ROOT_DIR/apps/macos/Info.plist" "$APP_DIR/Contents/Info.plist"
cp -R "$ROOT_DIR/assets/pack_default" "$APP_DIR/Contents/Resources/pack_default"

bash "$ROOT_DIR/scripts/prepare-export-font.sh" "$APP_DIR/Contents/Resources/pack_default/fonts"

echo "✅ 打包完成：$APP_DIR"
echo "   可直接双击打开，或运行: open \"$APP_DIR\""
