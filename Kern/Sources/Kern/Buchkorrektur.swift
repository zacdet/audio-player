import Foundation

/// Was du in der App an einem Buch korrigiert hast. Geht den Angaben der Datei (Tags, Ordner,
/// Dateiname) vor; die Datei selbst bleibt unverändert. Jedes Feld nil heißt: keine Korrektur.
public struct Buchkorrektur: Sendable, Hashable, Codable {
    /// Der Name in der App statt des Originalnamens.
    public var name: String?
    /// Der Autor in der App statt des Autors aus Tags oder Dateiname.
    public var autor: String?
    /// Die Serie statt `SERIES`-Tag und Ordner.
    public var serie: Serienzuordnung?
    /// Die Stelle in der Serie statt `PART`-Tag und Nummer im Dateinamen, ab 1.
    public var teil: Double?

    public init(name: String? = nil, autor: String? = nil, serie: Serienzuordnung? = nil, teil: Double? = nil) {
        self.name = name
        self.autor = autor
        self.serie = serie
        self.teil = teil
    }

    /// Nichts korrigiert: Es gilt, was die Datei sagt.
    public static let keine = Buchkorrektur()
}

/// Wohin du ein Buch gestellt hast: in eine Serie oder ausdrücklich in keine, auch wenn Tag oder
/// Ordner eine nennen.
public enum Serienzuordnung: Sendable, Hashable, Codable {
    /// Aus jeder Serie genommen.
    case keine
    /// In die Serie mit diesem Namen gestellt.
    case serie(String)
}
