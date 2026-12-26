package io.github.zacdet.audioplayer.kern

import java.io.File
import java.io.IOException
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicReference
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.SerializationException
import kotlinx.serialization.json.Json

/** Was die App je Buch merkt. Hängt an der Buchkennung, nicht am Pfad (ADR 0002). */
@Serializable
data class Buchdaten(
    val kennung: Buchkennung,
    val position: Double = 0.0,
    val tempo: Double = 1.0,
    /** Wann das Buch zuletzt lief, in Millisekunden seit 1970; null, solange es nie lief. */
    val zuletztGehoert: Long? = null,
    val lesezeichen: List<Lesezeichen> = emptyList(),
    val status: Buchstatus = Buchstatus.NEU,
    val korrektur: Buchkorrektur = Buchkorrektur.keine,
    /** Deine Sterne in halben Schritten (1…10). */
    val halbeSterne: Int? = null,
)

/** „Gefällt mir“ oder „Gefällt mir nicht“ für einen Titel; ohne Bewertung (null) ist er neutral. */
@Serializable
enum class Bewertung {
    @SerialName("gefaelltMir")
    GEFAELLT_MIR,

    @SerialName("gefaelltMirNicht")
    GEFAELLT_MIR_NICHT,
}

/** Was die App je Musiktitel merkt. */
@Serializable
data class Titeldaten(val kennung: Titelkennung, val bewertung: Bewertung? = null)

/** Eine eigene Playlist. Die Einträge hängen an der Titelkennung; ein Titel steht höchstens einmal darin. */
@Serializable
data class Playlist(
    val id: String,
    val name: String,
    /** Auch Einträge, deren Datei gerade fehlt. */
    val eintraege: List<Playlisteintrag> = emptyList(),
    val ausM3u: Boolean = false,
    val erstellt: Long,
)

@Serializable
data class Playlisteintrag(val id: String, val kennung: Titelkennung)

/** Ein Eintrag einer Playlist mit dem Titel, der ihm in der Bibliothek entspricht. */
data class Playlistzeile(val eintrag: Playlisteintrag, val titel: Titel) {
    val id: String get() = eintrag.id
}

/** Alles, was die App dauerhaft merkt, als unveränderlicher Stand. Playlistcover liegen als Dateien daneben. */
@Serializable
data class Gemerktes(
    /** Steht in jeder Datei, damit eine spätere Fassung alte erkennt und umrechnen kann. */
    val version: Int = 1,
    val buecher: List<Buchdaten> = emptyList(),
    val titel: List<Titeldaten> = emptyList(),
    val playlists: List<Playlist> = emptyList(),
    /** Deine Wahl Single oder Album je [Album.id]. */
    val albumarten: Map<String, Albumart> = emptyMap(),
    /** Deine Sterne je [Album.id], in halben Schritten. */
    val albumsterne: Map<String, Int> = emptyMap(),
    val letzterModus: Modus? = null,
    val erscheinungsbild: Erscheinungsbild = Erscheinungsbild.SYSTEM,
    val akzentfarbe: String? = null,
    /** Sekunden, 0…12. */
    val ueberblenden: Int = 0,
)

/** Hält [Gemerktes] über das Ende der App hinaus. */
interface Speicher {
    fun laden(): Gemerktes
    fun speichere(gemerktes: Gemerktes)
}

/** Nur im Arbeitsspeicher: für Tests und Vorschauen. */
class SpeicherImArbeitsspeicher : Speicher {
    var gemerktes = Gemerktes()
        private set

    override fun laden(): Gemerktes = gemerktes
    override fun speichere(gemerktes: Gemerktes) {
        this.gemerktes = gemerktes
    }
}

/**
 * Eine JSON-Datei, in einem Zug ersetzt. Geschrieben wird im Hintergrund; mehrere Änderungen kurz nacheinander
 * ergeben einen Schreibvorgang mit dem letzten Stand.
 */
class Dateispeicher(private val datei: File) : Speicher {
    private val schreiber = Executors.newSingleThreadExecutor { Thread(it, "Lauscher-Speicher").apply { isDaemon = true } }
    private val offen = AtomicReference<Gemerktes?>()

    /** Liegt noch eine unlesbare Datei am Platz, wird sie nicht ersetzt. */
    private var gesperrt = false

    override fun laden(): Gemerktes {
        if (!datei.exists()) return Gemerktes()
        return try {
            json.decodeFromString(Gemerktes.serializer(), datei.readText())
        } catch (_: SerializationException) {
            beiseite()
        } catch (_: IllegalArgumentException) {
            beiseite()
        } catch (_: IOException) {
            beiseite()
        }
    }

    /** Eine unlesbare Datei nie überschreiben: Sie bleibt daneben liegen. */
    private fun beiseite(): Gemerktes {
        gesperrt = !datei.renameTo(File(datei.path + ".unlesbar-" + System.currentTimeMillis()))
        return Gemerktes()
    }

    override fun speichere(gemerktes: Gemerktes) {
        if (gesperrt || offen.getAndSet(gemerktes) != null) return
        schreiber.execute {
            val stand = offen.getAndSet(null) ?: return@execute
            try {
                schreibeInEinemZug(datei, json.encodeToString(Gemerktes.serializer(), stand).toByteArray())
            } catch (_: IOException) {
                // Speicher voll: Die alte Datei bleibt ganz, die nächste Änderung versucht es wieder.
            }
        }
    }

    /** Wartet, bis alles geschrieben ist (beim Verlassen der App und im Test). */
    fun abwarten() {
        schreiber.submit {}.get(5, TimeUnit.SECONDS)
    }

    private companion object {
        val json = Json { ignoreUnknownKeys = true; coerceInputValues = true; encodeDefaults = true }
    }
}

/**
 * Die Cover eigener Playlists als Dateien `<id>.jpg` im Speicher der App. [zuschneiden] macht aus einem Bild ein
 * quadratisches JPEG von höchstens 600 × 600 und liefert null, wenn es kein lesbares Bild ist.
 */
class Playlistcover(private val ordner: File, private val zuschneiden: (ByteArray) -> ByteArray?) {
    class KeinBild : IOException("Kein lesbares Bild.")

    private fun datei(id: String) = File(ordner, "$id.jpg")

    fun daten(id: String): ByteArray? = datei(id).takeIf { it.isFile }?.let { datei ->
        try {
            datei.readBytes()
        } catch (_: IOException) {
            null
        }
    }

    fun vorhanden(id: String): Boolean = datei(id).isFile

    internal fun lege(bild: ByteArray, id: String) {
        val jpeg = zuschneiden(bild) ?: throw KeinBild()
        schreibeInEinemZug(datei(id), jpeg)
    }

    internal fun entferne(id: String) {
        datei(id).delete()
    }
}
