package io.github.zacdet.audioplayer.kern

/** Mehrere Bücher in fester Reihenfolge, z. B. die Bände einer Reihe. */
class Serie(val name: String, buecher: List<Buch>) {
    /**
     * In Lesereihenfolge: zuerst die Bände in deiner Reihenfolge, dahinter die übrigen nach `PART`-Tag, sonst
     * Nummer am Anfang des Dateinamens, sonst natürlich sortiert.
     */
    val buecher: List<Buch> = buecher.sortedWith(
        compareBy<Buch>({ it.korrektur.teil ?: Double.MAX_VALUE }, { nummer(it) ?: Double.MAX_VALUE })
            .thenBy(Natuerlich) { ohneEndung(dateiname(it.pfad)) },
    )

    val id: String get() = name

    override fun equals(other: Any?): Boolean = other is Serie && name == other.name && buecher == other.buecher
    override fun hashCode(): Int = name.hashCode()

    private companion object {
        val fuehrend = Regex("""^\s*(\d+(?:[.,]\d+)?)""")

        fun nummer(buch: Buch): Double? =
            buch.teilAusTag?.let(::fuehrendeZahl) ?: fuehrendeZahl(ohneEndung(dateiname(buch.pfad)))

        /** „2“, „02 Titel“, „1.5“ oder „1,5“; Text davor zählt nicht als Nummer. */
        fun fuehrendeZahl(text: String): Double? =
            fuehrend.find(text)?.groupValues?.get(1)?.replace(',', '.')?.toDoubleOrNull()
    }
}

/** Eine Zeile der Hörbuchliste: eine Serie oder ein Buch ohne Serie. */
sealed interface Hoerbucheintrag {
    val name: String

    /** Bei einer Serie der Autor des ersten Bands. */
    val autor: String?
    val id: String
    val buecher: List<Buch>

    data class EineSerie(val serie: Serie) : Hoerbucheintrag {
        override val name get() = serie.name
        override val autor get() = serie.buecher.firstOrNull()?.autor
        override val id get() = "serie:${serie.id}"
        override val buecher get() = serie.buecher
    }

    data class EinBuch(val buch: Buch) : Hoerbucheintrag {
        override val name get() = buch.name
        override val autor get() = buch.autor
        override val id get() = "buch:${buch.id}"
        override val buecher get() = listOf(buch)
    }
}

/** Ein Autor mit seinen Werken, nach Titel; eine Serie zählt beim Autor ihres ersten Bands. */
data class Autor(val name: String, val eintraege: List<Hoerbucheintrag>) {
    val id: String get() = normalisiert(name)
    val buecher: List<Buch> get() = eintraege.flatMap { it.buecher }
}

/** Wie die Hörbuchliste sortiert ist. */
enum class Hoerbuchsortierung(val bezeichnung: String) { TITEL("Titel"), AUTOR("Autor"), STERNE("Sterne") }

/** Ordnet Bücher zu Serien, Listeneinträgen und Autoren. */
object Hoerbuchordnung {
    /** Die Serien unter [buecher], nach Name. */
    fun serien(buecher: List<Buch>): List<Serie> =
        buecher.filter { it.serienname != null }.groupBy { it.serienname!! }
            .map { (name, baende) -> Serie(name, baende) }
            .sortedWith(compareBy(Natuerlich) { it.name })

    /**
     * Jede Serie mit mehr als einem Band einmal und jedes übrige Buch einzeln. [sterne] braucht nur die
     * Sortierung nach Sternen; eine Serie zählt mit ihrem besten Band.
     */
    fun eintraege(
        buecher: List<Buch>,
        sortiert: Hoerbuchsortierung = Hoerbuchsortierung.TITEL,
        sterne: (Buch) -> Sterne? = { null },
    ): List<Hoerbucheintrag> {
        val eintraege = serien(buecher).flatMap { serie ->
            if (serie.buecher.size > 1) listOf(Hoerbucheintrag.EineSerie(serie))
            else serie.buecher.map { Hoerbucheintrag.EinBuch(it) }
        } + buecher.filter { it.serienname == null }.map { Hoerbucheintrag.EinBuch(it) }
        val nachName = compareBy<Hoerbucheintrag, String>(Natuerlich) { it.name }
        val folge: Comparator<Hoerbucheintrag> = when (sortiert) {
            Hoerbuchsortierung.TITEL -> nachName
            Hoerbuchsortierung.AUTOR ->
                compareBy<Hoerbucheintrag, String?>(nullsLast(Natuerlich)) { it.autor }.then(nachName)
            Hoerbuchsortierung.STERNE -> {
                val wertung = eintraege.associate { it.id to (it.buecher.mapNotNull(sterne).maxOrNull()?.halbe ?: 0) }
                compareByDescending<Hoerbucheintrag> { wertung[it.id] ?: 0 }.then(nachName)
            }
        }
        return eintraege.sortedWith(folge)
    }

    /** Nach Name; Bücher ohne Autor stehen am Ende unter „Unbekannt“. */
    fun autoren(buecher: List<Buch>): List<Autor> =
        eintraege(buecher).groupBy { it.autor?.let(::normalisiert) ?: "" }.values
            .map { Autor(it.first().autor ?: Titel.UNBEKANNT, it) }
            .sortedWith(compareBy<Autor> { it.eintraege.first().autor == null }.thenBy(Natuerlich) { it.name })
}

/** Was die Suche findet: je nach Modus nur Bücher oder nur Musik, nie beides. */
sealed interface Suchergebnis {
    val istLeer: Boolean

    data class Hoerbuecher(val buecher: List<Buch>) : Suchergebnis {
        override val istLeer get() = buecher.isEmpty()
    }

    data class Musik(val kuenstler: List<Kuenstler>, val alben: List<Album>, val titel: List<Titel>) : Suchergebnis {
        override val istLeer get() = kuenstler.isEmpty() && alben.isEmpty() && titel.isEmpty()
    }
}

/** Jedes Wort des Suchbegriffs muss in einem der Felder vorkommen, ohne Groß-/Kleinschreibung und Akzente. */
object Suche {
    fun treffer(suchbegriff: String, modus: Modus, buecher: List<Buch>, musik: Musikbibliothek): Suchergebnis {
        val woerter = suchbegriff.split(Regex("\\s+")).filter { it.isNotEmpty() }.map(::gefaltet)
        fun passt(vararg felder: String?): Boolean {
            if (woerter.isEmpty()) return false
            val texte = felder.filterNotNull().map(::gefaltet)
            return woerter.all { wort -> texte.any { it.contains(wort) } }
        }
        return when (modus) {
            Modus.HOERBUECHER ->
                Suchergebnis.Hoerbuecher(buecher.filter { passt(it.name, it.autor, it.sprecher, it.serienname) })
            Modus.MUSIK -> Suchergebnis.Musik(
                musik.kuenstler.filter { passt(it.name) },
                musik.alben.filter { passt(it.name, it.kuenstler) },
                musik.titel.filter { passt(it.name, it.kuenstler, it.album) },
            )
        }
    }
}
