package io.github.zacdet.audioplayer.kern

import kotlin.test.Test
import org.junit.jupiter.api.DisplayName

// Testpunkt 2: Befehle rein, Zustand raus; die Audio-Engine ist ein Fake.

@DisplayName("Abspielsteuerung: Hörbücher")
class AbspielsteuerungTest {
    val engine = FakeEngine()
    val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())

    private fun buch(name: String, dauer: Double = 600.0): Buch {
        return Buch(url = "/tmp/${name}.m4b", pfad = "${name}.m4b", originalname = name, dauer = dauer)
    }

    @Test
    @DisplayName("Ein neues Buch beginnt am Anfang und spielt")
    fun neuesBuch() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)

        steuerung.abspielen(buch("Effi Briest"))

        gleich(steuerung.buch?.name, "Effi Briest")
        wahr(steuerung.spielt)
        gleich(steuerung.position, 0)
        gleich(engine.geladen, "/tmp/Effi Briest.m4b")
        wahr(engine.spielt)
    }

    @Test
    @DisplayName("Ein Buch lädt die Engine als Hörbuch, damit Sprache bei hohem Tempo klar bleibt")
    fun buchAlsHoerbuch() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)

        steuerung.abspielen(buch("Effi Briest"))

        gleich(engine.geladenerModus, Modus.HOERBUECHER)
    }

    @Test
    @DisplayName("30 s vor und 15 s zurück")
    fun springen() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(buch("Effi Briest"))
        engine.laeuftBis(100)

        steuerung.vorspringen()
        gleich(steuerung.position, 130)
        gleich(engine.position, 130)

        steuerung.zurueckspringen()
        gleich(steuerung.position, 115)
        gleich(engine.position, 115)
    }

    @Test
    @DisplayName("Springen bleibt im Buch")
    fun springenAmRand() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(buch("Effi Briest", dauer = 600.0))
        engine.laeuftBis(10)

        steuerung.zurueckspringen()
        gleich(steuerung.position, 0)

        engine.laeuftBis(590)
        steuerung.vorspringen()
        gleich(steuerung.position, 600)
    }

    @Test
    @DisplayName("Pause und weiter")
    fun pauseUndWeiter() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(buch("Effi Briest"))

        steuerung.abspielenOderPausieren()
        gleich(steuerung.spielt, false)
        gleich(engine.spielt, false)

        steuerung.abspielenOderPausieren()
        wahr(steuerung.spielt)
        wahr(engine.spielt)
    }

    @Test
    @DisplayName("Spulen auf eine Stelle")
    fun spulen() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(buch("Effi Briest"))

        steuerung.spulen(321.0)

        gleich(steuerung.position, 321)
        gleich(engine.position, 321)
    }

    @Test
    @DisplayName("Die Position wird je Buch gespeichert und wiederhergestellt")
    fun positionJeBuch() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        val effi = buch("Effi Briest")
        val process = buch("Der Process")

        steuerung.abspielen(effi)
        engine.laeuftBis(200)
        steuerung.abspielen(process)
        engine.laeuftBis(50)
        steuerung.abspielen(effi)

        gleich(steuerung.position, 200)
        gleich(engine.position, 200)

        steuerung.abspielen(process)
        gleich(steuerung.position, 50)
    }

    @Test
    @DisplayName("Die Position übersteht einen Neustart der Steuerung")
    fun positionNachNeustart() {
        val effi = buch("Effi Briest")
        val vorher = Abspielsteuerung(engine = engine, daten = daten)
        vorher.abspielen(effi)
        engine.laeuftBis(200)
        vorher.abspielenOderPausieren()

        val nachher = Abspielsteuerung(engine = FakeEngine(), daten = daten)
        nachher.abspielen(effi)

        gleich(nachher.position, 200)
    }

    @Test
    @DisplayName("Am Ende steht die Wiedergabe; ein erneuter Start beginnt von vorn")
    fun ende() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        val effi = buch("Effi Briest", dauer = 600.0)
        steuerung.abspielen(effi)

        engine.endet()
        gleich(steuerung.spielt, false)
        gleich(steuerung.position, 600)

        steuerung.abspielenOderPausieren()
        gleich(steuerung.position, 0)
        wahr(steuerung.spielt)
    }

    @Test
    @DisplayName("Hält das System die Wiedergabe an (Anruf, Kopfhörer ab), zeigt die Steuerung Pause")
    fun systemHaeltAn() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        val effi = buch("Effi Briest")
        steuerung.abspielen(effi)
        engine.laeuftBis(42)

        engine.wirdAngehalten()

        gleich(steuerung.spielt, false)
        gleich(daten.position(effi), 42)
    }

    @Test
    @DisplayName("Das aktuelle Kapitel folgt der Position")
    fun aktuellesKapitel() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        val mitKapiteln = Buch(
            url = "/tmp/k.m4b", pfad = "k.m4b", originalname = "K", dauer = 300.0,
            kapitel = listOf(
                Kapitel(name = "Eins", beginn = 0.0, ende = 100.0),
                Kapitel(name = "Zwei", beginn = 100.0, ende = 300.0),
            ))
        steuerung.abspielen(mitKapiteln)

        engine.laeuftBis(150)

        gleich(steuerung.kapitel?.name, "Zwei")
        gleich(steuerung.kapitelnummer, 2)
    }

    // Drei Kapitel: 0–100, 100–300, 300–400.
    private val dreiKapitel: Buch get() = Buch(
            url = "/tmp/drei.m4b", pfad = "drei.m4b", originalname = "Drei", dauer = 400.0,
            kapitel = listOf(
                Kapitel(name = "Eins", beginn = 0.0, ende = 100.0),
                Kapitel(name = "Zwei", beginn = 100.0, ende = 300.0),
                Kapitel(name = "Drei", beginn = 300.0, ende = 400.0),
            ))

    @Test
    @DisplayName("Kapitel vor springt an den Anfang des nächsten Kapitels")
    fun kapitelVor() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        val buch = dreiKapitel
        steuerung.abspielen(buch)
        engine.laeuftBis(40)

        steuerung.kapitelVor()

        gleich(steuerung.position, 100)
        gleich(engine.position, 100)
        gleich(steuerung.kapitelnummer, 2)
        gleich(steuerung.positionImKapitel, 0)
        gleich(steuerung.anteilGehoert, 0.25)
        gleich(daten.position(buch), 100)
    }

    @Test
    @DisplayName("Kapitel zurück: mitten im Kapitel an dessen Anfang, kurz nach dem Anfang ins vorige Kapitel")
    fun kapitelZurueck() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(dreiKapitel)
        engine.laeuftBis(250)

        steuerung.kapitelZurueck()
        gleich(steuerung.position, 100)
        gleich(engine.position, 100)
        gleich(steuerung.kapitelnummer, 2)

        engine.laeuftBis(102)
        steuerung.kapitelZurueck()
        gleich(steuerung.position, 0)
        gleich(steuerung.kapitelnummer, 1)
    }

    @Test
    @DisplayName("Kapitelsprünge bleiben im Buch")
    fun kapitelAmRand() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(dreiKapitel)
        engine.laeuftBis(1)

        steuerung.kapitelZurueck()
        gleich(steuerung.position, 0)

        wahr(steuerung.hatNaechstesKapitel)
        engine.laeuftBis(350)
        gleich(steuerung.hatNaechstesKapitel, false)
        steuerung.kapitelVor()
        gleich(steuerung.position, 350)
        gleich(steuerung.kapitelnummer, 3)
    }

    @Test
    @DisplayName("Position im Kapitel und im Buch")
    fun positionImKapitelUndBuch() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(dreiKapitel)

        engine.laeuftBis(150)
        gleich(steuerung.positionImKapitel, 50)
        gleich(steuerung.anteilGehoert, 0.375)

        engine.laeuftBis(400)
        gleich(steuerung.kapitelnummer, 3)
        gleich(steuerung.positionImKapitel, 100)
        gleich(steuerung.anteilGehoert, 1)
    }

    @Test
    @DisplayName("Ein Kapitel aus der Kapitelliste wählen")
    fun kapitelWaehlen() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        val buch = dreiKapitel
        steuerung.abspielen(buch)
        engine.laeuftBis(40)

        steuerung.spulen(buch.kapitel[2].beginn)

        gleich(steuerung.position, 300)
        gleich(engine.position, 300)
        gleich(steuerung.kapitelnummer, 3)
    }

    @Test
    @DisplayName("Ein Kapitel ohne Länge fängt Kapitel zurück nicht ein")
    fun kapitelOhneLaenge() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        val buch = Buch(
            url = "/tmp/leer.m4b", pfad = "leer.m4b", originalname = "Leer", dauer = 200.0,
            kapitel = listOf(
                Kapitel(name = "A", beginn = 0.0, ende = 100.0),
                Kapitel(name = "Leer", beginn = 100.0, ende = 100.0),
                Kapitel(name = "C", beginn = 100.0, ende = 200.0),
            ))
        steuerung.abspielen(buch)
        engine.laeuftBis(101)

        steuerung.kapitelZurueck()

        gleich(steuerung.position, 0)
        gleich(steuerung.kapitel?.name, "A")
        gleich(steuerung.kapitelnummer, 1)
        gleich(buch.kapitel.map { it.name }, listOf("A", "C"))
    }

    @Test
    @DisplayName("Ohne Kapitelmarken springt Kapitel zurück an den Anfang, Kapitel vor bleibt stehen")
    fun kapitelOhneMarken() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(buch("Effi Briest", dauer = 600.0))
        engine.laeuftBis(200)

        gleich(steuerung.hatNaechstesKapitel, false)
        steuerung.kapitelVor()
        gleich(steuerung.position, 200)

        steuerung.kapitelZurueck()
        gleich(steuerung.position, 0)
    }
}
