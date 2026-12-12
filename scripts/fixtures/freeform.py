"""Schreibt iTunes-Freiform-Tags (`----:<mean>:<name>`) oder einfache iTunes-Atome in eine MP4/M4B-Datei.

ffmpeg schreibt eigene Schlüssel nur als QuickTime-`mdta`-Tags; Hörbuch-Exporte (tone, Audible)
nutzen dagegen Freiform-Atome wie `----:com.pilabor.tone:SERIES`. Dieses Skript hängt sie an das
vorhandene `moov/udta/meta/ilst` an. Es braucht nur die Standardbibliothek.

Aufruf: python3 -I freeform.py <datei> <mean> NAME=WERT [NAME=WERT ...]
Mit <mean> = `-` entstehen statt Freiform-Atomen einfache iTunes-Atome, NAME ist dann der
Atomname (z. B. `©nrt` für den Sprecher).
"""

import struct
import sys

def atome(daten, start, ende):
    pos = start
    while pos < ende:
        groesse, typ = struct.unpack(">I4s", daten[pos : pos + 8])
        if groesse < 8:
            raise SystemExit(f"Atom {typ!r} bei {pos}: Größe {groesse} wird nicht unterstützt")
        yield pos, groesse, typ
        pos += groesse


def finde(daten, start, ende, typ):
    for pos, groesse, t in atome(daten, start, ende):
        if t == typ:
            return pos, groesse
    raise SystemExit(f"Atom {typ.decode()} fehlt")


def atom(typ, inhalt):
    return struct.pack(">I4s", 8 + len(inhalt), typ) + inhalt


def freiform(mean, name, wert):
    return atom(
        b"----",
        atom(b"mean", b"\0\0\0\0" + mean.encode())
        + atom(b"name", b"\0\0\0\0" + name.encode())
        + atom(b"data", struct.pack(">II", 1, 0) + wert.encode()),
    )


def main():
    if len(sys.argv) < 4:
        raise SystemExit(__doc__)
    pfad, mean, paare = sys.argv[1], sys.argv[2], sys.argv[3:]
    with open(pfad, "rb") as f:
        daten = bytearray(f.read())

    moov, moov_g = finde(daten, 0, len(daten), b"moov")
    mdat, _ = finde(daten, 0, len(daten), b"mdat")
    if moov < mdat:
        # Liegt moov vor mdat, verschiebt das Einfügen die Audiodaten und die Chunk-Offsets stimmen nicht mehr.
        raise SystemExit("moov liegt vor mdat (faststart); nicht unterstützt")

    udta, udta_g = finde(daten, moov + 8, moov + moov_g, b"udta")
    meta, meta_g = finde(daten, udta + 8, udta + udta_g, b"meta")
    # meta ist ein Full-Atom: 4 Byte Version/Flags vor den Kindern.
    ilst, ilst_g = finde(daten, meta + 12, meta + meta_g, b"ilst")

    neu = b""
    for paar in paare:
        name, _, wert = paar.partition("=")
        if mean == "-":
            typ = name.encode("latin-1")
            if len(typ) != 4:
                raise SystemExit(f"Atomname {name!r} muss genau 4 Zeichen haben")
            neu += atom(typ, atom(b"data", struct.pack(">II", 1, 0) + wert.encode()))
        else:
            neu += freiform(mean, name, wert)

    ende_ilst = ilst + ilst_g
    daten[ende_ilst:ende_ilst] = neu
    for pos in (moov, udta, meta, ilst):
        alt = struct.unpack(">I", daten[pos : pos + 4])[0]
        daten[pos : pos + 4] = struct.pack(">I", alt + len(neu))

    with open(pfad, "wb") as f:
        f.write(daten)


if __name__ == "__main__":
    main()
