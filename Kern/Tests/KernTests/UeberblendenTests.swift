import Foundation
import Testing
import Kern

/// Überblenden zwischen Musiktiteln (#49): Befehle rein, was die Engine überblenden soll raus.
@MainActor
@Suite("Überblenden")
struct UeberblendenTests {
    let engine = FakeEngine()
    let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())

    /// Ein Titel von `album` mit Titelnummer `nummer`; Datei `/tmp/<album>/<name>.mp3`.
    private func titel(
        _ name: String, album: String = "Album", nummer: Int? = nil, cd: Int? = nil, dauer: TimeInterval = 200,
        albumkuenstler: String? = nil
    ) -> Titel {
        Titel(
            url: url(name, album: album), pfad: "\(album)/\(name).mp3", name: name, kuenstler: "Band",
            albumkuenstler: albumkuenstler, album: album, titelnummer: nummer, cdNummer: cd, dauer: dauer
        )
    }

    private func url(_ name: String, album: String = "Album") -> URL {
        URL(fileURLWithPath: "/tmp/\(album)/\(name).mp3")
    }

    /// Zwei Titel aus verschiedenen Alben, wie in einer Playlist.
    private var playlist: [Titel] {
        [titel("Eins", album: "Erstes", nummer: 1), titel("Zwei", album: "Zweites", nummer: 5)]
    }

    @Test("Ohne Wahl ist Überblenden aus")
    func standardAus() {
        #expect(daten.ueberblenden == 0)
    }

    @Test("Die Einstellung gilt in ganzen Sekunden von 0 bis 12")
    func einstellungBegrenzt() {
        daten.setze(ueberblenden: 5)
        #expect(daten.ueberblenden == 5)
        daten.setze(ueberblenden: 4.6)
        #expect(daten.ueberblenden == 5)
        daten.setze(ueberblenden: 30)
        #expect(daten.ueberblenden == 12)
        daten.setze(ueberblenden: -3)
        #expect(daten.ueberblenden == 0)
    }

    @Test("Die Einstellung übersteht einen Neustart mit SwiftData")
    func nachNeustart() throws {
        let ablage = temporaereAblage()
        defer { wegraeumen(ablage) }

        Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage)).setze(ueberblenden: 7)

        #expect(Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage)).ueberblenden == 7)
    }

    @Test("Aus: Der nächste Titel ist lückenlos vorgemerkt, auch aus einem anderen Album")
    func ausHeisstLueckenlos() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)

        steuerung.abspielen(playlist)

        #expect(engine.vorgemerkt == url("Zwei", album: "Zweites"))
        #expect(engine.vorgemerktUeberblenden == 0)
    }

    @Test("Eingestellt: Zum Titel eines anderen Albums wird so lange übergeblendet")
    func anderesAlbum() {
        daten.setze(ueberblenden: 6)
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)

        steuerung.abspielen(playlist)

        #expect(engine.vorgemerkt == url("Zwei", album: "Zweites"))
        #expect(engine.vorgemerktUeberblenden == 6)
    }

    @Test("Direkt aufeinanderfolgende Titel desselben Albums bleiben lückenlos")
    func gleichesAlbumLueckenlos() {
        daten.setze(ueberblenden: 6)
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)

        steuerung.abspielen([titel("Eins", nummer: 1), titel("Zwei", nummer: 2)])

        #expect(engine.vorgemerkt == url("Zwei"))
        #expect(engine.vorgemerktUeberblenden == 0)
    }

    @Test("Vom letzten Titel einer CD zum ersten der nächsten bleibt es lückenlos")
    func naechsteCD() {
        daten.setze(ueberblenden: 6)
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)

        steuerung.abspielen([titel("Ende", nummer: 12, cd: 1), titel("Anfang", nummer: 1, cd: 2)])

        #expect(engine.vorgemerkt == url("Anfang"))
        #expect(engine.vorgemerktUeberblenden == 0)
    }

    @Test("Ohne Titelnummern bleibt es im selben Album lückenlos")
    func ohneNummern() {
        daten.setze(ueberblenden: 6)
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)

        steuerung.abspielen([titel("Eins"), titel("Zwei")])

        #expect(engine.vorgemerktUeberblenden == 0)
    }

    @Test("Zwei Titel desselben Albums, die nicht nacheinander stehen (etwa bei Shuffle), werden übergeblendet")
    func gleichesAlbumNichtDirekt() {
        daten.setze(ueberblenden: 6)
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)

        steuerung.abspielen([titel("Drei", nummer: 3), titel("Eins", nummer: 1)])

        #expect(engine.vorgemerkt == url("Eins"))
        #expect(engine.vorgemerktUeberblenden == 6)
    }

    @Test("Gleicher Albumname, anderer Albumkünstler: ein anderes Album, also übergeblendet")
    func andererAlbumkuenstler() {
        daten.setze(ueberblenden: 6)
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)

        steuerung.abspielen([
            titel("Eins", album: "Best of", nummer: 1, albumkuenstler: "A"),
            titel("Zwei", album: "Best of", nummer: 2, albumkuenstler: "B"),
        ])

        #expect(engine.vorgemerktUeberblenden == 6)
    }

    @Test("Ein abgelehnter Titel dazwischen wird übersprungen; übergeblendet wird zum nächsten gespielten")
    func abgelehntDazwischen() {
        daten.setze(ueberblenden: 6)
        let album = [titel("Eins", nummer: 1), titel("Zwei", nummer: 2), titel("Drei", nummer: 3)]
        daten.setzeBewertung(.gefaelltMirNicht, für: album[1])
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)

        steuerung.abspielen(album)

        #expect(engine.vorgemerkt == url("Drei"))
        #expect(engine.vorgemerktUeberblenden == 6)
    }

    @Test("Wiederholen einer: Der Titel beginnt lückenlos von vorn")
    func wiederholenEiner() {
        daten.setze(ueberblenden: 6)
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(playlist)

        steuerung.setzeWiederholen(.einer)

        #expect(engine.vorgemerkt == url("Eins", album: "Erstes"))
        #expect(engine.vorgemerktUeberblenden == 0)
    }

    @Test("Kurze Titel: höchstens die halbe Länge des kürzeren wird übergeblendet")
    func kurzeTitel() {
        daten.setze(ueberblenden: 12)
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)

        steuerung.abspielen([titel("Lang", album: "A", dauer: 300), titel("Kurz", album: "B", dauer: 10)])

        #expect(engine.vorgemerktUeberblenden == 5)
    }

    @Test("Nach dem Wechsel ist der übernächste vorgemerkt, wieder mit Überblenden")
    func nachWechsel() {
        daten.setze(ueberblenden: 4)
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen([titel("Eins", album: "A"), titel("Zwei", album: "B"), titel("Drei", album: "C")])

        engine.wechselt()

        #expect(steuerung.titel?.name == "Zwei")
        #expect(engine.vorgemerkt == url("Drei", album: "C"))
        #expect(engine.vorgemerktUeberblenden == 4)
    }

    @Test("Weiter von Hand während der Wiedergabe blendet kurz über, höchstens die eingestellte Dauer")
    func weiterVonHand() {
        daten.setze(ueberblenden: 8)
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(playlist)

        steuerung.naechsterTitel()

        #expect(engine.geladen == url("Zwei", album: "Zweites"))
        #expect(engine.geladenUeberblenden == 2)
        #expect(engine.spielt)

        daten.setze(ueberblenden: 1)
        steuerung.vorigerTitel()

        #expect(engine.geladen == url("Eins", album: "Erstes"))
        #expect(engine.geladenUeberblenden == 1)
    }

    @Test("Weiter von Hand in der Pause wechselt ohne Überblenden")
    func weiterInDerPause() {
        daten.setze(ueberblenden: 8)
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(playlist)
        steuerung.pausieren()

        steuerung.naechsterTitel()

        #expect(engine.geladen == url("Zwei", album: "Zweites"))
        #expect(engine.geladenUeberblenden == 0)
        #expect(!engine.spielt)
    }

    @Test("Weiter von Hand zum direkt folgenden Titel desselben Albums blendet nicht über")
    func weiterImAlbum() {
        daten.setze(ueberblenden: 8)
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen([titel("Eins", nummer: 1), titel("Zwei", nummer: 2)])

        steuerung.naechsterTitel()

        #expect(engine.geladenUeberblenden == 0)
    }

    @Test("Aus: Weiter von Hand wechselt hart wie bisher")
    func weiterAus() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(playlist)

        steuerung.naechsterTitel()

        #expect(engine.geladenUeberblenden == 0)
    }

    @Test("Hörbücher blenden nie über, weder von Musik zum Buch noch zurück")
    func hoerbuecherNie() {
        daten.setze(ueberblenden: 8)
        let buch = Buch(url: URL(fileURLWithPath: "/tmp/Buch.m4b"), pfad: "Buch.m4b", originalname: "Buch", dauer: 3600)
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(playlist)

        steuerung.abspielen(buch)
        #expect(engine.geladenerModus == .hoerbuecher)
        #expect(engine.geladenUeberblenden == 0)

        steuerung.abspielen(playlist)
        #expect(engine.geladenerModus == .musik)
        #expect(engine.geladenUeberblenden == 0)
    }

    @Test("Eine geänderte Einstellung gilt sofort für die Vormerkung")
    func einstellungSofort() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(playlist)

        steuerung.setzeUeberblenden(9)

        #expect(daten.ueberblenden == 9)
        #expect(engine.vorgemerkt == url("Zwei", album: "Zweites"))
        #expect(engine.vorgemerktUeberblenden == 9)

        steuerung.setzeUeberblenden(0)
        #expect(engine.vorgemerktUeberblenden == 0)
    }
}
