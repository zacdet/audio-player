package io.github.zacdet.audioplayer.kern

import kotlin.test.Test
import org.junit.jupiter.api.DisplayName

// Testpunkte 2 und 3: Status neu / angefangen / gehört, automatisch über die Abspielsteuerung und
// von Hand gesetzt.

@DisplayName("Status je Buch")
class StatusTest {
    val engine = FakeEngine()
    val uhr = FakeUhr()
    val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())
    val effi = Buch(url = "/tmp/e.m4b", pfad = "e.m4b", originalname = "Effi Briest", dauer = 600.0)
    val process = Buch(url = "/tmp/p.m4b", pfad = "p.m4b", originalname = "Der Process", dauer = 600.0)

    private fun steuerung(): Abspielsteuerung {
        return Abspielsteuerung(engine = engine, daten = daten, uhr = uhr)
    }

    @Test
    @DisplayName("Automatisch: neu, beim Abspielen angefangen, am Ende gehört")
    fun automatisch() {
        val steuerung = steuerung()
        gleich(daten.status(effi), Buchstatus.NEU)

        steuerung.abspielen(effi)
        gleich(daten.status(effi), Buchstatus.ANGEFANGEN)

        engine.laeuftBis(599)
        engine.endet()
        gleich(daten.status(effi), Buchstatus.GEHOERT)
    }

    @Test
    @DisplayName("Ein gehörtes Buch, erneut abgespielt, beginnt vorn und ist wieder angefangen")
    fun nochmal() {
        val steuerung = steuerung()
        steuerung.abspielen(effi)
        engine.endet()

        steuerung.abspielenOderPausieren()

        gleich(steuerung.position, 0)
        gleich(daten.status(effi), Buchstatus.ANGEFANGEN)
    }

    @Test
    @DisplayName("Von Hand gehört: ein Buch, das nicht geladen ist")
    fun gehoertVonHand() {
        val steuerung = steuerung()
        steuerung.abspielen(effi)
        engine.laeuftBis(200)

        steuerung.setzeStatus(Buchstatus.GEHOERT, process)

        gleich(daten.status(process), Buchstatus.GEHOERT)
        gleich(daten.status(effi), Buchstatus.ANGEFANGEN)
        wahr(steuerung.spielt)
    }

    @Test
    @DisplayName("Von Hand gehört beim laufenden Buch: hält an, und weiteres Speichern ändert es nicht")
    fun gehoertBeimLaufendenBuch() {
        val steuerung = steuerung()
        steuerung.abspielen(effi)
        engine.laeuftBis(200)

        steuerung.setzeStatus(Buchstatus.GEHOERT, effi)
        engine.wirdAngehalten()

        gleich(steuerung.spielt, false)
        gleich(daten.status(effi), Buchstatus.GEHOERT)
    }

    @Test
    @DisplayName("Von Hand neu: das Buch beginnt wieder vorn")
    fun neuVonHand() {
        val steuerung = steuerung()
        steuerung.abspielen(effi)
        engine.laeuftBis(200)
        steuerung.pausieren()

        steuerung.setzeStatus(Buchstatus.NEU, effi)

        gleich(daten.status(effi), Buchstatus.NEU)
        gleich(daten.position(effi), 0)
        gleich(steuerung.position, 0)
        gleich(engine.position, 0)

        // Auch nach über einer Stunde kein Rücksprung vor den Anfang, und beim Abspielen angefangen.
        uhr.vergeht(2 * 60 * 60)
        steuerung.abspielenOderPausieren()
        gleich(steuerung.position, 0)
        gleich(daten.status(effi), Buchstatus.ANGEFANGEN)
    }

    @Test
    @DisplayName("Von Hand angefangen: ein gehörtes Buch beginnt vorn, ein neues bleibt vorn")
    fun angefangenVonHand() {
        val steuerung = steuerung()
        steuerung.abspielen(effi)
        engine.endet()

        steuerung.setzeStatus(Buchstatus.ANGEFANGEN, effi)
        steuerung.setzeStatus(Buchstatus.ANGEFANGEN, process)

        gleich(daten.status(effi), Buchstatus.ANGEFANGEN)
        gleich(daten.position(effi), 0)
        gleich(daten.status(process), Buchstatus.ANGEFANGEN)
    }

    @Test
    @DisplayName("Status übersteht einen Neustart")
    fun neustart() {
        val ablage = temporaereAblage()
        val vorher = Abspielsteuerung(
            engine = engine, daten = Bibliotheksdaten(testspeicher(ablage)), uhr = uhr)
        vorher.abspielen(effi)
        vorher.setzeStatus(Buchstatus.GEHOERT, process)

        val nachher = Bibliotheksdaten(testspeicher(ablage))
        gleich(nachher.status(effi), Buchstatus.ANGEFANGEN)
        gleich(nachher.status(process), Buchstatus.GEHOERT)
    }
}
