package io.github.zacdet.audioplayer.kern

import java.nio.charset.Charset

/** ID3v2-Tag (2.2 bis 2.4) am Anfang einer Datei oder in einem WAV-Block. */
internal class Id3(
    val texte: Texte,
    val hatCover: Boolean,
    val cover: ByteArray?,
    val kapitel: List<Kapitelmarke>,
    /** Erste Stelle hinter dem Tag. */
    val ende: Long,
) {
    data class Kapitelmarke(val name: String?, val beginn: Double, val ende: Double)

    fun kapitel(dauer: Double): List<Kapitel> = kapitel.sortedBy { it.beginn }.mapIndexed { nummer, marke ->
        Kapitel(marke.name ?: "Kapitel ${nummer + 1}", marke.beginn, minOf(marke.ende, dauer))
    }

    fun angaben(dauer: Double) = Dateiangaben(
        dauer = dauer,
        titel = texte["TIT2"],
        album = texte["TALB"],
        kuenstler = texte["TPE1"],
        albumkuenstler = texte["TPE2"],
        komponist = texte["TCOM"],
        titelnummer = texte.nummer("TRCK"),
        cdNummer = texte.nummer("TPOS"),
        datum = texte["TDRC", "TYER", "TDRL"],
        veroeffentlichungstyp = texte["TXXX:MUSICBRAINZ ALBUM TYPE", "TXXX:RELEASETYPE"],
        hatCover = hatCover,
        cover = cover,
        kapitel = kapitel(dauer),
    )

    companion object {
        /** Kurze Namen aus Version 2.2. */
        private val alt = mapOf(
            "TT2" to "TIT2", "TAL" to "TALB", "TP1" to "TPE1", "TP2" to "TPE2", "TCM" to "TCOM", "TRK" to "TRCK",
            "TPA" to "TPOS", "TYE" to "TYER", "TXX" to "TXXX", "PIC" to "APIC",
        )

        fun lies(leser: Leser, anfang: Long, mitCover: Boolean): Id3? {
            if (leser.ascii(anfang, 3) != "ID3") return null
            val version = leser.u8(anfang + 3)
            val flags = leser.u8(anfang + 5)
            val groesse = syncsafe(leser.u32(anfang + 6))
            val ende = anfang + 10 + groesse + if (flags and 0x10 != 0) 10 else 0
            val sammler = Sammler(version, mitCover)
            val grenze = if (mitCover) Leser.GRENZE else Leser.TEXTGRENZE
            if (version in 2..4) {
                try {
                    if (flags and 0x80 != 0 && version < 4) {
                        // Ganzer Tag „unsynchronisiert“: erst zurückrechnen, dann lesen.
                        val roh = ohneSync(leser.bytes(anfang + 10, minOf(groesse, leser.laenge - anfang - 10, grenze.toLong()).toInt()))
                        val innen = Leser(Speicherquelle(roh))
                        sammler.rahmen(innen, nachZusatzkopf(innen, 0, version, flags), innen.laenge)
                    } else {
                        val stopp = minOf(anfang + 10 + groesse, leser.laenge)
                        sammler.rahmen(leser, nachZusatzkopf(leser, anfang + 10, version, flags), stopp)
                    }
                } catch (_: java.io.EOFException) {
                    // Abgeschnittener Tag: Was bis hier gelesen ist, gilt.
                }
            }
            return Id3(sammler.texte, sammler.hatCover, sammler.cover, sammler.kapitel, ende)
        }

        private fun nachZusatzkopf(leser: Leser, stelle: Long, version: Int, flags: Int): Long = when {
            version == 2 || flags and 0x40 == 0 -> stelle
            version == 3 -> stelle + 4 + leser.u32(stelle)
            else -> stelle + syncsafe(leser.u32(stelle))
        }

        fun syncsafe(wert: Long): Long =
            (wert and 0x7F) or (wert shr 1 and 0x3F80) or (wert shr 2 and 0x1FC000) or (wert shr 3 and 0xFE00000)

        fun ohneSync(daten: ByteArray): ByteArray {
            val ziel = ByteArray(daten.size)
            var n = 0
            var i = 0
            while (i < daten.size) {
                ziel[n++] = daten[i]
                if (daten[i] == 0xFF.toByte() && i + 1 < daten.size && daten[i + 1] == 0.toByte()) i++
                i++
            }
            return ziel.copyOf(n)
        }

        /** ID3v1 am Ende der Datei, für alte MP3 ohne neueren Tag. */
        fun liesAlt(leser: Leser): Texte? {
            val stelle = leser.laenge - 128
            if (stelle < 0 || leser.ascii(stelle, 3) != "TAG") return null
            val texte = Texte()
            fun feld(ab: Int, laenge: Int) = leser.ascii(stelle + ab, laenge).substringBefore('\u0000')
            texte.merke("TIT2", feld(3, 30))
            texte.merke("TPE1", feld(33, 30))
            texte.merke("TALB", feld(63, 30))
            texte.merke("TYER", feld(93, 4))
            if (leser.u8(stelle + 125) == 0) texte.merke("TRCK", leser.u8(stelle + 126).toString())
            return texte
        }
    }

    private class Sammler(private val version: Int, private val mitCover: Boolean) {
        val texte = Texte()
        var hatCover = false
        var cover: ByteArray? = null
        private var coverIstVorn = false
        val kapitel = mutableListOf<Kapitelmarke>()

        fun rahmen(leser: Leser, von: Long, bis: Long, ziel: (String, ByteArray) -> Unit = this::verarbeite) {
            var stelle = von
            val kopf = if (version == 2) 6 else 10
            while (stelle + kopf < bis) {
                val kurz = leser.ascii(stelle, if (version == 2) 3 else 4)
                if (kurz.any { it !in 'A'..'Z' && it !in '0'..'9' }) return
                val groesse = when (version) {
                    2 -> leser.u24(stelle + 3).toLong()
                    3 -> leser.u32(stelle + 4)
                    else -> groesse24(leser, stelle, bis)
                }
                val flags = if (version == 2) 0 else leser.u8(stelle + 9)
                val inhalt = stelle + kopf
                val name = alt[kurz] ?: kurz
                if (name == "APIC" && !mitCover && groesse > 0) hatCover = true
                if (inhalt + groesse > bis) return
                if (name == "APIC" && mitCover || name == "CHAP" || name.startsWith("T")) {
                    if (groesse in 1..(if (name == "APIC") Leser.GRENZE else Leser.TEXTGRENZE)) {
                        auspacken(leser.bytes(inhalt, groesse.toInt()), flags)?.let { ziel(name, it) }
                    }
                }
                stelle = inhalt + groesse
            }
        }

        /** In 2.4 ist die Größe „syncsafe“; manche Programme schreiben sie trotzdem gewöhnlich. */
        private fun groesse24(leser: Leser, stelle: Long, bis: Long): Long {
            val roh = leser.u32(stelle + 4)
            val sicher = syncsafe(roh)
            if (roh == sicher) return sicher
            if (roh and 0x80808080L != 0L) return roh
            fun passt(groesse: Long): Boolean {
                val danach = stelle + 10 + groesse
                if (danach == bis) return true
                if (danach + 4 > bis) return false
                val naechster = leser.ascii(danach, 4)
                return naechster.all { it in 'A'..'Z' || it in '0'..'9' } || naechster.all { it == '\u0000' }
            }
            return if (!passt(sicher) && passt(roh)) roh else sicher
        }

        /** Rückt Zusatzfelder und „Unsynchronisation“ heraus; null bei Verschlüsselung und Kompression. */
        private fun auspacken(daten: ByteArray, flags: Int): ByteArray? {
            if (version == 3) return if (flags and 0xC0 != 0) null else if (flags and 0x20 != 0) daten.drop(1) else daten
            if (version != 4) return daten
            if (flags and 0x0C != 0) return null
            var ab = 0
            if (flags and 0x40 != 0) ab += 1
            if (flags and 0x01 != 0) ab += 4
            val rest = if (ab in 1..daten.size) daten.drop(ab) else daten
            return if (flags and 0x02 != 0) ohneSync(rest) else rest
        }

        private fun ByteArray.drop(anzahl: Int) = copyOfRange(minOf(anzahl, size), size)

        private fun verarbeite(name: String, daten: ByteArray) {
            when (name) {
                "TXXX" -> {
                    val (beschreibung, rest) = geteilterText(daten)
                    texte.merke("TXXX:${beschreibung.trim()}", rest.substringBefore('\u0000'))
                }
                "APIC" -> bild(daten)
                "CHAP" -> kapitelmarke(daten)
                else -> texte.merke(name, text(daten))
            }
        }

        private fun text(daten: ByteArray): String? {
            if (daten.isEmpty()) return null
            return dekodiere(daten, 1, daten.size, daten[0].toInt()).trimStart('\u0000').substringBefore('\u0000')
        }

        private fun geteilterText(daten: ByteArray): Pair<String, String> {
            if (daten.isEmpty()) return "" to ""
            val kodierung = daten[0].toInt()
            val trenner = textende(daten, 1, kodierung)
            val breite = if (kodierung == 1 || kodierung == 2) 2 else 1
            return dekodiere(daten, 1, trenner, kodierung) to
                dekodiere(daten, minOf(trenner + breite, daten.size), daten.size, kodierung)
        }

        private fun bild(daten: ByteArray) {
            if (daten.size < 6) return
            val kodierung = daten[0].toInt()
            // 2.2: drei Zeichen Format; sonst ein MIME-Typ bis zur Null.
            val typstelle = if (version == 2) 4 else textende(daten, 1, 0) + 1
            if (typstelle >= daten.size) return
            val beschreibungsende = textende(daten, typstelle + 1, kodierung)
            val ab = beschreibungsende + if (kodierung == 1 || kodierung == 2) 2 else 1
            if (ab >= daten.size) return
            hatCover = true
            // Typ 3 ist die Vorderseite; sonst gilt das erste Bild.
            val vorn = daten[typstelle].toInt() == 3
            if (cover == null || vorn && !coverIstVorn) {
                cover = daten.copyOfRange(ab, daten.size)
                coverIstVorn = vorn
            }
        }

        private fun kapitelmarke(daten: ByteArray) {
            val ab = textende(daten, 0, 0) + 1
            if (ab + 16 > daten.size) return
            val leser = Leser(Speicherquelle(daten))
            var name: String? = null
            rahmen(leser, ab + 16L, leser.laenge) { rahmen, inhalt -> if (rahmen == "TIT2") name = text(inhalt).oderNull() }
            kapitel.add(Kapitelmarke(name, leser.u32(ab.toLong()) / 1000.0, leser.u32(ab + 4L) / 1000.0))
        }

        private fun textende(daten: ByteArray, ab: Int, kodierung: Int): Int {
            var stelle = ab
            if (kodierung == 1 || kodierung == 2) {
                while (stelle + 1 < daten.size) {
                    if (daten[stelle] == 0.toByte() && daten[stelle + 1] == 0.toByte()) return stelle
                    stelle += 2
                }
            } else {
                while (stelle < daten.size) {
                    if (daten[stelle] == 0.toByte()) return stelle
                    stelle++
                }
            }
            return daten.size
        }

        private fun dekodiere(daten: ByteArray, von: Int, bis: Int, kodierung: Int): String {
            if (von >= bis) return ""
            val zeichensatz: Charset = when (kodierung) {
                0 -> Charsets.ISO_8859_1
                1 -> Charsets.UTF_16
                2 -> Charsets.UTF_16BE
                else -> Charsets.UTF_8
            }
            // Ohne Marke ist UTF-16 in ID3 meist „little endian“.
            if (kodierung == 1 && bis - von >= 2) {
                val marke = (daten[von].toInt() and 0xFF shl 8) or (daten[von + 1].toInt() and 0xFF)
                if (marke != 0xFEFF && marke != 0xFFFE) return String(daten, von, bis - von, Charsets.UTF_16LE)
            }
            return String(daten, von, bis - von, zeichensatz)
        }
    }
}

/** Bytes im Arbeitsspeicher als Quelle. */
internal class Speicherquelle(private val daten: ByteArray) : Datenquelle {
    override val laenge: Long get() = daten.size.toLong()

    override fun lies(stelle: Long, ziel: ByteArray, anzahl: Int): Int {
        val menge = minOf(anzahl.toLong(), laenge - stelle).toInt().coerceAtLeast(0)
        if (menge > 0) daten.copyInto(ziel, 0, stelle.toInt(), stelle.toInt() + menge)
        return menge
    }

    override fun close() = Unit
}
