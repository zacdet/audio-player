import Foundation

/// Mehrere Bücher in fester Reihenfolge, z. B. die Bände einer Reihe.
public struct Serie: Sendable, Hashable, Identifiable {
    public let name: String
    /// In Lesereihenfolge: zuerst die Bände in deiner Reihenfolge (`Buchkorrektur.teil`), dahinter
    /// die übrigen nach `PART`-Tag, sonst Nummer am Anfang des Dateinamens, sonst natürlich sortiert.
    /// So bleibt ein später hinzugekommener Band hinter deiner Reihenfolge.
    public let buecher: [Buch]

    public init(name: String, buecher: [Buch]) {
        self.name = name
        self.buecher = buecher.sorted(by: Self.liegtVor)
    }

    public var id: String { name }

    /// Bände in deiner Reihenfolge kommen vor allen anderen; danach Bücher mit Nummer vor Büchern
    /// ohne; gleiche Nummern und Bücher ohne Nummer stehen in natürlicher Folge der Dateinamen
    /// („2“ vor „10“).
    static func liegtVor(_ a: Buch, _ b: Buch) -> Bool {
        switch (a.korrektur.teil, b.korrektur.teil) {
        case let (x?, y?) where x != y: return x < y
        case (.some, nil): return true
        case (nil, .some): return false
        default: break
        }
        switch (nummer(von: a), nummer(von: b)) {
        case let (x?, y?) where x != y: return x < y
        case (.some, nil): return true
        case (nil, .some): return false
        default: return dateiname(a).localizedStandardCompare(dateiname(b)) == .orderedAscending
        }
    }

    /// Nummer aus der Datei: `PART`-Tag, sonst Nummer am Anfang des Dateinamens.
    private static func nummer(von buch: Buch) -> Double? {
        if let teil = buch.teilAusTag, let zahl = fuehrendeZahl(in: teil) { return zahl }
        return fuehrendeZahl(in: dateiname(buch))
    }

    private static func dateiname(_ buch: Buch) -> String {
        ((buch.pfad as NSString).lastPathComponent as NSString).deletingPathExtension
    }

    /// „2“, „02 Titel“, „1.5“ oder „1,5“; Text davor zählt nicht als Nummer.
    private static func fuehrendeZahl(in text: String) -> Double? {
        guard let treffer = text.firstMatch(of: /^\s*(\d+(?:[.,]\d+)?)/) else { return nil }
        return Double(treffer.1.replacing(",", with: "."))
    }
}

/// Eine Zeile der Hörbuchliste: eine Serie oder ein Buch ohne Serie.
public enum Hoerbucheintrag: Sendable, Hashable, Identifiable {
    case serie(Serie)
    case buch(Buch)

    public var name: String {
        switch self {
        case let .serie(serie): serie.name
        case let .buch(buch): buch.name
        }
    }

    /// Wer es geschrieben hat; bei einer Serie der Autor des ersten Bands.
    public var autor: String? {
        switch self {
        case let .serie(serie): serie.buecher.first?.autor
        case let .buch(buch): buch.autor
        }
    }

    public var id: String {
        switch self {
        case let .serie(serie): "serie:\(serie.id)"
        case let .buch(buch): "buch:\(buch.id)"
        }
    }
}

extension Bibliothek {
    /// Die Serien unter `buecher`, nach Name sortiert.
    public static func serien(aus buecher: [Buch]) -> [Serie] {
        Dictionary(grouping: buecher.filter { $0.serienname != nil }) { $0.serienname! }
            .map { Serie(name: $0.key, buecher: $0.value) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Was die Hörbuchliste zeigt: jede Serie mit mehr als einem Band einmal und jedes übrige Buch
    /// einzeln, auch den einzigen Band einer Serie (etwa ein Autorenordner mit einem Buch).
    /// `sterne` braucht nur die Sortierung nach Sternen; eine Serie zählt mit ihrem besten Band.
    public static func eintraege(
        aus buecher: [Buch], sortiert: Hoerbuchsortierung = .titel, sterne: (Buch) -> Sterne? = { _ in nil }
    ) -> [Hoerbucheintrag] {
        let eintraege = serien(aus: buecher).flatMap { serie in
            serie.buecher.count > 1 ? [Hoerbucheintrag.serie(serie)] : serie.buecher.map(Hoerbucheintrag.buch)
        } + buecher.filter { $0.serienname == nil }.map(Hoerbucheintrag.buch)
        func wertung(_ eintrag: Hoerbucheintrag) -> Sterne? {
            switch eintrag {
            case let .buch(buch): sterne(buch)
            case let .serie(serie): serie.buecher.compactMap(sterne).max()
            }
        }
        let wertungen = sortiert == .sterne ? Dictionary(uniqueKeysWithValues: eintraege.map { ($0.id, wertung($0)) }) : [:]
        return eintraege.sorted { links, rechts in
            if sortiert == .sterne, let vorher = Sterne.vorher(wertungen[links.id] ?? nil, wertungen[rechts.id] ?? nil) {
                return vorher
            }
            if sortiert == .autor {
                switch (links.autor, rechts.autor) {
                case let (l?, r?) where l.localizedStandardCompare(r) != .orderedSame:
                    return l.localizedStandardCompare(r) == .orderedAscending
                case (.some, nil): return true
                case (nil, .some): return false
                default: break
                }
            }
            return links.name.localizedStandardCompare(rechts.name) == .orderedAscending
        }
    }
}

/// Ein Autor mit seinen Werken: Bücher und Serien, die er geschrieben hat.
public struct Autor: Sendable, Hashable, Identifiable {
    public let name: String
    /// Nach Titel; eine Serie zählt beim Autor ihres ersten Bands.
    public let eintraege: [Hoerbucheintrag]

    public init(name: String, eintraege: [Hoerbucheintrag]) {
        self.name = name
        self.eintraege = eintraege
    }

    public var id: String { Buchkennung.normalisiert(name) }

    /// Alle Bücher, auch die Bände der Serien, in Reihenfolge der Einträge.
    public var buecher: [Buch] {
        eintraege.flatMap { eintrag -> [Buch] in
            switch eintrag {
            case let .serie(serie): serie.buecher
            case let .buch(buch): [buch]
            }
        }
    }
}

extension Bibliothek {
    /// Die Autoren der Hörbuchliste nach Name; Bücher ohne Autor stehen am Ende unter „Unbekannt“.
    public static func autoren(aus buecher: [Buch]) -> [Autor] {
        var reihenfolge: [String] = []
        var jeAutor: [String: (name: String, eintraege: [Hoerbucheintrag])] = [:]
        for eintrag in eintraege(aus: buecher) {
            let name = eintrag.autor ?? Titel.unbekannt
            let schluessel = eintrag.autor.map(Buchkennung.normalisiert) ?? ""
            if jeAutor[schluessel] == nil {
                reihenfolge.append(schluessel)
                jeAutor[schluessel] = (name, [])
            }
            jeAutor[schluessel]!.eintraege.append(eintrag)
        }
        return reihenfolge
            .compactMap { jeAutor[$0].map { Autor(name: $0.name, eintraege: $0.eintraege) } }
            .sorted { links, rechts in
                // Ohne Autor (Schlüssel leer) ans Ende.
                let linksOhne = links.eintraege.first?.autor == nil, rechtsOhne = rechts.eintraege.first?.autor == nil
                if linksOhne != rechtsOhne { return rechtsOhne }
                return links.name.localizedStandardCompare(rechts.name) == .orderedAscending
            }
    }
}

/// Wie die Hörbuchliste sortiert ist: nach Titel (Name des Buchs oder der Serie), nach Autor oder
/// nach Sternen (beste zuerst).
public enum Hoerbuchsortierung: String, CaseIterable, Sendable {
    case titel, autor, sterne

    /// Wie die Wahl im Menü und am Knopf heißt.
    public var bezeichnung: String {
        switch self {
        case .titel: "Titel"
        case .autor: "Autor"
        case .sterne: "Sterne"
        }
    }
}
