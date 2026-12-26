package io.github.zacdet.audioplayer.kern

import java.io.Closeable
import java.io.File
import java.io.FileNotFoundException
import java.io.IOException
import java.io.InputStream
import java.io.RandomAccessFile
import java.net.URI
import java.text.Normalizer
import java.util.Locale

/** Eine Datei im Quellordner, wie die Aufzählung sie findet. */
data class Fund(
    val url: String,
    /** Relativ zum Quellordner, mit `/` getrennt. */
    val pfad: String,
    /** Größe und Änderungsdatum; null, wenn das Dateisystem sie nicht nennt. Dann wird die Datei immer gelesen. */
    val stempel: Dateistempel?,
)

/** Liest eine Datei an beliebigen Stellen. */
interface Datenquelle : Closeable {
    val laenge: Long

    /** Liest bis zu [anzahl] Bytes ab [stelle] in den Anfang von [ziel]; gibt die gelesene Zahl zurück (0 am Ende). */
    fun lies(stelle: Long, ziel: ByteArray, anzahl: Int): Int
}

/**
 * Der Quellordner eines Modus, `Musik/` oder `Hörbücher/`. In der App ein freigegebener Ordner
 * (Storage Access Framework), im Test ein Ordner im Dateisystem.
 */
interface Quellordner {
    /** Woran der Einlesestand erkennt, dass er zu diesem Ordner gehört. */
    val kennung: String

    /** Alle nicht versteckten Dateien, auch in Unterordnern, in beliebiger Reihenfolge. */
    fun dateien(): List<Fund>

    fun oeffne(url: String): Datenquelle

    /** Entfernt die Datei; war sie schon weg, ist das kein Fehler. */
    @Throws(IOException::class)
    fun loesche(url: String)

    /**
     * Entfernt den Unterordner, wenn darin nur noch Dateien liegen, für die [entbehrlich] gilt, und keine
     * Unterordner. Scheitert das, bleibt er stehen.
     */
    fun raeumeOrdner(pfad: String, entbehrlich: (String) -> Boolean)

    /** Legt eine neue Datei direkt im Quellordner an; wirft [NameVergeben], wenn es den Namen schon gibt. */
    @Throws(IOException::class)
    fun legeAn(name: String, inhalt: InputStream): Fund

    class NameVergeben(name: String) : IOException("Es gibt schon eine Datei „$name“.")

    companion object {
        /** Fest, unabhängig von der Bezeichnung in der App: Die Ordner gehören den Dateien des Menschen. */
        fun ordnername(modus: Modus): String = when (modus) {
            Modus.MUSIK -> "Musik"
            Modus.HOERBUECHER -> "Hörbücher"
        }

        /** Ob [name] so heißt, gleich ob Umlaute zerlegt sind (wie vom Mac kopiert). */
        fun heisst(name: String, gesucht: String): Boolean =
            Normalizer.normalize(name, Normalizer.Form.NFC).equals(gesucht, ignoreCase = true)
    }
}

/** Ein Quellordner im Dateisystem: für Tests und die Vorführung im Emulator. */
class Dateiordner(private val wurzel: File) : Quellordner {
    override val kennung: String get() = wurzel.absolutePath

    override fun dateien(): List<Fund> = wurzel.walkTopDown()
        .onEnter { it == wurzel || !it.name.startsWith(".") }
        .filter { it.isFile && !it.name.startsWith(".") }
        .map(::fund)
        .toList()

    private fun fund(datei: File) =
        Fund(datei.toURI().toString(), datei.relativeTo(wurzel).invariantSeparatorsPath, Dateistempel(datei.length(), datei.lastModified()))

    override fun oeffne(url: String): Datenquelle = Dateiquelle(datei(url))

    override fun loesche(url: String) {
        val datei = datei(url)
        if (!datei.delete() && datei.exists()) throw IOException("„${datei.name}“ ließ sich nicht löschen.")
    }

    override fun raeumeOrdner(pfad: String, entbehrlich: (String) -> Boolean) {
        val ordner = File(wurzel, pfad)
        val inhalt = ordner.listFiles() ?: return
        if (inhalt.all { it.isFile && entbehrlich(it.name) }) ordner.deleteRecursively()
    }

    override fun legeAn(name: String, inhalt: InputStream): Fund {
        val ziel = File(wurzel, name)
        if (!ziel.createNewFile()) throw Quellordner.NameVergeben(name)
        try {
            ziel.outputStream().use { inhalt.copyTo(it) }
        } catch (fehler: IOException) {
            ziel.delete()
            throw fehler
        }
        return fund(ziel)
    }

    companion object {
        private fun datei(url: String) = File(URI(url))

        /** Der Quellordner von [modus] unter [basis]; legt ihn an, wenn er fehlt. */
        fun anlegen(modus: Modus, basis: File): Dateiordner =
            Dateiordner(File(basis, Quellordner.ordnername(modus)).also { it.mkdirs() })
    }
}

class Dateiquelle(datei: File) : Datenquelle {
    private val zugriff = RandomAccessFile(datei, "r")
    override val laenge: Long = zugriff.length()

    override fun lies(stelle: Long, ziel: ByteArray, anzahl: Int): Int {
        zugriff.seek(stelle)
        var gelesen = 0
        while (gelesen < anzahl) {
            val stueck = zugriff.read(ziel, gelesen, anzahl - gelesen)
            if (stueck < 0) break
            gelesen += stueck
        }
        return gelesen
    }

    override fun close() = zugriff.close()
}

/** Import: Dateien aus einem anderen Ort (Teilen, „Öffnen mit“, Dateiauswahl) in einen Quellordner kopieren. */
object Import {
    /** Was „Musik oder Hörbuch?“ vorauswählt: Hörbücher, wenn jede Datei eine `.m4b` ist, sonst Musik. */
    fun vorauswahl(namen: List<String>): Modus =
        if (namen.isNotEmpty() && namen.all { endung(it) == "m4b" }) Modus.HOERBUECHER else Modus.MUSIK

    /**
     * Kopiert die Datei. Gibt es dort schon eine dieses Namens, bleibt sie unverändert, und die Kopie heißt
     * „Name 2.mp3“, „Name 3.mp3“, … [oeffnen] wird je Versuch neu gerufen.
     */
    fun uebernehmen(name: String, ordner: Quellordner, oeffnen: () -> InputStream): Fund {
        val sauber = name.replace('/', '-').replace('\u0000', ' ').trim().ifEmpty { "Datei" }
        val stamm = ohneEndung(sauber)
        val rest = sauber.removePrefix(stamm)
        val vorhanden = ordner.dateien().filter { '/' !in it.pfad }.map { it.pfad.lowercase(Locale.ROOT) }.toSet()
        var nummer = 1
        while (true) {
            val versuch = if (nummer == 1) sauber else "$stamm $nummer$rest"
            if (versuch.lowercase(Locale.ROOT) !in vorhanden) {
                try {
                    return oeffnen().use { ordner.legeAn(versuch, it) }
                } catch (_: Quellordner.NameVergeben) {
                    // Seit der Aufzählung dazugekommen: nächste Nummer.
                }
            }
            nummer++
        }
    }
}

/** Liest die ganze Datei, etwa ein Ordnercover; null, wenn es nicht geht. */
internal fun Quellordner.alles(url: String, hoechstens: Long = 32L shl 20): ByteArray? = try {
    oeffne(url).use { quelle ->
        if (quelle.laenge > hoechstens) return null
        val daten = ByteArray(quelle.laenge.toInt())
        if (quelle.lies(0, daten, daten.size) == daten.size) daten else null
    }
} catch (_: FileNotFoundException) {
    null
} catch (_: IOException) {
    null
}
