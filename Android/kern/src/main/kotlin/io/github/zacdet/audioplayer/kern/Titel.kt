package io.github.zacdet.audioplayer.kern

import kotlinx.serialization.Serializable
import kotlin.math.abs

/** Ein Musikstück: eine Audiodatei im Quellordner `Musik/`. Geordnet wird nur nach Tags. */
data class Titel(
    val url: String,
    /** Pfad relativ zum Quellordner, z. B. `Testalbum/01 Erster Titel.mp3`. */
    val pfad: String,
    /** Titel-Tag, sonst der Dateiname ohne Endung. */
    val name: String,
    val kuenstler: String = UNBEKANNT,
    /** Albumkünstler-Tag; fehlt er, gilt der Künstler. */
    val albumkuenstler: String? = null,
    /** Album-Tag, sonst der Ordner, in dem die Datei liegt (direkt im Quellordner: „Unbekannt“). */
    val album: String = UNBEKANNT,
    val titelnummer: Int? = null,
    val cdNummer: Int? = null,
    val jahr: Int? = null,
    /** MusicBrainz-Typ der Veröffentlichung („single“, „album“, „ep“ …). */
    val veroeffentlichungstyp: String? = null,
    /** Länge in Sekunden; 0, wenn die Datei nicht abspielbar ist. */
    val dauer: Double,
    val abspielbar: Boolean = true,
    val hatEingebettetesCover: Boolean = false,
    /** Ort von `cover.jpg` oder `folder.jpg` im Ordner der Datei. */
    val ordnercover: String? = null,
) {
    val id: String get() = pfad
    val hatCover: Boolean get() = hatEingebettetesCover || ordnercover != null

    /** Unter wem das Album steht: Albumkünstler, sonst Künstler. */
    val kuenstlerDesAlbums: String get() = albumkuenstler ?: kuenstler

    /** Woran der Titel wiedererkannt wird, auch nach Umbenennen oder Verschieben. */
    val kennung: Titelkennung by lazy { Titelkennung.aus(kuenstler, album, titelnummer, name, dauer) }

    companion object {
        /** So heißen Künstler und Album, wenn die Datei sie nicht nennt. */
        const val UNBEKANNT = "Unbekannt"
    }
}

/** Woran ein Titel wiedererkannt wird: Künstler, Album, Titelnummer, Titel und Dauer (±2 Sekunden). */
@Serializable
data class Titelkennung(
    val kuenstler: String,
    val album: String,
    val titelnummer: Int?,
    val name: String,
    val dauer: Double,
) {
    fun passt(andere: Titelkennung): Boolean =
        name == andere.name && kuenstler == andere.kuenstler && album == andere.album &&
            titelnummer == andere.titelnummer && abs(dauer - andere.dauer) <= TOLERANZ

    companion object {
        /** Neu kodierte Dateien sind oft Bruchteile einer Sekunde länger oder kürzer. */
        const val TOLERANZ = 2.0

        fun aus(kuenstler: String, album: String, titelnummer: Int?, name: String, dauer: Double) =
            Titelkennung(normalisiert(kuenstler), normalisiert(album), titelnummer, normalisiert(name), dauer)
    }
}

/** Die Titel eines Albums, in der Reihenfolge von CD- und Titelnummer. */
data class Album(val name: String, val kuenstler: String, val titel: List<Titel>) {
    val id: String by lazy { id(name, kuenstler) }
    val hatCover: Boolean get() = titel.any { it.hatCover }

    /** Das früheste Jahr seiner Titel. */
    val jahr: Int? get() = titel.mapNotNull { it.jahr }.minOrNull()
    val dauer: Double get() = titel.sumOf { it.dauer }

    companion object {
        fun id(name: String, kuenstler: String): String = normalisiert(kuenstler) + "\u001F" + normalisiert(name)
    }
}

/** Ein Albumkünstler mit seinen Alben. */
data class Kuenstler(val name: String, val alben: List<Album>) {
    val id: String by lazy { normalisiert(name) }
}

/** Der eingelesene Quellordner `Musik/`, geordnet zu Alben (gleicher Name und Albumkünstler) und Künstlern. */
class Musikbibliothek(titel: List<Titel>) {
    /** Alle Titel nach Name, auch nicht abspielbare. */
    val titel: List<Titel> = titel.sortedWith(compareBy(Natuerlich) { it.name })

    /** Nach Name. */
    val alben: List<Album> = titel.groupBy { Album.id(it.album, it.kuenstlerDesAlbums) }.values
        .map { gruppe ->
            val sortiert = gruppe.sortedWith(albumfolge)
            Album(sortiert[0].album, sortiert[0].kuenstlerDesAlbums, sortiert)
        }
        .sortedWith(compareBy<Album, String>(Natuerlich) { it.name }.thenBy(Natuerlich) { it.kuenstler })

    /** Nach Name. Gemeinschaftsalben („A & B“) stehen bei jedem Beteiligten. */
    val kuenstler: List<Kuenstler>

    init {
        // Bekannt sind Albumkünstler und die Teile nach `;` („Serj T; Serart“ macht „Serj T“ bekannt).
        val bekannt = alben.flatMap { listOf(it.kuenstler) + Kuenstlername.harteTeile(it.kuenstler) }
            .map(::normalisiert).toSet()
        val namen = LinkedHashMap<String, String>()
        val jeKuenstler = HashMap<String, MutableList<Album>>()
        for (album in alben) {
            for (teil in Kuenstlername.teile(album.kuenstler, bekannt)) {
                val schluessel = normalisiert(teil)
                namen.getOrPut(schluessel) { teil }
                jeKuenstler.getOrPut(schluessel) { mutableListOf() }.add(album)
            }
        }
        kuenstler = namen.map { (schluessel, name) -> Kuenstler(name, jeKuenstler.getValue(schluessel)) }
            .sortedWith(compareBy(Natuerlich) { it.name })
    }

    private val kuenstlerNachId by lazy { kuenstler.associateBy { it.id } }
    private val albumNachId by lazy { alben.associateBy { it.id } }

    /**
     * Wohin „Gehe zu Künstler“ führt: zum Künstler des Titels, sonst zum ersten seiner Teile mit eigenem Album,
     * sonst ebenso über den Albumkünstler. null bei Künstler „Unbekannt“.
     */
    fun kuenstlerVon(titel: Titel): Kuenstler? =
        if (normalisiert(titel.kuenstler) == unbekannt) null
        else kuenstlerAus(listOf(titel.kuenstler, titel.kuenstlerDesAlbums))

    /** Wohin der Künstlername in der Albumansicht führt; null bei „Unbekannt“. */
    fun kuenstlerVon(album: Album): Kuenstler? = kuenstlerAus(listOf(album.kuenstler))

    private fun kuenstlerAus(namen: List<String>): Kuenstler? {
        for (name in namen) {
            val teile = Kuenstlername.alleTeile(name)
            for (kandidat in if (teile.size > 1) listOf(name) + teile else listOf(name)) {
                val id = normalisiert(kandidat)
                if (id != unbekannt) kuenstlerNachId[id]?.let { return it }
            }
        }
        return null
    }

    /** Wohin „Gehe zu Album“ führt. */
    fun albumVon(titel: Titel): Album? = albumNachId[Album.id(titel.album, titel.kuenstlerDesAlbums)]

    fun album(id: String): Album? = albumNachId[id]
    fun kuenstler(id: String): Kuenstler? = kuenstlerNachId[id]

    /** Alles andere folgt aus den Titeln. */
    override fun equals(other: Any?): Boolean = this === other || other is Musikbibliothek && titel == other.titel
    override fun hashCode(): Int = titel.hashCode()

    companion object {
        val leer = Musikbibliothek(emptyList())
        private val unbekannt = normalisiert(Titel.UNBEKANNT)

        /** CD, dann Titelnummer; Titel ohne Nummer danach, nach Dateiname. */
        private val albumfolge = compareBy<Titel>({ it.cdNummer ?: 1 }, { it.titelnummer ?: Int.MAX_VALUE })
            .thenBy(Natuerlich) { it.pfad }
    }
}

/** Zerlegt Künstlernamen mehrerer Beteiligter („A & B“, „A, B“, „A feat. B“, „A; B“) in ihre Teile. */
internal object Kuenstlername {
    private val weich = Regex("""\s*,\s+|\s+(?:&|feat\.|ft\.|featuring|x|/)\s+""", RegexOption.IGNORE_CASE)

    /**
     * Die Teile, unter denen ein Album steht. `;` trennt immer; die übrigen Trenner nur, wenn ein Teil in
     * [bekannt] (normalisiert) liegt, damit Bandnamen wie „Angus & Julia Stone“ nicht zerfallen.
     */
    fun teile(name: String, bekannt: Set<String>): List<String> = harteTeile(name).flatMap { teil ->
        val weiche = weicheTeile(teil)
        if (weiche.any { normalisiert(it) in bekannt }) weiche else listOf(teil)
    }

    fun alleTeile(name: String): List<String> = harteTeile(name).flatMap(::weicheTeile)

    fun harteTeile(name: String): List<String> = bereinigt(name.split(';'), name)

    private fun weicheTeile(name: String): List<String> = bereinigt(name.split(weich), name)

    private fun bereinigt(teile: List<String>, sonst: String): List<String> =
        teile.map { it.trim() }.filter { it.isNotEmpty() }.distinctBy(::normalisiert).ifEmpty { listOf(sonst) }
}
