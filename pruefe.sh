#!/usr/bin/env bash
# Prüfbefehl des Repos: Tests des Kern-Pakets und Build der App für den iOS-Simulator.
# Aufruf: bash pruefe.sh
set -euo pipefail
cd "$(dirname "$0")"

if command -v xcodegen >/dev/null; then
  echo "== xcodegen: Xcode-Projekt passt zu project.yml"
  vorher="$(mktemp)"
  cp AudioPlayer.xcodeproj/project.pbxproj "$vorher"
  xcodegen generate --quiet
  if ! diff -q "$vorher" AudioPlayer.xcodeproj/project.pbxproj >/dev/null; then
    rm -f "$vorher"
    echo "AudioPlayer.xcodeproj war nicht aus project.yml erzeugt; jetzt neu erzeugt. Änderung mitcommitten." >&2
    exit 1
  fi
  rm -f "$vorher"
fi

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
