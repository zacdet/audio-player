#!/usr/bin/env bash
# Signiert die App neu und spielt sie per WLAN aufs iPhone, wenn das Profil bald abläuft.
# Mit dem kostenlosen Apple-Konto gilt ein Profil nur 7 Tage; launchd ruft das Skript täglich auf
# (scripts/aufspielen/einrichten.sh, legt Skript und Klon unter ~/Library/Application Support/lauscher/
# ab). Gebaut wird `origin/main` aus diesem Klon, unabhängig vom Arbeitsstand.
#
# Aufruf: bash scripts/aufspielen/aufspielen.sh [--jetzt | --pruefen]
#   --jetzt:   ohne Blick aufs Ablaufdatum neu signieren und aufspielen
#   --pruefen: nur Zugriff auf Repo, GitHub und iPhone testen, nichts bauen
set -euo pipefail

GERAET="${AUFSPIELEN_GERAET:-00008150-0009314222DBC01C}"
TEAM="${AUFSPIELEN_TEAM:-S968ZR4ZP5}"
BUNDLE="io.github.zacdet.audioplayer"
# Erneuern, wenn das Profil in höchstens so vielen Tagen abläuft.
VORLAUF_TAGE=2
PROFILE="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
# Eigener Klon außerhalb von ~/Documents: Dort darf ein launchd-Job nicht lesen (Datenschutz von macOS).
REPO="${AUFSPIELEN_REPO:-$HOME/Library/Application Support/lauscher/repo}"

# Ob das iPhone jetzt verbunden ist (per WLAN oder Kabel). `devicectl device info` gelingt auch,
# wenn es nur bekannt, aber offline ist; entscheidend ist der Tunnel.
erreichbar() {
  local json
  # Der Tunnel entsteht erst auf Anfrage: einmal anklopfen (bis 60 s), dann den Zustand lesen.
  timeout 60 xcrun devicectl device info apps --device "$GERAET" >/dev/null 2>&1 || true
  json="$(mktemp)"
  xcrun devicectl list devices --json-output "$json" >/dev/null 2>&1 || { rm -f "$json"; return 1; }
  python3 -I - "$json" "$GERAET" <<'PY'
import json, sys
daten = json.load(open(sys.argv[1]))
for geraet in daten.get("result", {}).get("devices", []):
    if geraet.get("hardwareProperties", {}).get("udid") == sys.argv[2]:
        sys.exit(0 if geraet.get("connectionProperties", {}).get("tunnelState") == "connected" else 1)
sys.exit(1)
PY
  local ergebnis=$?
  rm -f "$json"
  return $ergebnis
}

melden() { # <text>: Mitteilung auf dem Mac
  osascript -e "display notification \"$1\" with title \"Lauscher aufspielen\"" >/dev/null 2>&1 || true
}
trap 'melden "Fehlgeschlagen, siehe ~/Library/Logs/lauscher-aufspielen.log"' ERR

echo "== $(date '+%F %T')"

# Profile dieser App mit Ablaufdatum (Sekunden seit 1970).
profile_der_app() {
  shopt -s nullglob
  for datei in "$PROFILE"/*.mobileprovision; do
    inhalt="$(security cms -D -i "$datei" 2>/dev/null)" || continue
    kennung="$(plutil -extract Entitlements.application-identifier raw - -o - <<<"$inhalt" 2>/dev/null)" || continue
    [[ "$kennung" == *".$BUNDLE" ]] || continue
    ablauf="$(plutil -extract ExpirationDate raw - -o - <<<"$inhalt")"
    echo "$(date -j -u -f '%Y-%m-%dT%H:%M:%SZ' "$ablauf" +%s) $datei"
  done
}

if [[ "${1:-}" == "--pruefen" ]]; then
  git -C "$REPO" rev-parse --short HEAD
  git -C "$REPO" fetch -q origin main && echo "GitHub erreichbar."
  erreichbar && echo "iPhone erreichbar." || echo "iPhone nicht erreichbar."
  exit 0
fi

if [[ "${1:-}" != "--jetzt" ]]; then
  spaetestes=0
  while read -r ablauf _; do (( ablauf > spaetestes )) && spaetestes=$ablauf; done < <(profile_der_app)
  rest_tage=$(( (spaetestes - $(date +%s)) / 86400 ))
  if (( spaetestes > 0 && rest_tage > VORLAUF_TAGE )); then
    echo "Profil gilt noch $rest_tage Tage, nichts zu tun."
    exit 0
  fi
fi

# Ohne Verbindung zum iPhone kein Bau; morgen wieder versuchen.
if ! erreichbar; then
  echo "iPhone nicht erreichbar (gesperrt, im Ruhezustand oder nicht im selben WLAN?)."
  melden "iPhone nicht erreichbar, nächster Versuch morgen"
  exit 0
fi

# Altes Profil weg, sonst nimmt Xcode es wieder und die Frist bleibt.
while read -r _ datei; do rm -f "$datei"; done < <(profile_der_app)

arbeit="$(mktemp -d)"
trap 'rm -rf "$arbeit"' EXIT
git -C "$REPO" fetch -q origin main
git -C "$REPO" archive origin/main | tar -x -C "$arbeit"

xcodebuild build -project "$arbeit/AudioPlayer.xcodeproj" -scheme AudioPlayer \
  -destination "id=$GERAET" -derivedDataPath "$arbeit/DerivedData" \
  -allowProvisioningUpdates DEVELOPMENT_TEAM="$TEAM" CODE_SIGN_STYLE=Automatic -quiet 2>&1 \
  | grep -E "error:|BUILD" | grep -v "exit code 0" || true
app="$arbeit/DerivedData/Build/Products/Debug-iphoneos/AudioPlayer.app"
[[ -d "$app" ]] || { echo "Bau fehlgeschlagen."; false; }

xcrun devicectl device install app --device "$GERAET" "$app" >/dev/null
neu="$(profile_der_app | sort -n | tail -1 | cut -d' ' -f1)"
echo "Aufgespielt, Profil gilt bis $(date -r "$neu" '+%d.%m.%Y %H:%M')."
melden "Neu aufgespielt, gilt bis $(date -r "$neu" '+%d.%m.')"
