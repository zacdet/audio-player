#!/bin/bash
# Erzeugt eine erfundene Bibliothek (Töne statt Musik) für den Rundgang im Emulator: <ziel>/Musik und <ziel>/Hörbücher.
# Aufruf: scripts/android/demo-bibliothek.sh <ziel>
set -euo pipefail
ziel=${1:?Aufruf: $0 <ziel>}
mkdir -p "$ziel/Musik" "$ziel/Hörbücher"
ablage=$(mktemp -d)
trap 'rm -rf "$ablage"' EXIT
ff() { ffmpeg -nostdin -loglevel error -y "$@"; }

# Die Dateien hängen nicht voneinander ab und entstehen nebeneinander.
laufend=()
nebenher() { "$@" & laufend+=($!); }
warte() { local n; for n in "${laufend[@]}"; do wait "$n"; done; laufend=(); }

cover() { # datei farbe1 farbe2
    ff -f lavfi -i "gradients=s=600x600:c0=$2:c1=$3:n=2:x0=0:y0=0:x1=600:y1=600" -frames:v 1 -q:v 4 "$1"
}

titel() { # album kuenstler jahr nummer name sekunden ton
    local ordner="$ziel/Musik/$2/$1"
    mkdir -p "$ordner"
    ff -f lavfi -i "sine=f=$7:r=44100:d=$6" -i "$ablage/$1.jpg" -map 0 -map 1 -af "volume=0.3" -c:a libmp3lame -b:a 96k -c:v copy \
        -id3v2_version 3 -disposition:v attached_pic -metadata title="$5" -metadata artist="$2" -metadata album="$1" \
        -metadata album_artist="$2" -metadata date="$3" -metadata track="$4" "$ordner/$(printf %02d "$4") $5.mp3"
}

nebenher cover "$ablage/Nordlicht.jpg" 0x1F4E5F 0x79C99E
nebenher cover "$ablage/Stadt bei Nacht.jpg" 0x2B1B4D 0xE86A92
nebenher cover "$ablage/Sommerregen.jpg" 0x2F6FDB 0xBFE3FF
nebenher cover "$ablage/Der Leuchtturm.jpg" 0xD9531E 0xFFD9A0
nebenher cover "$ablage/Die Karte.jpg" 0x3C7D5A 0xE9F0C9
warte

nummer=0
for name in "Polarnacht" "Eisblumen" "Ein sehr langer Titel, der auf keinem Handy in eine einzige Zeile passt" "Morgenrot" "Heimweg"; do
    nummer=$((nummer + 1)); nebenher titel "Nordlicht" "Die Fjordfinken" 2021 $nummer "$name" 40 $((220 + nummer * 30))
done
nummer=0
for name in "Laternen" "Letzte Bahn" "Neonlicht" "Kiosk" "Drei Uhr früh"; do
    nummer=$((nummer + 1)); nebenher titel "Stadt bei Nacht" "Mila Sander" 2019 $nummer "$name" 30 $((330 + nummer * 20))
done
nebenher titel "Sommerregen" "Mila Sander" 2023 1 "Sommerregen" 25 440

# Dasselbe in den anderen Formaten, ohne Cover.
mkdir -p "$ziel/Musik/Formate"
nummer=0
for art in "flac flac" "m4a aac" "ogg libvorbis" "opus libopus" "wav pcm_s16le"; do
    nummer=$((nummer + 1)); set -- $art
    nebenher ff -f lavfi -i "sine=f=500:r=48000:d=12" -af "volume=0.3" -c:a "$2" -metadata title="Als $1" -metadata artist="Prüfstand" \
        -metadata album="Formate" -metadata track=$nummer "$ziel/Musik/Formate/$nummer.$1"
done
echo "kein Ton" > "$ziel/Musik/Formate/9 Kaputt.mp3"

buch() { # name autor sprecher kapitelzahl teil
    local kapitel="$ablage/$1.txt" sekunden=90
    { echo ";FFMETADATA1"; echo "title=$1"; echo "album=$1"; echo "artist=$2"; echo "composer=$3"
      for ((k = 0; k < $4; k++)); do
          echo "[CHAPTER]"; echo "TIMEBASE=1/1"; echo "START=$((k * sekunden))"; echo "END=$(((k + 1) * sekunden))"
          echo "title=Kapitel $((k + 1)): Unterwegs"
      done; } > "$kapitel"
    ff -f lavfi -i "sine=f=180:r=22050:d=$(($4 * sekunden))" -i "$kapitel" -i "$ablage/$1.jpg" -map 0 -map 2 -map_metadata 1 -map_chapters 1 \
        -af "volume=0.3" -c:a aac -b:a 32k -c:v copy -disposition:v attached_pic -f mp4 "$ziel/Hörbücher/${5:-}$1.m4b"
}
nebenher buch "Der Leuchtturm" "Karla Brandt" "Jonas Weil" 8
nebenher buch "Die Karte" "Karla Brandt" "Jonas Weil" 5
nebenher ff -f lavfi -i "sine=f=200:r=22050:d=300" -af "volume=0.3" -c:a libmp3lame -b:a 32k -metadata title="Ohne Kapitel" -metadata artist="Tom Reiher" \
    "$ziel/Hörbücher/Ohne Kapitel.mp3"

warte

printf '#EXTM3U\nDie Fjordfinken/Nordlicht/01 Polarnacht.mp3\nMila Sander/Stadt bei Nacht/04 Kiosk.mp3\nFehlt/Nicht da.mp3\n' > "$ziel/Abendliste.m3u"
