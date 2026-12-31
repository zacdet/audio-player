import CoreData
import Foundation
import SwiftData

/// Buch- und Titeldaten, Playlists und Einstellungen in SwiftData, auf Wunsch zusätzlich in der privaten
/// iCloud-Datenbank gesichert (#116, ADR 0002).
///
/// CloudKit kennt keine Eindeutigkeit: Zu einem Buch kann es mehrere Einträge geben, etwa einen von vor
/// und einen von nach einer Neuinstallation. Gelesen wird deshalb immer zusammengeführt
/// (`Zusammenfuehrung.swift`), und eine Änderung schreibt alle Doppelten gleich. Von selbst gelöscht wird
/// keiner, nur auf Wunsch des Menschen, dann alle. Einstellungen haben je Installation eine Zeile, und
/// jede schreibt nur ihre eigene.
@MainActor
public final class SwiftDataSpeicher: BuchdatenSpeicher {
    nonisolated static let modelle: [any PersistentModel.Type] = [
        GespeicherteBuchdaten.self, GespeichertesLesezeichen.self, GespeicherteEinstellungen.self,
        GespeicherteTiteldaten.self, GespeichertePlaylist.self, GespeicherterPlaylisteintrag.self,
        GespeicherteAlbumart.self, GespeicherteAlbumsterne.self,
    ]
    /// Kennzeichnet eigene Änderungen in der Historie des Speichers; alles andere kommt aus iCloud.
    private static let verfasser = "Lauscher"

    public var beiAbgleich: (() -> Void)?

    private let ort: URL
    private let uhr: any Uhr
    private var container: ModelContainer
    private var kontext: ModelContext
    /// Diese Installation; ihre Zeile in den Einstellungen löscht die App nie. Fehlt sie, hat iOS den
    /// Speicher geleert.
    private let geraet: String
    /// Bis wohin die Historie des Speichers schon berücksichtigt ist.
    private var gesehen: DefaultHistoryToken?
    private var beobachter: (any NSObjectProtocol)?
    private var pruefungGeplant = false
    private var kopieGeplant = false
    /// Wann zuletzt etwas aus iCloud kam; solange dort noch gearbeitet wird, bleibt die lokale Kopie stehen.
    private var letzterAbgleich: ContinuousClock.Instant?
    private static let ruhe = Duration.seconds(10)
    /// Gesetzt, solange nach dem Zurückholen noch etwas verschwinden kann: der vollständige Stand.
    private var offeneKopie: Bibliothekskopie?
    /// Ob `beiAbgleich` noch aussteht.
    private var ungemeldet = false

    /// Titeldaten liest jede Titelzeile; daher einmal geholt und erst nach dem Speichern neu.
    private var titelzwischenspeicher: [Titeldaten]?
    /// Liest jede Albenliste; daher einmal geholt und erst nach dem Speichern neu.
    private var albumartzwischenspeicher: [String: Albumart]?
    /// Liest jede Albenansicht; daher einmal geholt und erst nach dem Speichern neu.
    private var albumsternezwischenspeicher: [String: Int]?

    /// `ablage`: Datei der Datenbank; ohne Angabe der Standardort der App.
    /// `icloud`: Kennung des CloudKit-Containers; ohne Angabe bleibt alles auf dem Gerät. Nur angeben,
    /// wenn die App dafür signiert ist: Ohne Berechtigung bricht CloudKit die App ab, statt einen Fehler
    /// zu werfen. Ohne Anmeldung, ohne Netz oder bei vollem iCloud-Speicher arbeitet der Speicher lokal
    /// weiter und holt den Abgleich später nach.
    public init(ablage: URL? = nil, icloud: String? = nil, uhr: any Uhr = Systemuhr()) throws {
        ort = ablage ?? ModelConfiguration(cloudKitDatabase: .none).url
        self.uhr = uhr
        let kopie = Bibliothekskopie.gelesen(von: Self.kopiedatei(zu: ort))
        geraet = kopie?.geraet ?? UUID().uuidString

        // Vor dem allerersten Abgleich ist der Speicher (etwa aus 1.0) das einzige Exemplar: erst lokal
        // öffnen und die Kopie schreiben, dann iCloud dazunehmen.
        let gleichMitIcloud = icloud != nil && kopie != nil
        container = try Self.container(ort: ort, icloudFallsMoeglich: gleichMitIcloud ? icloud : nil)
        kontext = Self.kontext(container)
        // Vor allem anderen: Was iCloud ab hier ändert, auch während des Starts, fällt bei der Prüfung auf.
        gesehen = letzteTransaktion()
        beobachten()
        // Endete die App mitten im Zurückholen, geht es hier weiter.
        if let kopie, kopie.offen == true { wiederherstellen(aus: kopie) }
        nachziehen()
        sichereKopie()
        // Ließ sich die Kopie nicht schreiben, etwa bei vollem iPhone, bleibt es bis zum nächsten Start lokal.
        if let icloud, !gleichMitIcloud, Bibliothekskopie.gelesen(von: Self.kopiedatei(zu: ort)) != nil {
            container = try Self.container(ort: ort, icloudFallsMoeglich: icloud)
            kontext = Self.kontext(container)
        }
        pruefungPlanen()
    }

    /// Ob dieser Speicher gerade mit iCloud abgeglichen wird; für Tests.
    var mitIcloud: Bool { container.configurations.contains { $0.cloudKitContainerIdentifier != nil } }

    isolated deinit {
        if let beobachter { NotificationCenter.default.removeObserver(beobachter) }
    }

    static func container(ort: URL, icloud: String?) throws -> ModelContainer {
        try ModelContainer(
            for: Schema(modelle),
            configurations: ModelConfiguration(url: ort, cloudKitDatabase: icloud.map { .private($0) } ?? .none)
        )
    }

    private static func container(ort: URL, icloudFallsMoeglich icloud: String?) throws -> ModelContainer {
        do {
            return try container(ort: ort, icloud: icloud)
        } catch where icloud != nil {
            print("Ohne iCloud-Sicherung, sie ließ sich nicht öffnen: \(error)")
            return try container(ort: ort, icloud: nil)
        }
    }

    private static func kontext(_ container: ModelContainer) -> ModelContext {
        let kontext = ModelContext(container)
        kontext.author = verfasser
        return kontext
    }

    // MARK: - Bücher

    public func alleBuchdaten() -> [Buchdaten] {
        buchgruppen().map(\.daten)
    }

    public func speichere(_ daten: Buchdaten, statt alte: [Buchkennung]) {
        nachziehen()
        let gruppen = buchgruppen().filter { alte.contains($0.daten.kennung) }
        var zeilen = gruppen.flatMap(\.zeilen)
        // Die Stelle ändert sich beim Hören alle paar Sekunden und trägt ihre Zeit in `zuletztGehoert`.
        let nurGehoert = gruppen.count == 1 && gruppen[0].daten.gleichtVonHand(daten)
        if zeilen.isEmpty { zeilen = [neueZeile(GespeicherteBuchdaten())] }
        for zeile in zeilen {
            zeile.uebernehmen(daten)
            if !nurGehoert { zeile.geaendert = uhr.jetzt }
        }
        uebernehmeLesezeichen(daten.lesezeichen, in: zeilen)
        sichern("Buchdaten")
    }

    /// Ändert nur die Kennung: Danach sind es Doppelte desselben Buchs, und jede Angabe behält ihre Zeit.
    public func schlage(_ frueher: Buchkennung, zu heute: Buchkennung) {
        nachziehen()
        for zeile in buchgruppen().filter({ $0.daten.kennung == frueher }).flatMap(\.zeilen) {
            zeile.setze(\.name, heute.name)
            zeile.setze(\.dauer, heute.dauer)
        }
        sichern("Buchdaten")
    }

    public func loescheBuchdaten(_ kennung: Buchkennung) {
        nachziehen()
        // Die Lesezeichen gehen über die Kaskade der Beziehung mit.
        for gruppe in buchgruppen() where gruppe.daten.kennung == kennung {
            gruppe.zeilen.forEach(kontext.delete)
        }
        sichern("Buchdaten")
    }

    private func buchgruppen() -> [(daten: Buchdaten, zeilen: [GespeicherteBuchdaten])] {
        gruppiert(alle(GespeicherteBuchdaten.self), toleranz: Buchkennung.toleranz) { ($0.name, $0.dauer) }
            .map { zeilen in (Buchdaten.zusammengefuehrt(zeilen.map { Fassung($0.buchdaten, geaendert: $0.geaendert) }), zeilen) }
    }

    /// Gleicht die Lesezeichen der Einträge eines Buchs mit `lesezeichen` ab: entfernte löschen,
    /// geänderte übernehmen, neue anlegen.
    private func uebernehmeLesezeichen(_ lesezeichen: [Lesezeichen], in zeilen: [GespeicherteBuchdaten]) {
        let gewollt = Dictionary(lesezeichen.map { ($0.id.uuidString, $0) }, uniquingKeysWith: { erstes, _ in erstes })
        var vorhanden: Set<String> = []
        for gespeichert in zeilen.flatMap({ $0.lesezeichen ?? [] }) {
            if let neu = gewollt[gespeichert.kennung] {
                gespeichert.uebernehmen(neu)
                vorhanden.insert(gespeichert.kennung)
            } else {
                kontext.delete(gespeichert)
            }
        }
        for neu in lesezeichen where vorhanden.insert(neu.id.uuidString).inserted {
            let gespeichert = neueZeile(GespeichertesLesezeichen())
            gespeichert.uebernehmen(neu)
            gespeichert.buch = zeilen[0]
        }
    }

    // MARK: - Einstellungen

    public func letzterModus() -> Modus? {
        einstellungen().letzterModus.flatMap { Modus(rawValue: $0.inhalt) }
    }

    public func speichere(letzterModus: Modus) {
        waehle(\.letzterModus, letzterModus.rawValue)
    }

    public func darstellung() -> Darstellung {
        let werte = einstellungen()
        return Darstellung(
            erscheinungsbild: werte.erscheinungsbild.flatMap { Erscheinungsbild(rawValue: $0.inhalt) } ?? .system,
            akzentfarbe: werte.akzentfarbe.flatMap { Akzentfarbe(gespeichert: $0.inhalt) } ?? .standard
        )
    }

    /// Merkt nur, was sich ändert: Wer die Farbe wählt, hat das Erscheinungsbild nicht gewählt, und es
    /// soll keins aus der Sicherung verdecken.
    public func speichere(darstellung: Darstellung) {
        let bisher = self.darstellung()
        if darstellung.erscheinungsbild != bisher.erscheinungsbild { waehle(\.erscheinungsbild, darstellung.erscheinungsbild.rawValue) }
        if darstellung.akzentfarbe != bisher.akzentfarbe { waehle(\.akzentfarbe, darstellung.akzentfarbe.gespeichert) }
    }

    public func ueberblenden() -> Int? {
        einstellungen().ueberblenden?.inhalt
    }

    public func speichere(ueberblenden: Int) {
        waehle(\.ueberblenden, ueberblenden)
    }

    private func einstellungen() -> Einstellungswerte {
        .zusammengefuehrt(alle(GespeicherteEinstellungen.self).map(\.werte))
    }

    /// Schreibt die eine Einstellung in die Zeile dieser Installation. Sie ist damit die jüngste, auch
    /// wenn die Uhr eines anderen Geräts vorgeht.
    private func waehle<Wert>(_ einstellung: WritableKeyPath<Einstellungswerte, Fassung<Wert>?>, _ wert: Wert) {
        nachziehen()
        let bisher = einstellungen()[keyPath: einstellung]?.geaendert ?? .distantPast
        guard let zeile = eigeneZeile() else { return }
        zeile.werte[keyPath: einstellung] = Fassung(wert, geaendert: max(uhr.jetzt, bisher.addingTimeInterval(0.001)))
        sichern("Einstellungen")
    }

    private func eigeneZeile() -> GespeicherteEinstellungen? {
        alle(GespeicherteEinstellungen.self).first { $0.geraet == geraet }
    }

    // MARK: - Titel

    public func alleTiteldaten() -> [Titeldaten] {
        if let titelzwischenspeicher { return titelzwischenspeicher }
        let alle = titelgruppen().map(\.daten)
        titelzwischenspeicher = alle
        return alle
    }

    public func speichere(_ daten: Titeldaten, statt alt: Titelkennung?) {
        nachziehen()
        var zeilen = titelgruppen().first { $0.daten.kennung == alt }?.zeilen ?? []
        if zeilen.isEmpty { zeilen = [neueZeile(GespeicherteTiteldaten())] }
        for zeile in zeilen {
            zeile.uebernehmen(daten)
            zeile.geaendert = uhr.jetzt
        }
        titelzwischenspeicher = nil
        sichern("Titeldaten")
    }

    public func loescheTiteldaten(_ kennung: Titelkennung) {
        nachziehen()
        for gruppe in titelgruppen() where gruppe.daten.kennung == kennung {
            gruppe.zeilen.forEach(kontext.delete)
        }
        titelzwischenspeicher = nil
        sichern("Titeldaten")
    }

    private func titelgruppen() -> [(daten: Titeldaten, zeilen: [GespeicherteTiteldaten])] {
        gruppiert(alle(GespeicherteTiteldaten.self), toleranz: Titelkennung.toleranz) {
            ([$0.kuenstler, $0.album, $0.titelnummer.map(String.init) ?? "", $0.name], $0.dauer)
        }
        .map { zeilen in (Titeldaten.zusammengefuehrt(zeilen.map { Fassung($0.titeldaten, geaendert: $0.geaendert) }), zeilen) }
    }

    // MARK: - Playlists

    public func allePlaylists() -> [Playlist] {
        playlistgruppen().map(\.daten)
    }

    public func speichere(_ playlist: Playlist) {
        nachziehen()
        var zeilen = alle(GespeichertePlaylist.self).filter { $0.kennung == playlist.id.uuidString }
        if zeilen.isEmpty { zeilen = [neueZeile(GespeichertePlaylist())] }
        for zeile in zeilen {
            zeile.uebernehmen(playlist)
            zeile.geaendert = uhr.jetzt
        }
        // Vorhandene Einträge bleiben dieselben Zeilen. Neu geschriebene kämen doppelt an, wenn zwei
        // Geräte dieselbe Playlist ändern.
        let stellen = Dictionary(
            playlist.eintraege.enumerated().map { ($0.element.id.uuidString, $0.offset) }, uniquingKeysWith: { erste, _ in erste }
        )
        let jeName = Dictionary(grouping: playlist.eintraege.enumerated(), by: \.element.kennung.name)
        var vorhanden: Set<String> = []
        for gespeichert in zeilen.flatMap({ $0.eintraege ?? [] }) {
            // Denselben Titel kann ein anderes Gerät unter eigener Kennung angehängt haben. Solange der
            // Titel in der Playlist steht, bleibt auch dieser Eintrag, nur unsichtbar.
            let stelle = stellen[gespeichert.kennung]
                ?? jeName[gespeichert.name]?.first { $0.element.kennung.passt(zu: gespeichert.titelkennung) }?.offset
            if let stelle {
                gespeichert.setze(\.stelle, stelle)
                vorhanden.insert(gespeichert.kennung)
            } else {
                kontext.delete(gespeichert)
            }
        }
        for (stelle, neu) in playlist.eintraege.enumerated() where vorhanden.insert(neu.id.uuidString).inserted {
            let gespeichert = neueZeile(GespeicherterPlaylisteintrag())
            gespeichert.uebernehmen(neu, stelle: stelle)
            gespeichert.playlist = zeilen[0]
        }
        sichern("Playlist")
    }

    public func loeschePlaylist(_ id: UUID) {
        nachziehen()
        for zeile in alle(GespeichertePlaylist.self) where zeile.kennung == id.uuidString {
            kontext.delete(zeile)
        }
        sichern("Playlist")
    }

    private func playlistgruppen() -> [(daten: Playlist, zeilen: [GespeichertePlaylist])] {
        Dictionary(grouping: alle(GespeichertePlaylist.self), by: \.kennung).values.compactMap { zeilen in
            let fassungen = zeilen.compactMap { zeile in zeile.playlist.map { Fassung($0, geaendert: zeile.geaendert) } }
            guard !fassungen.isEmpty else { return nil }
            let eintraege = zeilen.flatMap { $0.eintraege ?? [] }.compactMap { zeile in
                zeile.eintrag.map { (stelle: zeile.stelle, eintrag: $0) }
            }
            return (.zusammengefuehrt(fassungen, eintraege: eintraege), zeilen)
        }
    }

    // MARK: - Alben

    public func albumarten() -> [String: Albumart] {
        if let albumartzwischenspeicher { return albumartzwischenspeicher }
        let alle = Self.neueste(self.alle(GespeicherteAlbumart.self), id: \.albumID, geaendert: \.geaendert, wert: \.art)
            .compactMapValues(Albumart.init(rawValue:))
        albumartzwischenspeicher = alle
        return alle
    }

    public func speichere(albumart: Albumart?, fuer albumID: String) {
        nachziehen()
        var zeilen = alle(GespeicherteAlbumart.self).filter { $0.albumID == albumID }
        if let albumart {
            if zeilen.isEmpty { zeilen = [neueZeile(GespeicherteAlbumart())] }
            for zeile in zeilen {
                zeile.setze(\.albumID, albumID)
                zeile.setze(\.art, albumart.rawValue)
                zeile.geaendert = uhr.jetzt
            }
        } else {
            zeilen.forEach(kontext.delete)
        }
        albumartzwischenspeicher = nil
        sichern("Albumart")
    }

    public func albumsterne() -> [String: Int] {
        if let albumsternezwischenspeicher { return albumsternezwischenspeicher }
        let alle = Self.neueste(self.alle(GespeicherteAlbumsterne.self), id: \.albumID, geaendert: \.geaendert, wert: \.halbeSterne)
        albumsternezwischenspeicher = alle
        return alle
    }

    public func speichere(albumsterne: Int?, fuer albumID: String) {
        nachziehen()
        var zeilen = alle(GespeicherteAlbumsterne.self).filter { $0.albumID == albumID }
        if let albumsterne {
            if zeilen.isEmpty { zeilen = [neueZeile(GespeicherteAlbumsterne())] }
            for zeile in zeilen {
                zeile.setze(\.albumID, albumID)
                zeile.setze(\.halbeSterne, albumsterne)
                zeile.geaendert = uhr.jetzt
            }
        } else {
            zeilen.forEach(kontext.delete)
        }
        albumsternezwischenspeicher = nil
        sichern("Albumsterne")
    }

    /// Je Album der zuletzt gewählte Wert, bei gleicher Zeit auf jedem Gerät derselbe.
    private static func neueste<Zeile, Wert: Comparable>(
        _ zeilen: [Zeile], id: (Zeile) -> String, geaendert: (Zeile) -> Date?, wert: (Zeile) -> Wert
    ) -> [String: Wert] {
        Dictionary(grouping: zeilen, by: id).compactMapValues { kopien in
            kopien.max { (geaendert($0) ?? .distantPast, wert($0)) < (geaendert($1) ?? .distantPast, wert($1)) }.map(wert)
        }
    }

    // MARK: - Ankommende Änderungen

    /// Meldet sich bei jeder Änderung an der Datei, auch bei eigenen.
    private func beobachten() {
        let ort = ort.standardizedFileURL
        beobachter = NotificationCenter.default.addObserver(
            forName: .NSPersistentStoreRemoteChange, object: nil, queue: nil
        ) { [weak self] meldung in
            guard (meldung.userInfo?[NSPersistentStoreURLKey] as? URL)?.standardizedFileURL == ort else { return }
            Task { @MainActor in self?.pruefungPlanen() }
        }
    }

    /// Ein Abgleich kommt in vielen kleinen Schritten; geprüft wird einmal kurz danach.
    private func pruefungPlanen() {
        guard !pruefungGeplant else { return }
        pruefungGeplant = true
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            self?.pruefungGeplant = false
            self?.pruefen()
        }
    }

    private func pruefen() {
        nachziehen()
        guard ungemeldet else { return }
        ungemeldet = false
        beiAbgleich?()
    }

    /// Übernimmt, was an der App vorbei in den Speicher kam, und ergänzt, was iOS daraus gelöscht hat.
    /// Vor jedem Schreiben aufrufen: Sonst entstünde die Zeile dieser Installation neu, bevor das Leeren
    /// auffällt, und die Kopie würde mit dem leeren Stand überschrieben.
    ///
    /// Meldet sich jemand von iCloud ab oder schaltet iCloud für Lauscher aus, löscht iOS mit Absicht
    /// alles aus dem abgeglichenen Speicher, auch was nie hochgeladen war. Die Zeile dieser Installation
    /// löscht sonst niemand; fehlt sie, war es iOS, und die Daten kommen aus der lokalen Kopie zurück.
    /// Meldet man sich wieder an, führt das Lesen beide zusammen.
    private func nachziehen() {
        let (fremd, bis) = neuesInHistorie()
        gesehen = bis
        if fremd {
            letzterAbgleich = .now
            ungemeldet = true
            // Ein neuer Kontext, denn der alte hält gelesene Einträge fest.
            kontext = Self.kontext(container)
            verwerfeZwischenspeicher()
            pruefungPlanen()
            kopiePlanen()
        }
        if eigeneZeile() == nil {
            if let kopie = offeneKopie ?? Bibliothekskopie.gelesen(von: Self.kopiedatei(zu: ort)) {
                wiederherstellen(aus: kopie)
            } else {
                // Die Einstellungen aus 1.0 gehören dieser Installation.
                let ausVersion1 = alle(GespeicherteEinstellungen.self).first { $0.geraet == nil }
                (ausVersion1 ?? neueZeile(GespeicherteEinstellungen())).geraet = geraet
                sichern("Einstellungen")
            }
        } else if fremd, let offeneKopie {
            wiederherstellen(aus: offeneKopie)
        }
    }

    /// Ob seit der letzten Prüfung jemand anderes geschrieben hat, und bis wohin die Historie reicht.
    private func neuesInHistorie() -> (fremd: Bool, bis: DefaultHistoryToken?) {
        do {
            let neue = try gesehen.map { bekannt in
                try kontext.fetchHistory(HistoryDescriptor<DefaultHistoryTransaction>(predicate: #Predicate { $0.token > bekannt }))
            } ?? kontext.fetchHistory(HistoryDescriptor<DefaultHistoryTransaction>())
            return (neue.contains { $0.author != Self.verfasser && !$0.changes.isEmpty }, neue.map(\.token).max() ?? gesehen)
        } catch {
            // Lieber einmal zu oft auffrischen als eine Änderung verpassen.
            return (true, letzteTransaktion())
        }
    }

    private func verwerfeZwischenspeicher() {
        titelzwischenspeicher = nil
        albumartzwischenspeicher = nil
        albumsternezwischenspeicher = nil
    }

    private func letzteTransaktion() -> DefaultHistoryToken? {
        var suche = HistoryDescriptor<DefaultHistoryTransaction>(sortBy: [SortDescriptor(\.transactionIdentifier, order: .reverse)])
        suche.fetchLimit = 1
        return try? kontext.fetchHistory(suche).first?.token
    }

    // MARK: - Lokale Kopie

    private static func kopiedatei(zu ort: URL) -> URL {
        ort.appendingPathExtension("kopie")
    }

    /// Ergänzt, was gegenüber `kopie` fehlt. iOS löscht womöglich in mehreren Schritten und in beliebiger
    /// Reihenfolge; bis Ruhe ist, bleibt die Kopie deshalb offen, und jeder weitere Schritt führt wieder
    /// hierher. Ergänzt wird als weiterer Eintrag, das Lesen führt zusammen.
    private func wiederherstellen(aus kopie: Bibliothekskopie) {
        letzterAbgleich = .now
        ungemeldet = true
        pruefungPlanen()
        var kopie = kopie
        kopie.offen = true
        offeneKopie = kopie

        let buecher = buchgruppen()
        for fassung in kopie.buecher {
            let da = buecher.first { $0.daten.kennung.passt(zu: fassung.inhalt.kennung) }
            let fassungen = da?.zeilen.map { Fassung($0.buchdaten, geaendert: $0.geaendert) } ?? []
            guard da?.daten != .zusammengefuehrt(fassungen + [fassung]) else { continue }
            let zeile = neueZeile(GespeicherteBuchdaten())
            zeile.uebernehmen(fassung.inhalt)
            zeile.geaendert = fassung.geaendert
            uebernehmeLesezeichen(fassung.inhalt.lesezeichen, in: [zeile])
        }
        let titel = Dictionary(grouping: titelgruppen(), by: \.daten.kennung.name)
        for fassung in kopie.titel {
            let da = titel[fassung.inhalt.kennung.name]?.first { $0.daten.kennung.passt(zu: fassung.inhalt.kennung) }
            let fassungen = da?.zeilen.map { Fassung($0.titeldaten, geaendert: $0.geaendert) } ?? []
            guard da?.daten != .zusammengefuehrt(fassungen + [fassung]) else { continue }
            let zeile = neueZeile(GespeicherteTiteldaten())
            zeile.uebernehmen(fassung.inhalt)
            zeile.geaendert = fassung.geaendert
        }
        let playlists = playlistgruppen()
        for fassung in kopie.playlists {
            let da = playlists.first { $0.daten.id == fassung.inhalt.id }?.daten
            guard !fassung.inhalt.enthalten(in: da) else { continue }
            let zeile = neueZeile(GespeichertePlaylist())
            zeile.uebernehmen(fassung.inhalt)
            zeile.geaendert = fassung.geaendert
            for (stelle, eintrag) in fassung.inhalt.eintraege.enumerated() {
                let gespeichert = neueZeile(GespeicherterPlaylisteintrag())
                gespeichert.uebernehmen(eintrag, stelle: stelle)
                gespeichert.playlist = zeile
            }
        }
        let albumarten = albumarten(), albumsterne = albumsterne()
        for (albumID, art) in kopie.albumarten where albumarten[albumID] == nil {
            let zeile = neueZeile(GespeicherteAlbumart())
            zeile.albumID = albumID
            zeile.art = art.inhalt
            zeile.geaendert = art.geaendert
        }
        for (albumID, sterne) in kopie.albumsterne where albumsterne[albumID] == nil {
            let zeile = neueZeile(GespeicherteAlbumsterne())
            zeile.albumID = albumID
            zeile.halbeSterne = sterne.inhalt
            zeile.geaendert = sterne.geaendert
        }
        let einstellungen = eigeneZeile() ?? neueZeile(GespeicherteEinstellungen())
        einstellungen.geraet = geraet
        einstellungen.werte = .zusammengefuehrt([einstellungen.werte, kopie.einstellungen])
        verwerfeZwischenspeicher()
        sichern("Zurückgeholtes")
    }

    /// Beim Hören wird alle paar Sekunden gespeichert; die Kopie folgt in größerem Abstand.
    private func kopiePlanen() {
        guard !kopieGeplant else { return }
        kopieGeplant = true
        Task { [weak self] in
            try? await Task.sleep(for: Self.ruhe)
            self?.kopieGeplant = false
            self?.sichereKopie()
        }
    }

    /// Schreibt die lokale Kopie sofort, etwa wenn die App in den Hintergrund geht. Kam gerade erst etwas
    /// aus iCloud, wartet sie: iOS könnte dabei sein, den Speicher Stück für Stück zu leeren.
    public func sichereKopie() {
        pruefen()
        if let letzterAbgleich, .now - letzterAbgleich < Self.ruhe { return kopiePlanen() }
        guard let kopie = vollstaendigerStand() else { return kopiePlanen() }
        if schreibe(kopie) { offeneKopie = nil }
    }

    /// Alles aus dem Speicher; nil, wenn während des Lesens jemand anderes schrieb.
    private func vollstaendigerStand() -> Bibliothekskopie? {
        let kopie = Bibliothekskopie(
            geraet: geraet,
            buecher: buchgruppen().map { Fassung($0.daten, geaendert: $0.zeilen.compactMap(\.geaendert).max()) },
            titel: titelgruppen().map { Fassung($0.daten, geaendert: $0.zeilen.compactMap(\.geaendert).max()) },
            playlists: playlistgruppen().map { Fassung($0.daten, geaendert: $0.zeilen.compactMap(\.geaendert).max()) },
            albumarten: Self.mitZeit(albumarten().mapValues(\.rawValue), alle(GespeicherteAlbumart.self), id: \.albumID, geaendert: \.geaendert),
            albumsterne: Self.mitZeit(albumsterne(), alle(GespeicherteAlbumsterne.self), id: \.albumID, geaendert: \.geaendert),
            einstellungen: einstellungen()
        )
        return neuesInHistorie().fremd ? nil : kopie
    }

    @discardableResult
    private func schreibe(_ kopie: Bibliothekskopie) -> Bool {
        do {
            try kopie.schreiben(nach: Self.kopiedatei(zu: ort))
            return true
        } catch {
            print("Lokale Kopie konnte nicht geschrieben werden: \(error)")
            return false
        }
    }

    private static func mitZeit<Zeile, Wert>(
        _ werte: [String: Wert], _ zeilen: [Zeile], id: (Zeile) -> String, geaendert: (Zeile) -> Date?
    ) -> [String: Fassung<Wert>] {
        let zeiten = Dictionary(grouping: zeilen, by: id).mapValues { $0.compactMap(geaendert).max() }
        return Dictionary(uniqueKeysWithValues: werte.map { ($0, Fassung($1, geaendert: zeiten[$0] ?? nil)) })
    }

    // MARK: - Zeilen

    private func alle<Zeile: PersistentModel>(_: Zeile.Type) -> [Zeile] {
        (try? kontext.fetch(FetchDescriptor<Zeile>())) ?? []
    }

    private func neueZeile<Zeile: PersistentModel>(_ zeile: Zeile) -> Zeile {
        kontext.insert(zeile)
        return zeile
    }

    private func sichern(_ was: String) {
        do {
            try kontext.save()
        } catch {
            print("\(was) konnte nicht gespeichert werden: \(error)")
        }
        // Was der Mensch jetzt löscht oder ändert, darf das Ergänzen nicht zurückdrehen.
        if offeneKopie != nil, var stand = vollstaendigerStand() {
            stand.offen = true
            offeneKopie = stand
            schreibe(stand)
        }
        kopiePlanen()
    }
}

extension Buchdaten {
    /// Ob Tempo, Sterne, Korrekturen und Lesezeichen gleich sind, also nur gehört wurde.
    fileprivate func gleichtVonHand(_ andere: Buchdaten) -> Bool {
        tempo == andere.tempo && halbeSterne == andere.halbeSterne && korrektur == andere.korrektur
            && Set(lesezeichen) == Set(andere.lesezeichen)
    }
}

extension Playlist {
    /// Ob es sie gibt und keiner ihrer Titel fehlt.
    fileprivate func enthalten(in andere: Playlist?) -> Bool {
        guard let andere else { return false }
        let jeName = Dictionary(grouping: andere.eintraege.map(\.kennung), by: \.name)
        return eintraege.allSatisfy { eintrag in jeName[eintrag.kennung.name]?.contains { $0.passt(zu: eintrag.kennung) } == true }
    }
}

extension PersistentModel {
    /// Schreibt nur, was sich ändert: Unverändertes soll weder hochgeladen werden noch eine Änderung
    /// überschreiben, die gerade aus iCloud ankam.
    fileprivate func setze<Wert: Equatable>(_ feld: ReferenceWritableKeyPath<Self, Wert>, _ wert: Wert) {
        if self[keyPath: feld] != wert { self[keyPath: feld] = wert }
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
    /// Wann angelegt oder zuletzt von Hand geändert; nil bei Daten aus Version 1.0.
    var geaendert: Date?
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
        setze(\.name, daten.kennung.name)
        setze(\.dauer, daten.kennung.dauer)
        setze(\.position, daten.position)
        setze(\.tempo, daten.tempo)
        setze(\.zuletztGehoert, daten.zuletztGehoert)
        setze(\.status, daten.status?.rawValue)
        setze(\.korrigierterName, daten.korrektur.name)
        setze(\.korrigierterAutor, daten.korrektur.autor)
        switch daten.korrektur.serie {
        case nil:
            setze(\.korrigierteSerie, nil)
            setze(\.ohneSerie, false)
        case .keine:
            setze(\.korrigierteSerie, nil)
            setze(\.ohneSerie, true)
        case let .serie(name):
            setze(\.korrigierteSerie, name)
            setze(\.ohneSerie, false)
        }
        setze(\.korrigierterTeil, daten.korrektur.teil)
        setze(\.halbeSterne, daten.halbeSterne)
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
        setze(\.kennung, lesezeichen.id.uuidString)
        setze(\.position, lesezeichen.position)
        setze(\.notiz, lesezeichen.notiz)
        setze(\.erstellt, lesezeichen.erstellt)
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
    /// Wann angelegt oder zuletzt von Hand geändert; nil bei Daten aus Version 1.0.
    var geaendert: Date?

    init() {}

    var titeldaten: Titeldaten {
        Titeldaten(
            kennung: Titelkennung(kuenstler: kuenstler, album: album, titelnummer: titelnummer, name: name, dauer: dauer),
            bewertung: bewertung.flatMap(Bewertung.init(rawValue:))
        )
    }

    func uebernehmen(_ daten: Titeldaten) {
        setze(\.kuenstler, daten.kennung.kuenstler)
        setze(\.album, daten.kennung.album)
        setze(\.titelnummer, daten.kennung.titelnummer)
        setze(\.name, daten.kennung.name)
        setze(\.dauer, daten.kennung.dauer)
        setze(\.bewertung, daten.bewertung?.rawValue)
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
    /// Wann angelegt oder zuletzt von Hand geändert; nil bei Daten aus Version 1.0.
    var geaendert: Date?
    @Relationship(deleteRule: .cascade, inverse: \GespeicherterPlaylisteintrag.playlist)
    var eintraege: [GespeicherterPlaylisteintrag]? = []

    init() {}

    /// Ohne ihre Einträge; die kommen aus allen Doppelten zusammen.
    var playlist: Playlist? {
        UUID(uuidString: kennung).map { Playlist(id: $0, name: name, ausM3u: ausM3u, erstellt: erstellt) }
    }

    func uebernehmen(_ playlist: Playlist) {
        setze(\.kennung, playlist.id.uuidString)
        setze(\.name, playlist.name)
        setze(\.ausM3u, playlist.ausM3u)
        setze(\.erstellt, playlist.erstellt)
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

    var titelkennung: Titelkennung {
        Titelkennung(kuenstler: kuenstler, album: album, titelnummer: titelnummer, name: name, dauer: dauer)
    }

    var eintrag: Playlisteintrag? {
        UUID(uuidString: kennung).map { Playlisteintrag(id: $0, kennung: titelkennung) }
    }

    func uebernehmen(_ eintrag: Playlisteintrag, stelle: Int) {
        setze(\.kennung, eintrag.id.uuidString)
        setze(\.stelle, stelle)
        setze(\.kuenstler, eintrag.kennung.kuenstler)
        setze(\.album, eintrag.kennung.album)
        setze(\.titelnummer, eintrag.kennung.titelnummer)
        setze(\.name, eintrag.kennung.name)
        setze(\.dauer, eintrag.kennung.dauer)
    }
}

/// Was die App über Bücher hinaus merkt, je Installation eine Zeile; Felder optional für CloudKit.
@Model
final class GespeicherteEinstellungen {
    /// Zu welcher Installation die Zeile gehört; nil nur in einem Speicher aus Version 1.0.
    var geraet: String?
    /// `Modus.rawValue`.
    var letzterModus: String?
    /// `Erscheinungsbild.rawValue`; nil: System.
    var erscheinungsbild: String?
    /// Name des Vorschlags (`Akzentvorschlag.rawValue`) oder eigene Farbe als `#RRGGBB`; nil: Orange.
    var akzentfarbe: String?
    /// Überblenden zwischen Musiktiteln in Sekunden; nil: aus.
    var ueberblenden: Int?
    // Wann die Einstellung gewählt wurde; nil bei Daten aus Version 1.0. Je Einstellung eine Zeit, sonst
    // machte ein Moduswechsel auch eine alte Farbe wieder zur jüngsten.
    var letzterModusGeaendert: Date?
    var erscheinungsbildGeaendert: Date?
    var akzentfarbeGeaendert: Date?
    var ueberblendenGeaendert: Date?

    init() {}

    var werte: Einstellungswerte {
        get {
            Einstellungswerte(
                letzterModus: letzterModus.map { Fassung($0, geaendert: letzterModusGeaendert) },
                erscheinungsbild: erscheinungsbild.map { Fassung($0, geaendert: erscheinungsbildGeaendert) },
                akzentfarbe: akzentfarbe.map { Fassung($0, geaendert: akzentfarbeGeaendert) },
                ueberblenden: ueberblenden.map { Fassung($0, geaendert: ueberblendenGeaendert) }
            )
        }
        set {
            setze(\.letzterModus, newValue.letzterModus?.inhalt)
            setze(\.letzterModusGeaendert, newValue.letzterModus?.geaendert)
            setze(\.erscheinungsbild, newValue.erscheinungsbild?.inhalt)
            setze(\.erscheinungsbildGeaendert, newValue.erscheinungsbild?.geaendert)
            setze(\.akzentfarbe, newValue.akzentfarbe?.inhalt)
            setze(\.akzentfarbeGeaendert, newValue.akzentfarbe?.geaendert)
            setze(\.ueberblenden, newValue.ueberblenden?.inhalt)
            setze(\.ueberblendenGeaendert, newValue.ueberblenden?.geaendert)
        }
    }
}

/// Deine Wahl Single oder Album für ein Album.
@Model
final class GespeicherteAlbumart {
    /// `Album.id`: normalisierter Albumkünstler und Albumname.
    var albumID: String = ""
    /// `Albumart.rawValue`.
    var art: String = ""
    /// Wann angelegt oder zuletzt von Hand geändert; nil bei Daten aus Version 1.0.
    var geaendert: Date?

    init() {}
}

/// Deine Sterne für ein Album.
@Model
final class GespeicherteAlbumsterne {
    /// `Album.id`: normalisierter Albumkünstler und Albumname.
    var albumID: String = ""
    /// Halbe Sterne, 1…10.
    var halbeSterne: Int = 0
    /// Wann angelegt oder zuletzt von Hand geändert; nil bei Daten aus Version 1.0.
    var geaendert: Date?

    init() {}
}
