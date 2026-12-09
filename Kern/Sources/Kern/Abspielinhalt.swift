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

    /// Name des Buchs bzw. Titel des Musikstücks.
    public var name: String {
        switch self {
        case let .buch(buch): buch.name
        case let .titel(titel): titel.name
        }
    }

    public var dauer: TimeInterval {
        switch self {
        case let .buch(buch): buch.dauer
        case let .titel(titel): titel.dauer
        }
    }

    /// Anteil von `position` an der Dauer, 0…1.
    public func anteil(bei position: TimeInterval) -> Double {
        guard dauer > 0 else { return 0 }
        return (position / dauer).begrenzt(auf: 0...1)
    }
}

/// Was der Mini-Player zeigt: einen Inhalt, wie weit er ist und ob er gerade läuft.
public struct MiniPlayer: Sendable, Hashable {
    public let inhalt: Abspielinhalt
    /// Position im Buch bzw. im Titel.
    public let position: TimeInterval
    public let spielt: Bool
}
