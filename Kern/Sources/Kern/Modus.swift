/// Musik oder Hörbücher. Immer ist genau ein Modus aktiv.
public enum Modus: String, CaseIterable, Sendable {
    case musik
    case hoerbuecher

    /// Wie der Modus in der App heißt.
    public var bezeichnung: String {
        switch self {
        case .musik: "Musik"
        case .hoerbuecher: "Hörbücher"
        }
    }
}
