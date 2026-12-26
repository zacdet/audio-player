package io.github.zacdet.audioplayer.kern

import java.io.File
import kotlin.test.Test
import org.junit.jupiter.api.DisplayName

// Überblenden zwischen Musiktiteln (#49): Befehle rein, was die Engine überblenden soll raus.

@DisplayName("Überblenden")
class UeberblendenTest {
    val engine = FakeEngine()
    val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())

    // Ein Titel von `album` mit Titelnummer `nummer`; Datei `/tmp/<album>/<name>.mp3`.
    private fun titel(name: String, album: String = "Album", nummer: Int? = null, cd: Int? = null, dauer: Double = 200.0, albumkuenstler: String? = null): Titel {
        return Titel(
            url = url(name, album = album), pfad = "${album}/${name}.mp3", name = name, kuenstler = "Band",
            albumkuenstler = albumkuenstler, album = album, titelnummer = nummer, cdNummer = cd, dauer = dauer)
    }

    private fun url(name: String, album: String = "Album"): String {
        return "/tmp/${album}/${name}.mp3"
    }

    // Zwei Titel aus verschiedenen Alben, wie in einer Playlist.
    private val playlist: List<Titel> get() = listOf(titel("Eins", album = "Erstes", nummer = 1), titel("Zwei", album = "Zweites", nummer = 5))

    @Test
    @DisplayName("Ohne Wahl ist Überblenden aus")
    fun standardAus() {
        gleich(daten.ueberblenden, 0)
    }

    @Test
    @DisplayName("Die Einstellung gilt in ganzen Sekunden von 0 bis 12")
    fun einstellungBegrenzt() {
        daten.setzeUeberblenden(5.0)
        gleich(daten.ueberblenden, 5)
        daten.setzeUeberblenden(4.6)
        gleich(daten.ueberblenden, 5)
        daten.setzeUeberblenden(30.0)
        gleich(daten.ueberblenden, 12)
        daten.setzeUeberblenden(-3.0)
        gleich(daten.ueberblenden, 0)
    }

    @Test
    @DisplayName("Die Einstellung übersteht einen Neustart")
    fun nachNeustart() {
        val ablage = temporaereAblage()

        Bibliotheksdaten(testspeicher(ablage)).setzeUeberblenden(7.0)

        gleich(Bibliotheksdaten(testspeicher(ablage)).ueberblenden, 7)
    }

    @Test
    @DisplayName("Aus: Der nächste Titel ist lückenlos vorgemerkt, auch aus einem anderen Album")
    fun ausHeisstLueckenlos() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)

        steuerung.abspielen(playlist)

        gleich(engine.vorgemerkt, url("Zwei", album = "Zweites"))
        gleich(engine.vorgemerktUeberblenden, 0)
    }

    @Test
    @DisplayName("Eingestellt: Zum Titel eines anderen Albums wird so lange übergeblendet")
    fun anderesAlbum() {
        daten.setzeUeberblenden(6.0)
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)

        steuerung.abspielen(playlist)

        gleich(engine.vorgemerkt, url("Zwei", album = "Zweites"))
        gleich(engine.vorgemerktUeberblenden, 6)
    }

    @Test
    @DisplayName("Direkt aufeinanderfolgende Titel desselben Albums bleiben lückenlos")
    fun gleichesAlbumLueckenlos() {
        daten.setzeUeberblenden(6.0)
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)

        steuerung.abspielen(listOf(titel("Eins", nummer = 1), titel("Zwei", nummer = 2)))

        gleich(engine.vorgemerkt, url("Zwei"))
        gleich(engine.vorgemerktUeberblenden, 0)
    }

    @Test
    @DisplayName("Vom letzten Titel einer CD zum ersten der nächsten bleibt es lückenlos")
    fun naechsteCD() {
        daten.setzeUeberblenden(6.0)
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)

        steuerung.abspielen(listOf(titel("Ende", nummer = 12, cd = 1), titel("Anfang", nummer = 1, cd = 2)))

        gleich(engine.vorgemerkt, url("Anfang"))
        gleich(engine.vorgemerktUeberblenden, 0)
    }

    @Test
    @DisplayName("Ohne Titelnummern bleibt es im selben Album lückenlos")
    fun ohneNummern() {
        daten.setzeUeberblenden(6.0)
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)

        steuerung.abspielen(listOf(titel("Eins"), titel("Zwei")))

        gleich(engine.vorgemerktUeberblenden, 0)
    }

    @Test
    @DisplayName("Zwei Titel desselben Albums, die nicht nacheinander stehen (etwa bei Shuffle), werden übergeblendet")
    fun gleichesAlbumNichtDirekt() {
        daten.setzeUeberblenden(6.0)
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)

        steuerung.abspielen(listOf(titel("Drei", nummer = 3), titel("Eins", nummer = 1)))

        gleich(engine.vorgemerkt, url("Eins"))
        gleich(engine.vorgemerktUeberblenden, 6)
    }

    @Test
    @DisplayName("Gleicher Albumname, anderer Albumkünstler: ein anderes Album, also übergeblendet")
    fun andererAlbumkuenstler() {
        daten.setzeUeberblenden(6.0)
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)

        steuerung.abspielen(listOf(
            titel("Eins", album = "Best of", nummer = 1, albumkuenstler = "A"),
            titel("Zwei", album = "Best of", nummer = 2, albumkuenstler = "B"),
        ))

        gleich(engine.vorgemerktUeberblenden, 6)
    }

    @Test
    @DisplayName("Ein abgelehnter Titel dazwischen wird übersprungen; übergeblendet wird zum nächsten gespielten")
    fun abgelehntDazwischen() {
        daten.setzeUeberblenden(6.0)
        val album = listOf(titel("Eins", nummer = 1), titel("Zwei", nummer = 2), titel("Drei", nummer = 3))
        daten.setzeBewertung(Bewertung.GEFAELLT_MIR_NICHT, album[1])
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)

        steuerung.abspielen(album)

        gleich(engine.vorgemerkt, url("Drei"))
        gleich(engine.vorgemerktUeberblenden, 6)
    }

    @Test
    @DisplayName("Wiederholen einer: Der Titel beginnt lückenlos von vorn")
    fun wiederholenEiner() {
        daten.setzeUeberblenden(6.0)
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(playlist)

        steuerung.setzeWiederholen(Wiederholen.EINER)

        gleich(engine.vorgemerkt, url("Eins", album = "Erstes"))
        gleich(engine.vorgemerktUeberblenden, 0)
    }

    @Test
    @DisplayName("Kurze Titel: höchstens die halbe Länge des kürzeren wird übergeblendet")
    fun kurzeTitel() {
        daten.setzeUeberblenden(12.0)
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)

        steuerung.abspielen(listOf(titel("Lang", album = "A", dauer = 300.0), titel("Kurz", album = "B", dauer = 10.0)))

        gleich(engine.vorgemerktUeberblenden, 5)
    }

    @Test
    @DisplayName("Nach dem Wechsel ist der übernächste vorgemerkt, wieder mit Überblenden")
    fun nachWechsel() {
        daten.setzeUeberblenden(4.0)
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(listOf(titel("Eins", album = "A"), titel("Zwei", album = "B"), titel("Drei", album = "C")))

        engine.wechselt()

        gleich(steuerung.titel?.name, "Zwei")
        gleich(engine.vorgemerkt, url("Drei", album = "C"))
        gleich(engine.vorgemerktUeberblenden, 4)
    }

    @Test
    @DisplayName("Weiter von Hand während der Wiedergabe blendet kurz über, höchstens die eingestellte Dauer")
    fun weiterVonHand() {
        daten.setzeUeberblenden(8.0)
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(playlist)

        steuerung.naechsterTitel()

        gleich(engine.geladen, url("Zwei", album = "Zweites"))
        gleich(engine.geladenUeberblenden, 2)
        wahr(engine.spielt)

        daten.setzeUeberblenden(1.0)
        steuerung.vorigerTitel()

        gleich(engine.geladen, url("Eins", album = "Erstes"))
        gleich(engine.geladenUeberblenden, 1)
    }

    @Test
    @DisplayName("Weiter von Hand in der Pause wechselt ohne Überblenden")
    fun weiterInDerPause() {
        daten.setzeUeberblenden(8.0)
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(playlist)
        steuerung.pausieren()

        steuerung.naechsterTitel()

        gleich(engine.geladen, url("Zwei", album = "Zweites"))
        gleich(engine.geladenUeberblenden, 0)
        wahr(!engine.spielt)
    }

    @Test
    @DisplayName("Weiter von Hand zum direkt folgenden Titel desselben Albums blendet nicht über")
    fun weiterImAlbum() {
        daten.setzeUeberblenden(8.0)
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(listOf(titel("Eins", nummer = 1), titel("Zwei", nummer = 2)))

        steuerung.naechsterTitel()

        gleich(engine.geladenUeberblenden, 0)
    }

    @Test
    @DisplayName("Aus: Weiter von Hand wechselt hart wie bisher")
    fun weiterAus() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(playlist)

        steuerung.naechsterTitel()

        gleich(engine.geladenUeberblenden, 0)
    }

    @Test
    @DisplayName("Hörbücher blenden nie über, weder von Musik zum Buch noch zurück")
    fun hoerbuecherNie() {
        daten.setzeUeberblenden(8.0)
        val buch = Buch(url = "/tmp/Buch.m4b", pfad = "Buch.m4b", originalname = "Buch", dauer = 3600.0)
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(playlist)

        steuerung.abspielen(buch)
        gleich(engine.geladenerModus, Modus.HOERBUECHER)
        gleich(engine.geladenUeberblenden, 0)

        steuerung.abspielen(playlist)
        gleich(engine.geladenerModus, Modus.MUSIK)
        gleich(engine.geladenUeberblenden, 0)
    }

    @Test
    @DisplayName("Eine geänderte Einstellung gilt sofort für die Vormerkung")
    fun einstellungSofort() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(playlist)

        steuerung.setzeUeberblenden(9.0)

        gleich(daten.ueberblenden, 9)
        gleich(engine.vorgemerkt, url("Zwei", album = "Zweites"))
        gleich(engine.vorgemerktUeberblenden, 9)

        steuerung.setzeUeberblenden(0.0)
        gleich(engine.vorgemerktUeberblenden, 0)
    }
}
