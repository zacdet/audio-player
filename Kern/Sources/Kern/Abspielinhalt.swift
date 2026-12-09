import Foundation

/// Was die Abspielsteuerung abspielt: ein Buch oder ein Titel, nie beides.
public enum Abspielinhalt: Sendable, Hashable {
    case buch(Buch)
    case titel(Titel)

    /// Der Modus, zu dem der Inhalt gehört.
    public var modus: Modus {
        switch self {
        case .buch: .hoerbuecher
        case .titel: .musik
        }
    }
}

/// Was der Mini-Player zeigt: einen Inhalt, wie weit er ist und ob er gerade läuft.
public struct MiniPlayer: Sendable, Hashable {
    public let inhalt: Abspielinhalt
    /// Position im Buch bzw. im Titel.
    public let position: TimeInterval
    public let spielt: Bool
}
