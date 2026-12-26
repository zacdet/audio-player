package io.github.zacdet.audioplayer.kern

import java.io.File
import java.nio.charset.Charset
import kotlin.test.Test
import org.junit.jupiter.api.DisplayName

// Testpunkt 3: `.m3u`-Import. Einträge werden in der vorhandenen Bibliothek gefunden (relativer Pfad,
// sonst Dateiname); es werden keine Audiodateien kopiert, und das Ergebnis ist eine normale Playlist.

@DisplayName("Bibliotheksdaten: m3u-Import")
class M3uImportTest {
    private val fixtureMusik: File get() = musikfixtures

    private fun temporaererOrdner(): File {
        val ordner = neuerOrdner()
        ordner.mkdirs()
        return ordner
    }

    // Legt `text` als Datei `name` in einen eigenen temporären Ordner.
    private fun m3u(text: String, name: String = "Autofahrt.m3u", kodierung: Charset = Charsets.UTF_8): File {
        val datei = temporaererOrdner().resolve(name)
        datei.writeBytes(text.toByteArray(kodierung))
        return datei
    }

    private fun Bibliotheksdaten.importiere(datei: File, titel: List<Titel>) =
        importiereM3u(datei.name, datei.readBytes(), titel)

    private fun titel(pfad: String, name: String): Titel {
        return Titel(url = "/tmp/${pfad}", pfad = pfad, name = name, kuenstler = "Band", album = "Album", dauer = 200.0)
    }

    @Test
    @DisplayName("Relative Pfade werden gefunden, in der Reihenfolge der Datei; Kommentare und Leerzeilen zählen nicht")
    fun relativePfade() {
        val musik = musik(fixtureMusik)
        val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())
        val datei = m3u(
            "#EXTM3U\r\n#EXTINF:2,Testband - Zweiter Titel\r\nTestalbum/02 Zweiter Titel.mp3\r\n\r\n" +
                "./Doppelalbum/a.m4a\r\n../Musik/Testalbum/01 Erster Titel.mp3\r\n")

        val ergebnis = daten.importiere(datei, musik.titel)

        gleich(ergebnis.playlist.name, "Autofahrt")
        wahr(ergebnis.playlist.ausM3u)
        wahr(ergebnis.nichtGefunden.isEmpty())
        gleich(daten.titelIn(ergebnis.playlist, musik.titel).map { it.name }, listOf("Zweiter Titel", "Drei", "Erster Titel"))
        gleich(daten.playlists.map { it.name }, listOf("Autofahrt"))
    }

    @Test
    @DisplayName("Absolute Mac-Pfade: nur der Dateiname passt, der Titel wird trotzdem gefunden")
    fun absoluteMacPfade() {
        val musik = musik(fixtureMusik)
        val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())
        val datei = m3u(
            "/Users/jemand/Music/Sammlung/Irgendein Album/02 Zweiter Titel.mp3\n" +
                "file:///Users/jemand/Music/Sammlung/Andere%20Platte/c.m4a\n")

        val ergebnis = daten.importiere(datei, musik.titel)

        wahr(ergebnis.nichtGefunden.isEmpty())
        gleich(daten.titelIn(ergebnis.playlist, musik.titel).map { it.pfad }, listOf("Testalbum/02 Zweiter Titel.mp3", "Doppelalbum/c.m4a"))
    }

    @Test
    @DisplayName("Nicht gefundene Einträge werden genannt, wie sie in der Datei stehen; die gefundenen kommen trotzdem")
    fun nichtGefunden() {
        val musik = musik(fixtureMusik)
        val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())
        val datei = m3u(
            "Testalbum/01 Erster Titel.mp3\nC:\\Musik\\Fehlt\\gibt es nicht.mp3\n/Users/jemand/Music/auch weg.flac\n")

        val ergebnis = daten.importiere(datei, musik.titel)

        gleich(ergebnis.nichtGefunden, listOf("C:\\Musik\\Fehlt\\gibt es nicht.mp3", "/Users/jemand/Music/auch weg.flac"))
        gleich(daten.titelIn(ergebnis.playlist, musik.titel).map { it.name }, listOf("Erster Titel"))
    }

    @Test
    @DisplayName("Gleicher Dateiname in zwei Ordnern: der Titel, dessen Ordner im Pfad steht")
    fun gleicherDateiname() {
        val alle = listOf(titel("Erstes Album/01.mp3", name = "Eins aus dem ersten"), titel("Zweites Album/01.mp3", name = "Eins aus dem zweiten"))
        val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())
        val datei = m3u("/Users/jemand/Music/Zweites Album/01.mp3\nErstes Album/01.mp3\n")

        val ergebnis = daten.importiere(datei, alle)

        gleich(daten.titelIn(ergebnis.playlist, alle).map { it.name }, listOf("Eins aus dem zweiten", "Eins aus dem ersten"))
    }

    @Test
    @DisplayName("Mehrdeutig: passt nur der Dateiname und gibt es ihn mehrfach, zählt der Eintrag als nicht gefunden")
    fun mehrdeutigerDateiname() {
        val alle = listOf(titel("Erstes Album/01.mp3", name = "Eins aus dem ersten"), titel("Zweites Album/01.mp3", name = "Eins aus dem zweiten"))
        val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())
        val datei = m3u("/Users/jemand/Music/Drittes Album/01.mp3\n")

        val ergebnis = daten.importiere(datei, alle)

        wahr(daten.titelIn(ergebnis.playlist, alle).isEmpty())
        gleich(ergebnis.nichtGefunden, listOf("/Users/jemand/Music/Drittes Album/01.mp3"))
    }

    @Test
    @DisplayName("Umlaute passen, ob zerlegt (wie auf dem Mac) oder nicht, und ohne Rücksicht auf Groß- und Kleinschreibung")
    fun umlaute() {
        val alle = listOf(titel("Märchen/Öde Straße.mp3", name = "Öde Straße"))
        val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())
        val datei = m3u("/Users/jemand/Music/Ma\u0308rchen/o\u0308de Stra\u00DFe.mp3\n")

        val ergebnis = daten.importiere(datei, alle)

        wahr(ergebnis.nichtGefunden.isEmpty())
        gleich(daten.titelIn(ergebnis.playlist, alle).map { it.name }, listOf("Öde Straße"))
    }

    @Test
    @DisplayName("Eine .m3u in Latin-1 wird gelesen; .m3u8 ist UTF-8")
    fun kodierung() {
        val alle = listOf(titel("Märchen/Öde Straße.mp3", name = "Öde Straße"))
        val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())

        val latin = daten.importiere(m3u("Märchen/Öde Straße.mp3\n", name = "Alt.m3u", kodierung = Charsets.ISO_8859_1), alle)
        val utf8 = daten.importiere(m3u("\uFEFFMärchen/Öde Straße.mp3\n", name = "Neu.m3u8"), alle)

        wahr(latin.nichtGefunden.isEmpty())
        wahr(utf8.nichtGefunden.isEmpty())
        gleich(utf8.playlist.name, "Neu")
    }

    @Test
    @DisplayName("Ein Titel, der mehrmals in der Datei steht, kommt einmal in die Playlist")
    fun doppelt() {
        val musik = musik(fixtureMusik)
        val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())
        val datei = m3u("Testalbum/01 Erster Titel.mp3\nDoppelalbum/a.m4a\n/irgendwo/01 Erster Titel.mp3\n")

        val ergebnis = daten.importiere(datei, musik.titel)

        wahr(ergebnis.nichtGefunden.isEmpty())
        gleich(daten.titelIn(ergebnis.playlist, musik.titel).map { it.name }, listOf("Erster Titel", "Drei"))
    }

    @Test
    @DisplayName("Der Import kopiert nichts: im Quellordner entsteht keine Datei")
    fun keineKopie() {
        val ordner = temporaererOrdner().resolve("Musik")
        kopiere(fixtureMusik, ordner)
        val vorher = inhalt(ordner)
        val musik = musik(ordner)
        val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())

        val ergebnis = daten.importiere(m3u("Testalbum/01 Erster Titel.mp3\nDoppelalbum/d.flac\n"), musik.titel)

        gleich(daten.titelIn(ergebnis.playlist, musik.titel).size, 2)
        gleich(inhalt(ordner), vorher)
    }

    // Alle Dateien und Ordner unter `ordner`, als relative Pfade.
    private fun inhalt(ordner: File): Set<String> {
        val pfade = (ordner.walkTopDown().map { it.relativeTo(ordner).path }.toList())!!
        wahr(!pfade.isEmpty())
        return (pfade).toSet()
    }
}
