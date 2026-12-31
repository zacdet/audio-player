#!/usr/bin/env bash
# Baut `origin/main` als Release, signiert die App und lädt sie zu TestFlight hoch.
# Voraussetzungen und die einmaligen Schritte in App Store Connect: README, „TestFlight“.
#
# Aufruf: bash scripts/testflight/hochladen.sh [--pruefen]
#   --pruefen: nur bauen und das Archiv prüfen, ohne Signatur, Account und Upload
#
# TESTFLIGHT_TEAM:  Team-ID; gilt ohne Rückfrage und ohne den Blick in Xcodes Liste der Teams.
#                   Ohne Angabe: das bezahlte Team aus Xcode, nach Rückfrage
# TESTFLIGHT_STAND: anderer Git-Stand als origin/main, nur zusammen mit --pruefen
set -euo pipefail

BUNDLE="io.github.zacdet.audioplayer"
CONTAINER="iCloud.io.github.zacdet.audioplayer"
LOG="$HOME/Library/Logs/lauscher-testflight.log"
REPO="$(cd "$(dirname "$0")/../.." && pwd)"

abbruch() { echo "$1" >&2; exit 1; }

pruefen=false
case "${1:-}" in
  "") ;;
  --pruefen) pruefen=true ;;
  *) abbruch "Unbekannte Angabe: $1. Erlaubt ist nur --pruefen." ;;
esac
stand="${TESTFLIGHT_STAND:-origin/main}"
if [[ "$stand" != origin/main ]] && ! $pruefen; then
  abbruch "Hochgeladen wird nur origin/main. TESTFLIGHT_STAND gilt nur mit --pruefen."
fi

# Teams, die Xcode kennt, je Zeile: <bezahlt|kostenlos> <Team-ID> <Name>
teams() {
  defaults export com.apple.dt.Xcode - | python3 -I -c '
import plistlib, sys
konten = plistlib.loads(sys.stdin.buffer.read()).get("IDEProvisioningTeamByIdentifier", {})
teams = {t["teamID"]: t for liste in konten.values() for t in liste}
for kennung, t in sorted(teams.items()):
    art = "kostenlos" if t.get("isFreeProvisioningTeam") else "bezahlt"
    print(art, kennung, t.get("teamName", "?"))
'
}

if ! $pruefen && [[ -n "${TESTFLIGHT_TEAM:-}" ]]; then
  # Xcode führt ein zur Mitgliedschaft hochgestuftes Team weiter als kostenlos. Die genannte ID gilt
  # deshalb ungeprüft; ein wirklich kostenloses Team lehnt Apple beim Signieren oder Hochladen ab.
  team="$TESTFLIGHT_TEAM"
elif ! $pruefen; then
  bekannt="$(teams)"
  bezahlt="$(grep '^bezahlt ' <<<"$bekannt" || true)"
  [[ -n "$bezahlt" ]] || abbruch "Xcode kennt kein bezahltes Team. Bekannt sind:
${bekannt:-keine}
Ist die Mitgliedschaft auf developer.apple.com/account aktiv, die Team-ID von dort angeben:
TESTFLIGHT_TEAM=<Team-ID> bash scripts/testflight/hochladen.sh
Sonst in Xcode → Einstellungen → Accounts den Apple Account mit der Mitgliedschaft anmelden."
  [[ "$(wc -l <<<"$bezahlt")" -eq 1 ]] || abbruch \
    "Xcode kennt mehrere bezahlte Teams, bitte eins mit TESTFLIGHT_TEAM=<Team-ID> wählen:
$bezahlt"
  team="$(cut -d' ' -f2 <<<"$bezahlt")"
  antwort=""
  read -r -p "Hochladen mit dem Team „$(cut -d' ' -f3- <<<"$bezahlt")“ ($team)? [j/N] " antwort || true
  [[ "$antwort" == [jJ]* ]] || abbruch "Abgebrochen, nichts hochgeladen."
fi

arbeit="$(mktemp -d)"
trap 'rm -rf "$arbeit"' EXIT
mkdir -p "$(dirname "$LOG")"
: > "$LOG"

# xcodebuild mit Ausgabe ins Log; bei einem Fehler die Fehlerzeilen zeigen und abbrechen.
xcode() { # <Schritt> <Argumente…>
  local schritt="$1"; shift
  echo "== $schritt"
  xcodebuild "$@" >>"$LOG" 2>&1 && return
  grep -E 'error:|ERROR' "$LOG" | sort -u | head -20 >&2 || true
  abbruch "Fehlgeschlagen: $schritt. Ganze Ausgabe: $LOG"
}

git -C "$REPO" fetch -q origin main
commit="$(git -C "$REPO" rev-parse --short "$stand^{commit}")"
git -C "$REPO" archive "$commit" | tar -x -C "$arbeit"

# Apple nimmt jede Buildnummer nur einmal. Datum und Uhrzeit (UTC) steigen von selbst.
# 10# entfernt führende Nullen: 00:05 Uhr wird 5.
jetzt="$(date -u '+%Y%m%d %H%M')"
nummer="${jetzt% *}.$((10#${jetzt#* }))"
archiv="$arbeit/Lauscher.xcarchive"
if $pruefen; then
  signatur=(CODE_SIGNING_ALLOWED=NO)
else
  signatur=(-allowProvisioningUpdates "DEVELOPMENT_TEAM=$team" CODE_SIGN_STYLE=Automatic)
fi
xcode "Bauen: $commit, Build $nummer" archive -project "$arbeit/AudioPlayer.xcodeproj" \
  -scheme AudioPlayer -configuration Release -destination 'generic/platform=iOS' \
  -archivePath "$archiv" -derivedDataPath "$arbeit/DerivedData" \
  "CURRENT_PROJECT_VERSION=$nummer" "${signatur[@]}"

# Was Apple sonst erst nach dem Upload bemängelt.
app="$archiv/Products/Applications/AudioPlayer.app"
angabe() { plutil -extract "$1" raw -o - "$app/Info.plist" 2>/dev/null || true; }
[[ "$(angabe CFBundleIdentifier)" == "$BUNDLE" ]] || abbruch "Falsche Bundle-ID im Archiv."
[[ "$(angabe CFBundleVersion)" == "$nummer" ]] || abbruch "Falsche Buildnummer im Archiv."
[[ "$(angabe ITSAppUsesNonExemptEncryption)" == false ]] || abbruch "Verschlüsselungsangabe fehlt."
[[ -f "$app/PrivacyInfo.xcprivacy" ]] || abbruch "Datenschutzdatei PrivacyInfo.xcprivacy fehlt."
# iCloud-Sicherung (#116): Mit Container in der Info.plist, aber ohne Berechtigung in der Signatur
# beendet CloudKit die App bei jedem Start.
[[ "$(angabe LauscherIcloudContainer)" == "$CONTAINER" ]] || abbruch "iCloud-Container fehlt in der Info.plist."
[[ "$(plutil -extract UIBackgroundModes json -o - "$app/Info.plist")" == *remote-notification* ]] \
  || abbruch "Hintergrundmodus für iCloud-Mitteilungen fehlt."
rechte="$arbeit/rechte.plist"
if $pruefen; then
  cp "$arbeit/App/Lauscher.entitlements" "$rechte"
else
  codesign -d --entitlements - --xml "$app" >"$rechte" 2>>"$LOG" || abbruch "Signatur nicht lesbar. Ganze Ausgabe: $LOG"
fi
recht() { plutil -extract "$1" json -o - "$rechte" 2>/dev/null || true; }
[[ "$(recht 'com\.apple\.developer\.icloud-container-identifiers')" == *"\"$CONTAINER\""* \
  && "$(recht 'com\.apple\.developer\.icloud-services')" == *CloudKit* ]] || abbruch "iCloud-Berechtigung fehlt."
[[ -n "$(plutil -extract aps-environment raw -o - "$rechte" 2>/dev/null)" ]] || abbruch "Berechtigung für Mitteilungen fehlt."
version="$(angabe CFBundleShortVersionString)"

if $pruefen; then
  echo "Archiv in Ordnung: Version $version, Build $nummer. Nichts signiert, nichts hochgeladen."
  exit 0
fi

cat > "$arbeit/export.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>upload</string>
  <key>teamID</key><string>$team</string>
  <key>signingStyle</key><string>automatic</string>
  <key>iCloudContainerEnvironment</key><string>Production</string>
  <key>manageAppVersionAndBuildNumber</key><false/>
</dict>
</plist>
PLIST
xcode "Hochladen zu App Store Connect" -exportArchive -archivePath "$archiv" \
  -exportPath "$arbeit/export" -exportOptionsPlist "$arbeit/export.plist" -allowProvisioningUpdates

echo "Hochgeladen: Version $version, Build $nummer (Commit $commit)."
echo "Die iCloud-Sicherung nutzt die Produktion von CloudKit. Sie arbeitet erst, wenn das Schema dort"
echo "freigeschaltet ist: README, „iCloud-Sicherung“."
echo "Läuft ab am $(date -v+90d '+%d.%m.%Y'). Lade spätestens dann einen neuen Build hoch."
echo "Jetzt noch in App Store Connect → TestFlight: Sobald der Build verarbeitet ist, der Gruppe"
echo "deiner Freunde hinzufügen. Erst dann bekommen sie ihn."
