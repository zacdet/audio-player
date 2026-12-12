import Foundation

/// Was die Suche findet: je nach Modus nur Bücher oder nur Musik, nie beides.
public enum Suchergebnis: Sendable, Hashable {
    /// Bücher in der Reihenfolge der Bibliothek.
    case hoerbuecher(buecher: [Buch])
    /// Künstler, Alben und Titel, je in der Reihenfolge der Musikbibliothek.
    case musik(kuenstler: [Kuenstler], alben: [Album], titel: [Titel])

    public var istLeer: Bool {
        switch self {
        case let .hoerbuecher(buecher): buecher.isEmpty
        case let .musik(kuenstler, alben, titel): kuenstler.isEmpty && alben.isEmpty && titel.isEmpty
        }
    }
}

/// Sucht in der Bibliothek des aktiven Modus. Jedes Wort des Suchbegriffs muss in einem der Felder
/// vorkommen, ohne Rücksicht auf Groß- und Kleinschreibung und Akzente.
public enum Suche {
    public static func treffer(für suchbegriff: String, im modus: Modus, buecher: [Buch], musik: Musikbibliothek) -> Suchergebnis {
        let woerter = suchbegriff.split(whereSeparator: \.isWhitespace).map(String.init)
        func passt(_ felder: [String?]) -> Bool {
            !woerter.isEmpty && woerter.allSatisfy { wort in
                felder.contains { $0?.localizedStandardContains(wort) == true }
            }
        }
        switch modus {
        case .hoerbuecher:
            return .hoerbuecher(buecher: buecher.filter { passt([$0.name, $0.autor, $0.sprecher, $0.serienname]) })
        case .musik:
            return .musik(
                kuenstler: musik.kuenstler.filter { passt([$0.name]) },
                alben: musik.alben.filter { passt([$0.name, $0.kuenstler]) },
                titel: musik.titel.filter { passt([$0.name, $0.kuenstler, $0.album]) }
            )
        }
    }
}
