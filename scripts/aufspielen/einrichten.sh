#!/usr/bin/env bash
# Richtet den täglichen launchd-Job ein (3 Uhr; verpasst der Mac die Zeit im Ruhezustand, läuft er
# beim Aufwachen). Log: ~/Library/Logs/lauscher-aufspielen.log
# Nach Änderungen an aufspielen.sh erneut ausführen: Der Job nutzt eine Kopie.
# Aufruf: bash scripts/aufspielen/einrichten.sh [--entfernen]
set -euo pipefail

NAME="io.github.zacdet.audioplayer.aufspielen"
PLIST="$HOME/Library/LaunchAgents/$NAME.plist"
# Außerhalb von ~/Documents, sonst verweigert macOS dem Job den Zugriff.
ORT="$HOME/Library/Application Support/lauscher"
SKRIPT="$ORT/aufspielen.sh"
QUELLE="$(cd "$(dirname "$0")" && pwd)/aufspielen.sh"
LOG="$HOME/Library/Logs/lauscher-aufspielen.log"

launchctl bootout "gui/$(id -u)/$NAME" 2>/dev/null || true
if [[ "${1:-}" == "--entfernen" ]]; then
  rm -f "$PLIST"
  rm -rf "$ORT"
  echo "Entfernt."
  exit 0
fi

mkdir -p "$ORT"
cp "$QUELLE" "$SKRIPT"
if [[ ! -d "$ORT/repo/.git" ]]; then
  git clone -q "$(git -C "$(dirname "$QUELLE")" remote get-url origin)" "$ORT/repo"
fi

cat > "$PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$NAME</string>
  <key>ProgramArguments</key>
  <array><string>/bin/bash</string><string>$SKRIPT</string>${ARGUMENT:+<string>$ARGUMENT</string>}</array>
  <key>StartCalendarInterval</key>
  <dict><key>Hour</key><integer>3</integer><key>Minute</key><integer>0</integer></dict>
  <key>EnvironmentVariables</key>
  <dict><key>PATH</key><string>/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin</string></dict>
  <key>StandardOutPath</key><string>$LOG</string>
  <key>StandardErrorPath</key><string>$LOG</string>
</dict>
</plist>
PLIST
launchctl bootstrap "gui/$(id -u)" "$PLIST"
echo "Eingerichtet: täglich 3 Uhr, Log $LOG"
