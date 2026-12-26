package io.github.zacdet.audioplayer.kern

import java.io.File
import kotlin.test.Test
import kotlin.test.assertFailsWith
import org.junit.jupiter.api.DisplayName

@DisplayName("Speicher: Datei und Playlist-Cover")
class SpeicherTest {
    private val ordner = neuerOrdner()
    private val datei: File = ordner.resolve("Daten/Bibliotheksdaten.json")

    @Test
    @DisplayName("Eine unlesbare Datei wird nicht überschrieben, sondern beiseitegelegt")
    fun unlesbar() {
        datei.parentFile.mkdirs()
        datei.writeText("{ kaputt")

        val daten = Bibliotheksdaten(testspeicher(datei))
        gleich(daten.letzterModus, null)
        daten.merkeModus(Modus.HOERBUECHER)

        gleich(Bibliotheksdaten(testspeicher(datei)).letzterModus, Modus.HOERBUECHER)
        val beiseite = datei.parentFile.listFiles().orEmpty().filter { "unlesbar" in it.name }
        gleich(beiseite.map { it.readText() }, listOf("{ kaputt"))
    }

    @Test
    @DisplayName("Viele Änderungen kurz nacheinander: Am Ende steht die letzte in der Datei")
    fun vieleAenderungen() {
        val speicher = Dateispeicher(datei)
        val daten = Bibliotheksdaten(speicher)
        for (nummer in 1..200) daten.legePlaylistAn("Liste $nummer")
        speicher.abwarten()

        gleich(Dateispeicher(datei).laden(), daten.gemerktes)
        gleich(daten.playlists.size, 200)
        gleich(datei.parentFile.list()?.toList(), listOf(datei.name))
    }

    @Test
    @DisplayName("Jede Änderung wird gemeldet, ein Setzen ohne Änderung nicht")
    fun meldung() {
        var meldungen = 0
        val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())
        daten.beiAenderung = { meldungen++ }
        daten.setze(Erscheinungsbild.DUNKEL)
        daten.setze(Erscheinungsbild.DUNKEL)

        gleich(meldungen, 1)
    }

    // Playlist-Cover. Das Zuschneiden macht die App; hier zählt „kein Bild“ als nicht lesbar.
    private val cover = Playlistcover(ordner.resolve("Cover")) { bild -> bild.takeIf { it.decodeToString() != "kein Bild" } }
    private val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher(), cover)
    private fun coverdateien() = ordner.resolve("Cover").list().orEmpty().toList()

    @Test
    @DisplayName("Cover setzen, ersetzen und entfernen; was kein Bild ist, lässt das alte stehen")
    fun coverSetzen() {
        val liste = daten.legePlaylistAn("Ruhig")
        gleich(daten.cover(liste), null)
        daten.setzeCover("eins".toByteArray(), liste)
        gleich(daten.cover(liste)?.decodeToString(), "eins")
        daten.setzeCover("zwei".toByteArray(), liste)
        assertFailsWith<Playlistcover.KeinBild> { daten.setzeCover("kein Bild".toByteArray(), liste) }
        gleich(daten.cover(liste)?.decodeToString(), "zwei")
        wahr(daten.hatCover(liste))
        daten.entferneCover(liste)
        gleich(daten.cover(liste), null)
    }

    @Test
    @DisplayName("Mit der Playlist verschwindet ihr Cover; für eine gelöschte wird keins abgelegt")
    fun coverLoeschen() {
        val weg = daten.legePlaylistAn("Weg")
        val bleibt = daten.legePlaylistAn("Bleibt")
        daten.setzeCover("a".toByteArray(), weg)
        daten.setzeCover("b".toByteArray(), bleibt)

        daten.loesche(weg)
        daten.setzeCover("c".toByteArray(), weg)

        gleich(coverdateien(), listOf("${bleibt.id}.jpg"))
    }
}
