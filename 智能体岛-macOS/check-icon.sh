#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
# A helper must never create an extra status item, even momentarily at launch.
if grep -qE 'NSStatus(Item|Bar)|play\.circle' Launcher.swift; then
  echo "启动台仍然注册了独立菜单栏图标" >&2
  exit 1
fi
test "$(grep -c 'NSStatusBar.system.statusItem' App.swift)" = 1
mkdir -p .build
swiftc -swift-version 5 -parse-as-library IslandMark.swift MarkTests.swift -o .build/check-icon
.build/check-icon
