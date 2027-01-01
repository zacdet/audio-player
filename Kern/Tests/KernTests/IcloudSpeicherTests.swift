import Foundation
import SwiftData
import Testing
@testable import Kern

/// Der Speicher, wenn iCloud mitschreibt (#116). iCloud selbst gibt es im Test nicht; ein zweiter Zugang
/// zu derselben Datei schreibt wie der Abgleich: an der App vorbei und unter fremdem Namen.
@MainActor
@Suite("SwiftDataSpeicher: Abgleich mit iCloud")
struct IcloudSpeicherTests {
    private let buch = Buch(url: URL(fileURLWithPath: "/x/Weg.m4b"), pfad: "Weg.m4b", originalname: "Der lange Weg", dauer: 3600)

    private func tag(_ zahl: Double) -> Date { Date(timeIntervalSince1970: zahl * 86400) }

    /// Schreibt, was der Abgleich aus iCloud holt.
    private func ausIcloud(_ ablage: URL, _ schreiben: (ModelContext) throws -> Void) throws {
        let kontext = ModelContext(try SwiftDataSpeicher.container(ort: ablage, icloud: nil))
        kontext.author = "iCloud"
        try schreiben(kontext)
        try kontext.save()
    }

    private func gesichertesBuch(_ kontext: ModelContext, position: Double = 3000, gehoert: Date? = nil) {
        let zeile = GespeicherteBuchdaten()
        kontext.insert(zeile)
        zeile.name = buch.kennung.name
        zeile.dauer = 3600.4
        zeile.position = position
        zeile.zuletztGehoert = gehoert ?? tag(10)
        zeile.status = "angefangen"
        zeile.tempo = 1.5
        zeile.halbeSterne = 9
        zeile.korrigierterName = "Mein Weg"
        zeile.geaendert = tag(10)
        let zeichen = GespeichertesLesezeichen()
        zeichen.uebernehmen(Lesezeichen(position: 100, notiz: "Anfang", erstellt: tag(1)))
        kontext.insert(zeichen)
        zeichen.buch = zeile
    }

    /// Leert den Speicher, wie iOS es beim Abmelden von iCloud tut.
    private func leeren(_ ablage: URL) throws {
        try ausIcloud(ablage) { kontext in
            for zeile in try kontext.fetch(FetchDescriptor<GespeicherteBuchdaten>()) { kontext.delete(zeile) }
            for zeile in try kontext.fetch(FetchDescriptor<GespeicherteTiteldaten>()) { kontext.delete(zeile) }
            for zeile in try kontext.fetch(FetchDescriptor<GespeichertePlaylist>()) { kontext.delete(zeile) }
            for zeile in try kontext.fetch(FetchDescriptor<GespeicherteAlbumart>()) { kontext.delete(zeile) }
            for zeile in try kontext.fetch(FetchDescriptor<GespeicherteAlbumsterne>()) { kontext.delete(zeile) }
            for zeile in try kontext.fetch(FetchDescriptor<GespeicherteEinstellungen>()) { kontext.delete(zeile) }
        }
    }

    private func anzahl<Zeile: PersistentModel>(_: Zeile.Type, in ablage: URL) throws -> Int {
        try ModelContext(try SwiftDataSpeicher.container(ort: ablage, icloud: nil)).fetchCount(FetchDescriptor<Zeile>())
    }

    private func warte(bis fertig: () -> Bool) async throws {
        for _ in 0..<100 where !fertig() { try await Task.sleep(for: .milliseconds(50)) }
        #expect(fertig())
    }

    // MARK: - Update von 1.0

    @Test("Ein Speicher aus Version 1.0 bleibt vollständig, auch beim zweiten Öffnen")
    func updateVon10() throws {
        let ablage = temporaereAblage()
        defer { wegraeumen(ablage) }
        try FileManager.default.copyItem(
            at: Bundle.module.resourceURL!.appendingPathComponent("Fixtures/Speicher/Version-1.0.store"), to: ablage
        )
        let titel = (1...3).map { (nummer: Int) in
            Titel(url: URL(fileURLWithPath: "/x/\(nummer).mp3"), pfad: "A/\(nummer).mp3", name: "Lied \(nummer)", kuenstler: "Band", album: "Platte", titelnummer: nummer, dauer: 180)
        }
        let album = Album(name: "Platte", kuenstler: "Band", titel: titel)
        let zweites = Buch(url: URL(fileURLWithPath: "/x/See.m4b"), pfad: "See.m4b", originalname: "Der stille See", dauer: 7200)

        for _ in 1...2 {
            let daten = Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage))
            #expect(daten.position(für: buch) == 1234)
            #expect(daten.zuletztGehoert(buch) == Date(timeIntervalSince1970: 1_700_000_000))
            #expect(daten.tempo(für: buch) == 1.5)
            #expect(daten.lesezeichen(für: buch).map(\.position) == [100, 900])
            #expect(daten.lesezeichen(für: buch).map(\.notiz) == ["Anfang", nil])
            #expect(daten.korrigiert(buch).name == "Weg (neu)")
            #expect(daten.buchsterne(buch) == 9)
            #expect(daten.status(für: zweites) == .gehoert)
            #expect(daten.bewertungen(für: titel) == [.gefaelltMir, .gefaelltMirNicht, nil])
            #expect(daten.playlists.map(\.name) == ["Unterwegs"])
            #expect(daten.playlists.first.map { daten.titel(in: $0, aus: titel).map(\.name) } == ["Lied 3", "Lied 1"])
            #expect(daten.gemerkteAlbumart(album.id) == .single)
            #expect(daten.gemerkteAlbumsterne(album.id) == 7)
            #expect(daten.letzterModus == .hoerbuecher)
            #expect(daten.erscheinungsbild == .dunkel)
            #expect(daten.ueberblenden == 4)
        }
        #expect(try anzahl(GespeicherteEinstellungen.self, in: ablage) == 1)
    }

    // MARK: - Neuinstallation

    @Test("Vor dem Abgleich gehört: kein doppeltes Buch, der neueste Stand gilt, der Rest kommt zurück")
    func neuinstallation() throws {
        let ablage = temporaereAblage()
        defer { wegraeumen(ablage) }
        let frisch = Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage))
        frisch.merke(position: 30, zuletztGehoert: tag(20), für: buch)
        frisch.setzeLesezeichen(bei: 20, erstellt: tag(20), für: buch)
        try ausIcloud(ablage) { gesichertesBuch($0) }

        let speicher = try SwiftDataSpeicher(ablage: ablage)
        let daten = Bibliotheksdaten(speicher: speicher)

        #expect(speicher.alleBuchdaten().count == 1)
        #expect(daten.position(für: buch) == 30)
        #expect(daten.tempo(für: buch) == 1.5)
        #expect(daten.korrigiert(buch).name == "Mein Weg")
        #expect(daten.lesezeichen(für: buch).map(\.position) == [20, 100])
    }

    @Test("Eine Änderung gilt für alle Kopien: Entferntes kommt nicht aus der anderen zurück")
    func alleKopien() throws {
        let ablage = temporaereAblage()
        defer { wegraeumen(ablage) }
        Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage)).merke(position: 30, zuletztGehoert: tag(20), für: buch)
        try ausIcloud(ablage) { gesichertesBuch($0) }
        let daten = Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage))

        daten.merke(buchsterne: nil, von: buch)
        daten.benenne(buch, um: "")
        daten.loesche(daten.lesezeichen(für: buch)[0], für: buch)
        daten.setzeStatus(.neu, für: buch)

        let danach = Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage))
        #expect(danach.buchsterne(buch) == nil)
        #expect(danach.korrigiert(buch).name == "Der lange Weg")
        #expect(danach.lesezeichen(für: buch).isEmpty)
        #expect(danach.status(für: buch) == .neu)
        // Kein Gerät räumt Kopien von selbst weg; so können sich zwei nichts gegenseitig löschen.
        #expect(try anzahl(GespeicherteBuchdaten.self, in: ablage) == 2)
    }

    @Test("Löschen entfernt alle Kopien, samt Lesezeichen")
    func loeschen() throws {
        let ablage = temporaereAblage()
        defer { wegraeumen(ablage) }
        Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage)).merke(position: 30, zuletztGehoert: tag(20), für: buch)
        try ausIcloud(ablage) { gesichertesBuch($0) }

        Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage)).vergiss(buch, bleibende: [])

        #expect(try anzahl(GespeicherteBuchdaten.self, in: ablage) == 0)
        #expect(try anzahl(GespeichertesLesezeichen.self, in: ablage) == 0)
    }

    @Test("Ein frisches Lauscher verdeckt keine gesicherten Einstellungen; danach gilt die letzte Wahl")
    func einstellungen() throws {
        let ablage = temporaereAblage()
        defer { wegraeumen(ablage) }
        let frisch = Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage))
        frisch.merke(letzterModus: .musik)
        frisch.setze(akzentfarbe: .vorschlag(.blau))
        try ausIcloud(ablage) { kontext in
            let zeile = GespeicherteEinstellungen()
            kontext.insert(zeile)
            zeile.geraet = "anderes"
            zeile.letzterModus = "hoerbuecher"
            zeile.letzterModusGeaendert = tag(10)
            zeile.erscheinungsbild = "dunkel"
            zeile.erscheinungsbildGeaendert = tag(10)
            zeile.ueberblenden = 4
            zeile.ueberblendenGeaendert = tag(10)
        }

        let daten = Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage))
        #expect(daten.letzterModus == .musik)
        #expect(daten.akzentfarbe == .vorschlag(.blau))
        #expect(daten.erscheinungsbild == .dunkel)
        #expect(daten.ueberblenden == 4)

        daten.setze(erscheinungsbild: .system)
        daten.setze(ueberblenden: 0)
        let danach = Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage))
        #expect(danach.erscheinungsbild == .system)
        #expect(danach.ueberblenden == 0)
        #expect(danach.akzentfarbe == .vorschlag(.blau))
    }

    @Test("Eine Einstellung zu ändern macht die anderen nicht neuer: Die spätere Wahl eines anderen Geräts gilt")
    func einstellungenJeFuerSich() throws {
        let ablage = temporaereAblage()
        defer { wegraeumen(ablage) }
        let uhr = FakeUhr()
        let daten = Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage, uhr: uhr))
        daten.setze(akzentfarbe: .vorschlag(.gruen))
        uhr.vergeht(100)
        // Ein anderes Gerät wählt Blau; hier kommt das erst nach dem Moduswechsel an.
        let blauGewaehlt = uhr.jetzt
        uhr.vergeht(100)
        daten.merke(letzterModus: .hoerbuecher)
        try ausIcloud(ablage) { kontext in
            let zeile = GespeicherteEinstellungen()
            kontext.insert(zeile)
            zeile.geraet = "anderes"
            zeile.akzentfarbe = "blau"
            zeile.akzentfarbeGeaendert = blauGewaehlt
        }

        let danach = Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage))
        #expect(danach.akzentfarbe == .vorschlag(.blau))
        #expect(danach.letzterModus == .hoerbuecher)
    }

    @Test("Unter früherer Kennung Gesichertes: Sterne und Tempo gelten wie zuletzt geändert, nicht nach Namen")
    func fruehereKennungMitZeiten() throws {
        let ablage = temporaereAblage()
        defer { wegraeumen(ablage) }
        let heute = Buch(url: URL(fileURLWithPath: "/x/1.mp3"), pfad: "1.mp3", originalname: "Album", fruehererOriginalname: "Zeile", dauer: 3600)
        let speicher = try SwiftDataSpeicher(ablage: ablage)
        let daten = Bibliotheksdaten(speicher: speicher)
        daten.merke(buchsterne: 9, von: heute)
        daten.merke(tempo: 1.25, für: heute)
        try ausIcloud(ablage) { kontext in
            let zeile = GespeicherteBuchdaten()
            kontext.insert(zeile)
            zeile.name = "zeile"
            zeile.dauer = 3600
            zeile.position = 900
            zeile.zuletztGehoert = tag(1)
            zeile.halbeSterne = 2
            zeile.tempo = 2
            zeile.geaendert = tag(1)
        }
        let danach = Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage))

        #expect(danach.vereinigeFruehere(aus: [heute]))

        #expect(danach.buchsterne(heute) == 9)
        #expect(danach.tempo(für: heute) == 1.25)
        #expect(danach.position(für: heute) == 900)
        #expect(!danach.vereinigeFruehere(aus: [heute]))
    }

    @Test("Bewertung, Albumart, Sterne und Playlist: doppelt gespeichert, einmal da, ganz änderbar")
    func uebrigeDoppelte() throws {
        let ablage = temporaereAblage()
        defer { wegraeumen(ablage) }
        let titel = Titel(url: URL(fileURLWithPath: "/x/1.mp3"), pfad: "1.mp3", name: "Lied", kuenstler: "Band", album: "Platte", titelnummer: 1, dauer: 180)
        let erste = Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage))
        erste.setzeBewertung(.gefaelltMir, für: titel)
        erste.merke(albumart: .single, fuer: "a")
        erste.merke(albumsterne: 4, fuer: "a")
        let liste = erste.legePlaylistAn(name: "Neu", titel: [titel])
        try ausIcloud(ablage) { kontext in
            let bewertung = GespeicherteTiteldaten()
            kontext.insert(bewertung)
            bewertung.uebernehmen(Titeldaten(kennung: titel.kennung, bewertung: .gefaelltMirNicht))
            let art = GespeicherteAlbumart()
            kontext.insert(art)
            art.albumID = "a"
            art.art = "album"
            let sterne = GespeicherteAlbumsterne()
            kontext.insert(sterne)
            sterne.albumID = "a"
            sterne.halbeSterne = 9
            let playlist = GespeichertePlaylist()
            kontext.insert(playlist)
            playlist.kennung = liste.id.uuidString
            playlist.name = "Alt"
            let eintrag = GespeicherterPlaylisteintrag()
            kontext.insert(eintrag)
            eintrag.uebernehmen(Playlisteintrag(kennung: titel.kennung), stelle: 0)
            eintrag.playlist = playlist
        }

        let daten = Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage))
        #expect(daten.bewertung(für: titel) == .gefaelltMir)
        #expect(daten.gemerkteAlbumart("a") == .single)
        #expect(daten.gemerkteAlbumsterne("a") == 4)
        #expect(daten.playlists.map(\.name) == ["Neu"])
        #expect(daten.playlists[0].eintraege.count == 1)

        daten.setzeBewertung(nil, für: titel)
        daten.merke(albumart: nil, fuer: "a")
        daten.merke(albumsterne: nil, fuer: "a")
        daten.entferne(daten.playlists[0].eintraege[0], aus: daten.playlists[0])
        let danach = Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage))
        #expect(danach.bewertung(für: titel) == nil)
        #expect(danach.gemerkteAlbumart("a") == nil)
        #expect(danach.gemerkteAlbumsterne("a") == nil)
        #expect(danach.playlists.map(\.eintraege) == [[]])

        danach.loesche(danach.playlists[0])
        #expect(try anzahl(GespeichertePlaylist.self, in: ablage) == 0)
        #expect(try anzahl(GespeicherterPlaylisteintrag.self, in: ablage) == 0)
    }

    @Test("Ein entfernter Titel bleibt weg, auch wenn ein anderes Gerät ihn ebenfalls angehängt hatte")
    func entfernterTitelBleibtWeg() throws {
        let ablage = temporaereAblage()
        defer { wegraeumen(ablage) }
        let titel = (1...3).map { (nummer: Int) in
            Titel(url: URL(fileURLWithPath: "/x/\(nummer).mp3"), pfad: "\(nummer).mp3", name: "Lied \(nummer)", kuenstler: "Band", album: "Platte", titelnummer: nummer, dauer: 180)
        }
        let id = Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage)).legePlaylistAn(name: "Liste", titel: titel).id
        try ausIcloud(ablage) { kontext in
            let playlist = try #require(try kontext.fetch(FetchDescriptor<GespeichertePlaylist>()).first)
            let nochmal = GespeicherterPlaylisteintrag()
            kontext.insert(nochmal)
            let kennung = Titelkennung(kuenstler: "Band", album: "Platte", titelnummer: 2, name: "Lied 2", dauer: 180.4)
            nochmal.uebernehmen(Playlisteintrag(kennung: kennung), stelle: 3)
            nochmal.playlist = playlist
        }
        let speicher = try SwiftDataSpeicher(ablage: ablage)
        let daten = Bibliotheksdaten(speicher: speicher)
        let liste = try #require(daten.playlist(id))
        let zeilen = daten.zeilen(in: liste, aus: titel)
        #expect(zeilen.map(\.titel.name) == ["Lied 1", "Lied 2", "Lied 3"])
        #expect(try anzahl(GespeicherterPlaylisteintrag.self, in: ablage) == 4)

        daten.entferne(zeilen[1].eintrag, aus: liste)

        speicher.sichereKopie()
        let danach = Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage))
        for stand in [daten, danach] {
            #expect(stand.titel(in: liste, aus: titel).map(\.name) == ["Lied 1", "Lied 3"])
        }
        #expect(try anzahl(GespeicherterPlaylisteintrag.self, in: ablage) == 2)
    }

    @Test("Umsortieren und Anhängen schreibt nur, was sich ändert; vorhandene Einträge bleiben dieselben Zeilen")
    func playlistZeilenBleiben() throws {
        let ablage = temporaereAblage()
        defer { wegraeumen(ablage) }
        let titel = (1...3).map { (nummer: Int) in
            Titel(url: URL(fileURLWithPath: "/x/\(nummer).mp3"), pfad: "\(nummer).mp3", name: "Lied \(nummer)", kuenstler: "Band", album: "Platte", titelnummer: nummer, dauer: 180)
        }
        let daten = Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage))
        let liste = daten.legePlaylistAn(name: "Liste", titel: Array(titel[0...1]))
        func zeilen() throws -> [String: Data] {
            let kontext = ModelContext(try SwiftDataSpeicher.container(ort: ablage, icloud: nil))
            let kodierer = JSONEncoder()
            kodierer.outputFormatting = .sortedKeys
            return Dictionary(uniqueKeysWithValues: try kontext.fetch(FetchDescriptor<GespeicherterPlaylisteintrag>()).map { ($0.name, try kodierer.encode($0.persistentModelID)) })
        }
        let vorher = try zeilen()

        daten.fuegeHinzu(titel[2], zu: liste)
        daten.ordne(liste, neu: daten.playlist(liste.id)!.eintraege.reversed())

        let nachher = try zeilen()
        #expect(nachher.count == 3)
        #expect(nachher["lied 1"] == vorher["lied 1"])
        #expect(nachher["lied 2"] == vorher["lied 2"])
        #expect(Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage)).playlists[0].eintraege.map(\.kennung.name) == ["lied 3", "lied 2", "lied 1"])
    }

    // MARK: - Ankommende Änderungen

    @Test("Was aus iCloud ankommt, erscheint ohne Neustart; eigenes Speichern löst nichts aus")
    func ankommend() async throws {
        let ablage = temporaereAblage()
        defer { wegraeumen(ablage) }
        let titel = Titel(url: URL(fileURLWithPath: "/x/1.mp3"), pfad: "1.mp3", name: "Lied", kuenstler: "Band", album: "Platte", titelnummer: 1, dauer: 180)
        let daten = Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage))
        // Zwischenspeicher füllen.
        #expect(daten.bewertung(für: titel) == nil)
        #expect(daten.gemerkteAlbumsterne("a") == nil)
        #expect(daten.position(für: buch) == nil)

        daten.merke(position: 5, zuletztGehoert: tag(1), für: buch)
        try await Task.sleep(for: .milliseconds(800))
        #expect(daten.abgleiche == 0)

        try ausIcloud(ablage) { kontext in
            gesichertesBuch(kontext)
            let bewertung = GespeicherteTiteldaten()
            kontext.insert(bewertung)
            bewertung.uebernehmen(Titeldaten(kennung: titel.kennung, bewertung: .gefaelltMir))
            let sterne = GespeicherteAlbumsterne()
            kontext.insert(sterne)
            sterne.albumID = "a"
            sterne.halbeSterne = 9
        }

        try await warte { daten.abgleiche > 0 }
        #expect(daten.position(für: buch) == 3000)
        #expect(daten.bewertung(für: titel) == .gefaelltMir)
        #expect(daten.gemerkteAlbumsterne("a") == 9)
    }

    @Test("Ein auf einem anderen Gerät gelöschtes Buch verschwindet auch hier und kommt nicht aus der Kopie zurück")
    func fremdGeloescht() async throws {
        let ablage = temporaereAblage()
        defer { wegraeumen(ablage) }
        let speicher = try SwiftDataSpeicher(ablage: ablage)
        let daten = Bibliotheksdaten(speicher: speicher)
        daten.merke(position: 5, zuletztGehoert: tag(1), für: buch)
        speicher.sichereKopie()

        try ausIcloud(ablage) { kontext in
            for zeile in try kontext.fetch(FetchDescriptor<GespeicherteBuchdaten>()) { kontext.delete(zeile) }
        }

        try await warte { daten.abgleiche > 0 }
        #expect(daten.position(für: buch) == nil)
        #expect(Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage)).position(für: buch) == nil)
    }

    // MARK: - Abmelden von iCloud

    @Test("Leert iOS den Speicher beim Abmelden, kommt alles aus der lokalen Kopie zurück", arguments: [true, false])
    func abgemeldet(waehrendDerAppLaeuft: Bool) async throws {
        let ablage = temporaereAblage()
        defer { wegraeumen(ablage) }
        try FileManager.default.copyItem(
            at: Bundle.module.resourceURL!.appendingPathComponent("Fixtures/Speicher/Version-1.0.store"), to: ablage
        )
        var speicher: SwiftDataSpeicher? = try SwiftDataSpeicher(ablage: ablage)
        var daten: Bibliotheksdaten? = Bibliotheksdaten(speicher: speicher!)
        daten!.merke(position: 2000, zuletztGehoert: tag(30000), für: buch)
        speicher!.sichereKopie()
        if waehrendDerAppLaeuft {
            try leeren(ablage)
            try await warte { daten!.abgleiche > 0 }
        } else {
            daten = nil
            speicher = nil
            try leeren(ablage)
            daten = Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage))
        }

        #expect(daten!.position(für: buch) == 2000)
        #expect(daten!.lesezeichen(für: buch).map(\.position) == [100, 900])
        #expect(daten!.korrigiert(buch).name == "Weg (neu)")
        #expect(daten!.playlists.map(\.name) == ["Unterwegs"])
        #expect(daten!.playlists.first?.eintraege.count == 2)
        #expect(daten!.erscheinungsbild == .dunkel)
        #expect(daten!.ueberblenden == 4)
        #expect(daten!.titel(mit: .gefaelltMir, aus: [Titel(url: URL(fileURLWithPath: "/x/1.mp3"), pfad: "A/1.mp3", name: "Lied 1", kuenstler: "Band", album: "Platte", titelnummer: 1, dauer: 180)]).count == 1)
    }

    /// Ein Speicher aus 1.0 mit fertiger lokaler Kopie.
    private func bestand(_ ablage: URL) throws -> (SwiftDataSpeicher, Bibliotheksdaten) {
        try FileManager.default.copyItem(
            at: Bundle.module.resourceURL!.appendingPathComponent("Fixtures/Speicher/Version-1.0.store"), to: ablage
        )
        let speicher = try SwiftDataSpeicher(ablage: ablage)
        return (speicher, Bibliotheksdaten(speicher: speicher))
    }

    @Test("Wird gleich nach dem Leeren etwas gespeichert, ist trotzdem nichts verloren")
    func sofortNachDemLeerenGespeichert() throws {
        let ablage = temporaereAblage()
        defer { wegraeumen(ablage) }
        let (speicher, daten) = try bestand(ablage)
        try leeren(ablage)

        daten.merke(letzterModus: .musik)
        daten.merke(position: 1300, zuletztGehoert: tag(30000), für: buch)
        speicher.sichereKopie()

        let danach = Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage))
        for stand in [daten, danach] {
            #expect(stand.letzterModus == .musik)
            #expect(stand.erscheinungsbild == .dunkel)
            #expect(stand.position(für: buch) == 1300)
            #expect(stand.lesezeichen(für: buch).count == 2)
            #expect(stand.playlists.count == 1)
        }
    }

    @Test("Leert iOS in mehreren Schritten, bleibt die Kopie unberührt, bis alles weg ist")
    func leerenInSchritten() async throws {
        let ablage = temporaereAblage()
        defer { wegraeumen(ablage) }
        let (speicher, daten) = try bestand(ablage)

        try ausIcloud(ablage) { kontext in
            for zeile in try kontext.fetch(FetchDescriptor<GespeicherteBuchdaten>()) { kontext.delete(zeile) }
        }
        speicher.sichereKopie()
        try await warte { daten.abgleiche > 0 }
        speicher.sichereKopie()
        try leeren(ablage)

        try await warte { daten.position(für: buch) == 1234 }
        #expect(daten.playlists.count == 1)
    }

    @Test("Leert iOS zuerst die Einstellungen und erst danach den Rest, kommt trotzdem alles zurück")
    func leerenBeginntMitEinstellungen() async throws {
        let ablage = temporaereAblage()
        defer { wegraeumen(ablage) }
        let (speicher, daten) = try bestand(ablage)

        try ausIcloud(ablage) { kontext in
            for zeile in try kontext.fetch(FetchDescriptor<GespeicherteEinstellungen>()) { kontext.delete(zeile) }
        }
        try await warte { daten.abgleiche == 1 }
        try ausIcloud(ablage) { kontext in
            for zeile in try kontext.fetch(FetchDescriptor<GespeicherteBuchdaten>()) { kontext.delete(zeile) }
            for zeile in try kontext.fetch(FetchDescriptor<GespeichertePlaylist>()) { kontext.delete(zeile) }
        }
        try await warte { daten.abgleiche == 2 }
        speicher.sichereKopie()

        let danach = Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage))
        for stand in [daten, danach] {
            #expect(stand.position(für: buch) == 1234)
            #expect(stand.lesezeichen(für: buch).count == 2)
            #expect(stand.playlists.first?.eintraege.count == 2)
        }
    }

    @Test("Endet die App mitten im Leeren, wird beim nächsten Start ergänzt")
    func leerenUeberNeustart() throws {
        let ablage = temporaereAblage()
        defer { wegraeumen(ablage) }
        do { _ = try bestand(ablage) }
        try ausIcloud(ablage) { kontext in
            for zeile in try kontext.fetch(FetchDescriptor<GespeicherteEinstellungen>()) { kontext.delete(zeile) }
        }
        do { _ = try SwiftDataSpeicher(ablage: ablage) }
        try ausIcloud(ablage) { kontext in
            for zeile in try kontext.fetch(FetchDescriptor<GespeichertesLesezeichen>()) { kontext.delete(zeile) }
            for zeile in try kontext.fetch(FetchDescriptor<GespeicherterPlaylisteintrag>()) { kontext.delete(zeile) }
            for zeile in try kontext.fetch(FetchDescriptor<GespeicherteAlbumsterne>()) { kontext.delete(zeile) }
        }

        let danach = Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage))
        #expect(danach.lesezeichen(für: buch).count == 2)
        #expect(danach.playlists.count == 1)
        #expect(danach.playlists.first?.eintraege.count == 2)
        #expect(try anzahl(GespeicherteAlbumsterne.self, in: ablage) == 1)
    }

    @Test("Was der Mensch gleich nach dem Zurückholen löscht oder hört, bleibt so, auch wenn iOS weiter leert")
    func aenderungWaehrendDesLeerens() async throws {
        let ablage = temporaereAblage()
        defer { wegraeumen(ablage) }
        let (_, daten) = try bestand(ablage)
        try ausIcloud(ablage) { kontext in
            for zeile in try kontext.fetch(FetchDescriptor<GespeicherteEinstellungen>()) { kontext.delete(zeile) }
        }
        try await warte { daten.abgleiche == 1 }

        daten.loesche(daten.playlists[0])
        daten.merke(position: 1300, zuletztGehoert: tag(30000), für: buch)
        try ausIcloud(ablage) { kontext in
            for zeile in try kontext.fetch(FetchDescriptor<GespeicherteBuchdaten>()) { kontext.delete(zeile) }
        }
        try await warte { daten.abgleiche == 2 }

        let danach = Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage))
        for stand in [daten, danach] {
            #expect(stand.position(für: buch) == 1300)
            #expect(stand.lesezeichen(für: buch).count == 2)
            #expect(stand.playlists.isEmpty)
        }
    }

    @Test("Lässt sich die Kopie nicht schreiben, etwa bei vollem iPhone, bleibt iCloud aus")
    func ohneKopieKeinIcloud() throws {
        let ablage = temporaereAblage()
        defer { wegraeumen(ablage) }
        try FileManager.default.createDirectory(at: ablage.appendingPathExtension("kopie"), withIntermediateDirectories: false)

        let speicher = try SwiftDataSpeicher(ablage: ablage, icloud: "iCloud.test")
        let daten = Bibliotheksdaten(speicher: speicher)
        daten.merke(position: 100, zuletztGehoert: tag(1), für: buch)

        #expect(!speicher.mitIcloud)
        #expect(daten.position(für: buch) == 100)
    }

    // MARK: - Modell

    @Test("Das Modell erfüllt, was CloudKit verlangt")
    func modell() {
        let schema = Schema(SwiftDataSpeicher.modelle)
        for tabelle in schema.entities {
            #expect(tabelle.uniquenessConstraints.isEmpty)
            for feld in tabelle.attributes {
                #expect(feld.isOptional || feld.defaultValue != nil, "\(tabelle.name).\(feld.name)")
                #expect(!feld.isUnique)
            }
            for beziehung in tabelle.relationships {
                #expect(beziehung.isOptional, "\(tabelle.name).\(beziehung.name)")
                #expect(beziehung.inverseName != nil, "\(tabelle.name).\(beziehung.name)")
            }
        }
    }
}
