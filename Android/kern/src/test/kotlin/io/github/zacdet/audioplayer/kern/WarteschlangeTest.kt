package io.github.zacdet.audioplayer.kern

import kotlin.random.Random
import kotlin.test.Test
import org.junit.jupiter.api.DisplayName

// Testpunkt 2: „Als Nächstes“, Shuffle und Wiederholen; die Audio-Engine ist ein Fake.

@DisplayName("Abspielsteuerung: Warteschlange, Shuffle, Wiederholen")
class WarteschlangeTest {
    val engine = FakeEngine()
    val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())

    private fun titel(name: String, album: String = "Album"): Titel {
        return Titel(
            url = "/tmp/${album}/${name}.mp3", pfad = "${album}/${name}.mp3", name = name,
            kuenstler = "Band", album = album, dauer = 200.0)
    }

    private val album: List<Titel> get() = listOf("Eins", "Zwei", "Drei").map { titel(it) }
    private val x: Titel get() = titel("X", album = "Anderes")
    private val y: Titel get() = titel("Y", album = "Anderes")
    private val w: Titel get() = titel("W", album = "Anderes")

    private fun namen(titel: List<Titel>): List<String> { return titel.map { it.name } }
    private fun wartend(steuerung: Abspielsteuerung): List<String> { return steuerung.warteschlange.map { it.titel.name } }

    // Lässt die Titel bis zum Ende laufen und liefert, was nacheinander lief, ab dem aktuellen.
    private fun spieleBisZumEnde(steuerung: Abspielsteuerung, hoechstens: Int = 20): List<String> {
        val gespielt = mutableListOf(steuerung.titel?.name ?: "-")
        for (i in 0 until hoechstens) {
            engine.wechselt()
            if (!steuerung.spielt) break
            gespielt.add(steuerung.titel?.name ?: "-")
        }
        return gespielt
    }

    // Warteschlange

    @Test
    @DisplayName("Angehängte Titel laufen vor dem Rest des Albums, in der Reihenfolge des Anhängens")
    fun vorDemRestDesAlbums() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(album)

        steuerung.anhaengen(x)
        steuerung.anhaengen(y)

        gleich(wartend(steuerung), listOf("X", "Y"))
        gleich(namen(steuerung.danach), listOf("Zwei", "Drei"))
        gleich(engine.vorgemerkt, x.url, "lückenlos: der erste der Warteschlange ist vorgemerkt")

        gleich(spieleBisZumEnde(steuerung), listOf("Eins", "X", "Y", "Zwei", "Drei"))
        wahr(steuerung.warteschlange.isEmpty())
    }

    @Test
    @DisplayName("Weiter nimmt den ersten der Warteschlange; danach geht das Album weiter")
    fun weiterMitWarteschlange() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(album)
        steuerung.anhaengen(x)

        steuerung.naechsterTitel()

        gleich(steuerung.titel, x)
        wahr(steuerung.spielt)
        gleich(engine.geladen, x.url)
        wahr(steuerung.warteschlange.isEmpty())
        gleich(engine.vorgemerkt, album[1].url)
        steuerung.naechsterTitel()
        gleich(steuerung.titel, album[1])
    }

    @Test
    @DisplayName("Umsortieren ändert, was als Nächstes läuft, ohne den laufenden Titel neu zu laden")
    fun umsortieren() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(album)
        steuerung.anhaengen(x)
        steuerung.anhaengen(y)
        steuerung.anhaengen(w)
        val vorher = engine.ladevorgaenge

        steuerung.verschiebeInWarteschlange(listOf(2), nach = 0)
        gleich(wartend(steuerung), listOf("W", "X", "Y"))
        gleich(engine.vorgemerkt, w.url)

        steuerung.verschiebeInWarteschlange(listOf(0), nach = 2)
        gleich(wartend(steuerung), listOf("X", "W", "Y"))
        gleich(engine.vorgemerkt, x.url)

        steuerung.verschiebeInWarteschlange(listOf(0, 1), nach = 3)
        gleich(wartend(steuerung), listOf("Y", "X", "W"))

        gleich(engine.ladevorgaenge, vorher)
        gleich(steuerung.titel, album[0])
    }

    @Test
    @DisplayName("Leeren: danach ist wieder das Album vorgemerkt")
    fun leeren() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(album)
        steuerung.anhaengen(x)
        steuerung.anhaengen(y)
        gleich(engine.vorgemerkt, x.url)

        steuerung.leereWarteschlange()
        wahr(steuerung.warteschlange.isEmpty())
        gleich(engine.vorgemerkt, album[1].url)
        gleich(namen(steuerung.danach), listOf("Zwei", "Drei"))
    }

    @Test
    @DisplayName("Derselbe Titel kann zweimal anstehen; jeder Eintrag bleibt für sich")
    fun doppeltAngehaengt() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(album)

        steuerung.anhaengen(x)
        steuerung.anhaengen(x)

        gleich(steuerung.warteschlange.size, 2)
        ungleich(steuerung.warteschlange[0].id, steuerung.warteschlange[1].id)
        gleich(spieleBisZumEnde(steuerung), listOf("Eins", "X", "X", "Zwei", "Drei"))
    }

    @Test
    @DisplayName("Zurück auf einem Titel aus der Warteschlange führt zum Albumtitel davor")
    fun zurueckAusWarteschlange() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(album)
        steuerung.anhaengen(x)
        engine.wechselt()
        gleich(steuerung.titel, x)

        steuerung.vorigerTitel()

        gleich(steuerung.titel, album[0])
        gleich(engine.vorgemerkt, album[1].url)
    }

    @Test
    @DisplayName("Ein neues Album lässt die Warteschlange stehen")
    fun neuesAlbumBehaeltWarteschlange() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.anhaengen(x)
        gleich(wartend(steuerung), listOf("X"), "auch ohne geladene Musik wird gesammelt")

        steuerung.abspielen(album)

        gleich(steuerung.titel, album[0])
        gleich(engine.vorgemerkt, x.url)
    }

    @Test
    @DisplayName("Nach einem Hörbuch: die Musik setzt fort, die Warteschlange ist wieder vorgemerkt")
    fun warteschlangeUeberstehtBuch() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        val buch = Buch(url = "/tmp/Effi.m4b", pfad = "Effi.m4b", originalname = "Effi", dauer = 600.0)
        steuerung.abspielen(album)
        steuerung.anhaengen(x)
        engine.wechselt()
        engine.laeuftBis(20)

        steuerung.abspielen(buch)
        gleich(engine.vorgemerkt, null)
        steuerung.anhaengen(y)
        steuerung.laden(Abspielinhalt.EinTitel(x))

        gleich(steuerung.titel, x)
        gleich(steuerung.position, 20)
        gleich(engine.vorgemerkt, y.url)
        gleich(namen(steuerung.danach), listOf("Zwei", "Drei"))
    }

    @Test
    @DisplayName("Nicht abspielbare Titel werden nicht angehängt")
    fun nichtAbspielbar() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        val kaputt = Titel(url = "/tmp/k.ogg", pfad = "k.ogg", name = "Kaputt", dauer = 0.0, abspielbar = false)

        steuerung.anhaengen(kaputt)

        wahr(steuerung.warteschlange.isEmpty())
    }

    // Shuffle

    @Test
    @DisplayName("Shuffle von Anfang an spielt jeden Titel genau einmal, dann hält die Wiedergabe an")
    fun shuffleJederTitelEinmal() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten, zufall = Random(7))
        val gross = (1..8).map { titel("T${it}") }

        steuerung.zufaelligAbspielen(gross)

        wahr(steuerung.shuffle)
        val gespielt = spieleBisZumEnde(steuerung)
        gleich(gespielt.size, 8)
        gleich((gespielt).toSet(), (gross.map { it.name }).toSet())
        ungleich(gespielt, gross.map { it.name }, "dieser Zufall mischt die Folge")
        gleich(steuerung.spielt, false)
    }

    @Test
    @DisplayName("Shuffle während der Wiedergabe: der Titel läuft weiter, die übrigen kommen gemischt, jeder einmal")
    fun shuffleEinschalten() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten, zufall = Random(7))
        val gross = (1..8).map { titel("T${it}") }
        steuerung.abspielen(gross)
        engine.laeuftBis(40)
        val vorher = engine.ladevorgaenge

        steuerung.setzeShuffle(true)

        gleich(engine.ladevorgaenge, vorher)
        gleich(steuerung.titel, gross[0])
        gleich(steuerung.position, 40)
        gleich((namen(steuerung.danach)).toSet(), (gross.drop(1).map { it.name }).toSet())
        ungleich(namen(steuerung.danach), gross.drop(1).map { it.name })
        gleich(engine.vorgemerkt, steuerung.danach.firstOrNull()?.url)
        val gespielt = spieleBisZumEnde(steuerung)
        gleich(gespielt.size, 8)
        gleich((gespielt).toSet().size, 8)
    }

    @Test
    @DisplayName("Shuffle aus: es geht in Albumreihenfolge nach dem laufenden Titel weiter")
    fun shuffleAusschalten() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten, zufall = Random(7))
        val gross = (1..5).map { titel("T${it}") }
        steuerung.zufaelligAbspielen(gross)
        val laufend = steuerung.titel

        steuerung.setzeShuffle(false)

        gleich(steuerung.shuffle, false)
        gleich(steuerung.titel, laufend)
        gleich(steuerung.folge, gross)
        val stelle = gross.indexOf(laufend!!)!!
        gleich(steuerung.danach, Array(gross[(stelle + 1)...]))
    }

    @Test
    @DisplayName("Shuffle lässt die Warteschlange, wie sie ist")
    fun shuffleUndWarteschlange() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten, zufall = Random(7))
        steuerung.abspielen(album)
        steuerung.anhaengen(x)
        steuerung.anhaengen(y)

        steuerung.setzeShuffle(true)

        gleich(wartend(steuerung), listOf("X", "Y"))
        gleich(engine.vorgemerkt, x.url)
    }

    @Test
    @DisplayName("Ein Album abspielen bei eingeschaltetem Shuffle: der gewählte Titel zuerst, der Rest gemischt")
    fun abspielenMitShuffle() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten, zufall = Random(7))
        val gross = (1..6).map { titel("T${it}") }
        steuerung.setzeShuffle(true)

        steuerung.abspielen(gross, 3)

        gleich(steuerung.titel, gross[3])
        gleich((namen(steuerung.danach)).toSet(), (gross.filter { it != gross[3] }.map { it.name }).toSet())
    }

    // Wiederholen

    @Test
    @DisplayName("Wiederholen schaltet aus → alle → einer → aus")
    fun wiederholenUmschalten() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        gleich(steuerung.wiederholen, Wiederholen.AUS)
        steuerung.wiederholenUmschalten()
        gleich(steuerung.wiederholen, Wiederholen.ALLE)
        steuerung.wiederholenUmschalten()
        gleich(steuerung.wiederholen, Wiederholen.EINER)
        steuerung.wiederholenUmschalten()
        gleich(steuerung.wiederholen, Wiederholen.AUS)
    }

    @Test
    @DisplayName("Wiederholen alle: nach dem letzten Titel geht es ohne Pause beim ersten weiter")
    fun wiederholenAlle() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(album, 2)
        gleich(engine.vorgemerkt, null)

        steuerung.setzeWiederholen(Wiederholen.ALLE)
        gleich(engine.vorgemerkt, album[0].url)

        engine.wechselt()
        gleich(steuerung.titel, album[0])
        wahr(steuerung.spielt)
        engine.wechselt()
        engine.wechselt()
        engine.wechselt()
        gleich(steuerung.titel, album[0], "zweite Runde")
        wahr(steuerung.spielt)
    }

    @Test
    @DisplayName("Wiederholen alle: Weiter beim letzten Titel springt zum ersten und spielt")
    fun wiederholenAlleWeiter() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.setzeWiederholen(Wiederholen.ALLE)
        steuerung.abspielen(album, 2)

        steuerung.naechsterTitel()

        gleich(steuerung.titel, album[0])
        wahr(steuerung.spielt)
    }

    @Test
    @DisplayName("Wiederholen einer: der Titel läuft wieder von vorn, die Warteschlange wartet")
    fun wiederholenEiner() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(album)
        steuerung.anhaengen(x)
        engine.laeuftBis(150)

        steuerung.setzeWiederholen(Wiederholen.EINER)
        gleich(engine.vorgemerkt, album[0].url)

        engine.wechselt()
        gleich(steuerung.titel, album[0])
        gleich(steuerung.position, 0)
        wahr(steuerung.spielt)
        gleich(wartend(steuerung), listOf("X"))
        gleich(engine.vorgemerkt, album[0].url)
    }

    @Test
    @DisplayName("Wiederholen einer: Weiter geht trotzdem zum nächsten Titel")
    fun wiederholenEinerWeiter() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(album)
        steuerung.setzeWiederholen(Wiederholen.EINER)

        steuerung.naechsterTitel()

        gleich(steuerung.titel, album[1])
        gleich(steuerung.wiederholen, Wiederholen.EINER)
        gleich(engine.vorgemerkt, album[1].url)
    }

    @Test
    @DisplayName("Wiederholen aus: nach dem letzten Titel ist nichts vorgemerkt")
    fun wiederholenAus() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.setzeWiederholen(Wiederholen.ALLE)
        steuerung.abspielen(album, 2)

        steuerung.setzeWiederholen(Wiederholen.AUS)

        gleich(engine.vorgemerkt, null)
    }
}
