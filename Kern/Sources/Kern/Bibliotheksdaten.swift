import Foundation
import Observation

/// Was die App je Buch merkt. Hängt an der Buchkennung, nicht am Pfad (ADR 0002).
public struct Buchdaten: Sendable, Hashable, Codable {
    public var kennung: Buchkennung
    public var position: TimeInterval
    /// Wiedergabetempo des Buchs, 1 = normal.
    public var tempo: Double
    /// Wann das Buch zuletzt lief; nil, solange es nie lief.
    public var zuletztGehoert: Date?
    /// In beliebiger Reihenfolge; `Bibliotheksdaten` sortiert nach Position.
    public var lesezeichen: [Lesezeichen]
    /// nil bei Daten von vor dem Status; dann leitet `Bibliotheksdaten` ihn aus der Position ab.
    public var status: Buchstatus?
    /// Was du in der App am Buch korrigiert hast.
    public var korrektur: Buchkorrektur
    /// Deine Sterne in halben Schritten (1…10); nil ohne Wertung.
    public var halbeSterne: Int?

    public init(
        kennung: Buchkennung, position: TimeInterval = 0, tempo: Double = 1, zuletztGehoert: Date? = nil,
        lesezeichen: [Lesezeichen] = [], status: Buchstatus? = nil, korrektur: Buchkorrektur = .keine,
        halbeSterne: Int? = nil
    ) {
        self.kennung = kennung
        self.position = position
        self.tempo = tempo
        self.zuletztGehoert = zuletztGehoert
        self.lesezeichen = lesezeichen
        self.status = status
        self.korrektur = korrektur
        self.halbeSterne = halbeSterne
    }
}

/// Speicher für Buchdaten, Titeldaten, Playlists, den letzten Modus und die Darstellung, ohne eigene Logik. Welcher Eintrag zu
/// welchem Buch bzw. Titel gehört, entscheidet `Bibliotheksdaten`.
@MainActor
public protocol BuchdatenSpeicher: AnyObject {
    func alleBuchdaten() -> [Buchdaten]
    /// Ersetzt die Einträge mit den Kennungen `alte`; danach meinen sie alle dieses Buch. Ohne passenden
    /// Eintrag kommt ein neuer hinzu.
    func speichere(_ daten: Buchdaten, statt alte: [Buchkennung])
    /// Vereinigt den Eintrag unter der früheren Kennung mit dem unter der heutigen.
    func schlage(_ frueher: Buchkennung, zu heute: Buchkennung)
    /// Entfernt den Eintrag mit genau dieser Kennung samt Lesezeichen.
    func loescheBuchdaten(_ kennung: Buchkennung)
    /// Der zuletzt benutzte Modus; nil, solange keiner gemerkt ist.
    func letzterModus() -> Modus?
    func speichere(letzterModus: Modus)
    /// Erscheinungsbild und Akzentfarbe; `Darstellung.standard`, solange nichts gemerkt ist.
    func darstellung() -> Darstellung
    func speichere(darstellung: Darstellung)
    /// Überblenden zwischen Musiktiteln in Sekunden; nil, solange nichts gewählt ist.
    func ueberblenden() -> Int?
    func speichere(ueberblenden: Int)
    func alleTiteldaten() -> [Titeldaten]
    /// Ersetzt den Eintrag mit der Kennung `alt` (oder legt einen neuen an, wenn `alt` nil ist).
    func speichere(_ daten: Titeldaten, statt alt: Titelkennung?)
    /// Entfernt den Eintrag mit genau dieser Kennung.
    func loescheTiteldaten(_ kennung: Titelkennung)
    func allePlaylists() -> [Playlist]
    /// Ersetzt die Playlist mit derselben `id` oder legt sie an.
    func speichere(_ playlist: Playlist)
    func loeschePlaylist(_ id: UUID)
    /// Deine Wahl Single oder Album je `Album.id`.
    func albumarten() -> [String: Albumart]
    /// Merkt die Wahl für das Album; nil vergisst sie.
    func speichere(albumart: Albumart?, fuer albumID: String)
    /// Deine Sterne je `Album.id`, in halben Schritten.
    func albumsterne() -> [String: Int]
    /// Merkt die Sterne für das Album; nil vergisst sie.
    func speichere(albumsterne: Int?, fuer albumID: String)
    /// Meldet, dass sich der Inhalt an der App vorbei geändert hat (aus iCloud).
    var beiAbgleich: (() -> Void)? { get set }
    /// Bringt die lokale Kopie auf den heutigen Stand, falls der Speicher eine führt.
    func sichereKopie()
}

/// Fortschritt, Tempo, letzte Wiedergabe und Lesezeichen je Buch, wiedererkannt über die Buchkennung,
/// die Bewertung je Titel und die eigenen Playlists, wiedererkannt über die Titelkennung, dazu der
/// zuletzt benutzte Modus und die Darstellung (Erscheinungsbild, Akzentfarbe).
///
/// Beobachtbar: Ansichten, die hier lesen, erneuern sich nach jeder Änderung.
@MainActor
@Observable
public final class Bibliotheksdaten {
    @ObservationIgnored private let speicher: BuchdatenSpeicher
    @ObservationIgnored private let playlistcover: Playlistcover
    /// Zählt Änderungen, damit Lesende sie beobachten; der Inhalt liegt im Speicher.
    private var stand = 0
    /// Zählt, wie oft Änderungen aus iCloud ankamen.
    public private(set) var abgleiche = 0
    /// Folgt auf jeden Abgleich; die `Abspielsteuerung` zieht dann nach.
    @ObservationIgnored var beiAbgleich: (() -> Void)?

    /// `coverordner`: wo die Cover eigener Playlists liegen, im Speicher der App, nicht in einem
    /// Quellordner. Ohne Angabe ein eigener Ordner im temporären Verzeichnis (Tests, Vorschau).
    public init(speicher: BuchdatenSpeicher, coverordner: URL? = nil) {
        self.speicher = speicher
        playlistcover = Playlistcover(
            ordner: coverordner
                ?? FileManager.default.temporaryDirectory.appendingPathComponent("Playlistcover-\(UUID().uuidString)")
        )
        speicher.beiAbgleich = { [weak self] in
            guard let self else { return }
            stand += 1
            abgleiche += 1
            beiAbgleich?()
        }
    }

    /// Aufrufen, wenn die App in den Hintergrund geht: Dort kann der Mensch sich von iCloud abmelden, und
    /// danach zählt die lokale Kopie.
    public func sichereKopie() {
        speicher.sichereKopie()
    }

    /// Die gemerkte Position eines Buchs, auch wenn die Datei inzwischen anders heißt oder liegt.
    public func position(für buch: Buch) -> TimeInterval? {
        eintrag(für: buch)?.position
    }

    /// `zuletztGehoert`: Das Buch lief bis zu diesem Zeitpunkt; ohne Angabe bleibt der alte Wert.
    /// Der Status folgt: am Ende gehört, nach Hören oder mit Fortschritt angefangen, sonst wie bisher.
    public func merke(position: TimeInterval, zuletztGehoert: Date? = nil, für buch: Buch) {
        aendere(buch) { daten in
            daten.position = position
            if let zuletztGehoert { daten.zuletztGehoert = zuletztGehoert }
            if buch.istAmEnde(bei: position) {
                daten.status = .gehoert
            } else if zuletztGehoert != nil || position > 0 {
                daten.status = .angefangen
            }
        }
    }

    // MARK: - Modus

    /// Der zuletzt benutzte Modus; nil, solange keiner gemerkt ist.
    public var letzterModus: Modus? {
        _ = stand
        return speicher.letzterModus()
    }

    public func merke(letzterModus modus: Modus) {
        guard speicher.letzterModus() != modus else { return }
        speicher.speichere(letzterModus: modus)
        stand += 1
    }

    // MARK: - Darstellung

    /// System, Hell oder Dunkel; ohne Wahl System.
    public var erscheinungsbild: Erscheinungsbild {
        _ = stand
        return speicher.darstellung().erscheinungsbild
    }

    /// Die Akzentfarbe; ohne Wahl Orange.
    public var akzentfarbe: Akzentfarbe {
        _ = stand
        return speicher.darstellung().akzentfarbe
    }

    public func setze(erscheinungsbild: Erscheinungsbild) {
        aendereDarstellung { $0.erscheinungsbild = erscheinungsbild }
    }

    /// Eine eigene Farbe, die genau einem Vorschlag gleicht, wird als dieser Vorschlag gemerkt.
    public func setze(akzentfarbe: Akzentfarbe) {
        aendereDarstellung { $0.akzentfarbe = akzentfarbe.vereinheitlicht }
    }

    private func aendereDarstellung(_ aenderung: (inout Darstellung) -> Void) {
        let alt = speicher.darstellung()
        var neu = alt
        aenderung(&neu)
        guard neu != alt else { return }
        speicher.speichere(darstellung: neu)
        stand += 1
    }

    // MARK: - Albumart

    func gemerkteAlbumart(_ albumID: String) -> Albumart? {
        _ = stand
        return speicher.albumarten()[albumID]
    }

    func merke(albumart: Albumart?, fuer albumID: String) {
        guard speicher.albumarten()[albumID] != albumart else { return }
        speicher.speichere(albumart: albumart, fuer: albumID)
        stand += 1
    }

    // MARK: - Sterne

    func buchsterne(_ buch: Buch) -> Int? {
        eintrag(für: buch)?.halbeSterne
    }

    func merke(buchsterne: Int?, von buch: Buch) {
        aendere(buch) { $0.halbeSterne = buchsterne }
    }

    func gemerkteAlbumsterne(_ albumID: String) -> Int? {
        _ = stand
        return speicher.albumsterne()[albumID]
    }

    func merke(albumsterne: Int?, fuer albumID: String) {
        guard speicher.albumsterne()[albumID] != albumsterne else { return }
        speicher.speichere(albumsterne: albumsterne, fuer: albumID)
        stand += 1
    }

    // MARK: - Überblenden

    /// Wählbare Dauer des Überblendens in Sekunden; 0 heißt aus.
    public static let ueberblendenBereich: ClosedRange<Int> = 0...12

    /// Wie viele Sekunden zwischen zwei Musiktiteln übergeblendet wird; 0 (Standard) heißt aus.
    public var ueberblenden: TimeInterval {
        _ = stand
        return TimeInterval(speicher.ueberblenden() ?? 0)
    }

    /// Gerundet auf ganze Sekunden und begrenzt auf `ueberblendenBereich`.
    public func setze(ueberblenden sekunden: TimeInterval) {
        let neu = Int(sekunden.rounded()).begrenzt(auf: Self.ueberblendenBereich)
        guard neu != speicher.ueberblenden() ?? 0 else { return }
        speicher.speichere(ueberblenden: neu)
        stand += 1
    }

    // MARK: - Status

    /// Der Status eines Buchs; ohne Daten neu.
    public func status(für buch: Buch) -> Buchstatus {
        eintrag(für: buch).map { Self.status(von: $0, buch: buch) } ?? .neu
    }

    /// Gespeicherter Status; Daten von vor dem Status leiten ihn aus der Position ab.
    private static func status(von daten: Buchdaten, buch: Buch) -> Buchstatus {
        if let status = daten.status { return status }
        if buch.istAmEnde(bei: daten.position) { return .gehoert }
        return daten.position > 0 || daten.zuletztGehoert != nil ? .angefangen : .neu
    }

    /// Setzt den Status von Hand. Neu beginnt das Buch vorn und vergisst, wann es lief; gehört
    /// steht es am Ende; angefangen beginnt ein gehörtes Buch vorn.
    public func setzeStatus(_ status: Buchstatus, für buch: Buch) {
        aendere(buch) { daten in
            daten.status = status
            switch status {
            case .neu:
                daten.position = 0
                daten.zuletztGehoert = nil
            case .gehoert:
                daten.position = buch.dauer
            case .angefangen:
                if buch.istAmEnde(bei: daten.position) { daten.position = 0 }
            }
        }
    }

    /// Wann das Buch zuletzt lief.
    public func zuletztGehoert(_ buch: Buch) -> Date? {
        eintrag(für: buch)?.zuletztGehoert
    }

    /// Das gemerkte Tempo eines Buchs.
    public func tempo(für buch: Buch) -> Double? {
        eintrag(für: buch)?.tempo
    }

    /// Wie lange das Buch ab `position` beim gemerkten Tempo noch dauert (ohne gemerktes Tempo 1×).
    public func restzeit(von buch: Buch, ab position: TimeInterval) -> TimeInterval {
        max(buch.dauer - position, 0) / (tempo(für: buch) ?? 1)
    }

    public func merke(tempo: Double, für buch: Buch) {
        aendere(buch) { $0.tempo = tempo }
    }

    // MARK: - Weiterhören

    /// Das Buch aus `buecher`, das zuletzt lief und angefangen ist; gehörte und neue zählen nicht.
    /// Liest den Speicher einmal, nicht je Buch.
    public func weiterhoeren(aus buecher: [Buch]) -> Buch? {
        let alle = alleEintraege()
        let kandidaten = buecher.compactMap { buch -> (Buch, Date)? in
            guard let daten = Self.eintrag(für: buch, in: alle),
                  Self.status(von: daten, buch: buch) == .angefangen,
                  let zuletzt = daten.zuletztGehoert else { return nil }
            return (buch, zuletzt)
        }
        return kandidaten.max { $0.1 < $1.1 }?.0
    }

    // MARK: - Lesezeichen

    /// Die Lesezeichen eines Buchs, nach Position.
    public func lesezeichen(für buch: Buch) -> [Lesezeichen] {
        (eintrag(für: buch)?.lesezeichen ?? []).sorted { $0.position < $1.position }
    }

    /// Setzt ein Lesezeichen bei `position`; eine leere Notiz zählt als keine.
    @discardableResult
    public func setzeLesezeichen(bei position: TimeInterval, notiz: String? = nil, erstellt: Date, für buch: Buch) -> Lesezeichen {
        let neu = Lesezeichen(position: position, notiz: notiz, erstellt: erstellt)
        aendere(buch) { $0.lesezeichen.append(neu) }
        return neu
    }

    /// Ändert die Notiz eines Lesezeichens; eine leere zählt als keine.
    public func setze(notiz: String?, von lesezeichen: Lesezeichen, für buch: Buch) {
        aendere(buch) { daten in
            guard let stelle = daten.lesezeichen.firstIndex(where: { $0.id == lesezeichen.id }) else { return }
            daten.lesezeichen[stelle].notiz = Lesezeichen.bereinigt(notiz)
        }
    }

    public func loesche(_ lesezeichen: Lesezeichen, für buch: Buch) {
        aendere(buch) { $0.lesezeichen.removeAll { $0.id == lesezeichen.id } }
    }

    // MARK: - Korrekturen

    /// `buch` mit deiner heutigen Korrektur; ohne Korrektur so, wie die Datei es sagt.
    public func korrigiert(_ buch: Buch) -> Buch {
        korrigiert([buch])[0]
    }

    /// Die Bücher mit deinen heutigen Korrekturen, in derselben Reihenfolge. Liest den Speicher einmal.
    public func korrigiert(_ buecher: [Buch]) -> [Buch] {
        let alle = alleEintraege()
        return buecher.map { buch in
            var neu = buch
            neu.korrektur = Self.eintrag(für: buch, in: alle)?.korrektur ?? .keine
            return neu
        }
    }

    /// Benennt das Buch in der App um. Ein leerer Name oder der Originalname hebt die Korrektur auf.
    /// Die Kennung bleibt am Originalnamen, die Datei unverändert.
    public func benenne(_ buch: Buch, um name: String) {
        let text = name.trimmingCharacters(in: .whitespacesAndNewlines)
        aendere(buch) { $0.korrektur.name = text.isEmpty || text == buch.originalname ? nil : text }
    }

    /// Ändert den Autor des Buchs in der App. Leer oder gleich dem Autor aus der Datei hebt die
    /// Korrektur auf. Die Kennung bleibt, die Datei unverändert.
    public func setzeAutor(_ autor: String, für buch: Buch) {
        let text = autor.trimmingCharacters(in: .whitespacesAndNewlines)
        aendere(buch) { $0.korrektur.autor = text.isEmpty || text == buch.originalautor ? nil : text }
    }

    /// Stellt das Buch ans Ende der Serie `name`; gibt es sie in `bibliothek` (den Büchern mit
    /// Korrekturen) noch nicht, beginnt es eine neue. Die bisherige Reihenfolge der Serie wird dabei
    /// als deine festgehalten, damit das Buch hinten bleibt.
    public func fuegeHinzu(_ buch: Buch, zuSerie name: String, in bibliothek: [Buch]) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        let andere = Bibliothek.serien(aus: bibliothek).first { $0.name == name }?.buecher
            .filter { !$0.kennung.passt(zu: buch.kennung) } ?? []
        for (stelle, band) in andere.enumerated() {
            aendere(band) { $0.korrektur.teil = Double(stelle + 1) }
        }
        aendere(buch) {
            $0.korrektur.serie = .serie(name)
            $0.korrektur.teil = andere.isEmpty ? nil : Double(andere.count + 1)
        }
    }

    /// Nimmt das Buch aus seiner Serie, auch wenn Tag oder Ordner eine nennen.
    public func entferneAusSerie(_ buch: Buch) {
        aendere(buch) {
            $0.korrektur.serie = .keine
            $0.korrektur.teil = nil
        }
    }

    /// Hält `baende` (die Bände einer Serie, umsortiert) als deine Reihenfolge fest.
    public func ordne(baende: [Buch]) {
        for (stelle, band) in baende.enumerated() {
            aendere(band) { $0.korrektur.teil = Double(stelle + 1) }
        }
    }

    // MARK: - Bewertung

    /// Die Bewertung eines Titels, auch wenn die Datei inzwischen anders heißt oder liegt; nil: neutral.
    public func bewertung(für titel: Titel) -> Bewertung? {
        Self.eintrag(für: titel.kennung, in: alleTiteleintraege())?.bewertung
    }

    /// Die Bewertungen von `titel` in derselben Reihenfolge. Liest den Speicher einmal, nicht je Titel,
    /// und sucht je Titel nur unter Einträgen mit gleichem Namen.
    public func bewertungen(für titel: [Titel]) -> [Bewertung?] {
        let jeName = Dictionary(grouping: alleTiteleintraege().filter { $0.bewertung != nil }, by: \.kennung.name)
        guard !jeName.isEmpty else { return titel.map { _ in nil } }
        return titel.map { Self.eintrag(für: $0.kennung, in: jeName[$0.kennung.name] ?? [])?.bewertung }
    }

    /// Die automatische Playlist „Gefällt mir“ bzw. „Gefällt mir nicht“: die Titel aus `titel` mit
    /// dieser Bewertung, in derselben Reihenfolge.
    public func titel(mit bewertung: Bewertung, aus titel: [Titel]) -> [Titel] {
        zip(titel, bewertungen(für: titel)).filter { $0.1 == bewertung }.map(\.0)
    }

    /// Setzt die Bewertung eines Titels; nil hebt sie auf. Während Musik läuft, geht das über
    /// `Abspielsteuerung.bewertungUmschalten`, damit der vorgemerkte Titel der Bewertung folgt.
    public func setzeBewertung(_ bewertung: Bewertung?, für titel: Titel) {
        let alt = Self.eintrag(für: titel.kennung, in: alleTiteleintraege())
        var neu = alt ?? Titeldaten(kennung: titel.kennung)
        neu.kennung = titel.kennung
        neu.bewertung = bewertung
        guard neu != alt else { return }
        speicher.speichere(neu, statt: alt?.kennung)
        stand += 1
    }

    // MARK: - Eigene Playlists

    /// Die eigenen Playlists, nach Name.
    public var playlists: [Playlist] {
        alleGespeichertenPlaylists().sorted {
            let vergleich = $0.name.localizedStandardCompare($1.name)
            return vergleich == .orderedSame ? $0.erstellt < $1.erstellt : vergleich == .orderedAscending
        }
    }

    /// Der heutige Stand einer Playlist; nil, wenn sie gelöscht ist.
    public func playlist(_ id: UUID) -> Playlist? {
        alleGespeichertenPlaylists().first { $0.id == id }
    }

    /// Legt eine Playlist an; ein leerer Name wird zu „Neue Playlist“. `titel` kommen in dieser
    /// Reihenfolge hinein, doppelte nur einmal.
    @discardableResult
    public func legePlaylistAn(name: String, titel: [Titel] = [], ausM3u: Bool = false, erstellt: Date = .now) -> Playlist {
        var neu = Playlist(name: Self.bereinigterName(name), ausM3u: ausM3u, erstellt: erstellt)
        for eintrag in titel where !neu.eintraege.contains(where: { $0.kennung.passt(zu: eintrag.kennung) }) {
            neu.eintraege.append(Playlisteintrag(kennung: eintrag.kennung))
        }
        speicher.speichere(neu)
        stand += 1
        return neu
    }

    /// Ein leerer Name lässt den alten stehen.
    public func benenne(_ playlist: Playlist, um name: String) {
        guard Self.bereinigterName(name, sonst: "") != "" else { return }
        aendere(playlist) { $0.name = Self.bereinigterName(name) }
    }

    /// Mit der Playlist verschwindet auch ihr Cover.
    public func loesche(_ playlist: Playlist) {
        speicher.loeschePlaylist(playlist.id)
        playlistcover.entferne(für: playlist.id)
        stand += 1
    }

    /// Das eigene Cover der Playlist als JPEG; nil ohne Cover.
    public func cover(von playlist: Playlist) -> Data? {
        _ = stand
        return playlistcover.daten(für: playlist.id)
    }

    /// Setzt das Bild als Cover der Playlist und ersetzt ein altes; das Bild wird mittig quadratisch
    /// zugeschnitten und auf höchstens 600 × 600 verkleinert. Ist die Playlist gelöscht, geschieht
    /// nichts. Wirft, wenn `bild` kein lesbares Bild ist; ein altes Cover bleibt dann.
    public func setzeCover(_ bild: Data, für playlist: Playlist) throws {
        guard self.playlist(playlist.id) != nil else { return }
        try playlistcover.lege(bild, für: playlist.id)
        stand += 1
    }

    /// Danach zeigt die Playlist wieder ihr Farbbild.
    public func entferneCover(von playlist: Playlist) {
        playlistcover.entferne(für: playlist.id)
        stand += 1
    }

    /// Hängt den Titel ans Ende an; steht er schon darin, bleibt alles, wie es ist (Rückgabe false).
    @discardableResult
    public func fuegeHinzu(_ titel: Titel, zu playlist: Playlist) -> Bool {
        guard let heute = self.playlist(playlist.id), !Self.enthaelt(heute, titel) else { return false }
        aendere(heute) { $0.eintraege.append(Playlisteintrag(kennung: titel.kennung)) }
        return true
    }

    /// Ob der Titel schon in der Playlist steht, auch unter altem Pfad.
    public func enthaelt(_ playlist: Playlist, _ titel: Titel) -> Bool {
        self.playlist(playlist.id).map { Self.enthaelt($0, titel) } ?? false
    }

    /// Die Titel der Playlist, die es in `titel` (der Bibliothek) gibt, in der Reihenfolge der Playlist.
    public func titel(in playlist: Playlist, aus titel: [Titel]) -> [Titel] {
        zeilen(in: playlist, aus: titel).map(\.titel)
    }

    /// Wie `titel(in:aus:)`, dazu der Eintrag je Titel zum Umsortieren und Entfernen. Einträge, deren
    /// Datei gerade fehlt, erscheinen nicht, bleiben aber gespeichert.
    public func zeilen(in playlist: Playlist, aus titel: [Titel]) -> [Playlistzeile] {
        guard let heute = self.playlist(playlist.id) else { return [] }
        let jeName = Dictionary(grouping: titel, by: \.kennung.name)
        return heute.eintraege.compactMap { eintrag in
            let passende = (jeName[eintrag.kennung.name] ?? []).filter { $0.kennung.passt(zu: eintrag.kennung) }
            let naechster = passende.min { abs($0.dauer - eintrag.kennung.dauer) < abs($1.dauer - eintrag.kennung.dauer) }
            return naechster.map { Playlistzeile(eintrag: eintrag, titel: $0) }
        }
    }

    /// Bringt die Einträge in die Reihenfolge von `reihenfolge` (die sichtbaren, umsortiert). Einträge,
    /// die darin fehlen, behalten ihren Platz.
    public func ordne(_ playlist: Playlist, neu reihenfolge: [Playlisteintrag]) {
        aendere(playlist) { heute in
            let ids = Set(reihenfolge.map(\.id))
            var neue = reihenfolge.filter { eintrag in heute.eintraege.contains { $0.id == eintrag.id } }.makeIterator()
            heute.eintraege = heute.eintraege.map { ids.contains($0.id) ? (neue.next() ?? $0) : $0 }
        }
    }

    public func entferne(_ eintrag: Playlisteintrag, aus playlist: Playlist) {
        aendere(playlist) { $0.eintraege.removeAll { $0.id == eintrag.id } }
    }

    private static func enthaelt(_ playlist: Playlist, _ titel: Titel) -> Bool {
        playlist.eintraege.contains { $0.kennung.passt(zu: titel.kennung) }
    }

    private static func bereinigterName(_ name: String, sonst ersatz: String = "Neue Playlist") -> String {
        let text = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? ersatz : text
    }

    /// Ändert den heutigen Stand der Playlist; gelöschte bleiben gelöscht.
    private func aendere(_ playlist: Playlist, _ aenderung: (inout Playlist) -> Void) {
        guard let alt = self.playlist(playlist.id) else { return }
        var neu = alt
        aenderung(&neu)
        guard neu != alt else { return }
        speicher.speichere(neu)
        stand += 1
    }

    private func alleGespeichertenPlaylists() -> [Playlist] {
        _ = stand
        return speicher.allePlaylists()
    }

    private func alleTiteleintraege() -> [Titeldaten] {
        _ = stand
        return speicher.alleTiteldaten()
    }

    /// Der Eintrag, dessen Kennung passt; bei mehreren der mit der nächsten Länge.
    private static func eintrag(für kennung: Titelkennung, in eintraege: [Titeldaten]) -> Titeldaten? {
        let passende = eintraege.filter { $0.kennung.passt(zu: kennung) }
        return passende.min { abs($0.kennung.dauer - kennung.dauer) < abs($1.kennung.dauer - kennung.dauer) }
    }

    /// Ändert den Eintrag des Buchs (oder legt ihn an) und behält, was die Änderung nicht berührt.
    /// Der Eintrag bekommt dabei die heutige Kennung des Buchs.
    private func aendere(_ buch: Buch, _ aenderung: (inout Buchdaten) -> Void) {
        let alt = eintrag(für: buch)
        var neu = alt ?? Buchdaten(kennung: buch.kennung)
        neu.kennung = buch.kennung
        aenderung(&neu)
        guard neu != alt else { return }
        speicher.speichere(neu, statt: alt.map { [$0.kennung] } ?? [])
        stand += 1
    }

    // MARK: - Löschen

    /// Vergisst alles, was die App zum Buch merkt: Fortschritt, Tempo, Status, Lesezeichen,
    /// Korrekturen. Bleibt eine andere Datei mit passender Kennung (`bleibende`), gehören die Daten
    /// auch ihr und bleiben stehen.
    func vergiss(_ buch: Buch, bleibende: [Buch]) {
        guard !bleibende.contains(where: { $0.kennung.passt(zu: buch.kennung) }),
              let alt = eintrag(für: buch) else { return }
        speicher.loescheBuchdaten(alt.kennung)
        // Aus iCloud kann dazu noch der Eintrag unter der früheren Kennung gekommen sein.
        if let frueher = Self.fruehererEintrag(von: buch, neben: bleibende, in: speicher.alleBuchdaten()) {
            speicher.loescheBuchdaten(frueher.kennung)
        }
        stand += 1
    }

    // MARK: - Frühere Kennung

    /// Macht aus zwei Einträgen eines Buchs einen: Unter der heutigen Kennung wurde schon gehört, und aus
    /// iCloud kam der Stand unter der Kennung von vor #56 dazu. `buecher`: alle Bücher der Bibliothek;
    /// könnte der frühere Eintrag auch einem anderen davon gehören, bleibt er stehen. Rückgabe: ob sich
    /// etwas geändert hat.
    func vereinigeFruehere(aus buecher: [Buch]) -> Bool {
        var alle = speicher.alleBuchdaten()
        var geaendert = false
        for buch in buecher where buch.fruehereKennung != nil {
            guard let heute = Self.eintrag(für: buch.kennung, in: alle),
                  let frueher = Self.fruehererEintrag(von: buch, neben: buecher, in: alle) else { continue }
            speicher.schlage(frueher.kennung, zu: heute.kennung)
            alle = speicher.alleBuchdaten()
            geaendert = true
        }
        if geaendert { stand += 1 }
        return geaendert
    }

    /// Der Eintrag unter der früheren Kennung, wenn er nur zu diesem Buch gehören kann.
    private static func fruehererEintrag(von buch: Buch, neben andere: [Buch], in eintraege: [Buchdaten]) -> Buchdaten? {
        guard let kennung = buch.fruehereKennung, !kennung.passt(zu: buch.kennung),
              !andere.contains(where: { anderes in
                  !anderes.kennung.passt(zu: buch.kennung)
                      && (anderes.kennung.passt(zu: kennung) || anderes.fruehereKennung?.passt(zu: kennung) == true)
              }) else { return nil }
        return eintrag(für: kennung, in: eintraege)
    }

    /// Vergisst, was die App zu den Titeln merkt: Bewertung und Einträge in Playlists (die Playlists
    /// selbst bleiben). Titel, zu denen eine Datei in `bleibende` passt, bleiben unberührt.
    func vergiss(_ titel: [Titel], bleibende: [Titel]) {
        let weg = titel.map(\.kennung).filter { kennung in
            !bleibende.contains { $0.kennung.passt(zu: kennung) }
        }
        guard !weg.isEmpty else { return }
        let trifft = { (kennung: Titelkennung) in weg.contains { $0.passt(zu: kennung) } }
        for eintrag in speicher.alleTiteldaten() where trifft(eintrag.kennung) {
            speicher.loescheTiteldaten(eintrag.kennung)
        }
        for playlist in speicher.allePlaylists() where playlist.eintraege.contains(where: { trifft($0.kennung) }) {
            var neu = playlist
            neu.eintraege.removeAll { trifft($0.kennung) }
            speicher.speichere(neu)
        }
        stand += 1
    }

    private func eintrag(für buch: Buch) -> Buchdaten? {
        Self.eintrag(für: buch, in: alleEintraege())
    }

    /// Der Eintrag des Buchs unter seiner Kennung, sonst unter der Kennung von vor #56. Die nächste
    /// Änderung (`aendere`) zieht einen alten Eintrag auf die heutige Kennung um.
    private static func eintrag(für buch: Buch, in eintraege: [Buchdaten]) -> Buchdaten? {
        if let heute = eintrag(für: buch.kennung, in: eintraege) { return heute }
        return buch.fruehereKennung.flatMap { eintrag(für: $0, in: eintraege) }
    }

    /// Alle Einträge; registriert die Ansicht, die hier liest, für spätere Änderungen.
    private func alleEintraege() -> [Buchdaten] {
        _ = stand
        return speicher.alleBuchdaten()
    }

    /// Der Eintrag, dessen Kennung passt; bei mehreren der mit der nächsten Länge.
    private static func eintrag(für kennung: Buchkennung, in eintraege: [Buchdaten]) -> Buchdaten? {
        let passende = eintraege.filter { $0.kennung.passt(zu: kennung) }
        return passende.min { abs($0.kennung.dauer - kennung.dauer) < abs($1.kennung.dauer - kennung.dauer) }
    }
}

/// Buchdaten nur im Arbeitsspeicher: für Tests und Vorschauen.
@MainActor
public final class SpeicherImArbeitsspeicher: BuchdatenSpeicher {
    private var eintraege: [Buchdaten] = []
    private var titeleintraege: [Titeldaten] = []
    private var playlisteintraege: [Playlist] = []
    private var modus: Modus?
    private var gemerkteDarstellung = Darstellung.standard
    private var gemerktesUeberblenden: Int?
    private var gemerkteAlbumarten: [String: Albumart] = [:]

    public init() {}

    public var beiAbgleich: (() -> Void)?
    public func sichereKopie() {}

    public func albumarten() -> [String: Albumart] { gemerkteAlbumarten }
    private var gemerkteAlbumsterne: [String: Int] = [:]
    public func albumsterne() -> [String: Int] { gemerkteAlbumsterne }
    public func speichere(albumsterne: Int?, fuer albumID: String) { gemerkteAlbumsterne[albumID] = albumsterne }
    public func speichere(albumart: Albumart?, fuer albumID: String) { gemerkteAlbumarten[albumID] = albumart }

    public func letzterModus() -> Modus? { modus }
    public func speichere(letzterModus: Modus) { modus = letzterModus }

    public func darstellung() -> Darstellung { gemerkteDarstellung }
    public func speichere(darstellung: Darstellung) { gemerkteDarstellung = darstellung }

    public func ueberblenden() -> Int? { gemerktesUeberblenden }
    public func speichere(ueberblenden: Int) { gemerktesUeberblenden = ueberblenden }

    public func alleBuchdaten() -> [Buchdaten] { eintraege }

    public func speichere(_ daten: Buchdaten, statt alte: [Buchkennung]) {
        eintraege.removeAll { alte.contains($0.kennung) }
        eintraege.append(daten)
    }

    public func schlage(_ frueher: Buchkennung, zu heute: Buchkennung) {
        let beide = eintraege.filter { $0.kennung == frueher || $0.kennung == heute }
        guard !beide.isEmpty else { return }
        var neu = Buchdaten.zusammengefuehrt(beide.map { Fassung($0, geaendert: nil) })
        neu.kennung = heute
        speichere(neu, statt: beide.map(\.kennung))
    }

    public func loescheBuchdaten(_ kennung: Buchkennung) {
        eintraege.removeAll { $0.kennung == kennung }
    }

    public func alleTiteldaten() -> [Titeldaten] { titeleintraege }

    public func speichere(_ daten: Titeldaten, statt alt: Titelkennung?) {
        if let alt, let index = titeleintraege.firstIndex(where: { $0.kennung == alt }) {
            titeleintraege[index] = daten
        } else {
            titeleintraege.append(daten)
        }
    }

    public func loescheTiteldaten(_ kennung: Titelkennung) {
        titeleintraege.removeAll { $0.kennung == kennung }
    }

    public func allePlaylists() -> [Playlist] { playlisteintraege }

    public func speichere(_ playlist: Playlist) {
        if let index = playlisteintraege.firstIndex(where: { $0.id == playlist.id }) {
            playlisteintraege[index] = playlist
        } else {
            playlisteintraege.append(playlist)
        }
    }

    public func loeschePlaylist(_ id: UUID) {
        playlisteintraege.removeAll { $0.id == id }
    }
}
