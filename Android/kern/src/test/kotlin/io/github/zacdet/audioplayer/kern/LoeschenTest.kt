package io.github.zacdet.audioplayer.kern

import java.io.File
import java.io.IOException
import kotlin.test.Test
import kotlin.test.assertFailsWith
import kotlinx.coroutines.runBlocking
import org.junit.jupiter.api.DisplayName

// Bücher, Titel und Alben löschen (#43): die Datei verschwindet aus dem Quellordner, mit ihr alles,
// was die App zu ihr merkt; läuft sie gerade, hält die Wiedergabe vorher an.

@DisplayName("Löschen")
class LoeschenTest {
    val engine = FakeEngine()
    val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())
    val ordner = neuerOrdner()

    // Legt eine Datei mit beliebigem Inhalt unter `ordner` an.
    private fun datei(pfad: String): File {
        val url = ordner.resolve(pfad)
        url.parentFile.mkdirs()
        url.writeText("x")
        return url
    }

    private fun gibt(pfad: String): Boolean {
        return ordner.resolve(pfad).exists()
    }

    private fun buch(pfad: String, name: String, dauer: Double = 3600.0): Buch {
        return Buch(url = datei(pfad).toURI().toString(), pfad = pfad, originalname = name, dauer = dauer)
    }

    private fun titel(pfad: String, name: String, album: String = "Album"): Titel {
        return Titel(url = datei(pfad).toURI().toString(), pfad = pfad, name = name, kuenstler = "Band", album = album, dauer = 200.0)
    }

    // Bücher

    @Test
    @DisplayName("Ein gelöschtes Buch verliert Datei, Fortschritt, Tempo, Lesezeichen und Korrekturen")
    fun buchMitDaten() {
        val effi = buch("Effi Briest.m4b", name = "Effi Briest")
        daten.merkePosition(120.0, effi, zuletztGehoert = JETZT)
        daten.merkeTempo(1.5, effi)
        daten.setzeLesezeichen(60.0, effi, JETZT)
        daten.benenne(effi, "Effi")
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)

        runBlocking { steuerung.loesche(effi, listOf(effi), Dateiordner(ordner)) }

        wahr(!gibt("Effi Briest.m4b"))
        // Kommt dieselbe Datei wieder (etwa neu importiert), beginnt sie ohne alte Daten.
        val wieder = buch("Effi Briest.m4b", name = "Effi Briest")
        gleich(daten.position(wieder), null)
        gleich(daten.tempo(wieder), null)
        wahr(daten.lesezeichen(wieder).isEmpty())
        gleich(daten.korrigiert(wieder).name, "Effi Briest")
        gleich(daten.status(wieder), Buchstatus.NEU)
    }

    @Test
    @DisplayName("Läuft das gelöschte Buch, hält die Wiedergabe vorher an und der Mini-Player ist leer")
    fun laufendesBuch() {
        val effi = buch("Effi Briest.m4b", name = "Effi Briest")
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.wechsleModus(Modus.HOERBUECHER)
        steuerung.abspielen(effi)
        engine.laeuftBis(300)

        runBlocking { steuerung.loesche(effi, listOf(effi), Dateiordner(ordner)) }

        wahr(!steuerung.spielt)
        wahr(!engine.spielt)
        gleich(engine.geladen, null, "die Engine hält die Datei nicht mehr")
        gleich(steuerung.buch, null)
        gleich(steuerung.miniPlayer, null)
        // Spätere Meldungen der Engine legen keine Daten für das gelöschte Buch an.
        engine.wirdAngehalten()
        gleich(daten.position(effi), null)
    }

    @Test
    @DisplayName("Ein gelöschtes Buch, das nur noch im Mini-Player stand, verschwindet von dort")
    fun geparktesBuch() {
        val effi = buch("Effi Briest.m4b", name = "Effi Briest")
        val lied = titel("Album/Lied.mp3", name = "Lied")
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(effi)
        steuerung.abspielen(listOf(lied))
        steuerung.pausieren()
        steuerung.wechsleModus(Modus.HOERBUECHER)
        gleich(steuerung.miniPlayer?.inhalt, Abspielinhalt.EinBuch(effi))

        runBlocking { steuerung.loesche(effi, listOf(effi), Dateiordner(ordner)) }

        gleich(steuerung.miniPlayer?.inhalt, Abspielinhalt.EinTitel(lied), "Das Pausierte aus dem anderen Modus bleibt stehen")
        gleich(steuerung.titel, lied, "Musik läuft unberührt weiter")
    }

    @Test
    @DisplayName("Eine andere Datei desselben Buchs behält die Daten")
    fun doppelteDatei() {
        val effi = buch("Effi Briest.m4b", name = "Effi Briest")
        val kopie = buch("Kopie/Effi Briest.m4b", name = "Effi Briest")
        daten.merkePosition(120.0, effi)
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)

        runBlocking { steuerung.loesche(effi, listOf(effi, kopie), Dateiordner(ordner)) }

        wahr(!gibt("Effi Briest.m4b"))
        wahr(gibt("Kopie/Effi Briest.m4b"))
        gleich(daten.position(kopie), 120)
    }

    // Titel

    @Test
    @DisplayName("Ein gelöschter Titel verliert Datei, Bewertung und seine Einträge in Playlists")
    fun titelMitDaten() {
        val eins = titel("Album/Eins.mp3", name = "Eins")
        val zwei = titel("Album/Zwei.mp3", name = "Zwei")
        daten.setzeBewertung(Bewertung.GEFAELLT_MIR, eins)
        daten.setzeBewertung(Bewertung.GEFAELLT_MIR, zwei)
        val liste = daten.legePlaylistAn(name = "Liste", titel = listOf(eins, zwei))
        val andere = daten.legePlaylistAn(name = "Andere", titel = listOf(eins))
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)

        runBlocking { steuerung.loesche(listOf(eins), listOf(eins, zwei), Dateiordner(ordner)) }

        wahr(!gibt("Album/Eins.mp3"))
        val wieder = titel("Album/Eins.mp3", name = "Eins")
        gleich(daten.bewertung(wieder), null)
        gleich(daten.bewertung(zwei), Bewertung.GEFAELLT_MIR)
        gleich(daten.titelIn(liste, listOf(wieder, zwei)), listOf(zwei), "auch die gespeicherten Einträge sind weg")
        wahr(daten.titelIn(andere, listOf(wieder, zwei)).isEmpty())
        ungleich(daten.playlist(andere.id), null, "die Playlist selbst bleibt, auch leer")
    }

    @Test
    @DisplayName("Läuft der gelöschte Titel, hält die Wiedergabe an und der Mini-Player ist leer")
    fun laufenderTitel() {
        val eins = titel("Album/Eins.mp3", name = "Eins")
        val zwei = titel("Album/Zwei.mp3", name = "Zwei")
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(listOf(eins, zwei))

        runBlocking { steuerung.loesche(listOf(eins), listOf(eins, zwei), Dateiordner(ordner)) }

        wahr(!steuerung.spielt)
        gleich(engine.geladen, null)
        gleich(engine.vorgemerkt, null)
        gleich(steuerung.titel, null)
        wahr(steuerung.folge.isEmpty())
        gleich(steuerung.miniPlayer, null)
    }

    @Test
    @DisplayName("Gelöschte Titel fallen aus „Als Nächstes“ und aus der Folge; was läuft, läuft weiter")
    fun ausWarteschlangeUndFolge() {
        val album = listOf("Eins", "Zwei", "Drei", "Vier").map { titel("Album/${it}.mp3", name = it) }
        val x = titel("Anderes/X.mp3", name = "X", album = "Anderes")
        val y = titel("Anderes/Y.mp3", name = "Y", album = "Anderes")
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(album, 1)
        steuerung.anhaengen(x)
        steuerung.anhaengen(y)
        steuerung.anhaengen(x)

        runBlocking { steuerung.loesche(listOf(x, album[0], album[2]), album + listOf(x, y), Dateiordner(ordner)) }

        gleich(steuerung.titel, album[1])
        wahr(steuerung.spielt)
        gleich(steuerung.warteschlange.map { it.titel }, listOf(y))
        gleich(steuerung.folge, listOf(album[1], album[3]))
        gleich(steuerung.danach, listOf(album[3]))
        gleich(engine.vorgemerkt, y.url)
        steuerung.leereWarteschlange()
        gleich(engine.vorgemerkt, album[3].url, "nach der Warteschlange der nächste verbliebene Titel")
        steuerung.vorigerTitel()
        gleich(steuerung.titel, album[1], "davor ist nichts mehr; zurück an den Anfang")
    }

    @Test
    @DisplayName("Läuft ein Titel aus „Als Nächstes“, bleibt er, auch wenn seine ganze Folge gelöscht ist")
    fun folgeWegTitelAusWarteschlange() {
        val eins = titel("Album/Eins.mp3", name = "Eins")
        val x = titel("Anderes/X.mp3", name = "X", album = "Anderes")
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(listOf(eins))
        steuerung.anhaengen(x)
        steuerung.naechsterTitel()
        gleich(steuerung.titel, x)

        runBlocking { steuerung.loesche(listOf(eins), listOf(eins, x), Dateiordner(ordner)) }

        gleich(steuerung.titel, x)
        wahr(steuerung.spielt)
        gleich(engine.vorgemerkt, null)
        steuerung.naechsterTitel()
        steuerung.vorigerTitel()
        gleich(steuerung.titel, x)
    }

    @Test
    @DisplayName("Gelöschte Musik, die nur noch im Mini-Player stand, verschwindet von dort")
    fun geparkteMusik() {
        val eins = titel("Album/Eins.mp3", name = "Eins")
        val effi = buch("Effi Briest.m4b", name = "Effi Briest")
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(listOf(eins))
        steuerung.abspielen(effi)
        steuerung.pausieren()
        gleich(steuerung.miniPlayer?.inhalt, Abspielinhalt.EinTitel(eins))

        runBlocking { steuerung.loesche(listOf(eins), listOf(eins), Dateiordner(ordner)) }

        gleich(steuerung.miniPlayer?.inhalt, Abspielinhalt.EinBuch(effi))
        steuerung.wechsleModus(Modus.HOERBUECHER)
        gleich(steuerung.miniPlayer?.inhalt, Abspielinhalt.EinBuch(effi))
    }

    @Test
    @DisplayName("Lässt sich eine Datei des Albums nicht löschen, gehen die übrigen trotzdem, mit ihren Daten")
    fun teilweiseGescheitert() {
        val eins = titel("Album/Eins.mp3", name = "Eins")
        val zwei = titel("Gesperrt/Zwei.mp3", name = "Zwei")
        daten.setzeBewertung(Bewertung.GEFAELLT_MIR, eins)
        daten.setzeBewertung(Bewertung.GEFAELLT_MIR, zwei)
        wahr(ordner.resolve("Gesperrt").setWritable(false))
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)

        assertFailsWith<IOException> { runBlocking { steuerung.loesche(listOf(zwei, eins), listOf(eins, zwei), Dateiordner(ordner)) } }
        ordner.resolve("Gesperrt").setWritable(true)

        wahr(!gibt("Album/Eins.mp3"))
        gleich(daten.bewertung(eins), null)
        wahr(gibt("Gesperrt/Zwei.mp3"))
        gleich(daten.bewertung(zwei), Bewertung.GEFAELLT_MIR, "die Datei ist noch da, also auch ihre Daten")
    }

    // Ordner

    @Test
    @DisplayName("Bleiben im Album-Ordner nur Cover-Dateien, verschwindet er ganz; der Ordner darüber bleibt")
    fun albumOrdnerMitCover() {
        val eins = titel("Band/Album/Eins.mp3", name = "Eins")
        val zwei = titel("Band/Album/Zwei.mp3", name = "Zwei")
        datei("Band/Album/cover.jpg")
        datei("Band/Album/Folder.JPG")
        datei("Band/Album/.DS_Store")
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)

        runBlocking { steuerung.loesche(listOf(eins, zwei), listOf(eins, zwei), Dateiordner(ordner)) }

        wahr(!gibt("Band/Album"))
        wahr(gibt("Band"), "leere Ordner bleiben stehen")
    }

    @Test
    @DisplayName("Ein einzelner Titel nimmt den Ordner mit, wenn danach nur Cover bleibt; sonst bleibt der Ordner")
    fun ordnerNurWennLeerBisAufCover() {
        val eins = titel("Album/Eins.mp3", name = "Eins")
        val zwei = titel("Album/Zwei.mp3", name = "Zwei")
        datei("Album/cover.jpg")
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)

        runBlocking { steuerung.loesche(listOf(eins), listOf(eins, zwei), Dateiordner(ordner)) }
        wahr(gibt("Album/cover.jpg"), "Zwei liegt noch darin")

        runBlocking { steuerung.loesche(listOf(zwei), listOf(zwei), Dateiordner(ordner)) }
        wahr(!gibt("Album"))
    }

    @Test
    @DisplayName("Andere Dateien halten den Ordner; der Quellordner selbst bleibt immer")
    fun andereDateienUndQuellordner() {
        val eins = titel("Album/Eins.mp3", name = "Eins")
        datei("Album/booklet.pdf")
        val lose = titel("Lose.mp3", name = "Lose")
        datei("cover.jpg")
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)

        runBlocking { steuerung.loesche(listOf(eins, lose), listOf(eins, lose), Dateiordner(ordner)) }

        wahr(gibt("Album/booklet.pdf"))
        wahr(gibt("cover.jpg"))
    }

    @Test
    @DisplayName("Der Ordner eines gelöschten Buchs bleibt, auch wenn er leer ist")
    fun buchOrdnerBleibt() {
        val band = buch("Reihe/Band 1.m4b", name = "Band 1")
        datei("Reihe/cover.jpg")
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)

        runBlocking { steuerung.loesche(band, listOf(band), Dateiordner(ordner)) }

        wahr(gibt("Reihe/cover.jpg"))
    }

    // Neustart

    @Test
    @DisplayName("Nach einem Neustart ist nichts vom Gelöschten übrig")
    fun neustart() {
        val ablage = temporaereAblage()
        val effi = buch("Effi Briest.m4b", name = "Effi Briest")
        val eins = titel("Album/Eins.mp3", name = "Eins")
        val zwei = titel("Album/Zwei.mp3", name = "Zwei")
        val liste: Playlist
        run {
            val daten = Bibliotheksdaten(testspeicher(ablage))
            daten.merkePosition(120.0, effi)
            daten.setzeLesezeichen(60.0, effi, JETZT)
            daten.setzeBewertung(Bewertung.GEFAELLT_MIR, eins)
            liste = daten.legePlaylistAn(name = "Liste", titel = listOf(eins, zwei))
            val steuerung = Abspielsteuerung(engine = engine, daten = daten)
            runBlocking { steuerung.loesche(effi, listOf(effi), Dateiordner(ordner)) }
            runBlocking { steuerung.loesche(listOf(eins), listOf(eins, zwei), Dateiordner(ordner)) }
            gleich(daten.bewertung(eins), null, "auch der Zwischenspeicher der Titeldaten ist frisch")
        }

        val daten = Bibliotheksdaten(testspeicher(ablage))
        gleich(daten.position(effi), null)
        wahr(daten.lesezeichen(effi).isEmpty())
        gleich(daten.bewertung(eins), null)
        gleich(daten.playlist(liste.id)?.eintraege?.map { it.kennung }, listOf(zwei.kennung))
    }
}
