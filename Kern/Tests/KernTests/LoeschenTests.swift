import Foundation
import Testing
import Kern

/// Bücher, Titel und Alben löschen (#43): die Datei verschwindet aus dem Quellordner, mit ihr alles,
/// was die App zu ihr merkt; läuft sie gerade, hält die Wiedergabe vorher an.
@MainActor
@Suite("Löschen")
struct LoeschenTests {
    let engine = FakeEngine()
    let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())
    let ordner = FileManager.default.temporaryDirectory
        .appendingPathComponent("KernTests-\(UUID().uuidString)", isDirectory: true)

    /// Legt eine Datei mit beliebigem Inhalt unter `ordner` an.
    @discardableResult
    private func datei(_ pfad: String) throws -> URL {
        let url = ordner.appendingPathComponent(pfad)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("x".utf8).write(to: url)
        return url
    }

    private func gibt(_ pfad: String) -> Bool {
        FileManager.default.fileExists(atPath: ordner.appendingPathComponent(pfad).path)
    }

    private func buch(_ pfad: String, name: String, dauer: TimeInterval = 3600) throws -> Buch {
        Buch(url: try datei(pfad), pfad: pfad, originalname: name, dauer: dauer)
    }

    private func titel(_ pfad: String, name: String, album: String = "Album") throws -> Titel {
        Titel(url: try datei(pfad), pfad: pfad, name: name, kuenstler: "Band", album: album, dauer: 200)
    }

    private func aufraeumen() {
        try? FileManager.default.removeItem(at: ordner)
    }

    // MARK: - Bücher

    @Test("Ein gelöschtes Buch verliert Datei, Fortschritt, Tempo, Lesezeichen und Korrekturen")
    func buchMitDaten() throws {
        defer { aufraeumen() }
        let effi = try buch("Effi Briest.m4b", name: "Effi Briest")
        daten.merke(position: 120, zuletztGehoert: .now, für: effi)
        daten.merke(tempo: 1.5, für: effi)
        daten.setzeLesezeichen(bei: 60, erstellt: .now, für: effi)
        daten.benenne(effi, um: "Effi")
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)

        try steuerung.loesche(effi, aus: [effi])

        #expect(!gibt("Effi Briest.m4b"))
        // Kommt dieselbe Datei wieder (etwa neu importiert), beginnt sie ohne alte Daten.
        let wieder = try buch("Effi Briest.m4b", name: "Effi Briest")
        #expect(daten.position(für: wieder) == nil)
        #expect(daten.tempo(für: wieder) == nil)
        #expect(daten.lesezeichen(für: wieder).isEmpty)
        #expect(daten.korrigiert(wieder).name == "Effi Briest")
        #expect(daten.status(für: wieder) == .neu)
    }

    @Test("Ist der Quellordner nicht erreichbar, scheitert das Löschen und vergisst nichts")
    func quellordnerNichtErreichbar() throws {
        let effi = try buch("Reihe/Effi Briest.m4b", name: "Effi Briest")
        let lied = try titel("Album/Lied.mp3", name: "Lied")
        daten.merke(position: 120, zuletztGehoert: .now, für: effi)
        daten.setzeBewertung(.gefaelltMir, für: lied)
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        aufraeumen()

        #expect(throws: (any Error).self) { try steuerung.loesche(effi, aus: [effi]) }
        #expect(throws: (any Error).self) { try steuerung.loesche([lied], aus: [lied]) }

        #expect(daten.position(für: effi) == 120)
        #expect(daten.bewertung(für: lied) == .gefaelltMir)
    }

    @Test("Läuft das gelöschte Buch, hält die Wiedergabe vorher an und der Mini-Player ist leer")
    func laufendesBuch() throws {
        defer { aufraeumen() }
        let effi = try buch("Effi Briest.m4b", name: "Effi Briest")
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.wechsleModus(zu: .hoerbuecher)
        steuerung.abspielen(effi)
        engine.laeuftBis(300)

        try steuerung.loesche(effi, aus: [effi])

        #expect(!steuerung.spielt)
        #expect(!engine.spielt)
        #expect(engine.geladen == nil, "die Engine hält die Datei nicht mehr")
        #expect(steuerung.buch == nil)
        #expect(steuerung.miniPlayer == nil)
        // Spätere Meldungen der Engine legen keine Daten für das gelöschte Buch an.
        engine.wirdAngehalten()
        #expect(daten.position(für: effi) == nil)
    }

    @Test("Ein gelöschtes Buch, das nur noch im Mini-Player stand, verschwindet von dort")
    func geparktesBuch() throws {
        defer { aufraeumen() }
        let effi = try buch("Effi Briest.m4b", name: "Effi Briest")
        let lied = try titel("Album/Lied.mp3", name: "Lied")
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(effi)
        steuerung.abspielen([lied])
        steuerung.pausieren()
        steuerung.wechsleModus(zu: .hoerbuecher)
        #expect(steuerung.miniPlayer?.inhalt == .buch(effi))

        try steuerung.loesche(effi, aus: [effi])

        #expect(steuerung.miniPlayer?.inhalt == .titel(lied), "Das Pausierte aus dem anderen Modus bleibt stehen")
        #expect(steuerung.titel == lied, "Musik läuft unberührt weiter")
    }

    @Test("Eine andere Datei desselben Buchs behält die Daten")
    func doppelteDatei() throws {
        defer { aufraeumen() }
        let effi = try buch("Effi Briest.m4b", name: "Effi Briest")
        let kopie = try buch("Kopie/Effi Briest.m4b", name: "Effi Briest")
        daten.merke(position: 120, für: effi)
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)

        try steuerung.loesche(effi, aus: [effi, kopie])

        #expect(!gibt("Effi Briest.m4b"))
        #expect(gibt("Kopie/Effi Briest.m4b"))
        #expect(daten.position(für: kopie) == 120)
    }

    // MARK: - Titel

    @Test("Ein gelöschter Titel verliert Datei, Bewertung und seine Einträge in Playlists")
    func titelMitDaten() throws {
        defer { aufraeumen() }
        let eins = try titel("Album/Eins.mp3", name: "Eins")
        let zwei = try titel("Album/Zwei.mp3", name: "Zwei")
        daten.setzeBewertung(.gefaelltMir, für: eins)
        daten.setzeBewertung(.gefaelltMir, für: zwei)
        let liste = daten.legePlaylistAn(name: "Liste", titel: [eins, zwei])
        let andere = daten.legePlaylistAn(name: "Andere", titel: [eins])
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)

        try steuerung.loesche([eins], aus: [eins, zwei])

        #expect(!gibt("Album/Eins.mp3"))
        let wieder = try titel("Album/Eins.mp3", name: "Eins")
        #expect(daten.bewertung(für: wieder) == nil)
        #expect(daten.bewertung(für: zwei) == .gefaelltMir)
        #expect(daten.titel(in: liste, aus: [wieder, zwei]) == [zwei], "auch die gespeicherten Einträge sind weg")
        #expect(daten.titel(in: andere, aus: [wieder, zwei]).isEmpty)
        #expect(daten.playlist(andere.id) != nil, "die Playlist selbst bleibt, auch leer")
    }

    @Test("Läuft der gelöschte Titel, hält die Wiedergabe an und der Mini-Player ist leer")
    func laufenderTitel() throws {
        defer { aufraeumen() }
        let eins = try titel("Album/Eins.mp3", name: "Eins")
        let zwei = try titel("Album/Zwei.mp3", name: "Zwei")
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen([eins, zwei])

        try steuerung.loesche([eins], aus: [eins, zwei])

        #expect(!steuerung.spielt)
        #expect(engine.geladen == nil)
        #expect(engine.vorgemerkt == nil)
        #expect(steuerung.titel == nil)
        #expect(steuerung.folge.isEmpty)
        #expect(steuerung.miniPlayer == nil)
    }

    @Test("Gelöschte Titel fallen aus „Als Nächstes“ und aus der Folge; was läuft, läuft weiter")
    func ausWarteschlangeUndFolge() throws {
        defer { aufraeumen() }
        let album = try ["Eins", "Zwei", "Drei", "Vier"].map { try titel("Album/\($0).mp3", name: $0) }
        let x = try titel("Anderes/X.mp3", name: "X", album: "Anderes")
        let y = try titel("Anderes/Y.mp3", name: "Y", album: "Anderes")
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(album, ab: 1)
        steuerung.anhaengen(x)
        steuerung.anhaengen(y)
        steuerung.anhaengen(x)

        try steuerung.loesche([x, album[0], album[2]], aus: album + [x, y])

        #expect(steuerung.titel == album[1])
        #expect(steuerung.spielt)
        #expect(steuerung.warteschlange.map(\.titel) == [y])
        #expect(steuerung.folge == [album[1], album[3]])
        #expect(steuerung.danach == [album[3]])
        #expect(engine.vorgemerkt == y.url)
        steuerung.leereWarteschlange()
        #expect(engine.vorgemerkt == album[3].url, "nach der Warteschlange der nächste verbliebene Titel")
        steuerung.vorigerTitel()
        #expect(steuerung.titel == album[1], "davor ist nichts mehr; zurück an den Anfang")
    }

    @Test("Läuft ein Titel aus „Als Nächstes“, bleibt er, auch wenn seine ganze Folge gelöscht ist")
    func folgeWegTitelAusWarteschlange() throws {
        defer { aufraeumen() }
        let eins = try titel("Album/Eins.mp3", name: "Eins")
        let x = try titel("Anderes/X.mp3", name: "X", album: "Anderes")
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen([eins])
        steuerung.anhaengen(x)
        steuerung.naechsterTitel()
        #expect(steuerung.titel == x)

        try steuerung.loesche([eins], aus: [eins, x])

        #expect(steuerung.titel == x)
        #expect(steuerung.spielt)
        #expect(engine.vorgemerkt == nil)
        steuerung.naechsterTitel()
        steuerung.vorigerTitel()
        #expect(steuerung.titel == x)
    }

    @Test("Gelöschte Musik, die nur noch im Mini-Player stand, verschwindet von dort")
    func geparkteMusik() throws {
        defer { aufraeumen() }
        let eins = try titel("Album/Eins.mp3", name: "Eins")
        let effi = try buch("Effi Briest.m4b", name: "Effi Briest")
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen([eins])
        steuerung.abspielen(effi)
        steuerung.pausieren()
        #expect(steuerung.miniPlayer?.inhalt == .titel(eins))

        try steuerung.loesche([eins], aus: [eins])

        #expect(steuerung.miniPlayer?.inhalt == .buch(effi))
        steuerung.wechsleModus(zu: .hoerbuecher)
        #expect(steuerung.miniPlayer?.inhalt == .buch(effi))
    }

    @Test("Lässt sich eine Datei des Albums nicht löschen, gehen die übrigen trotzdem, mit ihren Daten")
    func teilweiseGescheitert() throws {
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: ordner.appendingPathComponent("Gesperrt").path)
            aufraeumen()
        }
        let eins = try titel("Album/Eins.mp3", name: "Eins")
        let zwei = try titel("Gesperrt/Zwei.mp3", name: "Zwei")
        daten.setzeBewertung(.gefaelltMir, für: eins)
        daten.setzeBewertung(.gefaelltMir, für: zwei)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: ordner.appendingPathComponent("Gesperrt").path)
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)

        #expect(throws: (any Error).self) { try steuerung.loesche([zwei, eins], aus: [eins, zwei]) }

        #expect(!gibt("Album/Eins.mp3"))
        #expect(daten.bewertung(für: eins) == nil)
        #expect(gibt("Gesperrt/Zwei.mp3"))
        #expect(daten.bewertung(für: zwei) == .gefaelltMir, "die Datei ist noch da, also auch ihre Daten")
    }

    // MARK: - Ordner

    @Test("Bleiben im Album-Ordner nur Cover-Dateien, verschwindet er ganz; der Ordner darüber bleibt")
    func albumOrdnerMitCover() throws {
        defer { aufraeumen() }
        let eins = try titel("Band/Album/Eins.mp3", name: "Eins")
        let zwei = try titel("Band/Album/Zwei.mp3", name: "Zwei")
        try datei("Band/Album/cover.jpg")
        try datei("Band/Album/Folder.JPG")
        try datei("Band/Album/.DS_Store")
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)

        try steuerung.loesche([eins, zwei], aus: [eins, zwei])

        #expect(!gibt("Band/Album"))
        #expect(gibt("Band"), "leere Ordner bleiben stehen")
    }

    @Test("Ein einzelner Titel nimmt den Ordner mit, wenn danach nur Cover bleibt; sonst bleibt der Ordner")
    func ordnerNurWennLeerBisAufCover() throws {
        defer { aufraeumen() }
        let eins = try titel("Album/Eins.mp3", name: "Eins")
        let zwei = try titel("Album/Zwei.mp3", name: "Zwei")
        try datei("Album/cover.jpg")
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)

        try steuerung.loesche([eins], aus: [eins, zwei])
        #expect(gibt("Album/cover.jpg"), "Zwei liegt noch darin")

        try steuerung.loesche([zwei], aus: [zwei])
        #expect(!gibt("Album"))
    }

    @Test("Andere Dateien halten den Ordner; der Quellordner selbst bleibt immer")
    func andereDateienUndQuellordner() throws {
        defer { aufraeumen() }
        let eins = try titel("Album/Eins.mp3", name: "Eins")
        try datei("Album/booklet.pdf")
        let lose = try titel("Lose.mp3", name: "Lose")
        try datei("cover.jpg")
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)

        try steuerung.loesche([eins, lose], aus: [eins, lose])

        #expect(gibt("Album/booklet.pdf"))
        #expect(gibt("cover.jpg"))
    }

    @Test("Der Ordner eines gelöschten Buchs bleibt, auch wenn er leer ist")
    func buchOrdnerBleibt() throws {
        defer { aufraeumen() }
        let band = try buch("Reihe/Band 1.m4b", name: "Band 1")
        try datei("Reihe/cover.jpg")
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)

        try steuerung.loesche(band, aus: [band])

        #expect(gibt("Reihe/cover.jpg"))
    }

    // MARK: - SwiftData

    @Test("Mit SwiftData bleibt nach einem Neustart nichts vom Gelöschten übrig")
    func neustartMitSwiftData() throws {
        defer { aufraeumen() }
        let ablage = temporaereAblage()
        defer { wegraeumen(ablage) }
        let effi = try buch("Effi Briest.m4b", name: "Effi Briest")
        let eins = try titel("Album/Eins.mp3", name: "Eins")
        let zwei = try titel("Album/Zwei.mp3", name: "Zwei")
        let liste: Playlist
        do {
            let daten = Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage))
            daten.merke(position: 120, für: effi)
            daten.setzeLesezeichen(bei: 60, erstellt: .now, für: effi)
            daten.setzeBewertung(.gefaelltMir, für: eins)
            liste = daten.legePlaylistAn(name: "Liste", titel: [eins, zwei])
            let steuerung = Abspielsteuerung(engine: engine, daten: daten)
            try steuerung.loesche(effi, aus: [effi])
            try steuerung.loesche([eins], aus: [eins, zwei])
            #expect(daten.bewertung(für: eins) == nil, "auch der Zwischenspeicher der Titeldaten ist frisch")
        }

        let daten = Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage))
        #expect(daten.position(für: effi) == nil)
        #expect(daten.lesezeichen(für: effi).isEmpty)
        #expect(daten.bewertung(für: eins) == nil)
        #expect(daten.playlist(liste.id)?.eintraege.map(\.kennung) == [zwei.kennung])
    }
}
