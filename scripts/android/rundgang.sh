#!/bin/bash
# Läuft im Emulator (siehe .github/workflows/android.yml): spielt Bibliothek, App und Test auf, bedient die App und
# holt die Bilder. Aufruf: scripts/android/rundgang.sh <demo-ordner> <bilder-ordner>
set -uo pipefail
demo=$1
bilder=$2
app=io.github.zacdet.audioplayer
apks=Android/app/build/outputs/apk
mkdir -p "$bilder"

adb shell settings put system screen_off_timeout 1800000
adb push "$demo" /sdcard/Lauscher > /dev/null
adb install -r "$apks/debug/app-debug.apk"
adb install -r "$apks/androidTest/debug/app-debug-androidTest.apk"
adb logcat -c

adb shell am instrument -w "$app.test/androidx.test.runner.AndroidJUnitRunner" | tee "$bilder/ergebnis.txt"
adb exec-out run-as "$app" tar c -C files bilder | tar x --strip-components=1 -C "$bilder"
adb logcat -d -v brief '*:E' Lauscher:D ExoPlayer:I > "$bilder/logcat.txt"

scripts/android/release-probe.py "$apks/release/app-release.apk" "$bilder"
release=$?
adb logcat -d -v brief '*:E' > "$bilder/logcat-release.txt"
grep -q '^OK (' "$bilder/ergebnis.txt" && [ $release = 0 ]
