#!/bin/bash
set -eu
cd "$(dirname "$0")"
mkdir -p .build
WORK="$(mktemp -d "$PWD/.build/launcher.XXXXXXXX")"
trap 'rm -rf "$WORK"' EXIT
APP="$WORK/智能体岛启动台.app"
OUT="outputs/智能体岛启动台.app"
ID="local.sr.AgentIsland.Launcher"
mkdir -p "$APP/Contents/"{MacOS,Resources}
cp outputs/智能体岛.app/Contents/Resources/Island.icns "$APP/Contents/Resources/"
cp Info.plist "$APP/Contents/"
plutil -replace CFBundleIdentifier -string "$ID" "$APP/Contents/Info.plist"
plutil -replace CFBundleExecutable -string IslandLauncher "$APP/Contents/Info.plist"
plutil -replace CFBundleName -string 智能体岛启动台 "$APP/Contents/Info.plist"
swiftc -swift-version 5 -parse-as-library -target "$(uname -m)-apple-macosx14.0" Launcher.swift -o "$APP/Contents/MacOS/IslandLauncher"
codesign --force --sign - "$APP"
codesign --verify --strict "$APP"
if [[ -e "$OUT" ]]; then
    test "$(plutil -extract CFBundleIdentifier raw "$OUT/Contents/Info.plist")" = "$ID"
    mv "$OUT" "$WORK/previous.app"
fi
if ! mv "$APP" "$OUT"; then
    if [[ -d "$WORK/previous.app" ]]; then mv "$WORK/previous.app" "$OUT"; fi
    exit 1
fi
echo "$OUT"
