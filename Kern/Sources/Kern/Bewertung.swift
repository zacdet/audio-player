import Foundation

/// „Gefällt mir“ oder „Gefällt mir nicht“ für einen Titel; ohne Bewertung (nil) ist ein Titel neutral.
public enum Bewertung: String, Sendable, Hashable, Codable, CaseIterable {
    case gefaelltMir
    case gefaelltMirNicht
}

/// Was die App je Musiktitel merkt. Hängt an der Titelkennung, nicht am Pfad.
public struct Titeldaten: Sendable, Hashable, Codable {
    public var kennung: Titelkennung
    public var bewertung: Bewertung?

    public init(kennung: Titelkennung, bewertung: Bewertung? = nil) {
        self.kennung = kennung
        self.bewertung = bewertung
    }
}
