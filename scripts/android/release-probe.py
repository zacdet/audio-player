#!/usr/bin/env python3
"""Prüft die verkleinerte Release-APK im Emulator: Ordner freigeben, abspielen, neu starten.

R8 entfernt beim Release-Bau Code; was dabei kaputtgeht, zeigt der Rundgang mit der Debug-Fassung nicht.
Aufruf: release-probe.py <apk> <bilder-ordner>. Die Bibliothek liegt schon unter /sdcard/Music/Lauscher.
"""
import re
import subprocess
import sys
import time
import xml.etree.ElementTree as ET

APP = "io.github.zacdet.audioplayer"
apk, bilder = sys.argv[1:]


def adb(*befehl: str) -> str:
    return subprocess.run(["adb", *befehl], check=True, capture_output=True, text=True).stdout


def bild(name: str) -> None:
    with open(f"{bilder}/{name}.png", "wb") as datei:
        subprocess.run(["adb", "exec-out", "screencap", "-p"], check=True, stdout=datei)


def finde(muster: str, frist: float = 20) -> tuple[int, int]:
    """Mitte des ersten Elements, dessen Text oder Beschreibung passt."""
    ende = time.time() + frist
    while time.time() < ende:
        ausgabe = subprocess.run(["adb", "exec-out", "uiautomator", "dump", "/dev/tty"], capture_output=True, text=True).stdout
        if "<hierarchy" in ausgabe:
            for knoten in ET.fromstring(ausgabe[ausgabe.index("<hierarchy"):ausgabe.rindex(">") + 1]).iter("node"):
                if any(re.search(muster, knoten.get(feld, ""), re.I) for feld in ("text", "content-desc")):
                    x1, y1, x2, y2 = map(int, re.findall(r"\d+", knoten.get("bounds")))
                    return (x1 + x2) // 2, (y1 + y2) // 2
        time.sleep(0.5)
    bild("release-fehler")
    sys.exit(f"Nicht gefunden: {muster}")


def tippe(muster: str) -> None:
    x, y = finde(muster)
    adb("shell", "input", "tap", str(x), str(y))
    time.sleep(1)


def starte() -> None:
    adb("shell", "am", "start", "-W", "-n", f"{APP}/.Hauptaktivitaet")


def spielt() -> bool:
    sitzung = adb("shell", "dumpsys", "media_session").split(f"package={APP}", 1)
    return len(sitzung) == 2 and re.search(r"state=(PLAYING|3\b)", sitzung[1].split("package=", 1)[0]) is not None


subprocess.run(["adb", "uninstall", APP], capture_output=True)
adb("install", apk)
adb("logcat", "-c")
starte()
tippe("^Ordner wählen$")
tippe("^Music$")
tippe("^Lauscher$")
tippe("^(use this folder|diesen ordner verwenden)$")
tippe("^(allow|zulassen)$")
tippe("Nordlicht")
if "Hörbücher" not in adb("shell", "ls", "/sdcard/Music/Lauscher"):
    sys.exit("Der fehlende Unterordner wurde nicht angelegt.")
tippe("Polarnacht")
ende = time.time() + 15
while not spielt():
    if time.time() > ende:
        bild("release-fehler")
        sys.exit("Es spielt nichts.")
    time.sleep(0.5)
time.sleep(2)
bild("50-release-player")
adb("shell", "cmd", "media_session", "dispatch", "pause")
time.sleep(1)
adb("shell", "am", "force-stop", APP)
starte()
# Nach dem Neustart sind Freigabe und Bibliothek noch da.
finde("Nordlicht")
bild("51-release-neustart")
if "FATAL EXCEPTION" in adb("logcat", "-d", "-v", "brief", "*:E"):
    sys.exit("Absturz, siehe logcat.")
print("Release-Fassung in Ordnung")
