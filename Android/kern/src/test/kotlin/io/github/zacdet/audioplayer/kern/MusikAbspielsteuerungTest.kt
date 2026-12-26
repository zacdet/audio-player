package io.github.zacdet.audioplayer.kern

import java.io.File
import kotlin.random.Random
import kotlin.test.Test
import org.junit.jupiter.api.DisplayName

// Testpunkt 2: Befehle rein, Zustand raus; die Audio-Engine ist ein Fake.

@DisplayName("Abspielsteuerung: Musik")
class MusikAbspielsteuerungTest {
    val engine = FakeEngine()
    val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())

    private fun titel(name: String, nummer: Int, dauer: Double = 200.0, abspielbar: Boolean = true): Titel {
        return Titel(
            url = "/tmp/Album/${name}.mp3", pfad = "Album/${name}.mp3", name = name,
            kuenstler = "Band", album = "Album", titelnummer = nummer, dauer = if (abspielbar) dauer else 0.0,
            abspielbar = abspielbar)
    }

    private val album: List<Titel> get() = listOf(titel("Eins", nummer = 1), titel("Zwei", nummer = 2), titel("Drei", nummer = 3))

    private fun url(name: String): String { return "/tmp/Album/${name}.mp3" }

    @Test
    @DisplayName("Album abspielen: der erste Titel läuft, der zweite ist für lückenloses Weiterspielen vorgemerkt")
    fun albumAbspielen() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)

        steuerung.abspielen(album)

        gleich(steuerung.titel?.name, "Eins")
        wahr(steuerung.spielt)
        gleich(steuerung.position, 0)
        gleich(engine.geladen, url("Eins"))
        gleich(engine.vorgemerkt, url("Zwei"))
        wahr(engine.spielt)
    }

    @Test
    @DisplayName("Ab einem gewählten Titel")
    fun abTitel() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)

        steuerung.abspielen(album, 1)

        gleich(steuerung.titel?.name, "Zwei")
        gleich(engine.geladen, url("Zwei"))
        gleich(engine.vorgemerkt, url("Drei"))
    }

    @Test
    @DisplayName("Ein Titel lädt die Engine als Musik")
    fun titelAlsMusik() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)

        steuerung.abspielen(album)

        gleich(engine.geladenerModus, Modus.MUSIK)
    }

    @Test
    @DisplayName("Weiter springt zum nächsten Titel und spielt weiter")
    fun weiter() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(album)
        engine.laeuftBis(50)

        steuerung.naechsterTitel()

        gleich(steuerung.titel?.name, "Zwei")
        gleich(steuerung.position, 0)
        wahr(steuerung.spielt)
        gleich(engine.geladen, url("Zwei"))
        wahr(engine.spielt)
        gleich(engine.vorgemerkt, url("Drei"))
    }

    @Test
    @DisplayName("Zurück: kurz nach dem Anfang zum vorigen Titel, sonst an den Anfang des Titels")
    fun zurueck() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(album, 1)
        engine.laeuftBis(40)

        steuerung.vorigerTitel()
        gleich(steuerung.titel?.name, "Zwei")
        gleich(steuerung.position, 0)
        gleich(engine.position, 0)

        engine.laeuftBis(2)
        steuerung.vorigerTitel()
        gleich(steuerung.titel?.name, "Eins")
        gleich(engine.geladen, url("Eins"))
        wahr(steuerung.spielt)

        steuerung.vorigerTitel()
        gleich(steuerung.titel?.name, "Eins")
        gleich(steuerung.position, 0)
    }

    @Test
    @DisplayName("Endet ein Titel, läuft der vorgemerkte ohne neues Laden weiter")
    fun lueckenlos() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(album)
        val geladenVorher = engine.ladevorgaenge

        engine.wechselt()

        gleich(steuerung.titel?.name, "Zwei")
        gleich(steuerung.position, 0)
        wahr(steuerung.spielt)
        gleich(engine.ladevorgaenge, geladenVorher)
        gleich(engine.vorgemerkt, url("Drei"))
    }

    @Test
    @DisplayName("Ende des Albums: die Wiedergabe hält an und steht wieder beim ersten Titel")
    fun endeDesAlbums() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(album, 2)
        gleich(engine.vorgemerkt, null)

        engine.endet()

        gleich(steuerung.spielt, false)
        gleich(steuerung.titel?.name, "Eins")
        gleich(steuerung.position, 0)
        gleich(engine.geladen, url("Eins"))
        gleich(engine.spielt, false)

        steuerung.abspielenOderPausieren()
        wahr(steuerung.spielt)
        gleich(steuerung.titel?.name, "Eins")
    }

    @Test
    @DisplayName("Weiter beim letzten Titel wirkt wie das Ende des Albums")
    fun weiterAmEnde() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(album, 2)

        steuerung.naechsterTitel()

        gleich(steuerung.spielt, false)
        gleich(steuerung.titel?.name, "Eins")
    }

    @Test
    @DisplayName("Nicht abspielbare Titel werden übersprungen")
    fun nichtAbspielbar() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        val mitLuecke = listOf(titel("Eins", nummer = 1), titel("Kaputt", nummer = 2, abspielbar = false), titel("Drei", nummer = 3))

        steuerung.abspielen(mitLuecke)

        gleich(engine.vorgemerkt, url("Drei"))
        steuerung.naechsterTitel()
        gleich(steuerung.titel?.name, "Drei")
    }

    @Test
    @DisplayName("Ein gewählter nicht abspielbarer Titel startet beim nächsten abspielbaren")
    fun gewaehltNichtAbspielbar() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        val mitLuecke = listOf(titel("Eins", nummer = 1), titel("Kaputt", nummer = 2, abspielbar = false), titel("Drei", nummer = 3))

        steuerung.abspielen(mitLuecke, 1)

        gleich(steuerung.titel?.name, "Drei")
    }

    @Test
    @DisplayName("Steht ein Titel zweimal in der Liste, beginnt die Wiedergabe an der gewählten Stelle")
    fun doppelterTitel() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        val liste = listOf(titel("Eins", nummer = 1), titel("Zwei", nummer = 2), titel("Eins", nummer = 1))

        steuerung.abspielen(liste, 2)

        gleich(steuerung.titel?.name, "Eins")
        gleich(engine.vorgemerkt, null, "die zweite „Eins“ ist die letzte der Liste")
    }

    @Test
    @DisplayName("Spulen bleibt im Titel")
    fun spulen() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(album)

        steuerung.spulen(120.0)
        gleich(steuerung.position, 120)
        gleich(engine.position, 120)

        steuerung.spulen(500.0)
        gleich(steuerung.position, 200)
    }

    @Test
    @DisplayName("Zufällig spielt jeden Titel des Albums genau einmal")
    fun zufaellig() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten, zufall = Random(7))

        steuerung.zufaelligAbspielen(album)

        wahr(steuerung.spielt)
        wahr(steuerung.shuffle, "der Shuffle-Knopf im Player zeigt es an")
        gleich(steuerung.folge.size, 3)
        gleich((steuerung.folge.map { it.name }).toSet(), listOf("Eins", "Zwei", "Drei"))
        gleich(steuerung.titel, steuerung.folge.firstOrNull())
        ungleich(steuerung.folge.map { it.name }, listOf("Eins", "Zwei", "Drei"), "dieser Zufall mischt die Folge")
    }

    @Test
    @DisplayName("Musik nach einem Hörbuch: Position des Buchs bleibt, Musik spielt mit 1,0×")
    fun musikNachBuch() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        val buch = Buch(url = "/tmp/Effi.m4b", pfad = "Effi.m4b", originalname = "Effi", dauer = 600.0)
        steuerung.abspielen(buch)
        steuerung.setzeTempo(2.0)
        engine.laeuftBis(100)

        steuerung.abspielen(album)
        engine.laeuftBis(30)
        engine.wechselt()
        engine.laeuftBis(10)

        gleich(steuerung.buch, null)
        gleich(engine.tempo, 1)
        gleich(daten.position(buch), 100)
        gleich(daten.tempo(buch), 2)
    }

    @Test
    @DisplayName("Ein Hörbuch nach Musik: kein Titel mehr geladen, nichts vorgemerkt")
    fun buchNachMusik() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(album)
        val buch = Buch(url = "/tmp/Effi.m4b", pfad = "Effi.m4b", originalname = "Effi", dauer = 600.0)

        steuerung.abspielen(buch)

        gleich(steuerung.titel, null)
        wahr(steuerung.folge.isEmpty())
        gleich(engine.vorgemerkt, null)
        gleich(steuerung.buch?.name, "Effi")
    }
}
