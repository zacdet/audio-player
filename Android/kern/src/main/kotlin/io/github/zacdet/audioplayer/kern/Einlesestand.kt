package io.github.zacdet.audioplayer.kern

import java.io.File
import java.io.IOException
import java.util.concurrent.atomic.AtomicReferenceArray
import kotlin.coroutines.cancellation.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.KSerializer
import kotlinx.serialization.Serializable
import kotlinx.serialization.SerializationException
import kotlinx.serialization.json.Json

/** Woran eine unveränderte Datei erkannt wird, ohne sie zu öffnen. */
@Serializable
data class Dateistempel(val groesse: Long, val geaendert: Long)

/**
 * Der Einlesestand eines Quellordners: was Lauscher beim letzten Einlesen je Datei gelesen hat. Damit erscheint
 * die Bibliothek beim Start sofort, und geöffnet werden nur neue und geänderte Dateien. Eine eigene Datei, nicht
 * in der Datensicherung: Der Stand lässt sich jederzeit neu bilden.
 */
class Einlesestand(val datei: File) {
    constructor(modus: Modus, basis: File) : this(File(File(basis, "Einlesestand"), "${modus.name.lowercase()}.json"))

    companion object {
        /**
         * Hochzählen, sobald aus derselben Datei etwas anderes gelesen wird: Ein Stand mit anderer Version gilt
         * als nicht vorhanden, dann wird einmal alles neu gelesen.
         */
        internal const val VERSION = 1
        internal val json = Json { ignoreUnknownKeys = true }
    }

    /** null, wenn es keinen gibt, er nicht lesbar ist, eine andere Version hat oder zu einem anderen Ordner gehört. */
    internal fun <A> laden(ordner: Quellordner, art: KSerializer<A>): Map<String, GemerkteDatei<A>>? = try {
        val gemerkt = json.decodeFromString(GemerkterOrdner.serializer(art), datei.readText())
        gemerkt.dateien.takeIf { gemerkt.version == VERSION && gemerkt.ordner == ordner.kennung }
    } catch (_: IOException) {
        null
    } catch (_: SerializationException) {
        null
    } catch (_: IllegalArgumentException) {
        null
    }

    /** Scheitert das Schreiben, wird beim nächsten Mal mehr gelesen. */
    internal fun <A> speichern(ordner: Quellordner, dateien: Map<String, GemerkteDatei<A>>, art: KSerializer<A>) {
        try {
            schreibeInEinemZug(datei, json.encodeToString(GemerkterOrdner.serializer(art), GemerkterOrdner(VERSION, ordner.kennung, dateien)).toByteArray())
        } catch (_: IOException) {
            // Der alte Stand bleibt; was sich seitdem geändert hat, verrät der Dateistempel.
        }
    }
}

@Serializable
internal data class GemerkteDatei<A>(val url: String, val stempel: Dateistempel, val angaben: A)

@Serializable
internal data class GemerkterOrdner<A>(val version: Int, val ordner: String, val dateien: Map<String, GemerkteDatei<A>>)

/** Ein eingelesener Quellordner und was dafür zu tun war (relative Pfade). */
class Abgleich<T>(
    val inhalt: T,
    /** Geöffnet, weil neu, geändert oder alles neu gelesen wurde. */
    val gelesen: List<String>,
    /** Im Einlesestand, aber nicht mehr da. */
    val entfernt: List<String>,
)

/** Ersetzt [ziel] in einem Zug: Bricht das Schreiben ab, bleibt die alte Datei ganz. */
internal fun schreibeInEinemZug(ziel: File, inhalt: ByteArray) {
    ziel.parentFile?.mkdirs()
    val neu = File(ziel.path + ".neu")
    try {
        neu.outputStream().use { strom ->
            strom.write(inhalt)
            strom.fd.sync()
        }
        if (!neu.renameTo(ziel)) throw IOException("„${ziel.name}“ ließ sich nicht ersetzen.")
    } catch (fehler: IOException) {
        neu.delete()
        throw fehler
    }
}

/** Die Angaben, und ob sie gemerkt werden dürfen (nicht, wenn sich die Datei gerade nicht lesen ließ). */
internal class Gelesen<A>(val angaben: A, val merken: Boolean)

/** Wie viele Dateien gleichzeitig geöffnet werden. */
private const val LESEBREITE = 4

/**
 * Gleicht [ordner] mit [stand] ab: Dateien mit gleichem Pfad, gleicher Größe und gleichem Änderungsdatum
 * behalten ihre gemerkten Angaben, alle anderen liest [lesen]. [auffrischen] ergänzt, was nicht an der Datei
 * hängt. Wird die Aufgabe abgebrochen, merkt sich der Stand, was fertig gelesen war.
 */
internal suspend fun <A> abgleichen(
    ordner: Quellordner,
    stand: Einlesestand?,
    art: KSerializer<A>,
    allesNeu: Boolean,
    lesen: (Fund) -> Gelesen<A>,
    auffrischen: (Map<String, List<Fund>>, Fund, A) -> A = { _, _, angaben -> angaben },
): Abgleich<List<Pair<Fund, A>>> = withContext(Dispatchers.IO) {
    val alle = ordner.dateien()
    val funde = alle.filter { istAudiodatei(it.pfad) }.sortedBy { it.pfad }
    val gemerkt = stand?.laden(ordner, art)
    val nutzbar = if (allesNeu) emptyMap() else gemerkt.orEmpty()

    val ergebnisse = AtomicReferenceArray<Gelesen<A>?>(funde.size)
    val offen = mutableListOf<Int>()
    for ((stelle, fund) in funde.withIndex()) {
        val bekannt = nutzbar[fund.pfad]
        if (bekannt != null && bekannt.stempel == fund.stempel) {
            ergebnisse.set(stelle, Gelesen(bekannt.angaben, true))
        } else {
            offen.add(stelle)
        }
    }

    var abbruch: CancellationException? = null
    try {
        coroutineScope {
            val lesende = Dispatchers.IO.limitedParallelism(LESEBREITE)
            for (stelle in offen) {
                launch(lesende) {
                    ensureActive()
                    ergebnisse.set(stelle, lesen(funde[stelle]))
                }
            }
        }
    } catch (fehler: CancellationException) {
        abbruch = fehler
    }

    val jeOrdner = alle.groupBy { ordnerpfad(it.pfad) }
    val inhalt = mutableListOf<Pair<Fund, A>>()
    val neuerStand = LinkedHashMap<String, GemerkteDatei<A>>()
    for ((stelle, fund) in funde.withIndex()) {
        val gelesen = ergebnisse.get(stelle) ?: continue
        val frisch = auffrischen(jeOrdner, fund, gelesen.angaben)
        inhalt.add(fund to frisch)
        if (gelesen.merken && fund.stempel != null) neuerStand[fund.pfad] = GemerkteDatei(fund.url, fund.stempel, frisch)
    }
    if (stand != null && neuerStand != gemerkt) stand.speichern(ordner, neuerStand, art)
    abbruch?.let { throw it }

    val vorhanden = funde.mapTo(HashSet()) { it.pfad }
    Abgleich(inhalt, offen.map { funde[it].pfad }, gemerkt.orEmpty().keys.filter { it !in vorhanden }.sorted())
}

/** Der gemerkte Stand, nach Pfad, ohne eine Datei anzufassen. null ohne brauchbaren Stand. */
internal fun <A> gemerkt(ordner: Quellordner, stand: Einlesestand, art: KSerializer<A>): List<Pair<Fund, A>>? =
    stand.laden(ordner, art)?.toSortedMap()?.map { (pfad, datei) -> Fund(datei.url, pfad, datei.stempel) to datei.angaben }
