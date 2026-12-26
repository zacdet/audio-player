package io.github.zacdet.audioplayer.kern

/** Was eine Audiodatei über sich sagt, gleich in welchem Format. Texte sind nie leer. */
internal class Dateiangaben(
    /** Sekunden. */
    val dauer: Double,
    val titel: String? = null,
    val album: String? = null,
    val kuenstler: String? = null,
    val albumkuenstler: String? = null,
    val autor: String? = null,
    val komponist: String? = null,
    val sprecher: String? = null,
    val titelnummer: Int? = null,
    val cdNummer: Int? = null,
    val datum: String? = null,
    val veroeffentlichungstyp: String? = null,
    val serie: String? = null,
    val teil: String? = null,
    val hatCover: Boolean = false,
    /** Nur, wenn beim Lesen danach gefragt wurde. */
    val cover: ByteArray? = null,
    val kapitel: List<Kapitel> = emptyList(),
    val istAlac: Boolean = false,
) {
    /** Die Jahreszahl vorn im Datums-Tag („2003“, „2003-05-01“). */
    val jahr: Int?
        get() = datum?.take(4)?.takeIf { it.length == 4 && it.all { ziffer -> ziffer in '0'..'9' } }?.toInt()?.takeIf { it > 0 }
}

/** Sammelt Texte unter Schlüsseln; der erste Wert eines Schlüssels gilt. */
internal class Texte {
    private val werte = HashMap<String, String>()

    fun merke(schluessel: String, wert: String?) {
        wert.oderNull()?.let { werte.putIfAbsent(schluessel.uppercase(), it) }
    }

    /** Der erste vorhandene unter [schluessel], in dieser Reihenfolge. */
    operator fun get(vararg schluessel: String): String? = schluessel.firstNotNullOfOrNull { werte[it.uppercase()] }

    /** „3/12“ oder „3“; 0 zählt als keine. */
    fun nummer(vararg schluessel: String): Int? =
        this[*schluessel]?.substringBefore('/')?.trim()?.toIntOrNull()?.takeIf { it > 0 }
}

/** Liest Länge, Tags, Cover und Kapitel. Ein eigener Leser, weil Android Kapitel und viele Tags nicht nennt. */
internal object Tagleser {
    /**
     * null, wenn die Datei kein lesbares Audio ist. [mitCover]: auch die Bytes des Covers, sonst nur, ob es
     * eins gibt.
     */
    fun lies(quelle: Datenquelle, mitCover: Boolean = false): Dateiangaben? {
        val leser = Leser(quelle)
        if (leser.laenge < 12) return null
        val id3 = Id3.lies(leser, 0, mitCover)
        val anfang = id3?.ende ?: 0
        val marke = leser.ascii(anfang, 4)
        val angaben = when {
            marke == "fLaC" -> Flac.lies(leser, anfang, mitCover)
            marke == "OggS" -> Ogg.lies(leser, anfang, mitCover)
            marke == "RIFF" && leser.ascii(anfang + 8, 4) == "WAVE" -> Wav.lies(leser, anfang, mitCover)
            leser.ascii(anfang + 4, 4) in mp4Anfaenge -> Mp4.lies(leser, mitCover)
            else -> Mpeg.lies(leser, anfang, id3)
        }
        return angaben?.takeIf { it.dauer.isFinite() && it.dauer > 0 }
    }

    private val mp4Anfaenge = setOf("ftyp", "moov", "mdat", "free", "skip", "wide")
}
