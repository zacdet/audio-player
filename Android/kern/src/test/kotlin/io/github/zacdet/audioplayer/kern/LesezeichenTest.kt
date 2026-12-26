package io.github.zacdet.audioplayer.kern

import kotlin.test.Test
import org.junit.jupiter.api.DisplayName

// Testpunkte 2 und 3: Lesezeichen über die Abspielsteuerung setzen, in den Bibliotheksdaten
// wiederfinden; sie hängen am Buch, nicht am Pfad.

@DisplayName("Lesezeichen")
class LesezeichenTest {
    val engine = FakeEngine()
    val uhr = FakeUhr()
    val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())
    val effi = Buch(url = "/tmp/e.m4b", pfad = "e.m4b", originalname = "Effi Briest", dauer = 600.0)

    @Test
    @DisplayName("Lesezeichen an der aktuellen Stelle, mit und ohne Notiz, nach Position sortiert")
    fun anlegen() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten, uhr = uhr)
        steuerung.abspielen(effi)
        engine.laeuftBis(300)
        steuerung.lesezeichenSetzen(notiz = "Hier fängt das Turnier an")
        engine.laeuftBis(120)
        steuerung.lesezeichenSetzen()

        val lesezeichen = daten.lesezeichen(effi)
        gleich(lesezeichen.map { it.position }, listOf(120, 300))
        gleich(lesezeichen.map { it.notiz }, listOf(null, "Hier fängt das Turnier an"))
        wahr(lesezeichen.all { it.erstellt == uhr.jetzt })
    }

    @Test
    @DisplayName("Eine leere Notiz zählt als keine Notiz")
    fun leereNotiz() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten, uhr = uhr)
        steuerung.abspielen(effi)
        steuerung.lesezeichenSetzen(notiz = "   ")

        gleich(daten.lesezeichen(effi).map { it.notiz }, listOf(null))
    }

    @Test
    @DisplayName("Löschen entfernt nur dieses Lesezeichen")
    fun loeschen() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten, uhr = uhr)
        steuerung.abspielen(effi)
        engine.laeuftBis(100)
        steuerung.lesezeichenSetzen(notiz = "eins")
        engine.laeuftBis(200)
        steuerung.lesezeichenSetzen(notiz = "zwei")

        daten.loesche(daten.lesezeichen(effi)[0], effi)

        gleich(daten.lesezeichen(effi).map { it.notiz }, listOf("zwei"))
    }

    @Test
    @DisplayName("Ein Tipp auf ein Lesezeichen springt dorthin")
    fun anspringen() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten, uhr = uhr)
        steuerung.abspielen(effi)
        engine.laeuftBis(250)
        steuerung.lesezeichenSetzen()
        engine.laeuftBis(400)

        steuerung.spulen(daten.lesezeichen(effi)[0].position)

        gleich(steuerung.position, 250)
        gleich(engine.position, 250)
    }

    @Test
    @DisplayName("Lesezeichen gehören zu ihrem Buch")
    fun jeBuch() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten, uhr = uhr)
        steuerung.abspielen(effi)
        steuerung.lesezeichenSetzen()

        val anderes = Buch(url = "/tmp/p.m4b", pfad = "p.m4b", originalname = "Der Process", dauer = 600.0)
        wahr(daten.lesezeichen(anderes).isEmpty())
    }
}

// Testpunkt 3: Lesezeichen überstehen Umbenennen der Datei und einen Neustart.

@DisplayName("Lesezeichen: Erkennung und Neustart")
class LesezeichenErkennungTest {
    @Test
    @DisplayName("Lesezeichen bleiben nach Umbenennen der Datei erhalten")
    fun umbenennen() {
        val quelle = hoerbuchfixtures
        val ordner = neuerOrdner()
        kopiere(quelle, ordner)
        val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())
        val engine = FakeEngine()
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen((buecher(ordner).firstOrNull { it.name == "Der zweite Band" })!!)
        engine.laeuftBis(1.5)
        steuerung.lesezeichenSetzen(notiz = "Hier")

        verschiebe(ordner.resolve("Die Testreihe/Band 2 [dQw4w9WgXcQ].m4b"),
            ordner.resolve("Die Testreihe/Zweiter Band.m4b"))

        val nachher = (buecher(ordner).firstOrNull { it.name == "Der zweite Band" })!!
        gleich(nachher.pfad, "Die Testreihe/Zweiter Band.m4b")
        gleich(daten.lesezeichen(nachher).map { it.position }, listOf(1.5))
        gleich(daten.lesezeichen(nachher).map { it.notiz }, listOf("Hier"))
    }

    @Test
    @DisplayName("Lesezeichen überstehen einen Neustart, auch nach Löschen")
    fun neustart() {
        val ablage = temporaereAblage()
        val effi = Buch(url = "/tmp/e.m4b", pfad = "e.m4b", originalname = "Effi Briest", dauer = 36_000.0)
        val am = JETZT

        val vorher = Bibliotheksdaten(testspeicher(ablage))
        vorher.merkePosition(900.0, effi)
        vorher.setzeLesezeichen(700.0, effi, am, "Strand")
        val weg = vorher.setzeLesezeichen(100.0, effi, am)
        vorher.setzeLesezeichen(300.0, effi, am)
        vorher.loesche(weg, effi)

        val nachher = Bibliotheksdaten(testspeicher(ablage))
        val lesezeichen = nachher.lesezeichen(effi)
        gleich(lesezeichen.map { it.position }, listOf(300, 700))
        gleich(lesezeichen.map { it.notiz }, listOf(null, "Strand"))
        gleich(lesezeichen.map { it.erstellt }, listOf(am, am))
        gleich(nachher.position(effi), 900)
    }
}

// Testpunkt 2: Die Stelle zählt, an der man das Lesezeichen angefangen hat zu setzen.

@DisplayName("Lesezeichen: Stelle beim Öffnen")
class LesezeichenStelleTest {
    @Test
    @DisplayName("Läuft die Wiedergabe beim Notiz-Tippen weiter, gilt die Stelle vom Öffnen")
    fun stelleVomOeffnen() {
        val engine = FakeEngine()
        val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        val effi = Buch(url = "/tmp/e.m4b", pfad = "e.m4b", originalname = "Effi Briest", dauer = 600.0)
        steuerung.abspielen(effi)
        engine.laeuftBis(120)
        val stelle = steuerung.position
        engine.laeuftBis(140)

        steuerung.lesezeichenSetzen(stelle, notiz = "Crampas")

        gleich(daten.lesezeichen(effi).map { it.position }, listOf(120))
    }
}
