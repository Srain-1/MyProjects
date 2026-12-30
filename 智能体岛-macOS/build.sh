#!/bin/bash
set -eu
cd "$(dirname "$0")"
mkdir -p .build outputs
OUT="outputs/智能体岛.app"
WORK="$(mktemp -d "$PWD/.build/assemble.XXXXXXXX")"
trap 'rm -rf "$WORK"' EXIT
APP="$WORK/智能体岛.app"
mkdir -p "$APP/Contents/"{MacOS,Resources}
cp Assets/*.svg "$APP/Contents/Resources/"
cp Info.plist "$APP/Contents/"
mkdir "$WORK/Island.iconset"
swiftc -swift-version 5 -parse-as-library IslandMark.swift Icon.swift -o "$WORK/icon"
"$WORK/icon" "$WORK/Island.iconset"
iconutil -c icns "$WORK/Island.iconset" -o "$APP/Contents/Resources/Island.icns"
swiftc -swift-version 5 -parse-as-library -target "$(uname -m)-apple-macosx14.0" Core.swift CodexMeter.swift Layout.swift Formats.swift Services.swift Store.swift IslandMark.swift Island14.swift System14.swift Connections14.swift Analytics14.swift Glass.swift Breakdown.swift Trends.swift TrendCard.swift Projects.swift ProjectViews.swift TaskCenter.swift Views.swift Shell.swift App.swift -o "$APP/Contents/MacOS/AgentIsland"
codesign --force --sign - "$APP"
codesign --verify --strict "$APP"
if test -e "$OUT"; then
  test "$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$OUT/Contents/Info.plist")" = "local.sr.AgentIsland" || exit 1
  mv "$OUT" "$WORK/previous.app"
fi
if ! mv "$APP" "$OUT"; then
  if [[ -d "$WORK/previous.app" ]]; then mv "$WORK/previous.app" "$OUT"; fi
  exit 1
fi
echo "$OUT"
./build-launcher.sh
