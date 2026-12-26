package io.github.zacdet.audioplayer.kern

import java.io.ByteArrayOutputStream
import java.io.EOFException
import java.util.Base64

/** Vorbis-Kommentare, wie FLAC und Ogg sie tragen. */
internal class Vorbiskommentar(leser: Leser, start: Long, ende: Long, private val mitCover: Boolean) {
    val texte = Texte()
    var hatCover = false
        private set
    var cover: ByteArray? = null
        private set

    init {
        try {
            var stelle = start + 4 + leser.u32le(start)
            val anzahl = leser.u32le(stelle)
            stelle += 4
            var i = 0L
            while (i++ < anzahl && stelle + 4 <= ende) {
                val laenge = leser.u32le(stelle)
                eintrag(leser, stelle + 4, minOf(laenge, ende - stelle - 4))
                stelle += 4 + laenge
            }
        } catch (_: EOFException) {
            // Abgeschnitten: Was bis hier gelesen ist, gilt.
        }
    }

    private fun eintrag(leser: Leser, stelle: Long, laenge: Long) {
        if (laenge > BILDNAME.length && leser.ascii(stelle, BILDNAME.length).equals(BILDNAME, ignoreCase = true)) {
            hatCover = true
            if (!mitCover || laenge > Leser.GRENZE) return
            val wert = leser.bytes(stelle + BILDNAME.length, (laenge - BILDNAME.length).toInt())
            try {
                bild(Base64.getMimeDecoder().decode(wert))
            } catch (_: IllegalArgumentException) {
                // Kein Base64: kein Cover.
            }
        } else if (laenge in 1..Leser.TEXTGRENZE) {
            val text = String(leser.bytes(stelle, laenge.toInt()), Charsets.UTF_8)
            val name = text.substringBefore('=', "")
            if (name.isNotEmpty()) texte.merke(name, text.substringAfter('='))
        }
    }

    /** Ein Bildblock, wie FLAC ihn speichert. */
    fun bild(daten: ByteArray) {
        hatCover = true
        if (!mitCover || cover != null) return
        try {
            val leser = Leser(Speicherquelle(daten))
            val nachTyp = 8 + leser.u32(4)
            val nachBeschreibung = nachTyp + 4 + leser.u32(nachTyp)
            cover = leser.bytes(nachBeschreibung + 20, leser.u32(nachBeschreibung + 16).toInt())
        } catch (_: EOFException) {
            // Kaputtes Bild: kein Cover.
        }
    }

    fun angaben(dauer: Double) = Dateiangaben(
        dauer = dauer,
        titel = texte["TITLE"],
        album = texte["ALBUM"],
        kuenstler = texte["ARTIST"],
        albumkuenstler = texte["ALBUMARTIST", "ALBUM ARTIST"],
        komponist = texte["COMPOSER"],
        sprecher = texte["NARRATOR"],
        titelnummer = texte.nummer("TRACKNUMBER"),
        cdNummer = texte.nummer("DISCNUMBER"),
        datum = texte["DATE", "YEAR"],
        veroeffentlichungstyp = texte["RELEASETYPE", "MUSICBRAINZ_ALBUMTYPE"],
        hatCover = hatCover,
        cover = cover,
    )

    companion object {
        /** Ein Kommentar ohne Einträge. */
        fun leer(mitCover: Boolean) = Vorbiskommentar(Leser(Speicherquelle(ByteArray(8))), 0, 8, mitCover)

        private const val BILDNAME = "METADATA_BLOCK_PICTURE="
    }
}

internal object Flac {
    fun lies(leser: Leser, anfang: Long, mitCover: Boolean): Dateiangaben? {
        var stelle = anfang + 4
        var dauer = 0.0
        var kommentar = Vorbiskommentar.leer(mitCover)
        val bilder = mutableListOf<Pair<Long, Int>>()
        while (true) {
            val kopf = leser.u8(stelle)
            val laenge = leser.u24(stelle + 1)
            val inhalt = stelle + 4
            when (kopf and 0x7F) {
                0 -> {
                    val rate = leser.u24(inhalt + 10) shr 4
                    val proben = (leser.u8(inhalt + 13) and 15).toLong() shl 32 or leser.u32(inhalt + 14)
                    if (rate > 0) dauer = proben.toDouble() / rate
                }
                4 -> kommentar = Vorbiskommentar(leser, inhalt, minOf(inhalt + laenge, leser.laenge), mitCover)
                6 -> bilder.add(inhalt to laenge)
            }
            stelle = inhalt + laenge
            if (kopf and 0x80 != 0) break
        }
        for ((ort, laenge) in bilder) kommentar.bild(if (mitCover) leser.bytes(ort, laenge) else ByteArray(0))
        return kommentar.angaben(dauer)
    }
}

/** Ogg mit Opus, Vorbis oder FLAC. */
internal object Ogg {
    fun lies(leser: Leser, anfang: Long, mitCover: Boolean): Dateiangaben? {
        val nummer = leser.u32le(anfang + 14)
        val pakete = pakete(leser, anfang, nummer, if (mitCover) Leser.GRENZE else Leser.TEXTGRENZE)
        val kopf = pakete.firstOrNull() ?: return null
        val zweites = pakete.getOrNull(1) ?: ByteArray(0)
        val innen = Leser(Speicherquelle(kopf))
        val rate: Long
        var vorlauf = 0
        val kommentarstelle: Int
        when {
            innen.ascii(0, 8) == "OpusHead" -> {
                rate = 48000
                vorlauf = innen.u16le(10)
                kommentarstelle = 8
            }
            innen.ascii(1, 6) == "vorbis" -> {
                rate = innen.u32le(12)
                kommentarstelle = 7
            }
            innen.ascii(1, 4) == "FLAC" -> {
                // 9 Bytes Kopf, „fLaC“, 4 Bytes Blockkopf, dann STREAMINFO.
                rate = (innen.u24(17 + 10) shr 4).toLong()
                kommentarstelle = 4
            }
            else -> return null
        }
        if (rate <= 0) return null
        val ende = letzteStelle(leser, nummer) ?: return null
        val kommentar =
            if (zweites.size > kommentarstelle) Vorbiskommentar(Leser(Speicherquelle(zweites)), kommentarstelle.toLong(), zweites.size.toLong(), mitCover)
            else Vorbiskommentar.leer(mitCover)
        return kommentar.angaben((ende - vorlauf).toDouble() / rate)
    }

    /** Die ersten beiden Pakete der Spur: Kopf und Kommentar, auch über mehrere Seiten; ab [grenze] abgeschnitten. */
    private fun pakete(leser: Leser, anfang: Long, nummer: Long, grenze: Int): List<ByteArray> {
        val fertig = mutableListOf<ByteArray>()
        val laufend = ByteArrayOutputStream()
        var stelle = anfang
        while (fertig.size < 2 && leser.ascii(stelle, 4) == "OggS" && laufend.size() < grenze) {
            val abschnitte = leser.u8(stelle + 26)
            var inhalt = stelle + 27 + abschnitte
            val gehoert = leser.u32le(stelle + 14) == nummer
            for (i in 0 until abschnitte) {
                val laenge = leser.u8(stelle + 27 + i)
                if (gehoert && fertig.size < 2) {
                    laufend.write(leser.bytes(inhalt, laenge))
                    if (laenge < 255) {
                        fertig.add(laufend.toByteArray())
                        laufend.reset()
                    }
                }
                inhalt += laenge
            }
            stelle = inhalt
        }
        if (fertig.size == 1 && laufend.size() > 0) fertig.add(laufend.toByteArray())
        return fertig
    }

    /** Die Zeitmarke der letzten Seite, gesucht vom Ende der Datei her. */
    private fun letzteStelle(leser: Leser, nummer: Long): Long? {
        // Eine Seite ist höchstens 65 307 Bytes lang.
        for (fenster in longArrayOf(1 shl 16, 1 shl 18, 1 shl 21)) {
            val ab = maxOf(0, leser.laenge - fenster)
            val daten = leser.bytes(ab, (leser.laenge - ab).toInt())
            val innen = Leser(Speicherquelle(daten))
            var i = daten.size - 27
            while (i >= 0) {
                if (daten[i] == 'O'.code.toByte() && innen.ascii(i.toLong(), 4) == "OggS" && innen.u32le(i + 14L) == nummer) {
                    val marke = innen.u64le(i + 6L)
                    if (marke > 0) return marke
                }
                i--
            }
            if (ab == 0L) break
        }
        return null
    }
}

internal object Wav {
    fun lies(leser: Leser, anfang: Long, mitCover: Boolean): Dateiangaben? {
        var stelle = anfang + 12
        var bytesJeSekunde = 0L
        var daten = 0L
        var id3: Id3? = null
        val info = Texte()
        while (stelle + 8 <= leser.laenge) {
            val typ = leser.ascii(stelle, 4)
            val laenge = leser.u32le(stelle + 4)
            val inhalt = stelle + 8
            when (typ) {
                "fmt " -> bytesJeSekunde = leser.u32le(inhalt + 8)
                "data" -> daten = minOf(laenge, leser.laenge - inhalt)
                "id3 ", "ID3 " -> id3 = Id3.lies(leser, inhalt, mitCover)
                "LIST" -> if (leser.ascii(inhalt, 4) == "INFO") liesInfo(leser, inhalt + 4, minOf(inhalt + laenge, leser.laenge), info)
            }
            stelle = inhalt + laenge + (laenge and 1)
        }
        if (bytesJeSekunde <= 0) return null
        val dauer = daten.toDouble() / bytesJeSekunde
        return id3?.angaben(dauer) ?: Dateiangaben(
            dauer = dauer, titel = info["INAM"], kuenstler = info["IART"], album = info["IPRD"], datum = info["ICRD"],
            titelnummer = info.nummer("ITRK", "IPRT"),
        )
    }

    private fun liesInfo(leser: Leser, von: Long, bis: Long, info: Texte) {
        var stelle = von
        while (stelle + 8 <= bis) {
            val laenge = leser.u32le(stelle + 4)
            if (stelle + 8 + laenge > bis) return
            info.merke(leser.ascii(stelle, 4), String(leser.bytes(stelle + 8, laenge.toInt()), Charsets.UTF_8).trimEnd('\u0000'))
            stelle += 8 + laenge + (laenge and 1)
        }
    }
}
