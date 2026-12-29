#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
root="$PWD"
version=$(plutil -extract CFBundleShortVersionString raw Info.plist)
arch=$(uname -m)
builder="${DMGBUILD:-dmgbuild}"
command -v "$builder" >/dev/null || { echo '需要安装 dmgbuild 1.6.5 或指定 DMGBUILD 路径'; exit 1; }
work=$(mktemp -d "$PWD/.build/dmg.XXXXXXXX")
cd "$work"
trap 'if [[ -d "$work/verify" ]] && mount | grep -Fq " on $work/verify "; then hdiutil detach "$work/verify" || exit 1; fi; rm -rf "$work"' EXIT
mkdir 智能体岛
for app in 智能体岛.app 智能体岛启动台.app; do
    src="$root/outputs/$app"
    test "$(plutil -extract CFBundleShortVersionString raw "$src/Contents/Info.plist")" = "$version"
    bin=$(plutil -extract CFBundleExecutable raw "$src/Contents/Info.plist")
    lipo "$src/Contents/MacOS/$bin" -verify_arch "$arch"
    ditto --noqtn "$src" "智能体岛/$app"
done
swift "$root/Packaging/Install.swift" "$version"
"$builder" -s "$root/Packaging/layout.py" "智能体岛 $version" package.dmg
hdiutil verify package.dmg >/dev/null
hdiutil attach -readonly -nobrowse -noautoopen package.dmg -mountpoint "$work/verify"
test "$(readlink verify/Applications)" = /Applications
for app in 智能体岛.app 智能体岛启动台.app; do
    src="$root/outputs/$app"
    cmp "verify/智能体岛/$app/Contents/Info.plist" "$src/Contents/Info.plist"
    bin=$(plutil -extract CFBundleExecutable raw "$src/Contents/Info.plist")
    cmp "verify/智能体岛/$app/Contents/MacOS/$bin" "$src/Contents/MacOS/$bin"
    codesign --verify --deep --strict --verbose=2 "verify/智能体岛/$app"
done
hdiutil detach "$work/verify"
out="$root/outputs/智能体岛-$version-$arch.dmg"
mv package.dmg "$out"
shasum -a 256 "$out"
