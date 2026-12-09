import Foundation

/// Ein Titel unter „Als Nächstes“. Derselbe Titel kann mehrfach anstehen; jeder Eintrag hat daher
/// eine eigene Kennung, über die er sich verschieben und entfernen lässt.
public struct Warteschlangeneintrag: Sendable, Hashable, Identifiable {
    public let id: UUID
    public let titel: Titel

    init(_ titel: Titel) {
        id = UUID()
        self.titel = titel
    }
}

/// Wie die Musik nach dem letzten Titel bzw. am Ende eines Titels weitergeht.
public enum Wiederholen: Sendable, Hashable {
    /// Nach dem letzten Titel hält die Wiedergabe an.
    case aus
    /// Nach dem letzten Titel geht es beim ersten weiter.
    case alle
    /// Der laufende Titel beginnt von vorn, solange nicht von Hand weitergeschaltet wird.
    case einer

    /// Die Reihenfolge des Knopfs im Musik-Player: aus → alle → einer → aus.
    var naechste: Wiederholen {
        switch self {
        case .aus: .alle
        case .alle: .einer
        case .einer: .aus
        }
    }
}

extension Array {
    /// Verschiebt die Elemente an `stellen` vor die Stelle `ziel` (gezählt vor dem Verschieben), wie
    /// `onMove` in SwiftUI es meldet; ihre Reihenfolge untereinander bleibt.
    mutating func verschiebe(von stellen: IndexSet, nach ziel: Int) {
        let bewegt = stellen.map { self[$0] }
        for stelle in stellen.reversed() { remove(at: stelle) }
        let neu = ziel - stellen.count(in: 0..<ziel)
        insert(contentsOf: bewegt, at: Swift.min(Swift.max(neu, 0), count))
    }
}

/// Reicht Zufallszahlen eines beliebigen Generators weiter, damit die Steuerung ihn speichern kann.
struct Zufallsquelle: RandomNumberGenerator {
    var basis: any RandomNumberGenerator

    mutating func next() -> UInt64 { basis.next() }
}
