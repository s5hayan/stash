#!/bin/zsh
# Renders the README screenshots into docs/ from sample data.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
swiftc -O -swift-version 5 $(ls Sources/*.swift | grep -v main.swift) scripts/screenshots/main.swift -o build/screenshots
build/screenshots docs
