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
# Der Speicher ist erst eine Weile nach dem Start eingehängt. Per adb nimmt Android Audiodateien nur in Ordnern wie
# „Music“ an; sonst geht es als root daran vorbei.
for _ in $(seq 60); do adb shell mkdir -p /sdcard/Music/Lauscher 2> /dev/null && break; sleep 2; done
if ! adb push "$demo/." /sdcard/Music/Lauscher > /dev/null; then
    adb root && adb wait-for-device && sleep 3
    adb push "$demo/." /data/media/0/Music/Lauscher > /dev/null || exit 1
    adb shell chown -R media_rw:media_rw /data/media/0/Music/Lauscher
fi
echo "$(adb shell find /sdcard/Music/Lauscher -type f | wc -l) Dateien auf dem Gerät"
adb install -r "$apks/debug/app-debug.apk"
adb install -r "$apks/androidTest/debug/app-debug-androidTest.apk"
adb logcat -c

adb shell am instrument -w "$app.test/androidx.test.runner.AndroidJUnitRunner" | tee "$bilder/ergebnis.txt"
adb exec-out run-as "$app" tar c -C files bilder | tar x --strip-components=1 -C "$bilder"
adb logcat -d -v brief '*:E' Lauscher:D ExoPlayer:I > "$bilder/logcat.txt"

# Beim ersten Start legt die App fehlende Unterordner selbst an; die Probe prüft das.
adb shell rm -r /sdcard/Music/Lauscher/Hörbücher
scripts/android/release-probe.py "$apks/release/app-release.apk" "$bilder"
release=$?
adb logcat -d -v brief '*:E' > "$bilder/logcat-release.txt"
grep -q '^OK (' "$bilder/ergebnis.txt" && [ $release = 0 ]
