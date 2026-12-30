#!/bin/bash
set -eu
cd "$(dirname "$0")"
mkdir -p .build
swiftc -swift-version 5 -parse-as-library Core.swift CodexMeter.swift Layout.swift Formats.swift Services.swift Store.swift IslandMark.swift Island14.swift System14.swift Connections14.swift Analytics14.swift Glass.swift Breakdown.swift Trends.swift TrendCard.swift Projects.swift ProjectViews.swift TaskCenter.swift Views.swift Shell.swift AppChecks.swift -o .build/check-app
.build/check-app
