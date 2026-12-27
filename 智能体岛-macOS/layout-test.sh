#!/bin/bash
set -eu
cd "$(dirname "$0")"
mkdir -p .build
swiftc -parse-as-library LayoutTests.swift Layout.swift -o .build/layout-check
.build/layout-check
swiftc Core.swift RateTests.swift -o .build/rates && .build/rates
