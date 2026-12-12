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
mkdir -p "$ziel/Hörbücher/Die Testreihe" "$ziel/Musik/Testalbum" "$ziel/Musik/Lose Dateien" "$ziel/Musik/Doppelalbum" "$ziel/Musik/Kompilation"

# Cover: einfarbiges PNG, 64×64.
ff -f lavfi -i color=c=0xD9531E:s=64x64 -frames:v 1 -fflags +bitexact -flags +bitexact "$tmp/cover.png"

# --- Hörbuch im Serienordner „Die Testreihe“: M4B mit drei Kapiteln, Titel, Autor und Serien-Tags
# (SERIES/PART als Freiform-Tags wie bei tone/Audible) und Sprecher (©nrt). Der SERIES-Tag nennt
# bewusst eine andere Serie als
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
python3 -I "$hier/freeform.py" "$buch" - "©nrt=Max Leser"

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

# --- Musik: zweiter Titel desselben Albums, ohne Cover; der Künstler weicht vom Albumkünstler ab.
# shellcheck disable=SC2046
ff $(still 2) -map_metadata -1 -c:a libmp3lame -b:a 32k \
  -metadata title="Zweiter Titel" -metadata artist="Gastsängerin" -metadata album_artist="Testband" \
  -metadata album="Testalbum" -metadata track="2/2" -metadata disc="1/1" \
  -id3v2_version 3 -write_id3v1 0 "${genau[@]}" "$ziel/Musik/Testalbum/02 Zweiter Titel.mp3"

# --- Musik: M4A-Album über zwei CDs, Cover nur als cover.jpg im Ordner. Die Dateinamen sortieren
# bewusst anders als CD- und Titelnummer, damit Tests sehen, dass die Tags die Reihenfolge bestimmen.
# Jahr: verschieden je Titel (auch als volles Datum, einer ohne), damit Tests das früheste sehen.
doppel() { # <datei> <titel> <cd> <nummer> <datum>
  # shellcheck disable=SC2046
  ff $(still 1) -map_metadata -1 -c:a aac -b:a 24k \
    -metadata title="$2" -metadata artist="Solistin" -metadata album_artist="Verschiedene" \
    -metadata album="Doppelalbum" -metadata disc="$3/2" -metadata track="$4" -metadata date="$5" \
    "${genau[@]}" -f ipod "$ziel/Musik/Doppelalbum/$1"
}
doppel "a.m4a" "Drei" 2 1 "2003-05-01"
doppel "b.m4a" "Zwei" 1 2 ""
doppel "c.m4a" "Eins" 1 1 "2001"
# FLAC mit Vorbis-Kommentaren: Albumkünstler, CD- und Titelnummer stehen dort anders als in ID3 und MP4.
# shellcheck disable=SC2046
ff $(still 1) -map_metadata -1 -c:a flac \
  -metadata title="Vier" -metadata artist="Solistin" -metadata album_artist="Verschiedene" \
  -metadata album="Doppelalbum" -metadata disc="2/2" -metadata track="2" -metadata date=2002 \
  "${genau[@]}" "$ziel/Musik/Doppelalbum/d.flac"
ff -f lavfi -i color=c=0x46607A:s=64x64 -frames:v 1 -fflags +bitexact -flags +bitexact \
  "$ziel/Musik/Doppelalbum/cover.jpg"

# --- Musik: Ordnercover als folder.jpg für die Dateien ohne Tags.
ff -f lavfi -i color=c=0x5B6B5A:s=64x64 -frames:v 1 -fflags +bitexact -flags +bitexact \
  "$ziel/Musik/Lose Dateien/folder.jpg"

# --- Musik: Kompilation, deren Titel ein eigenes Cover eingebettet haben (PNG); das Album hat
# zusätzlich ein Ordnercover (JPEG), das als Album-Cover Vorrang hat.
# shellcheck disable=SC2046
ff $(still 1) -i "$tmp/cover.png" -map 0:a -map 1:v \
  -c:a libmp3lame -b:a 32k -c:v png -disposition:v attached_pic \
  -metadata title="Hit" -metadata artist="Sängerin" -metadata album_artist="Verschiedene" \
  -metadata album="Kompilation" -metadata track="1/1" \
  -metadata:s:v title="Album cover" -metadata:s:v comment="Cover (front)" \
  -id3v2_version 3 -write_id3v1 0 "${genau[@]}" "$ziel/Musik/Kompilation/01 Hit.mp3"
ff -f lavfi -i color=c=0x7A4660:s=64x64 -frames:v 1 -fflags +bitexact -flags +bitexact \
  "$ziel/Musik/Kompilation/cover.jpg"

# --- Musik: MP3 ganz ohne Tags.
# shellcheck disable=SC2046
ff $(still 2) -map_metadata -1 -c:a libmp3lame -b:a 32k \
  -id3v2_version 0 -write_id3v1 0 -write_xing 0 "${genau[@]}" "$ziel/Musik/Lose Dateien/ohne tags.mp3"

# --- OGG (Opus): spielt iOS nicht ab, muss als „nicht abspielbar“ erscheinen.
# shellcheck disable=SC2046
ff $(still 2) -ar 48000 -c:a libopus -b:a 16k -metadata title="Ogg-Titel" "${genau[@]}" \
  "$ziel/Musik/Lose Dateien/stueck.ogg"

# --- Hörbücher für die Erkennung von Titel und Autor (#56), eigener Ordner neben dem Quellordner.
# Je Datei eine Lage, wie sie in echten Hörbuch-Sammlungen vorkommt.
tags="$hier/../../Kern/Tests/KernTests/Fixtures/Tags"
rm -rf "$tags"
mkdir -p "$tags"
mp3() { # <datei> [-metadata …]
  local datei="$1"; shift
  # shellcheck disable=SC2046
  ff $(still 1) -map_metadata -1 -c:a libmp3lame -b:a 32k "$@" \
    -id3v2_version 3 -write_id3v1 0 "${genau[@]}" "$tags/$datei"
}
m4b() { # <datei> [-metadata …]
  local datei="$1"; shift
  # shellcheck disable=SC2046
  ff $(still 1) -map_metadata -1 -c:a aac -b:a 24k "$@" "${genau[@]}" -f ipod "$tags/$datei"
}
# M4B: Titel und Album gleich.
m4b "Weg.m4b" -metadata title="Der lange Weg" -metadata album="Der lange Weg" -metadata artist="Anna Autorin"
# MP3: Buchtitel im Album, im Titel ein Kapitelname.
mp3 "Track 01.mp3" -metadata album="Das Buch im Album" -metadata title="Kapitel 1" -metadata artist="Bernd Buchmann"
# MP3: Titel-Tag ist der Autor, kein Album.
mp3 "Der stille See.mp3" -metadata title="Clara Clausen" -metadata artist="Clara Clausen"
# MP3 ohne Tags, „Autor - Titel“.
mp3 "Dora Dichter - Die Nachtreise.mp3" -id3v2_version 0
# MP3 ohne Tags, „Titel Hörbuch Autor“ mit Zusatz und mehreren Leerzeichen.
mp3 "Gespräche im Wald   Hörbuch Emil Erzähler (128 kbps).mp3" -id3v2_version 0
# MP3: Autor nur als Albuminterpret (TPE2).
mp3 "Albuminterpret.mp3" -metadata album="Fremde Ufer" -metadata album_artist="Fritz Fährmann"
# M4B: Autor nur als Komponist.
m4b "Komponist.m4b" -metadata title="Gesang der Steine" -metadata composer="Greta Gräber"

# --- Musik für die Einordnung als Single oder Album (#65), eigener Ordner neben dem Quellordner.
# Je Album zwei verschiedene Titel, damit nur der Tag es zur Single macht; „Tag Album“ hat einen
# Titel, damit nur der Tag es zum Album macht.
art="$hier/../../Kern/Tests/KernTests/Fixtures/Albumart"
rm -rf "$art"
mkdir -p "$art/Tag Single MP3" "$art/Tag Single FLAC" "$art/Tag Single M4A" "$art/Tag Album"
for t in Eins Zwei; do
  # shellcheck disable=SC2046
  ff $(still 1) -map_metadata -1 -c:a libmp3lame -b:a 32k -metadata title="$t" -metadata artist="Band" \
    -metadata album="Tag Single MP3" -metadata "MusicBrainz Album Type=single" \
    -id3v2_version 3 -write_id3v1 0 "${genau[@]}" "$art/Tag Single MP3/$t.mp3"
  # shellcheck disable=SC2046
  ff $(still 1) -map_metadata -1 -c:a flac -metadata title="$t" -metadata artist="Band" \
    -metadata album="Tag Single FLAC" -metadata RELEASETYPE=single "${genau[@]}" "$art/Tag Single FLAC/$t.flac"
  # shellcheck disable=SC2046
  ff $(still 1) -map_metadata -1 -c:a aac -b:a 24k -metadata title="$t" -metadata artist="Band" \
    -metadata album="Tag Single M4A" "${genau[@]}" -f ipod "$art/Tag Single M4A/$t.m4a"
  python3 -I "$hier/freeform.py" "$art/Tag Single M4A/$t.m4a" com.apple.iTunes "MusicBrainz Album Type=single"
done
# shellcheck disable=SC2046
ff $(still 1) -map_metadata -1 -c:a libmp3lame -b:a 32k -metadata title="Song" -metadata artist="Band" \
  -metadata album="Tag Album" -metadata "MusicBrainz Album Type=album" \
  -id3v2_version 3 -write_id3v1 0 "${genau[@]}" "$art/Tag Album/Song.mp3"

echo "Fixtures erzeugt in Kern/Tests/KernTests/Fixtures/Quellordner und Fixtures/Tags:"
(cd "$ziel" && find . -type f | LC_ALL=C sort)
(cd "$tags" && find . -type f | LC_ALL=C sort)
(cd "$art" && find . -type f | LC_ALL=C sort)
