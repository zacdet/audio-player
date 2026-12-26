package io.github.zacdet.audioplayer.kern

import kotlin.test.Test
import org.junit.jupiter.api.DisplayName

// Testpunkt 2: Fortsetzen nach einer Pause. Engine und Uhr sind Fakes.

@DisplayName("Abspielsteuerung: Fortsetzen nach Pause")
class PauseTest {
    val engine = FakeEngine()
    val uhr = FakeUhr()
    val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())
    val effi = Buch(url = "/tmp/e.m4b", pfad = "e.m4b", originalname = "Effi Briest", dauer = 600.0)

    // Spielt Effi bis 300 s und pausiert.
    private fun gehoertBis300(): Abspielsteuerung {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten, uhr = uhr)
        steuerung.abspielen(effi)
        engine.laeuftBis(300)
        steuerung.pausieren()
        return steuerung
    }

    @Test
    @DisplayName("Nach über einer Stunde Pause geht es 10 s zurück")
    fun nachUeberEinerStunde() {
        val steuerung = gehoertBis300()

        uhr.vergeht(61 * 60)
        steuerung.abspielenOderPausieren()

        gleich(steuerung.position, 290)
        gleich(engine.position, 290)
        wahr(steuerung.spielt)
    }

    @Test
    @DisplayName("Nach 59 Minuten Pause geht es an derselben Stelle weiter")
    fun nach59Minuten() {
        val steuerung = gehoertBis300()

        uhr.vergeht(59 * 60)
        steuerung.abspielenOderPausieren()

        gleich(steuerung.position, 300)
        gleich(engine.position, 300)
    }

    @Test
    @DisplayName("Auch nach einem Neustart der App: über eine Stunde Pause, 10 s zurück")
    fun nachNeustart() {
        gehoertBis300()

        uhr.vergeht(2 * 60 * 60)
        val nachher = Abspielsteuerung(engine = FakeEngine(), daten = daten, uhr = uhr)
        nachher.abspielen(effi)

        gleich(nachher.position, 290)
    }

    @Test
    @DisplayName("Läuft das Buch schon, springt ein erneutes Abspielen nicht zurück")
    fun laeuftSchon() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten, uhr = uhr)
        steuerung.abspielen(effi)
        uhr.vergeht(2 * 60 * 60)
        engine.laeuftBis(300)

        steuerung.abspielen(effi)

        gleich(steuerung.position, 300)
    }

    @Test
    @DisplayName("Hielt das System die Wiedergabe an, zählt die Pause ab da; am Anfang bleibt es bei 0")
    fun systemPauseAmAnfang() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten, uhr = uhr)
        steuerung.abspielen(effi)
        engine.laeuftBis(4)
        engine.wirdAngehalten()

        uhr.vergeht(61 * 60)
        steuerung.fortsetzen()

        gleich(steuerung.position, 0)
    }

    @Test
    @DisplayName("Wechsel aus einem laufenden Buch: das andere Buch springt nach langer Pause zurück")
    fun wechselAusLaufendemBuch() {
        gehoertBis300()
        uhr.vergeht(2 * 60 * 60)
        val process = Buch(url = "/tmp/p.m4b", pfad = "p.m4b", originalname = "Der Process", dauer = 600.0)
        val steuerung = Abspielsteuerung(engine = engine, daten = daten, uhr = uhr)
        steuerung.abspielen(process)
        wahr(steuerung.spielt)

        steuerung.abspielen(effi)

        gleich(steuerung.position, 290)
        gleich(engine.position, 290)
    }

    @Test
    @DisplayName("Wer in der Pause eine Stelle wählt, hört genau dort weiter")
    fun spulenInDerPause() {
        val steuerung = gehoertBis300()
        uhr.vergeht(2 * 60 * 60)

        steuerung.spulen(100.0)
        steuerung.fortsetzen()

        gleich(steuerung.position, 100)
    }
}
