package io.github.zacdet.audioplayer.kern

import kotlin.test.Test
import org.junit.jupiter.api.DisplayName

// Testpunkt 3: Bibliotheksdaten. Die Bewertung hängt an der Titelkennung, nicht am Pfad.

@DisplayName("Bibliotheksdaten: Bewertung")
class BewertungTest {
    private fun titel(name: String, dauer: Double = 200.0, pfad: String? = null): Titel {
        val pfad = pfad ?: "Album/${name}.mp3"
        return Titel(
            url = "/tmp/${pfad}", pfad = pfad, name = name, kuenstler = "Band", album = "Album",
            titelnummer = 1, dauer = dauer)
    }

    @Test
    @DisplayName("Ohne Bewertung ist ein Titel neutral; gesetzt gilt sie, aufgehoben ist er wieder neutral")
    fun setzenUndAufheben() {
        val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())
        val eins = titel("Eins")
        gleich(daten.bewertung(eins), null)

        daten.setzeBewertung(Bewertung.GEFAELLT_MIR, eins)
        gleich(daten.bewertung(eins), Bewertung.GEFAELLT_MIR)

        daten.setzeBewertung(Bewertung.GEFAELLT_MIR_NICHT, eins)
        gleich(daten.bewertung(eins), Bewertung.GEFAELLT_MIR_NICHT)

        daten.setzeBewertung(null, eins)
        gleich(daten.bewertung(eins), null)
    }

    @Test
    @DisplayName("Die Bewertung übersteht Umbenennen und Verschieben der Datei und einen Neustart")
    fun umbenennenUndNeustart() {
        val musik = musikfixtures
        val ordner = neuerOrdner()
        kopiere(musik, ordner)
        val ablage = temporaereAblage()

        val vorher = musik(ordner)
        val daten = Bibliotheksdaten(testspeicher(ablage))
        daten.setzeBewertung(Bewertung.GEFAELLT_MIR_NICHT, (vorher.titel.firstOrNull { it.name == "Zweiter Titel" })!!)
        daten.setzeBewertung(Bewertung.GEFAELLT_MIR, (vorher.titel.firstOrNull { it.name == "Eins" })!!)

        ordner.resolve("Woanders").mkdirs()
        verschiebe(ordner.resolve("Testalbum/02 Zweiter Titel.mp3"),
            ordner.resolve("Woanders/umbenannt.mp3"))

        // Frisch geöffnete Ablage und neu eingelesener Ordner, wie nach einem Neustart der App.
        val nachher = musik(ordner)
        val neu = Bibliotheksdaten(testspeicher(ablage))
        val zweiter = (nachher.titel.firstOrNull { it.name == "Zweiter Titel" })!!
        gleich(zweiter.pfad, "Woanders/umbenannt.mp3")
        gleich(neu.bewertung(zweiter), Bewertung.GEFAELLT_MIR_NICHT)
        gleich(neu.bewertung((nachher.titel.firstOrNull { it.name == "Eins" })!!), Bewertung.GEFAELLT_MIR)
        gleich(neu.bewertung((nachher.titel.firstOrNull { it.name == "Erster Titel" })!!), null)
    }

    @Test
    @DisplayName("Automatische Playlists: die Titel mit der Bewertung, in der Reihenfolge der Bibliothek")
    fun automatischePlaylists() {
        val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())
        val alle = listOf("Anton", "Berta", "Cäsar", "Dora").map { titel(it) }
        daten.setzeBewertung(Bewertung.GEFAELLT_MIR, alle[2])
        daten.setzeBewertung(Bewertung.GEFAELLT_MIR_NICHT, alle[1])
        daten.setzeBewertung(Bewertung.GEFAELLT_MIR, alle[0])

        gleich(daten.titelMit(Bewertung.GEFAELLT_MIR, alle).map { it.name }, listOf("Anton", "Cäsar"))
        gleich(daten.titelMit(Bewertung.GEFAELLT_MIR_NICHT, alle).map { it.name }, listOf("Berta"))

        daten.setzeBewertung(null, alle[0])
        gleich(daten.titelMit(Bewertung.GEFAELLT_MIR, alle).map { it.name }, listOf("Cäsar"))
    }
}
