import Foundation

/// Mehrere Bücher in fester Reihenfolge, z. B. die Bände einer Reihe.
public struct Serie: Sendable, Hashable, Identifiable {
    public let name: String
    /// In Lesereihenfolge: deine Reihenfolge (`Buchkorrektur.teil`), sonst `PART`-Tag, sonst Nummer am
    /// Anfang des Dateinamens, sonst natürlich sortiert. Alle drei teilen sich eine Zahlenfolge.
    public let buecher: [Buch]

    public init(name: String, buecher: [Buch]) {
        self.name = name
        self.buecher = buecher.sorted(by: Self.liegtVor)
    }

    public var id: String { name }

    /// Bücher mit Nummer kommen vor Büchern ohne; gleiche Nummern und Bücher ohne Nummer stehen
    /// in natürlicher Folge der Dateinamen („2“ vor „10“).
    static func liegtVor(_ a: Buch, _ b: Buch) -> Bool {
        switch (nummer(von: a), nummer(von: b)) {
        case let (x?, y?) where x != y: return x < y
        case (.some, nil): return true
        case (nil, .some): return false
        default: return dateiname(a).localizedStandardCompare(dateiname(b)) == .orderedAscending
        }
    }

    private static func nummer(von buch: Buch) -> Double? {
        if let teil = buch.korrektur.teil { return teil }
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

    /// Was die Hörbuchliste zeigt: jede Serie einmal und jedes Buch ohne Serie, nach Name sortiert.
    public static func eintraege(aus buecher: [Buch]) -> [Hoerbucheintrag] {
        let serien = serien(aus: buecher).map(Hoerbucheintrag.serie)
        let einzeln = buecher.filter { $0.serienname == nil }.map(Hoerbucheintrag.buch)
        return (serien + einzeln).sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}
