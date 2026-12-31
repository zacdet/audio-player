import Foundation

// Doppelte Einträge zusammenführen (#116, ADR 0002). Zwei Geräte, oder eins vor und nach einer
// Neuinstallation, legen zu demselben Buch je einen Eintrag an; über iCloud liegen dann beide in jedem
// Speicher. Alles hier ist eine reine Funktion über die Menge der Einträge: Die Reihenfolge, in der sie
// ankommen, ändert nichts, also bilden alle Geräte dasselbe Ergebnis. Gelöscht wird dabei nie etwas,
// deshalb können sich zwei Geräte auch nichts gegenseitig wegnehmen.

/// Ein Eintrag, wie ihn ein Gerät geschrieben hat.
struct Fassung<Inhalt: Hashable & Sendable>: Hashable, Sendable {
    var inhalt: Inhalt
    /// Wann dieser Inhalt zuletzt von Hand geändert wurde; nil bei Daten aus Version 1.0.
    var geaendert: Date?

    init(_ inhalt: Inhalt, geaendert: Date?) {
        self.inhalt = inhalt
        self.geaendert = geaendert
    }

    /// Die Zeit zum Vergleichen: Daten aus 1.0 sind älter als alles.
    fileprivate var zeit: Date { geaendert ?? .distantPast }
}

extension Fassung: Codable where Inhalt: Codable {}

/// Teilt in Gruppen, die dasselbe meinen: gleicher Name, Länge höchstens `toleranz` über der kürzesten
/// der Gruppe. „Passt zu“ allein reicht nicht, denn es gilt nicht über Ketten hinweg (3600 passt zu
/// 3650 und 3650 zu 3700, aber 3600 nicht zu 3700).
func gruppiert<Eintrag, Name: Hashable>(
    _ eintraege: [Eintrag], toleranz: TimeInterval, nach merkmal: (Eintrag) -> (name: Name, dauer: TimeInterval)
) -> [[Eintrag]] {
    Dictionary(grouping: eintraege) { merkmal($0).name }.values.flatMap { gleichnamige in
        var gruppen: [[Eintrag]] = []
        var kuerzeste = -TimeInterval.infinity
        for eintrag in gleichnamige.sorted(by: { merkmal($0).dauer < merkmal($1).dauer }) {
            let dauer = merkmal(eintrag).dauer
            if dauer - kuerzeste > toleranz {
                gruppen.append([])
                kuerzeste = dauer
            }
            gruppen[gruppen.count - 1].append(eintrag)
        }
        return gruppen
    }
}

/// Entscheidet bei sonst gleichem Rang. Welcher Text gewinnt, ist egal; wichtig ist, dass jedes Gerät
/// denselben wählt.
private func gleichstand(_ links: some Any, _ rechts: some Any) -> Bool {
    String(describing: links) > String(describing: rechts)
}

extension Buchdaten {
    /// Ein Buch aus allen seinen Einträgen (mindestens einem). Stelle und Status kommen aus dem zuletzt
    /// gehörten Eintrag. Tempo, Sterne und Korrekturen gelten je für sich, wie zuletzt geändert; ein
    /// Eintrag ohne Angabe verdeckt keinen mit. Lesezeichen werden vereinigt.
    static func zusammengefuehrt(_ fassungen: [Fassung<Buchdaten>]) -> Buchdaten {
        precondition(!fassungen.isEmpty)
        // Lesezeichen haben keine feste Reihenfolge und dürfen den Gleichstand nicht entscheiden.
        let ohneLesezeichen = fassungen.map { fassung in
            var fassung = fassung
            fassung.inhalt.lesezeichen = []
            return fassung
        }
        let gehoert = ohneLesezeichen.min { links, rechts in
            let l = links.inhalt, r = rechts.inhalt
            if l.zuletztGehoert != r.zuletztGehoert { return l.zuletztGehoert ?? .distantPast > r.zuletztGehoert ?? .distantPast }
            if (l.status == nil) != (r.status == nil) { return l.status != nil }
            if l.position != r.position { return l.position > r.position }
            if links.zeit != rechts.zeit { return links.zeit > rechts.zeit }
            return gleichstand(l, r)
        }!.inhalt
        let geaendert = ohneLesezeichen.sorted { links, rechts in
            links.zeit != rechts.zeit ? links.zeit > rechts.zeit : gleichstand(links.inhalt, rechts.inhalt)
        }.map(\.inhalt)

        var ergebnis = gehoert
        ergebnis.tempo = geaendert.first { $0.tempo != 1 }?.tempo ?? 1
        ergebnis.halbeSterne = geaendert.lazy.compactMap(\.halbeSterne).first
        ergebnis.korrektur.name = geaendert.lazy.compactMap(\.korrektur.name).first
        ergebnis.korrektur.autor = geaendert.lazy.compactMap(\.korrektur.autor).first
        // Die Stelle zählt nur in ihrer Serie.
        let einordnung = geaendert.first { $0.korrektur.serie != nil || $0.korrektur.teil != nil }?.korrektur
        ergebnis.korrektur.serie = einordnung?.serie
        ergebnis.korrektur.teil = einordnung?.teil
        ergebnis.lesezeichen = Lesezeichen.vereinigt(fassungen.flatMap(\.inhalt.lesezeichen))
        return ergebnis
    }
}

extension Lesezeichen {
    /// Jedes Lesezeichen einmal, nach Stelle.
    static func vereinigt(_ alle: [Lesezeichen]) -> [Lesezeichen] {
        Dictionary(alle.map { ($0.id, $0) }, uniquingKeysWith: { gleichstand($0, $1) ? $0 : $1 }).values.sorted {
            ($0.position, $0.erstellt, $0.id.uuidString) < ($1.position, $1.erstellt, $1.id.uuidString)
        }
    }
}

extension Titeldaten {
    /// Ein Titel aus allen seinen Einträgen (mindestens einem): Es gilt die letzte Änderung, auch wenn
    /// sie die Bewertung aufgehoben hat.
    static func zusammengefuehrt(_ fassungen: [Fassung<Titeldaten>]) -> Titeldaten {
        fassungen.min { links, rechts in
            if links.zeit != rechts.zeit { return links.zeit > rechts.zeit }
            let l = links.inhalt.bewertung, r = rechts.inhalt.bewertung
            if (l == nil) != (r == nil) { return l != nil }
            return gleichstand(links.inhalt, rechts.inhalt)
        }!.inhalt
    }
}

extension Playlist {
    /// Eine Playlist aus allen Fassungen mit derselben `id` (mindestens einer): Name wie zuletzt
    /// geändert, die Titel aller Fassungen, jeder einmal.
    static func zusammengefuehrt(_ fassungen: [Fassung<Playlist>]) -> Playlist {
        zusammengefuehrt(
            fassungen, eintraege: fassungen.flatMap { fassung in fassung.inhalt.eintraege.enumerated().map { ($0.offset, $0.element) } }
        )
    }

    /// `eintraege`: die Einträge aller Fassungen mit ihrer Stelle; die in den Fassungen selbst zählen nicht.
    static func zusammengefuehrt(_ fassungen: [Fassung<Playlist>], eintraege: [(stelle: Int, eintrag: Playlisteintrag)]) -> Playlist {
        var ergebnis = fassungen.map { fassung in
            var fassung = fassung
            fassung.inhalt.eintraege = []
            return fassung
        }.min { links, rechts in
            links.zeit != rechts.zeit ? links.zeit > rechts.zeit : gleichstand(links.inhalt, rechts.inhalt)
        }!.inhalt
        // Zwei Geräte können denselben Titel je selbst angehängt haben. Gesucht wird nur unter
        // gleichnamigen, sonst dauerte das bei langen Playlists.
        var gesehen: [String: [Titelkennung]] = [:]
        for (_, eintrag) in eintraege.sorted(by: { ($0.stelle, $0.eintrag.id.uuidString) < ($1.stelle, $1.eintrag.id.uuidString) }) {
            let name = eintrag.kennung.name
            guard !gesehen[name, default: []].contains(where: { $0.passt(zu: eintrag.kennung) }) else { continue }
            gesehen[name, default: []].append(eintrag.kennung)
            ergebnis.eintraege.append(eintrag)
        }
        return ergebnis
    }
}

/// Die Einstellungen, wie sie gespeichert sind; nil heißt nie gewählt.
struct Einstellungswerte: Hashable, Sendable, Codable {
    var letzterModus: String?
    var erscheinungsbild: String?
    var akzentfarbe: String?
    var ueberblenden: Int?

    /// Jede Einstellung für sich, wie zuletzt gesetzt. So verdeckt ein frisch installiertes Lauscher, in
    /// dem erst der Modus gewechselt wurde, nicht die gesicherte Akzentfarbe.
    static func zusammengefuehrt(_ fassungen: [Fassung<Einstellungswerte>]) -> Einstellungswerte {
        let sortiert = fassungen.sorted { links, rechts in
            links.zeit != rechts.zeit ? links.zeit > rechts.zeit : gleichstand(links.inhalt, rechts.inhalt)
        }.map(\.inhalt)
        return Einstellungswerte(
            letzterModus: sortiert.lazy.compactMap(\.letzterModus).first,
            erscheinungsbild: sortiert.lazy.compactMap(\.erscheinungsbild).first,
            akzentfarbe: sortiert.lazy.compactMap(\.akzentfarbe).first,
            ueberblenden: sortiert.lazy.compactMap(\.ueberblenden).first
        )
    }
}
