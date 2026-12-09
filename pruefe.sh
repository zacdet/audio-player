#!/usr/bin/env bash
# Prüfbefehl des Repos: Tests des Kern-Pakets und Build der App für den iOS-Simulator.
# Aufruf: bash pruefe.sh
set -euo pipefail
cd "$(dirname "$0")"

echo "== swift test (Kern)"
(cd Kern && swift test)

echo "== xcodebuild build (App)"
xcodebuild build \
  -project AudioPlayer.xcodeproj \
  -scheme AudioPlayer \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath build/DerivedData \
  CODE_SIGNING_ALLOWED=NO \
  -quiet

echo "== pruefe.sh: alles grün"
