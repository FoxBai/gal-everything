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
bash "$ROOT_DIR/scripts/prepare-export-font.sh"
cp -R "$ROOT_DIR/assets/pack_default" "$APP_DIR/Contents/Resources/pack_default"

# The icon catalog is derived from the same artwork as the player's title screen.
temp="$(mktemp -d "${TMPDIR:-/tmp}/gal-icon.XXXXXX")"
trap 'rm -rf "$temp"' EXIT
iconset="$temp/AppIcon.iconset"
mkdir -p "$iconset"
for size in 16 32 128 256 512; do
    for scale in 1 2; do
        pixels=$((size * scale))
        suffix=""
        if [[ "$scale" == 2 ]]; then suffix="@2x"; fi
        sips -z "$pixels" "$pixels" "$ROOT_DIR/assets/pack_default/ui/app_icon.png" \
            --out "$iconset/icon_${size}x${size}${suffix}.png" >/dev/null
    done
done
iconutil -c icns "$iconset" -o "$APP_DIR/Contents/Resources/AppIcon.icns"

echo "✅ 打包完成：$APP_DIR"
echo "   可直接双击打开，或运行: open \"$APP_DIR\""
