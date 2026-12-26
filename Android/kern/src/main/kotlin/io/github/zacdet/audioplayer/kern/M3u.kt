package io.github.zacdet.audioplayer.kern

import java.net.URLDecoder
import java.nio.ByteBuffer
import java.nio.charset.CharacterCodingException
import java.text.Normalizer
import java.util.Locale

/** Ergebnis eines `.m3u`-Imports: die neue Playlist und die Zeilen, zu denen es keinen Titel gibt. */
data class M3uImport(val playlist: Playlist, val nichtGefunden: List<String>)

/**
 * Importiert eine `.m3u`- bzw. `.m3u8`-Datei einmalig als Playlist, benannt nach der Datei. Jeder Eintrag wird unter
 * [titel] gesucht: über den Pfad, so weit er von hinten übereinstimmt, mindestens im Dateinamen; mehrdeutige gelten
 * als nicht gefunden. Audiodateien werden nicht kopiert.
 */
fun Bibliotheksdaten.importiereM3u(
    dateiname: String, inhalt: ByteArray, titel: List<Titel>, erstellt: Long = System.currentTimeMillis(),
): M3uImport {
    val suche = M3u.Suche(titel)
    val gefunden = mutableListOf<Titel>()
    val nichtGefunden = mutableListOf<String>()
    for (zeile in M3u.eintraege(M3u.text(inhalt))) {
        val treffer = suche.titel(zeile)
        if (treffer != null) gefunden.add(treffer) else nichtGefunden.add(zeile)
    }
    return M3uImport(legePlaylistAn(ohneEndung(dateiname), gefunden, ausM3u = true, erstellt = erstellt), nichtGefunden)
}

internal object M3u {
    /** UTF-8 (auch mit BOM), sonst Latin-1, wie ältere Programme `.m3u` schreiben. */
    fun text(daten: ByteArray): String = try {
        Charsets.UTF_8.newDecoder().decode(ByteBuffer.wrap(daten)).toString()
    } catch (_: CharacterCodingException) {
        String(daten, Charsets.ISO_8859_1)
    }.removePrefix("\uFEFF")

    /** Die Pfadzeilen: ohne Leerzeilen und ohne Zeilen mit `#`. */
    fun eintraege(text: String): List<String> =
        text.split('\n', '\r').map { it.trim() }.filter { it.isNotEmpty() && !it.startsWith("#") }

    class Suche(titel: List<Titel>) {
        private val jeDateiname: Map<String, List<Pair<Titel, List<String>>>> =
            titel.map { it to teile(it.pfad) }.filter { it.second.isNotEmpty() }.groupBy { it.second.last() }

        /** Passen mehrere gleich weit, ist der Eintrag mehrdeutig und bleibt ungefunden. */
        fun titel(eintrag: String): Titel? {
            val gesucht = teile(pfad(eintrag))
            val passende = jeDateiname[gesucht.lastOrNull() ?: return null].orEmpty()
                .map { (titel, teile) -> titel to gemeinsamesEnde(gesucht, teile) }
            val laengste = passende.maxOfOrNull { it.second } ?: return null
            return passende.filter { it.second == laengste }.singleOrNull()?.first
        }

        private fun gemeinsamesEnde(links: List<String>, rechts: List<String>): Int =
            links.asReversed().zip(rechts.asReversed()).takeWhile { (a, b) -> a == b }.size
    }

    /** `file://`-Adressen entschlüsselt, Windows-Trenner zu `/`. */
    private fun pfad(eintrag: String): String {
        if (eintrag.startsWith("file:", ignoreCase = true)) {
            try {
                // „+“ ist in Pfaden ein gewöhnliches Zeichen.
                return URLDecoder.decode(eintrag.substring(5).replace("+", "%2B"), "UTF-8")
            } catch (_: IllegalArgumentException) {
                // Kaputte Adresse: wie ein Pfad behandeln.
            }
        }
        return eintrag.replace('\\', '/')
    }

    /** Bestandteile ohne `.`, `..`, Laufwerk und leere, ohne Groß-/Kleinschreibung, Umlaute zusammengesetzt. */
    private fun teile(pfad: String): List<String> = pfad.split('/')
        .map { Normalizer.normalize(it, Normalizer.Form.NFC).lowercase(Locale.ROOT) }
        .filter { it.isNotEmpty() && it != "." && it != ".." && !(it.length == 2 && it.endsWith(":")) }
}
