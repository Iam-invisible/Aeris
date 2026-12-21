#!/usr/bin/env bash
# Generates Wisp.xcodeproj from project.yml. Safe to re-run any time.
set -euo pipefail
cd "$(dirname "$0")/.."
if ! command -v xcodegen >/dev/null 2>&1; then
  echo "XcodeGen not found; installing with Homebrew…"
  brew install xcodegen
fi
[[ -f build/StockCatalog.json ]] || scripts/package-mods.py Debug
xcodegen generate --quiet
echo "Generated Wisp.xcodeproj"
