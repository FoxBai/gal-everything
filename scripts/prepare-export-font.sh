#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
dest="${1:-$root/assets/pack_default/fonts}"
name=HarmonyOS_Sans_SC_Regular.ttf
digest=297b088424be212207df2ce8b98e335468b782aa6b96832af0b8b773d711e2b1
mkdir -p "$dest"
license=HarmonyOS-Sans-License.txt
if [[ ! -f "$dest/$license" ]]; then
    cp "$root/assets/pack_default/fonts/$license" "$dest/$license"
fi
verified() {
    [[ -f "$1" ]] && [[ "$(shasum -a 256 "$1" | cut -d' ' -f1)" == "$digest" ]]
}
if verified "$dest/$name"; then exit 0; fi
temp="$(mktemp -d "$dest/.harmony-font.XXXXXX")"
trap 'rm -rf "$temp"' EXIT
# Both sources contain the original Huawei TTF. Verify its bytes before packaging.
mirror=https://media.githubusercontent.com/media/Jannchie/223/5867a3c846cebf5a53ce40c226bf47dd81e1f098/src/assets/fonts
if ! curl -fsSL --retry 2 "$mirror/$name" -o "$temp/$name" || ! verified "$temp/$name"; then
    curl -fsSL --retry 2 https://developer.huawei.com/images/download/general/HarmonyOS-Sans.zip -o "$temp/fonts.zip"
    python3 - "$temp/fonts.zip" "$temp/$name" <<'PYFONT'
from pathlib import Path
import sys, zipfile
with zipfile.ZipFile(sys.argv[1]) as archive:
    target = Path(sys.argv[2])
    member = next(n for n in archive.namelist() if n.split("/")[-1] == target.name and "__MACOSX" not in n)
    target.write_bytes(archive.read(member))
PYFONT
fi
if ! verified "$temp/$name"; then
    echo "鸿蒙黑体下载校验失败。" >&2
    exit 1
fi
chmod 644 "$temp/$name"
mv "$temp/$name" "$dest/$name"
