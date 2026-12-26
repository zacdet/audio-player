package io.github.zacdet.audioplayer.kern

import kotlin.test.Test
import org.junit.jupiter.api.DisplayName

// Testpunkt 3: „Weiterhören“ ist das zuletzt gehörte Buch der Bibliothek, das nicht fertig ist.

@DisplayName("Weiterhören")
class WeiterhoerenTest {
    val engine = FakeEngine()
    val uhr = FakeUhr()
    val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())

    private fun buch(name: String): Buch {
        return Buch(url = "/tmp/${name}.m4b", pfad = "${name}.m4b", originalname = name, dauer = 600.0)
    }

    @Test
    @DisplayName("Ohne gehörtes Buch gibt es nichts weiterzuhören")
    fun leer() {
        gleich(daten.weiterhoeren(listOf(buch("Effi Briest"))), null)
    }

    @Test
    @DisplayName("Das zuletzt gehörte Buch")
    fun zuletzt() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten, uhr = uhr)
        steuerung.abspielen(buch("Effi Briest"))
        engine.laeuftBis(100)
        uhr.vergeht(60)
        steuerung.abspielen(buch("Der Process"))
        uhr.vergeht(60)
        engine.laeuftBis(50)
        steuerung.pausieren()

        val buecher = listOf(buch("Effi Briest"), buch("Der Process"), buch("Der Schimmelreiter"))
        gleich(daten.weiterhoeren(buecher)?.name, "Der Process")
    }

    @Test
    @DisplayName("Ein gehörtes Buch fällt heraus, dann kommt das davor")
    fun gehoertFaelltHeraus() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten, uhr = uhr)
        steuerung.abspielen(buch("Effi Briest"))
        engine.laeuftBis(100)
        uhr.vergeht(60)
        steuerung.abspielen(buch("Der Process"))
        engine.endet()

        gleich(daten.weiterhoeren(listOf(buch("Effi Briest"), buch("Der Process")))?.name, "Effi Briest")
    }

    @Test
    @DisplayName("Nur Bücher, die noch in der Bibliothek sind")
    fun nurVorhandene() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten, uhr = uhr)
        steuerung.abspielen(buch("Effi Briest"))
        engine.laeuftBis(100)
        uhr.vergeht(60)
        steuerung.abspielen(buch("Der Process"))
        engine.laeuftBis(100)
        steuerung.pausieren()

        gleich(daten.weiterhoeren(listOf(buch("Effi Briest")))?.name, "Effi Briest")
    }

    @Test
    @DisplayName("Von Hand neu gesetzt: nicht mehr unter Weiterhören")
    fun neuGesetzt() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten, uhr = uhr)
        steuerung.abspielen(buch("Effi Briest"))
        engine.laeuftBis(100)
        steuerung.pausieren()

        steuerung.setzeStatus(Buchstatus.NEU, buch("Effi Briest"))

        gleich(daten.weiterhoeren(listOf(buch("Effi Briest"))), null)
    }
}
