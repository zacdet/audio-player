package io.github.zacdet.audioplayer.kern

import kotlin.test.Test
import org.junit.jupiter.api.DisplayName

// Testpunkt 2: Tempo je Buch. Befehle rein, Zustand raus; Engine und Uhr sind Fakes.

@DisplayName("Abspielsteuerung: Tempo")
class TempoTest {
    val engine = FakeEngine()
    val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())

    private fun buch(name: String, dauer: Double = 600.0): Buch {
        return Buch(url = "/tmp/${name}.m4b", pfad = "${name}.m4b", originalname = name, dauer = dauer)
    }

    @Test
    @DisplayName("Schneller und langsamer in Schritten von 0,25")
    fun schritte() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(buch("Effi Briest"))
        gleich(steuerung.tempo, 1)

        steuerung.schneller()
        gleich(steuerung.tempo, 1.25)
        gleich(engine.tempo, 1.25)

        steuerung.langsamer()
        steuerung.langsamer()
        gleich(steuerung.tempo, 0.75)
        gleich(engine.tempo, 0.75)
    }

    @Test
    @DisplayName("Das Tempo bleibt zwischen 0,5× und 3,0×")
    fun grenzen() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(buch("Effi Briest"))

        for (i in 0 until 20) { steuerung.schneller() }
        gleich(steuerung.tempo, 3.0)

        for (i in 0 until 20) { steuerung.langsamer() }
        gleich(steuerung.tempo, 0.5)
        gleich(engine.tempo, 0.5)

        steuerung.setzeTempo(7.0)
        gleich(steuerung.tempo, 3.0)
        steuerung.setzeTempo(0.1)
        gleich(steuerung.tempo, 0.5)
    }

    @Test
    @DisplayName("Ein gewähltes Tempo landet auf dem nächsten Schritt von 0,25")
    fun vorschlaegeUndRaster() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(buch("Effi Briest"))

        steuerung.setzeTempo(2.0)
        gleich(steuerung.tempo, 2)
        steuerung.setzeTempo(1.4)
        gleich(steuerung.tempo, 1.5)
        steuerung.setzeTempo(1.1)
        gleich(steuerung.tempo, 1)
    }

    @Test
    @DisplayName("Jedes Buch hat sein eigenes Tempo, auch nach einem Neustart")
    fun tempoJeBuch() {
        val effi = buch("Effi Briest")
        val process = buch("Der Process")
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)

        steuerung.abspielen(effi)
        steuerung.setzeTempo(2.0)
        engine.laeuftBis(100)
        steuerung.abspielen(process)
        gleich(steuerung.tempo, 1)
        gleich(engine.tempo, 1)
        steuerung.setzeTempo(1.5)

        steuerung.abspielen(effi)
        gleich(steuerung.tempo, 2)
        gleich(engine.tempo, 2)
        gleich(steuerung.position, 100)

        val neueEngine = FakeEngine()
        val nachher = Abspielsteuerung(engine = neueEngine, daten = daten)
        nachher.abspielen(process)
        gleich(nachher.tempo, 1.5)
        gleich(neueEngine.tempo, 1.5)
    }

    @Test
    @DisplayName("Restzeit beim gewählten Tempo")
    fun restzeit() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(buch("Effi Briest", dauer = 600.0))
        engine.laeuftBis(300)
        gleich(steuerung.restzeitBeiTempo, 300)

        steuerung.setzeTempo(1.5)
        gleich(steuerung.restzeitBeiTempo, 200)

        steuerung.setzeTempo(3.0)
        gleich(steuerung.restzeitBeiTempo, 100)
    }

    @Test
    @DisplayName("Restzeit eines Buchs, das gerade nicht läuft, beim gemerkten Tempo")
    fun restzeitOhneWiedergabe() {
        val effi = buch("Effi Briest", dauer = 600.0)
        gleich(daten.restzeit(effi, 300.0), 300, "ohne gemerktes Tempo 1×")

        daten.merkeTempo(1.5, effi)
        gleich(daten.restzeit(effi, 300.0), 200)
        gleich(daten.restzeit(effi, 700.0), 0, "nie negativ")
    }
}
