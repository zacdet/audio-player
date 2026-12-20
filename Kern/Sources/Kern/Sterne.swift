import Foundation

/// Deine Wertung eines Albums oder Hörbuchs: 0,5 bis 5 Sterne in halben Schritten. Keine Wertung ist
/// nil, nicht 0. Nicht zu verwechseln mit der `Bewertung` eines Titels (Gefällt mir / nicht).
public struct Sterne: Sendable, Hashable, Comparable {
    /// Halbe Sterne, 1…10.
    public let halbe: Int

    public static let bereich = 1...10

    public init?(halbe: Int) {
        guard Self.bereich.contains(halbe) else { return nil }
        self.halbe = halbe
    }

    /// Gerundet auf halbe Sterne; unter 0,25 gibt es keine Wertung.
    public init?(wert: Double) {
        self.init(halbe: Int((wert * 2).rounded()))
    }

    /// 4,5 für neun halbe Sterne.
    public var wert: Double { Double(halbe) / 2 }

    /// „4,5“ bzw. „4“, wie unter Cover und in Zeilen.
    public var text: String {
        halbe.isMultiple(of: 2) ? "\(halbe / 2)" : "\(halbe / 2),5"
    }

    public static func < (links: Sterne, rechts: Sterne) -> Bool { links.halbe < rechts.halbe }

    /// Wertung nach einem Tipp auf Stern `stern` (1…5): linke Hälfte gibt einen halben, rechte einen
    /// ganzen. Ein Tipp auf den Wert, der schon gilt, löscht die Wertung.
    public static func nachTipp(stern: Int, rechteHaelfte: Bool, bisher: Sterne?) -> Sterne? {
        guard let neu = Sterne(halbe: stern * 2 - (rechteHaelfte ? 0 : 1)) else { return bisher }
        return neu == bisher ? nil : neu
    }
}

extension Bibliotheksdaten {
    public func sterne(von buch: Buch) -> Sterne? {
        buchsterne(buch).flatMap(Sterne.init(halbe:))
    }

    public func setze(sterne: Sterne?, von buch: Buch) {
        merke(buchsterne: sterne?.halbe, von: buch)
    }

    public func sterne(von album: Album) -> Sterne? {
        gemerkteAlbumsterne(album.id).flatMap(Sterne.init(halbe:))
    }

    public func setze(sterne: Sterne?, von album: Album) {
        merke(albumsterne: sterne?.halbe, fuer: album.id)
    }
}
