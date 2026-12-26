package io.github.zacdet.audioplayer.kern

import kotlin.test.Test
import org.junit.jupiter.api.DisplayName

// Testpunkt 3: Bibliotheksdaten merken Erscheinungsbild und Akzentfarbe der Einstellungen.

@DisplayName("Bibliotheksdaten: Erscheinungsbild und Akzentfarbe")
class DarstellungTest {
    @Test
    @DisplayName("Ohne gespeicherte Wahl: System und Orange")
    fun standard() {
        val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())
        gleich(daten.darstellung.erscheinungsbild, Erscheinungsbild.SYSTEM)
        gleich(daten.darstellung.akzentfarbe, Akzentfarbe.Vorschlag(Akzentvorschlag.ORANGE))
        gleich(daten.darstellung.akzentfarbe.farbwert, Farbwert.ausHex("#D9531E"))
    }

    @Test
    @DisplayName("Die sechs Vorschläge in der Reihenfolge des Mockups")
    fun vorschlaege() {
        gleich(Akzentvorschlag.entries.map { it.bezeichnung }, listOf("Orange", "Blau", "Grün", "Violett", "Rot", "Schwarz"))
        gleich(Akzentvorschlag.entries.map { it.farbwert.hex }, listOf("#D9531E", "#2F6FDB", "#3C7D5A", "#8A4FBF", "#C2364F", "#151514"))
    }

    @Test
    @DisplayName("Erscheinungsbild und Vorschlag überstehen einen Neustart")
    fun vorschlagNachNeustart() {
        val ablage = temporaereAblage()

        val vorher = Bibliotheksdaten(testspeicher(ablage))
        vorher.setze(Erscheinungsbild.DUNKEL)
        vorher.setze(Akzentfarbe.Vorschlag(Akzentvorschlag.VIOLETT))

        val nachher = Bibliotheksdaten(testspeicher(ablage))
        gleich(nachher.darstellung.erscheinungsbild, Erscheinungsbild.DUNKEL)
        gleich(nachher.darstellung.akzentfarbe, Akzentfarbe.Vorschlag(Akzentvorschlag.VIOLETT))
    }

    @Test
    @DisplayName("Eine eigene Farbe übersteht einen Neustart")
    fun eigeneFarbeNachNeustart() {
        val ablage = temporaereAblage()

        val vorher = Bibliotheksdaten(testspeicher(ablage))
        vorher.setze(Erscheinungsbild.HELL)
        vorher.setze(Akzentfarbe.Eigene(Farbwert.von(rot = 0x0E, gruen = 0x8C, blau = 0x8C)))

        val nachher = Bibliotheksdaten(testspeicher(ablage))
        gleich(nachher.darstellung.erscheinungsbild, Erscheinungsbild.HELL)
        gleich(nachher.darstellung.akzentfarbe, Akzentfarbe.Eigene(Farbwert.von(rot = 0x0E, gruen = 0x8C, blau = 0x8C)))
        gleich(nachher.darstellung.akzentfarbe.farbwert.hex, "#0E8C8C")
    }

    @Test
    @DisplayName("Zurück auf System und auf einen Vorschlag übersteht ebenfalls einen Neustart")
    fun zurueckNachNeustart() {
        val ablage = temporaereAblage()

        val erst = Bibliotheksdaten(testspeicher(ablage))
        erst.setze(Erscheinungsbild.DUNKEL)
        erst.setze(Akzentfarbe.Eigene(Farbwert.von(rot = 1, gruen = 2, blau = 3)))

        val dann = Bibliotheksdaten(testspeicher(ablage))
        dann.setze(Erscheinungsbild.SYSTEM)
        dann.setze(Akzentfarbe.Vorschlag(Akzentvorschlag.BLAU))

        val zuletzt = Bibliotheksdaten(testspeicher(ablage))
        gleich(zuletzt.darstellung.erscheinungsbild, Erscheinungsbild.SYSTEM)
        gleich(zuletzt.darstellung.akzentfarbe, Akzentfarbe.Vorschlag(Akzentvorschlag.BLAU))
    }

    @Test
    @DisplayName("Darstellung und letzter Modus liegen nebeneinander, keines überschreibt das andere")
    fun nebenLetztemModus() {
        val ablage = temporaereAblage()

        val vorher = Bibliotheksdaten(testspeicher(ablage))
        vorher.merkeModus(Modus.HOERBUECHER)
        vorher.setze(Akzentfarbe.Vorschlag(Akzentvorschlag.GRUEN))
        vorher.setze(Erscheinungsbild.DUNKEL)
        vorher.merkeModus(Modus.MUSIK)

        val nachher = Bibliotheksdaten(testspeicher(ablage))
        gleich(nachher.letzterModus, Modus.MUSIK)
        gleich(nachher.darstellung.akzentfarbe, Akzentfarbe.Vorschlag(Akzentvorschlag.GRUEN))
        gleich(nachher.darstellung.erscheinungsbild, Erscheinungsbild.DUNKEL)
    }

    @Test
    @DisplayName("Eine eigene Farbe gleich einem Vorschlag gilt als dieser Vorschlag")
    fun eigeneGleichVorschlag() {
        val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())
        daten.setze(Akzentfarbe.Eigene(Farbwert.ausHex("#2f6fdb")!!))
        gleich(daten.darstellung.akzentfarbe, Akzentfarbe.Vorschlag(Akzentvorschlag.BLAU))
    }

    @Test
    @DisplayName("Schwarz wird im Dunkeln hell, alle anderen Farben bleiben, wie gewählt")
    fun imDunkeln() {
        gleich(Akzentfarbe.Vorschlag(Akzentvorschlag.SCHWARZ).farbwert(dunkel = true).hex, "#F2F1EE")
        gleich(Akzentfarbe.Vorschlag(Akzentvorschlag.SCHWARZ).farbwert(dunkel = false).hex, "#151514")
        gleich(Akzentfarbe.Vorschlag(Akzentvorschlag.ORANGE).farbwert(dunkel = true).hex, "#D9531E")
        gleich(Akzentfarbe.Eigene(Farbwert.ausHex("#0E8C8C")!!).farbwert(dunkel = true).hex, "#0E8C8C")
    }

    @Test
    @DisplayName("Auf hellen Akzentfarben steht dunkle Schrift, auf den Vorschlägen weiße")
    fun schriftAufAkzent() {
        for (vorschlag in Akzentvorschlag.entries) {
            wahr(!Akzentfarbe.Vorschlag(vorschlag).farbwert(dunkel = false).istHell, "${vorschlag}")
        }
        wahr(Akzentfarbe.Vorschlag(Akzentvorschlag.SCHWARZ).farbwert(dunkel = true).istHell)
        wahr(Farbwert.ausHex("#FFCC00")!!.istHell)
        wahr(!Farbwert.ausHex("#0E8C8C")!!.istHell)
    }

    @Test
    @DisplayName("Farbwert aus Anteilen 0…1: gerundet und auf den sRGB-Bereich begrenzt")
    fun farbwertAusAnteilen() {
        gleich(Farbwert.ausAnteilen(0.5, gruen = 1.2, blau = -0.1).hex, "#80FF00")
        gleich(Farbwert.ausHex("D9531E"), Farbwert.von(rot = 0xD9, gruen = 0x53, blau = 0x1E))
        gleich(Farbwert.ausHex("#12345"), null)
        gleich(Farbwert.ausHex("#GG0000"), null)
    }
}
