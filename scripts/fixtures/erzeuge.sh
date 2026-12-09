#!/usr/bin/env bash
# Erzeugt die Test-Fixtures: kleine stille Audiodateien mit Tags und Kapiteln, als Quellordner-Baum.
# Braucht ffmpeg und python3. Die Ausgabe ist reproduzierbar (bitexact) und liegt im Repo.
#
# Aufruf: bash scripts/fixtures/erzeuge.sh
set -euo pipefail

hier="$(cd "$(dirname "$0")" && pwd)"
ziel="$hier/../../Kern/Tests/KernTests/Fixtures/Quellordner"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

ff() { ffmpeg -hide_banner -loglevel error -nostdin -y "$@"; }
still() { echo "-f lavfi -t $1 -i anullsrc=r=22050:cl=mono"; }
genau=(-fflags +bitexact -flags:a +bitexact)

rm -rf "$ziel"
mkdir -p "$ziel/Hörbücher/Die Testreihe" "$ziel/Musik/Testalbum" "$ziel/Musik/Lose Dateien"

# Cover: einfarbiges PNG, 64×64.
ff -f lavfi -i color=c=0xD9531E:s=64x64 -frames:v 1 -fflags +bitexact -flags +bitexact "$tmp/cover.png"

# --- Hörbuch im Serienordner „Die Testreihe“: M4B mit drei Kapiteln, Titel, Autor und Serien-Tags
# (SERIES/PART als Freiform-Tags wie bei tone/Audible). Der Tag nennt bewusst eine andere Serie als
# der Ordner, damit Tests den Vorrang „Tag vor Ordner“ sehen.
cat > "$tmp/kapitel.txt" <<'META'
;FFMETADATA1
title=Der zweite Band
artist=Erika Muster
album=Der zweite Band

[CHAPTER]
TIMEBASE=1/1000
START=0
END=1000
title=Erstes Kapitel

[CHAPTER]
TIMEBASE=1/1000
START=1000
END=2000
title=Zweites Kapitel

[CHAPTER]
TIMEBASE=1/1000
START=2000
END=3000
title=Drittes Kapitel
META
buch="$ziel/Hörbücher/Die Testreihe/Band 2 [dQw4w9WgXcQ].m4b"
# shellcheck disable=SC2046
ff $(still 3) -i "$tmp/kapitel.txt" -map 0:a -map_metadata 1 -map_chapters 1 \
  -c:a aac -b:a 24k "${genau[@]}" -f ipod "$buch"
python3 -I "$hier/freeform.py" "$buch" com.pilabor.tone SERIES="Die Tagreihe" PART=2

# --- Hörbuch ohne Ordner und ohne Kapitel: Serie nur aus den Tags.
lose="$ziel/Hörbücher/Lose Folge.m4b"
# shellcheck disable=SC2046
ff $(still 2) -c:a aac -b:a 24k -metadata title="Die lose Folge" -metadata artist="Erika Muster" \
  "${genau[@]}" -f ipod "$lose"
python3 -I "$hier/freeform.py" "$lose" com.pilabor.tone SERIES="Die Tagreihe" PART=1

# --- Hörbuch als MP3 ohne Titel-Tag, mit YouTube-ID im Dateinamen und eingebettetem Cover:
# Name kommt aus dem Dateinamen ohne „[…]“-ID.
# shellcheck disable=SC2046
ff $(still 2) -i "$tmp/cover.png" -map 0:a -map 1:v \
  -c:a libmp3lame -b:a 32k -c:v png -disposition:v attached_pic -map_metadata -1 \
  -metadata artist="Erika Muster" -metadata:s:v title="Album cover" -metadata:s:v comment="Cover (front)" \
  -id3v2_version 3 -write_id3v1 0 "${genau[@]}" "$ziel/Hörbücher/Ohne Titel [aBcDeFgHiJ0].mp3"

# --- Hörbuch als OGG (Opus): spielt iOS nicht ab, muss als „nicht abspielbar“ erscheinen.
# shellcheck disable=SC2046
ff $(still 2) -ar 48000 -c:a libopus -b:a 16k "${genau[@]}" "$ziel/Hörbücher/Kaputt.ogg"

# --- Musik: MP3 mit Album-Tags und eingebettetem Cover.
# shellcheck disable=SC2046
ff $(still 2) -i "$tmp/cover.png" -map 0:a -map 1:v \
  -c:a libmp3lame -b:a 32k -c:v png -disposition:v attached_pic \
  -metadata title="Erster Titel" -metadata artist="Testband" -metadata album_artist="Testband" \
  -metadata album="Testalbum" -metadata track="1/2" -metadata date=2024 \
  -metadata:s:v title="Album cover" -metadata:s:v comment="Cover (front)" \
  -id3v2_version 3 -write_id3v1 0 "${genau[@]}" "$ziel/Musik/Testalbum/01 Erster Titel.mp3"

# --- Musik: MP3 ganz ohne Tags.
# shellcheck disable=SC2046
ff $(still 2) -map_metadata -1 -c:a libmp3lame -b:a 32k \
  -id3v2_version 0 -write_id3v1 0 -write_xing 0 "${genau[@]}" "$ziel/Musik/Lose Dateien/ohne tags.mp3"

# --- OGG (Opus): spielt iOS nicht ab, muss als „nicht abspielbar“ erscheinen.
# shellcheck disable=SC2046
ff $(still 2) -ar 48000 -c:a libopus -b:a 16k -metadata title="Ogg-Titel" "${genau[@]}" \
  "$ziel/Musik/Lose Dateien/stueck.ogg"

echo "Fixtures erzeugt in Kern/Tests/KernTests/Fixtures/Quellordner:"
(cd "$ziel" && find . -type f | LC_ALL=C sort)
