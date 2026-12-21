#!/usr/bin/env bash
# Runs the WispKit unit tests (Swift Testing).
set -euo pipefail
cd "$(dirname "$0")/../Packages/WispKit"
scratch="$(mktemp -d -t aeris-tests)"
trap 'rm -rf "$scratch"' EXIT
swift test --scratch-path "$scratch" "$@"
