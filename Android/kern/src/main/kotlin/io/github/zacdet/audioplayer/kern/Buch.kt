package io.github.zacdet.audioplayer.kern

import kotlinx.serialization.Serializable
import kotlin.math.abs

/** Ein Hörbuch: genau eine Audiodatei im Quellordner `Hörbücher/`. Zeiten sind Sekunden. */
class Buch(
    /** Wo die Datei liegt. */
    val url: String,
    /** Pfad relativ zum Quellordner, z. B. `Die Testreihe/Band 2.m4b`. */
    val pfad: String,
    /** Name ohne Korrektur: Album-Tag, sonst Titel-Tag (wenn es nicht der Autor ist), sonst der bereinigte Dateiname. */
    val originalname: String,
    autor: String? = null,
    /** Wer das Buch liest: Tag `©nrt`, sonst `NARRATOR`. */
    val sprecher: String? = null,
    /** Gesamtlänge; 0, wenn die Datei nicht abspielbar ist. */
    val dauer: Double,
    val hatCover: Boolean = false,
    val abspielbar: Boolean = true,
    kapitel: List<Kapitel>? = null,
    /** Freiform-Tag `SERIES`, gleich aus welchem Namensraum. */
    val serieAusTag: String? = null,
    /** Freiform-Tag `PART`, so wie er dort steht (z. B. „2“ oder „1.5“). */
    val teilAusTag: String? = null,
    /** Was du in der App korrigiert hast; kommt aus den Bibliotheksdaten. */
    val korrektur: Buchkorrektur = Buchkorrektur.keine,
) {
    /** Autor ohne Korrektur. */
    val originalautor: String? = autor

    /** Mindestens ein Kapitel, wenn das Buch abspielbar ist. */
    val kapitel: List<Kapitel> =
        // Marken ohne Länge wären nie das aktuelle Kapitel und würden „Kapitel zurück“ festhalten.
        kapitel.orEmpty().filter { it.dauer > 0 }.ifEmpty {
            if (abspielbar) listOf(Kapitel(originalname, 0.0, dauer)) else emptyList()
        }

    val id: String get() = pfad

    /** Wie das Buch in der App heißt: deine Korrektur, sonst der Originalname. */
    val name: String get() = korrektur.name ?: originalname

    val autor: String? get() = korrektur.autor ?: originalautor

    /** Deine Korrektur, sonst `SERIES`-Tag, sonst der Ordner, in dem die Datei direkt liegt. */
    val serienname: String?
        get() = when (val serie = korrektur.serie) {
            Serienzuordnung.Keine -> null
            is Serienzuordnung.Serie -> serie.name
            null -> serieAusTag ?: dateiname(ordnerpfad(pfad)).takeIf { it.isNotEmpty() }
        }

    /** Woran das Buch wiedererkannt wird, auch nach Umbenennen oder Verschieben. */
    val kennung: Buchkennung by lazy { Buchkennung.aus(originalname, dauer) }

    /** Ohne Kapitelmarken ist das ganze Buch ein Kapitel. */
    val hatKapitelmarken: Boolean get() = kapitel.size > 1

    fun mit(korrektur: Buchkorrektur): Buch =
        if (korrektur == this.korrektur) this else Buch(
            url, pfad, originalname, originalautor, sprecher, dauer, hatCover, abspielbar, kapitel, serieAusTag,
            teilAusTag, korrektur,
        )

    fun kapitelBei(position: Double): Kapitel? = kapitelindex(position)?.let { kapitel[it] }

    /** Wie jedes Kapitel in der Kapitelliste erscheint, wenn die Wiedergabe bei [position] steht. */
    fun kapitelstaende(position: Double): List<Kapitelstand> {
        val aktuell = kapitelindex(position)
        return kapitel.indices.map { index ->
            when {
                aktuell == null || index > aktuell -> Kapitelstand.SPAETER
                index < aktuell -> Kapitelstand.GEHOERT
                else -> Kapitelstand.AKTUELL
            }
        }
    }

    /** Nummer des Kapitels, in dem [position] liegt, ab 1. */
    fun kapitelnummer(position: Double): Int? = kapitelindex(position)?.plus(1)

    /** Ein Buch ohne Länge ist nie zu Ende. */
    internal fun istAmEnde(position: Double): Boolean = dauer > 0 && position >= dauer

    private fun kapitelindex(position: Double): Int? {
        val index = kapitel.indexOfLast { it.beginn <= position }
        return if (index >= 0) index else if (kapitel.isEmpty()) null else 0
    }

    private val felder: List<Any?>
        get() = listOf(
            url, pfad, originalname, originalautor, sprecher, dauer, hatCover, abspielbar, kapitel, serieAusTag,
            teilAusTag, korrektur,
        )

    override fun equals(other: Any?): Boolean = this === other || other is Buch && pfad == other.pfad && felder == other.felder
    override fun hashCode(): Int = pfad.hashCode()
    override fun toString(): String = "Buch($pfad, $name)"
}

/** Wo ein Kapitel relativ zur Position steht: davor, darin oder danach. */
enum class Kapitelstand { GEHOERT, AKTUELL, SPAETER }

/** Ein Abschnitt eines Buchs, aus den Kapitelmarken der Datei. */
@Serializable
data class Kapitel(val name: String, val beginn: Double, val ende: Double) {
    val dauer: Double get() = ende - beginn

    /** Wie viel des Kapitels bei [position] im Buch gehört ist, 0…1. */
    fun anteilGehoert(position: Double): Double =
        if (dauer <= 0) (if (position >= ende) 1.0 else 0.0) else ((position - beginn) / dauer).coerceIn(0.0, 1.0)
}

/** Woran ein Buch wiedererkannt wird (ADR 0002): normalisierter Originalname und Gesamtlänge (±1 Minute). */
@Serializable
data class Buchkennung(val name: String, val dauer: Double) {
    fun passt(andere: Buchkennung): Boolean = name == andere.name && abs(dauer - andere.dauer) <= TOLERANZ

    companion object {
        const val TOLERANZ = 60.0
        fun aus(originalname: String, dauer: Double) = Buchkennung(normalisiert(originalname), dauer)
    }
}

/** Was du in der App an einem Buch korrigiert hast; geht den Angaben der Datei vor. null: keine Korrektur. */
@Serializable
data class Buchkorrektur(
    val name: String? = null,
    val autor: String? = null,
    val serie: Serienzuordnung? = null,
    /** Die Stelle in der Serie, ab 1. */
    val teil: Double? = null,
) {
    companion object {
        val keine = Buchkorrektur()
    }
}

/** Wohin du ein Buch gestellt hast: in eine Serie oder ausdrücklich in keine. */
@Serializable
sealed interface Serienzuordnung {
    @Serializable
    data object Keine : Serienzuordnung

    @Serializable
    data class Serie(val name: String) : Serienzuordnung
}

/** Wie weit ein Buch gehört ist. Wird beim Hören gesetzt und lässt sich von Hand ändern. */
enum class Buchstatus { NEU, ANGEFANGEN, GEHOERT }

/** Eine gemerkte Stelle in einem Buch, optional mit Notiz. */
@Serializable
data class Lesezeichen(
    val id: String,
    val position: Double,
    /** Ohne Notiz null, nie leer. */
    val notiz: String? = null,
    /** Millisekunden seit 1970. */
    val erstellt: Long,
)
