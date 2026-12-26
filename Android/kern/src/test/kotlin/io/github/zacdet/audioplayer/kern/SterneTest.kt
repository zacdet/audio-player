package io.github.zacdet.audioplayer.kern

import kotlin.test.Test
import org.junit.jupiter.api.DisplayName

// Sterne für Alben und Hörbücher (#88): 0,5 bis 5 in halben Schritten.

@DisplayName("Sterne")
class SterneTest {
    private val effi = Buch(url = "/tmp/e.m4b", pfad = "e.m4b", originalname = "Effi Briest", dauer = 36_000.0)

    private val meddle: Album get() {
        val titel = Titel(
            url = "/Musik/Meddle/1.mp3", pfad = "Meddle/1.mp3", name = "Echoes",
            kuenstler = "Pink Floyd", album = "Meddle", dauer = 60.0)
        return Album(name = "Meddle", kuenstler = "Pink Floyd", titel = listOf(titel))
    }

    @Test
    @DisplayName("Nur halbe Schritte von 0,5 bis 5")
    fun werte() {
        gleich(Sterne.ausHalben(0), null)
        gleich(Sterne.ausHalben(11), null)
        gleich(Sterne.ausHalben(9)?.wert, 4.5)
        gleich(Sterne.ausHalben(9)?.text, "4,5")
        gleich(Sterne.ausHalben(8)?.text, "4")
        gleich(Sterne.ausWert(3.4)?.halbe, 7, "gerundet auf halbe Sterne")
        gleich(Sterne.ausWert(0.1), null)
    }

    @Test
    @DisplayName("Antippen eines Sterns: linke Hälfte halb, rechte ganz; derselbe Wert noch einmal löscht")
    fun antippen() {
        gleich(Sterne.nachTipp(stern = 4, rechteHaelfte = false, bisher = null)?.halbe, 7)
        gleich(Sterne.nachTipp(stern = 4, rechteHaelfte = true, bisher = null)?.halbe, 8)
        gleich(Sterne.nachTipp(stern = 4, rechteHaelfte = true, bisher = Sterne.ausHalben(8)), null)
        gleich(Sterne.nachTipp(stern = 1, rechteHaelfte = false, bisher = Sterne.ausHalben(8))?.halbe, 1)
    }

    @Test
    @DisplayName("Bücher und Alben behalten ihre Sterne über einen Neustart")
    fun nachNeustart() {
        val ablage = temporaereAblage()

        val vorher = Bibliotheksdaten(testspeicher(ablage))
        vorher.merkePosition(900.0, effi)
        vorher.setze(Sterne.ausHalben(9), effi)
        vorher.setze(Sterne.ausHalben(5), meddle)

        val nachher = Bibliotheksdaten(testspeicher(ablage))
        gleich(nachher.sterne(effi)?.halbe, 9)
        gleich(nachher.position(effi), 900, "andere Buchdaten bleiben")
        gleich(nachher.sterne(meddle)?.halbe, 5)

        nachher.setze(null, effi)
        nachher.setze(null, meddle)
        val geloescht = Bibliotheksdaten(testspeicher(ablage))
        gleich(geloescht.sterne(effi), null)
        gleich(geloescht.sterne(meddle), null)
    }

    @Test
    @DisplayName("Album-Sterne hängen an Albumkünstler und Name, ohne Groß-/Kleinschreibung")
    fun albumKennung() {
        val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())
        daten.setze(Sterne.ausHalben(10), meddle)
        val anders = Album(name = "meddle", kuenstler = "PINK FLOYD", titel = meddle.titel)
        gleich(daten.sterne(anders)?.halbe, 10)
    }

    private fun album(name: String): Album {
        val titel = Titel(url = "/M/${name}/1.mp3", pfad = "${name}/1.mp3", name = "Eins", kuenstler = "Band", album = name, dauer = 60.0)
        return Album(name = name, kuenstler = "Band", titel = listOf(titel))
    }

    private fun buch(pfad: String): Buch {
        return Buch(url = "/H/${pfad}", pfad = pfad, originalname = pfad.substringAfterLast('/'), dauer = 60.0)
    }

    @Test
    @DisplayName("Alben nach Sternen: beste zuerst, gleiche nach Name, ohne am Ende")
    fun albenNachSternen() {
        val wertung = mapOf("B" to 8, "A" to 8, "C" to 10)
        val alben = listOf("Ohne", "B", "C", "A").map(::album)
        val sortiert = Albensortierung.STERNE.sortiert(alben) { Sterne.ausHalben(wertung[it.name] ?: 0) }
        gleich(sortiert.map { it.name }, listOf("C", "A", "B", "Ohne"))
    }

    @Test
    @DisplayName("Hörbücher nach Sternen; eine Serie zählt mit ihrem besten Band")
    fun buecherNachSternen() {
        val wertung = mapOf("Gut.mp3" to 6, "Reihe/2.mp3" to 9, "Mittel.mp3" to 4)
        val buecher = listOf("Ohne.mp3", "Gut.mp3", "Mittel.mp3", "Reihe/1.mp3", "Reihe/2.mp3").map(::buch)
        val eintraege = Hoerbuchordnung.eintraege(buecher, Hoerbuchsortierung.STERNE) { Sterne.ausHalben(wertung[it.pfad] ?: 0) }
        gleich(eintraege.map { it.name }, listOf("Reihe", "Gut.mp3", "Mittel.mp3", "Ohne.mp3"))
    }
}
