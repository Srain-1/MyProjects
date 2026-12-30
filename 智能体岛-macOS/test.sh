#!/bin/bash
set -eu
cd "$(dirname "$0")"
mkdir -p .build
files=(Tests.swift Core.swift)
if [[ -e Services.swift ]]; then files+=(Services.swift); fi
swiftc -swift-version 5 -parse-as-library "${files[@]}" -o .build/check
.build/check
swiftc -swift-version 5 Core.swift PriceTests.swift -o .build/price
.build/price
swiftc -swift-version 5 Core.swift CodexMeter.swift MeterTests.swift -o .build/meter-tests
.build/meter-tests
swiftc -swift-version 5 -parse-as-library Projects.swift ProjectTests.swift -o .build/project-tests
.build/project-tests
swiftc -swift-version 5 -parse-as-library Core.swift Trends.swift TrendTests.swift -o .build/trend-tests
.build/trend-tests
swiftc -swift-version 5 -parse-as-library -DANALYTICS_TEST Core.swift Layout.swift Formats.swift Trends.swift Analytics14.swift AnalyticsTests14.swift -o .build/analytics-tests
.build/analytics-tests
swiftc -swift-version 5 -D CONNECTION_TEST -parse-as-library Core.swift Services.swift Connections14.swift ConnectionTests14.swift -o .build/check-connections
.build/check-connections
./check-icon.sh
