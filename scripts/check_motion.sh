#!/usr/bin/env bash
#
# Counts flashes and checks the breath for jumps, using the app's own
# source files. No Xcode project, simulator or phone needed.
#
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
OUT="$(mktemp -d)"
trap 'rm -rf "$OUT"' EXIT

swiftc -O -default-isolation MainActor -parse-as-library -o "$OUT/check_motion" \
  scripts/check_motion.swift \
  NeuroLight/Engine/FlashTiming.swift \
  NeuroLight/Engine/LightPacer.swift \
  NeuroLight/Models/*.swift \
  "NeuroLight/Utilities/AppStorage+Keys.swift"
"$OUT/check_motion"
