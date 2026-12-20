import Foundation
import SwiftData

/// Buch- und Titeldaten, Playlists und Einstellungen in SwiftData. Das Modell ist CloudKit-tauglich (alle Felder mit Standardwert, keine
/// Eindeutigkeits-Regel), damit der spätere iCloud-Sync ohne Umbau kommt.
@MainActor
public final class SwiftDataSpeicher: BuchdatenSpeicher {
    private let kontext: ModelContext
    /// Titeldaten liest jede Titelzeile; daher einmal geholt und erst nach dem Speichern neu.
    private var titelzwischenspeicher: [Titeldaten]?
    /// Liest jede Albenliste; daher einmal geholt und erst nach dem Speichern neu.
    private var albumartzwischenspeicher: [String: Albumart]?
    /// Liest jede Albenansicht; daher einmal geholt und erst nach dem Speichern neu.
    private var albumsternezwischenspeicher: [String: Int]?

    /// `ablage`: Datei der Datenbank; ohne Angabe der Standardort der App.
    public init(ablage: URL? = nil) throws {
        let konfiguration = ablage.map { ModelConfiguration(url: $0) } ?? ModelConfiguration()
        let container = try ModelContainer(
            for: GespeicherteBuchdaten.self, GespeichertesLesezeichen.self, GespeicherteEinstellungen.self,
            GespeicherteTiteldaten.self, GespeichertePlaylist.self, GespeicherterPlaylisteintrag.self,
            GespeicherteAlbumart.self, GespeicherteAlbumsterne.self,
            configurations: konfiguration)
        kontext = ModelContext(container)
    }

    public func alleBuchdaten() -> [Buchdaten] {
        eintraege().map(\.buchdaten)
    }

    public func speichere(_ daten: Buchdaten, statt alt: Buchkennung?) {
        let eintrag = alt.flatMap { alt in eintraege().first { $0.buchdaten.kennung == alt } }
            ?? {
                let neu = GespeicherteBuchdaten()
                kontext.insert(neu)
                return neu
            }()
        eintrag.uebernehmen(daten)
        uebernehmeLesezeichen(daten.lesezeichen, in: eintrag)
        do {
            try kontext.save()
        } catch {
            print("Buchdaten konnten nicht gespeichert werden: \(error)")
        }
    }

    public func loescheBuchdaten(_ kennung: Buchkennung) {
        // Die Lesezeichen gehen über die Kaskade der Beziehung mit.
        for eintrag in eintraege() where eintrag.buchdaten.kennung == kennung {
            kontext.delete(eintrag)
        }
        sichern("Buchdaten")
    }

    public func letzterModus() -> Modus? {
        einstellungen()?.letzterModus.flatMap(Modus.init(rawValue:))
    }

    public func speichere(letzterModus: Modus) {
        einstellungenOderNeu().letzterModus = letzterModus.rawValue
        sichern("Letzter Modus")
    }

    public func darstellung() -> Darstellung {
        guard let eintrag = einstellungen() else { return .standard }
        return Darstellung(
            erscheinungsbild: eintrag.erscheinungsbild.flatMap(Erscheinungsbild.init(rawValue:)) ?? .system,
            akzentfarbe: eintrag.akzentfarbe.flatMap(Akzentfarbe.init(gespeichert:)) ?? .standard
        )
    }

    public func speichere(darstellung: Darstellung) {
        let eintrag = einstellungenOderNeu()
        eintrag.erscheinungsbild = darstellung.erscheinungsbild.rawValue
        eintrag.akzentfarbe = darstellung.akzentfarbe.gespeichert
        sichern("Darstellung")
    }

    public func ueberblenden() -> Int? {
        einstellungen()?.ueberblenden
    }

    public func speichere(ueberblenden: Int) {
        einstellungenOderNeu().ueberblenden = ueberblenden
        sichern("Überblenden")
    }

    public func alleTiteldaten() -> [Titeldaten] {
        if let titelzwischenspeicher { return titelzwischenspeicher }
        let alle = titeleintraege().map(\.titeldaten)
        titelzwischenspeicher = alle
        return alle
    }

    public func speichere(_ daten: Titeldaten, statt alt: Titelkennung?) {
        let eintrag = alt.flatMap { alt in titeleintraege().first { $0.titeldaten.kennung == alt } }
            ?? {
                let neu = GespeicherteTiteldaten()
                kontext.insert(neu)
                return neu
            }()
        eintrag.uebernehmen(daten)
        titelzwischenspeicher = nil
        do {
            try kontext.save()
        } catch {
            print("Titeldaten konnten nicht gespeichert werden: \(error)")
        }
    }

    public func loescheTiteldaten(_ kennung: Titelkennung) {
        for eintrag in titeleintraege() where eintrag.titeldaten.kennung == kennung {
            kontext.delete(eintrag)
        }
        titelzwischenspeicher = nil
        sichern("Titeldaten")
    }

    public func allePlaylists() -> [Playlist] {
        playlisteintraege().compactMap(\.playlist)
    }

    public func speichere(_ playlist: Playlist) {
        let eintrag = playlisteintraege().first { $0.kennung == playlist.id.uuidString }
            ?? {
                let neu = GespeichertePlaylist()
                kontext.insert(neu)
                return neu
            }()
        eintrag.uebernehmen(playlist)
        // Einträge neu schreiben: so stimmt die Reihenfolge (`stelle`) ohne Abgleich.
        for alt in eintrag.eintraege ?? [] { kontext.delete(alt) }
        for (stelle, neu) in playlist.eintraege.enumerated() {
            let gespeichert = GespeicherterPlaylisteintrag()
            gespeichert.uebernehmen(neu, stelle: stelle)
            kontext.insert(gespeichert)
            gespeichert.playlist = eintrag
        }
        sichern("Playlist")
    }

    public func loeschePlaylist(_ id: UUID) {
        for eintrag in playlisteintraege() where eintrag.kennung == id.uuidString {
            kontext.delete(eintrag)
        }
        sichern("Playlist")
    }

    public func albumarten() -> [String: Albumart] {
        if let albumartzwischenspeicher { return albumartzwischenspeicher }
        let alle = Dictionary(
            albumarteintraege().compactMap { eintrag in Albumart(rawValue: eintrag.art).map { (eintrag.albumID, $0) } },
            uniquingKeysWith: { erste, _ in erste }
        )
        albumartzwischenspeicher = alle
        return alle
    }

    public func speichere(albumart: Albumart?, fuer albumID: String) {
        for eintrag in albumarteintraege() where eintrag.albumID == albumID {
            kontext.delete(eintrag)
        }
        if let albumart {
            let neu = GespeicherteAlbumart()
            neu.albumID = albumID
            neu.art = albumart.rawValue
            kontext.insert(neu)
        }
        albumartzwischenspeicher = nil
        sichern("Albumart")
    }

    public func albumsterne() -> [String: Int] {
        if let albumsternezwischenspeicher { return albumsternezwischenspeicher }
        let alle = Dictionary(
            albumsterneeintraege().map { ($0.albumID, $0.halbeSterne) }, uniquingKeysWith: { erste, _ in erste }
        )
        albumsternezwischenspeicher = alle
        return alle
    }

    public func speichere(albumsterne: Int?, fuer albumID: String) {
        for eintrag in albumsterneeintraege() where eintrag.albumID == albumID {
            kontext.delete(eintrag)
        }
        if let albumsterne {
            let neu = GespeicherteAlbumsterne()
            neu.albumID = albumID
            neu.halbeSterne = albumsterne
            kontext.insert(neu)
        }
        albumsternezwischenspeicher = nil
        sichern("Albumsterne")
    }

    private func albumsterneeintraege() -> [GespeicherteAlbumsterne] {
        (try? kontext.fetch(FetchDescriptor<GespeicherteAlbumsterne>())) ?? []
    }

    private func albumarteintraege() -> [GespeicherteAlbumart] {
        (try? kontext.fetch(FetchDescriptor<GespeicherteAlbumart>())) ?? []
    }

    private func sichern(_ was: String) {
        do {
            try kontext.save()
        } catch {
            print("\(was) konnte nicht gespeichert werden: \(error)")
        }
    }

    private func playlisteintraege() -> [GespeichertePlaylist] {
        (try? kontext.fetch(FetchDescriptor<GespeichertePlaylist>())) ?? []
    }

    private func titeleintraege() -> [GespeicherteTiteldaten] {
        (try? kontext.fetch(FetchDescriptor<GespeicherteTiteldaten>())) ?? []
    }

    /// Der eine Eintrag für Einstellungen; ohne Eindeutigkeits-Regel gilt der erste.
    private func einstellungen() -> GespeicherteEinstellungen? {
        (try? kontext.fetch(FetchDescriptor<GespeicherteEinstellungen>()))?.first
    }

    /// Der eine Eintrag für Einstellungen; legt ihn an, wenn es noch keinen gibt. Alle Einstellungen
    /// gehen hier durch, damit es bei einem Eintrag bleibt.
    private func einstellungenOderNeu() -> GespeicherteEinstellungen {
        if let eintrag = einstellungen() { return eintrag }
        let neu = GespeicherteEinstellungen()
        kontext.insert(neu)
        return neu
    }

    /// Gleicht die Lesezeichen des Eintrags mit `lesezeichen` ab: entfernte löschen, geänderte
    /// übernehmen, neue anlegen.
    private func uebernehmeLesezeichen(_ lesezeichen: [Lesezeichen], in eintrag: GespeicherteBuchdaten) {
        let gewollt = Dictionary(lesezeichen.map { ($0.id.uuidString, $0) }, uniquingKeysWith: { erstes, _ in erstes })
        var vorhanden: Set<String> = []
        for gespeichert in eintrag.lesezeichen ?? [] {
            if let neu = gewollt[gespeichert.kennung] {
                gespeichert.uebernehmen(neu)
                vorhanden.insert(gespeichert.kennung)
            } else {
                kontext.delete(gespeichert)
            }
        }
        for neu in lesezeichen where !vorhanden.contains(neu.id.uuidString) {
            let gespeichert = GespeichertesLesezeichen()
            gespeichert.uebernehmen(neu)
            kontext.insert(gespeichert)
            gespeichert.buch = eintrag
        }
    }

    private func eintraege() -> [GespeicherteBuchdaten] {
        (try? kontext.fetch(FetchDescriptor<GespeicherteBuchdaten>())) ?? []
    }
}

@Model
final class GespeicherteBuchdaten {
    /// Normalisierter Originalname (`Buchkennung.name`).
    var name: String = ""
    var dauer: Double = 0
    var position: Double = 0
    var tempo: Double = 1
    var zuletztGehoert: Date?
    /// `Buchstatus.rawValue`; nil bei Daten von vor dem Status.
    var status: String?
    /// Korrektur des Namens; nil: Originalname.
    var korrigierterName: String?
    /// Korrektur des Autors; nil: Autor aus der Datei.
    var korrigierterAutor: String?
    /// Korrektur der Serie; nil: keine Korrektur (es sei denn `ohneSerie`).
    var korrigierteSerie: String?
    /// Ausdrücklich aus jeder Serie genommen, auch wenn Tag oder Ordner eine nennen.
    var ohneSerie: Bool = false
    /// Korrektur der Stelle in der Serie.
    var korrigierterTeil: Double?
    /// Deine Sterne in halben Schritten; nil ohne Wertung.
    var halbeSterne: Int?
    /// Optional und ohne Eindeutigkeit, wie CloudKit es verlangt.
    @Relationship(deleteRule: .cascade, inverse: \GespeichertesLesezeichen.buch)
    var lesezeichen: [GespeichertesLesezeichen]? = []

    init() {}

    var buchdaten: Buchdaten {
        Buchdaten(
            kennung: Buchkennung(normalisiertemNamen: name, dauer: dauer), position: position, tempo: tempo,
            zuletztGehoert: zuletztGehoert, lesezeichen: (lesezeichen ?? []).compactMap(\.lesezeichen),
            status: status.flatMap(Buchstatus.init(rawValue:)),
            korrektur: Buchkorrektur(
                name: korrigierterName,
                autor: korrigierterAutor,
                serie: ohneSerie ? .keine : korrigierteSerie.map(Serienzuordnung.serie),
                teil: korrigierterTeil
            ),
            halbeSterne: halbeSterne
        )
    }

    func uebernehmen(_ daten: Buchdaten) {
        name = daten.kennung.name
        dauer = daten.kennung.dauer
        position = daten.position
        tempo = daten.tempo
        zuletztGehoert = daten.zuletztGehoert
        status = daten.status?.rawValue
        korrigierterName = daten.korrektur.name
        korrigierterAutor = daten.korrektur.autor
        switch daten.korrektur.serie {
        case nil:
            korrigierteSerie = nil
            ohneSerie = false
        case .keine:
            korrigierteSerie = nil
            ohneSerie = true
        case let .serie(name):
            korrigierteSerie = name
            ohneSerie = false
        }
        korrigierterTeil = daten.korrektur.teil
        halbeSterne = daten.halbeSterne
    }
}

@Model
final class GespeichertesLesezeichen {
    /// `Lesezeichen.id` als Text.
    var kennung: String = ""
    var position: Double = 0
    var notiz: String?
    var erstellt: Date = Date.distantPast
    var buch: GespeicherteBuchdaten?

    init() {}

    var lesezeichen: Lesezeichen? {
        guard let id = UUID(uuidString: kennung) else { return nil }
        return Lesezeichen(id: id, position: position, notiz: notiz, erstellt: erstellt)
    }

    func uebernehmen(_ lesezeichen: Lesezeichen) {
        kennung = lesezeichen.id.uuidString
        position = lesezeichen.position
        notiz = lesezeichen.notiz
        erstellt = lesezeichen.erstellt
    }
}

/// Was die App je Musiktitel merkt; die Felder bilden die `Titelkennung`, schon normalisiert.
@Model
final class GespeicherteTiteldaten {
    var kuenstler: String = ""
    var album: String = ""
    var titelnummer: Int?
    var name: String = ""
    var dauer: Double = 0
    /// `Bewertung.rawValue`; nil: neutral.
    var bewertung: String?

    init() {}

    var titeldaten: Titeldaten {
        Titeldaten(
            kennung: Titelkennung(kuenstler: kuenstler, album: album, titelnummer: titelnummer, name: name, dauer: dauer),
            bewertung: bewertung.flatMap(Bewertung.init(rawValue:))
        )
    }

    func uebernehmen(_ daten: Titeldaten) {
        kuenstler = daten.kennung.kuenstler
        album = daten.kennung.album
        titelnummer = daten.kennung.titelnummer
        name = daten.kennung.name
        dauer = daten.kennung.dauer
        bewertung = daten.bewertung?.rawValue
    }
}

/// Eine eigene Playlist; die Einträge tragen ihre Stelle, weil Beziehungen keine Reihenfolge haben.
@Model
final class GespeichertePlaylist {
    /// `Playlist.id` als Text.
    var kennung: String = ""
    var name: String = ""
    var ausM3u: Bool = false
    var erstellt: Date = Date.distantPast
    @Relationship(deleteRule: .cascade, inverse: \GespeicherterPlaylisteintrag.playlist)
    var eintraege: [GespeicherterPlaylisteintrag]? = []

    init() {}

    var playlist: Playlist? {
        guard let id = UUID(uuidString: kennung) else { return nil }
        let sortiert = (eintraege ?? []).sorted { $0.stelle < $1.stelle }
        return Playlist(id: id, name: name, eintraege: sortiert.compactMap(\.eintrag), ausM3u: ausM3u, erstellt: erstellt)
    }

    func uebernehmen(_ playlist: Playlist) {
        kennung = playlist.id.uuidString
        name = playlist.name
        ausM3u = playlist.ausM3u
        erstellt = playlist.erstellt
    }
}

/// Ein Titel in einer Playlist; die Felder bilden die `Titelkennung`, schon normalisiert.
@Model
final class GespeicherterPlaylisteintrag {
    /// `Playlisteintrag.id` als Text.
    var kennung: String = ""
    var stelle: Int = 0
    var kuenstler: String = ""
    var album: String = ""
    var titelnummer: Int?
    var name: String = ""
    var dauer: Double = 0
    var playlist: GespeichertePlaylist?

    init() {}

    var eintrag: Playlisteintrag? {
        guard let id = UUID(uuidString: kennung) else { return nil }
        return Playlisteintrag(
            id: id,
            kennung: Titelkennung(kuenstler: kuenstler, album: album, titelnummer: titelnummer, name: name, dauer: dauer)
        )
    }

    func uebernehmen(_ eintrag: Playlisteintrag, stelle: Int) {
        kennung = eintrag.id.uuidString
        self.stelle = stelle
        kuenstler = eintrag.kennung.kuenstler
        album = eintrag.kennung.album
        titelnummer = eintrag.kennung.titelnummer
        name = eintrag.kennung.name
        dauer = eintrag.kennung.dauer
    }
}

/// Was die App über Bücher hinaus merkt. Es gibt einen Eintrag; Felder optional für CloudKit.
@Model
final class GespeicherteEinstellungen {
    /// `Modus.rawValue`.
    var letzterModus: String?
    /// `Erscheinungsbild.rawValue`; nil: System.
    var erscheinungsbild: String?
    /// Name des Vorschlags (`Akzentvorschlag.rawValue`) oder eigene Farbe als `#RRGGBB`; nil: Orange.
    var akzentfarbe: String?
    /// Überblenden zwischen Musiktiteln in Sekunden; nil: aus.
    var ueberblenden: Int?

    init() {}
}

/// Deine Wahl Single oder Album für ein Album.
@Model
final class GespeicherteAlbumart {
    /// `Album.id`: normalisierter Albumkünstler und Albumname.
    var albumID: String = ""
    /// `Albumart.rawValue`.
    var art: String = ""

    init() {}
}

/// Deine Sterne für ein Album.
@Model
final class GespeicherteAlbumsterne {
    /// `Album.id`: normalisierter Albumkünstler und Albumname.
    var albumID: String = ""
    /// Halbe Sterne, 1…10.
    var halbeSterne: Int = 0

    init() {}
}
