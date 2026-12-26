package io.github.zacdet.audioplayer.kern

import kotlin.test.Test
import org.junit.jupiter.api.DisplayName

// Testpunkt 2: Moduswechsel und Mini-Player; die Audio-Engine ist ein Fake.

@DisplayName("Abspielsteuerung: Modus und Mini-Player")
class MiniPlayerTest {
    val engine = FakeEngine()
    val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())

    private val effi = Buch(url = "/tmp/Effi.m4b", pfad = "Effi.m4b", originalname = "Effi", dauer = 600.0)

    private fun titel(name: String, nummer: Int): Titel {
        return Titel(
            url = "/tmp/Album/${name}.mp3", pfad = "Album/${name}.mp3", name = name,
            kuenstler = "Band", album = "Album", titelnummer = nummer, dauer = 200.0)
    }

    private val album: List<Titel> get() = listOf(titel("Eins", nummer = 1), titel("Zwei", nummer = 2), titel("Drei", nummer = 3))

    @Test
    @DisplayName("Läuft etwas im aktiven Modus, zeigt der Mini-Player genau das")
    fun laeuftGleicherModus() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.wechsleModus(Modus.MUSIK)

        steuerung.abspielen(album, 1)
        engine.laeuftBis(40)

        gleich(steuerung.miniPlayer?.inhalt, Abspielinhalt.EinTitel(album[1]))
        gleich(steuerung.miniPlayer?.spielt, true)
        gleich(steuerung.miniPlayer?.position, 40)
    }

    @Test
    @DisplayName("Läuft etwas im anderen Modus, zeigt der Mini-Player trotzdem das Laufende")
    fun laeuftAndererModus() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.wechsleModus(Modus.HOERBUECHER)
        steuerung.abspielen(effi)
        engine.laeuftBis(100)
        steuerung.pausieren()
        steuerung.wechsleModus(Modus.MUSIK)
        steuerung.abspielen(album)
        engine.laeuftBis(30)

        steuerung.wechsleModus(Modus.HOERBUECHER)

        gleich(steuerung.miniPlayer?.inhalt, Abspielinhalt.EinTitel(album[0]))
        gleich(steuerung.miniPlayer?.spielt, true)
        gleich(steuerung.miniPlayer?.position, 30)
    }

    @Test
    @DisplayName("Läuft nichts, zeigt der Mini-Player das zuletzt Gespielte des aktiven Modus, auch pausiert")
    fun laeuftNichtGleicherModus() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.wechsleModus(Modus.HOERBUECHER)
        steuerung.abspielen(effi)
        engine.laeuftBis(100)

        steuerung.pausieren()

        gleich(steuerung.miniPlayer?.inhalt, Abspielinhalt.EinBuch(effi))
        gleich(steuerung.miniPlayer?.spielt, false)
        gleich(steuerung.miniPlayer?.position, 100)
    }

    @Test
    @DisplayName("Läuft nichts, und das Pausierte ist aus dem anderen Modus: das zuletzt Gespielte des aktiven Modus")
    fun laeuftNichtAndererModus() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.wechsleModus(Modus.HOERBUECHER)
        steuerung.abspielen(effi)
        engine.laeuftBis(100)
        steuerung.wechsleModus(Modus.MUSIK)
        steuerung.abspielen(album, 1)
        engine.laeuftBis(30)
        steuerung.pausieren()

        steuerung.wechsleModus(Modus.HOERBUECHER)

        gleich(steuerung.miniPlayer?.inhalt, Abspielinhalt.EinBuch(effi))
        gleich(steuerung.miniPlayer?.spielt, false)
        gleich(steuerung.miniPlayer?.position, 100)
        gleich(steuerung.titel, album[1], "der Moduswechsel lädt nichts um")
    }

    @Test
    @DisplayName("Hat der aktive Modus noch nichts gespielt, bleibt das Pausierte aus dem anderen Modus stehen")
    fun nichtsImAktivenModus() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.wechsleModus(Modus.MUSIK)
        steuerung.abspielen(album)
        engine.laeuftBis(30)
        steuerung.pausieren()

        steuerung.wechsleModus(Modus.HOERBUECHER)

        gleich(steuerung.miniPlayer?.inhalt, Abspielinhalt.EinTitel(album[0]))
        gleich(steuerung.miniPlayer?.spielt, false)
    }

    @Test
    @DisplayName("Play im anderen Modus pausiert das laufende Buch; seine Position bleibt, und es setzt dort fort")
    fun playAnderesModusBuch() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.wechsleModus(Modus.HOERBUECHER)
        steuerung.abspielen(effi)
        engine.laeuftBis(100)
        steuerung.wechsleModus(Modus.MUSIK)
        wahr(steuerung.spielt, "der Moduswechsel pausiert nichts")
        wahr(engine.spielt)

        steuerung.abspielen(album)

        gleich(engine.geladen, album[0].url, "es läuft nie beides")
        gleich(steuerung.buch, null)
        gleich(daten.position(effi), 100)

        steuerung.pausieren()
        steuerung.wechsleModus(Modus.HOERBUECHER)
        gleich(steuerung.miniPlayer?.inhalt, Abspielinhalt.EinBuch(effi))
        steuerung.laden(Abspielinhalt.EinBuch(effi))
        steuerung.abspielenOderPausieren()

        gleich(steuerung.buch, effi)
        gleich(steuerung.position, 100)
        gleich(engine.geladen, effi.url)
        gleich(engine.position, 100)
        wahr(engine.spielt)
    }

    @Test
    @DisplayName("Play im anderen Modus pausiert die laufende Musik; sie setzt beim selben Titel und derselben Stelle fort")
    fun playAnderesModusMusik() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.wechsleModus(Modus.MUSIK)
        steuerung.abspielen(album, 1)
        engine.laeuftBis(30)
        steuerung.wechsleModus(Modus.HOERBUECHER)

        steuerung.abspielen(effi)

        gleich(engine.geladen, effi.url, "es läuft nie beides")
        gleich(steuerung.titel, null)

        steuerung.pausieren()
        steuerung.wechsleModus(Modus.MUSIK)
        gleich(steuerung.miniPlayer?.inhalt, Abspielinhalt.EinTitel(album[1]))
        gleich(steuerung.miniPlayer?.position, 30)
        steuerung.laden(Abspielinhalt.EinTitel(album[1]))
        steuerung.abspielenOderPausieren()

        gleich(steuerung.titel, album[1])
        gleich(steuerung.folge, album)
        gleich(steuerung.position, 30)
        wahr(steuerung.spielt)
        gleich(engine.geladen, album[1].url)
        gleich(engine.position, 30)
        gleich(engine.vorgemerkt, album[2].url, "die Folge geht danach weiter")
    }

    @Test
    @DisplayName("Laden aus dem Mini-Player startet nichts; das Geladene wird zum Gezeigten")
    fun ladenOhneAbspielen() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.wechsleModus(Modus.HOERBUECHER)
        steuerung.abspielen(effi)
        engine.laeuftBis(100)
        steuerung.abspielen(album)
        steuerung.pausieren()
        steuerung.wechsleModus(Modus.HOERBUECHER)

        steuerung.laden(Abspielinhalt.EinBuch(effi))

        gleich(steuerung.buch, effi)
        gleich(steuerung.spielt, false)
        gleich(engine.spielt, false)
        gleich(engine.position, 100)
        gleich(steuerung.miniPlayer?.inhalt, Abspielinhalt.EinBuch(effi))
    }

    @Test
    @DisplayName("Laden des schon Geladenen ändert nichts")
    fun ladenGeladenes() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(album, 1)
        engine.laeuftBis(30)
        val vorher = engine.ladevorgaenge

        steuerung.laden(Abspielinhalt.EinTitel(album[1]))

        gleich(engine.ladevorgaenge, vorher)
        wahr(steuerung.spielt)
        gleich(steuerung.position, 30)
    }

    @Test
    @DisplayName("Nach dem Neueinlesen findet der Mini-Player die gemerkte Musik über den Pfad wieder")
    fun musikNachNeueinlesen() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(album, 1)
        engine.laeuftBis(30)
        steuerung.abspielen(effi)
        steuerung.pausieren()
        val neuEingelesen = Titel(
            url = album[1].url, pfad = album[1].pfad, name = "Zwei", kuenstler = "Band", album = "Album",
            titelnummer = 2, dauer = 200.0, hatEingebettetesCover = true)

        steuerung.laden(Abspielinhalt.EinTitel(neuEingelesen))

        gleich(steuerung.position, 30)
        gleich(steuerung.folge, album)
    }

    @Test
    @DisplayName("Ein Titel mit demselben Pfad wie der geladene lädt nicht neu")
    fun ladenGeladenerTitelNeuEingelesen() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(album, 1)
        engine.laeuftBis(30)
        val vorher = engine.ladevorgaenge
        val neuEingelesen = Titel(
            url = album[1].url, pfad = album[1].pfad, name = "Zwei", kuenstler = "Band", album = "Album",
            titelnummer = 2, dauer = 200.0, hatEingebettetesCover = true)

        steuerung.laden(Abspielinhalt.EinTitel(neuEingelesen))

        gleich(engine.ladevorgaenge, vorher)
        gleich(steuerung.position, 30)
    }

    @Test
    @DisplayName("Nach einem Neustart zeigt der Mini-Player im Modus Hörbücher das zuletzt gehörte Buch")
    fun buchNachNeustart() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.wechsleModus(Modus.HOERBUECHER)

        steuerung.zuletztGespielt(effi)

        gleich(steuerung.miniPlayer?.inhalt, Abspielinhalt.EinBuch(effi))
        gleich(steuerung.buch, null, "gezeigt, nicht geladen")
        gleich(engine.geladen, null)
    }

    @Test
    @DisplayName("Das zuletzt gehörte Buch nach dem Neustart verdrängt nichts, was in dieser Sitzung lief")
    fun buchNachNeustartVerdraengtNichts() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        val anderes = Buch(url = "/tmp/Anderes.m4b", pfad = "Anderes.m4b", originalname = "Anderes", dauer = 300.0)
        steuerung.wechsleModus(Modus.HOERBUECHER)
        steuerung.abspielen(anderes)
        steuerung.pausieren()

        steuerung.zuletztGespielt(effi)

        gleich(steuerung.miniPlayer?.inhalt, Abspielinhalt.EinBuch(anderes))
    }

    @Test
    @DisplayName("Ohne je etwas gespielt zu haben, zeigt der Mini-Player nichts")
    fun nochNichtsGespielt() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)

        gleich(steuerung.miniPlayer, null)
    }
}

// Testpunkt 3: Der zuletzt benutzte Modus steht in den Bibliotheksdaten.

@DisplayName("Bibliotheksdaten: letzter Modus")
class LetzterModusTest {
    @Test
    @DisplayName("Ohne gemerkten Modus öffnet die App in Musik")
    fun ohneGemerktenModus() {
        val steuerung = Abspielsteuerung(engine = FakeEngine(), daten = Bibliotheksdaten(SpeicherImArbeitsspeicher()))

        gleich(steuerung.aktiverModus, Modus.MUSIK)
    }

    @Test
    @DisplayName("Der zuletzt benutzte Modus übersteht einen Neustart")
    fun nachNeustart() {
        val ablage = temporaereAblage()
        val vorher = Abspielsteuerung(engine = FakeEngine(), daten = Bibliotheksdaten(testspeicher(ablage)))

        vorher.wechsleModus(Modus.HOERBUECHER)

        val nachher = Abspielsteuerung(engine = FakeEngine(), daten = Bibliotheksdaten(testspeicher(ablage)))
        gleich(nachher.aktiverModus, Modus.HOERBUECHER)

        nachher.wechsleModus(Modus.MUSIK)
        val danach = Abspielsteuerung(engine = FakeEngine(), daten = Bibliotheksdaten(testspeicher(ablage)))
        gleich(danach.aktiverModus, Modus.MUSIK)
    }
}
