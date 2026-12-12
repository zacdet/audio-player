import Foundation

/// Wie Alben und Singles in der Musik sortiert sind.
public enum Albensortierung: String, CaseIterable, Sendable {
    /// A–Z nach Albumname, bei gleichem Namen nach Künstler.
    case name
    /// Nach Albumkünstler, darin nach Jahr (älteste zuerst), dann Name.
    case interpret
    /// Älteste zuerst; ohne Jahr am Ende, nach Name.
    case jahrAufsteigend
    /// Neueste zuerst; ohne Jahr am Ende, nach Name.
    case jahrAbsteigend

    /// Wie die Wahl im Menü heißt.
    public var bezeichnung: String {
        switch self {
        case .name: "A–Z"
        case .interpret: "Interpret"
        case .jahrAufsteigend: "Jahr, älteste zuerst"
        case .jahrAbsteigend: "Jahr, neueste zuerst"
        }
    }

    public func sortiert(_ alben: [Album]) -> [Album] {
        alben.sorted { links, rechts in
            switch self {
            case .name:
                break
            case .interpret:
                let vergleich = links.kuenstler.localizedStandardCompare(rechts.kuenstler)
                if vergleich != .orderedSame { return vergleich == .orderedAscending }
                if let vorher = Self.nachJahr(links, rechts, neuesteZuerst: false) { return vorher }
            case .jahrAufsteigend, .jahrAbsteigend:
                if let vorher = Self.nachJahr(links, rechts, neuesteZuerst: self == .jahrAbsteigend) { return vorher }
            }
            let vergleich = links.name.localizedStandardCompare(rechts.name)
            if vergleich != .orderedSame { return vergleich == .orderedAscending }
            return links.kuenstler.localizedStandardCompare(rechts.kuenstler) == .orderedAscending
        }
    }

    /// Nil, wenn das Jahr nicht entscheidet (gleich oder beide ohne).
    private static func nachJahr(_ links: Album, _ rechts: Album, neuesteZuerst: Bool) -> Bool? {
        switch (links.jahr, rechts.jahr) {
        case let (l?, r?) where l != r: neuesteZuerst ? l > r : l < r
        case (.some, nil): true
        case (nil, .some): false
        default: nil
        }
    }
}
