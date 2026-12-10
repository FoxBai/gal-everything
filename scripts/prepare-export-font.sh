#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
dest="${1:-$root/assets/pack_default/fonts}"
name=NotoSansCJKsc-Regular.otf
revision=523d033d6cb47f4a80c58a35753646f5c3608a78
blob=dc15562470b4f842321894787a0d066879ccff8b
mkdir -p "$dest"
if [[ ! -f "$dest/OFL.txt" ]]; then
    cp "$root/assets/pack_default/fonts/OFL.txt" "$dest/OFL.txt"
fi
if [[ -f "$dest/$name" ]] && [[ "$(git hash-object "$dest/$name")" == "$blob" ]]; then
    exit 0
fi
temp="$(mktemp "$dest/.export-font.XXXXXX")"
trap 'rm -f "$temp"' EXIT
curl --fail --location --silent --show-error --retry 3 \
    "https://raw.githubusercontent.com/notofonts/noto-cjk/$revision/Sans/OTF/SimplifiedChinese/$name" -o "$temp"
if [[ "$(git hash-object "$temp")" != "$blob" ]]; then
    echo "下载的中文字体验证失败。" >&2
    exit 1
fi
chmod 644 "$temp"
mv "$temp" "$dest/$name"
