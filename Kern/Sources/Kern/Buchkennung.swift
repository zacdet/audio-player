import Foundation

/// Woran ein Buch wiedererkannt wird (ADR 0002): normalisierter Originalname und Gesamtlänge
/// (±1 Minute). Daten hängen an dieser Kennung, nicht am Pfad.
public struct Buchkennung: Sendable, Hashable, Codable {
    /// Originalname, normalisiert: ohne Groß-/Kleinschreibung, Akzente und doppelte Leerzeichen.
    public let name: String
    public let dauer: TimeInterval

    /// Wie weit die Länge abweichen darf, damit es dasselbe Buch ist.
    public static let toleranz: TimeInterval = 60

    public init(originalname: String, dauer: TimeInterval) {
        self.name = Self.normalisiert(originalname)
        self.dauer = dauer
    }

    /// Aus einem gespeicherten, schon normalisierten Namen.
    init(normalisiertemNamen name: String, dauer: TimeInterval) {
        self.name = name
        self.dauer = dauer
    }

    /// Ob `andere` dasselbe Buch meint.
    public func passt(zu andere: Buchkennung) -> Bool {
        name == andere.name && abs(dauer - andere.dauer) <= Self.toleranz
    }

    static func normalisiert(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }
}
