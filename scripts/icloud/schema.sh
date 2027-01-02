#!/usr/bin/env bash
# Legt das Datenbankschema der iCloud-Sicherung (#116) in der Entwicklungsumgebung von CloudKit an.
# Einmalig vor dem ersten Upload mit Sicherung, danach nach jeder Änderung am Datenmodell. Die
# Produktion legt nie selbst etwas an; der Schritt dorthin geschieht von Hand (README, „iCloud-Sicherung“).
#
# Achtung: Xcode legt dabei im Apple-Konto an, was noch fehlt: den iCloud-Container und eine App-ID
# für die Hilfs-App. Ein Container lässt sich nie wieder löschen.
#
# Baut Lauscher als eigene Hilfs-App („….schema“) aufs iPhone, damit das echte Lauscher samt Daten
# bleibt, startet sie und entfernt sie wieder. Das iPhone muss bei iCloud angemeldet sein.
#
# Aufruf: bash scripts/icloud/schema.sh <iPhone> <Team-ID>
#   <iPhone>: Name oder Kennung aus `xcrun devicectl list devices`
set -euo pipefail

[[ $# -eq 2 ]] || { sed -n '2,/^set /p' "$0" | sed '$d; s/^# \{0,1\}//'; exit 2; }
geraet="$1"
team="$2"
bundle="io.github.zacdet.audioplayer.schema"
cd "$(dirname "$0")/../.."

antwort=""
read -r -p "Container und Hilfs-App im Apple-Konto des Teams $team anlegen, falls sie fehlen? [j/N] " antwort || true
[[ "$antwort" == [jJ]* ]] || { echo "Abgebrochen, nichts angelegt."; exit 1; }

arbeit="$(mktemp -d)"
trap 'rm -rf "$arbeit"' EXIT
echo "== Bauen"
xcodebuild build -project AudioPlayer.xcodeproj -scheme AudioPlayer -configuration Debug \
  -destination 'generic/platform=iOS' -derivedDataPath "$arbeit/DerivedData" -quiet \
  -allowProvisioningUpdates "DEVELOPMENT_TEAM=$team" CODE_SIGN_STYLE=Automatic \
  "PRODUCT_BUNDLE_IDENTIFIER=$bundle" ICLOUD_SICHERUNG=YES

# `--`: Sonst hält devicectl das Startargument der App für ein eigenes.
echo "== Schema anlegen (dauert bis zu einer Minute, iPhone entsperrt lassen)"
xcrun devicectl device install app --device "$geraet" \
  "$arbeit/DerivedData/Build/Products/Debug-iphoneos/AudioPlayer.app" >/dev/null
xcrun devicectl device process launch --console --terminate-existing --device "$geraet" \
  -- "$bundle" -icloudSchemaAnlegen YES 2>&1 | tee "$arbeit/ausgabe" || true
xcrun devicectl device uninstall app --device "$geraet" "$bundle" >/dev/null || true

grep -q '^SCHEMA ANGELEGT' "$arbeit/ausgabe" || { echo "Fehlgeschlagen, siehe oben." >&2; exit 1; }
echo "Das Schema steht in der Entwicklungsumgebung. Weiter mit Schritt 2 im README, „iCloud-Sicherung“."
