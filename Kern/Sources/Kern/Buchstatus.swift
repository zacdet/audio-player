/// Wie weit ein Buch gehört ist. Wird beim Hören automatisch gesetzt und lässt sich von Hand ändern.
public enum Buchstatus: String, Sendable, Hashable, CaseIterable {
    case neu, angefangen, gehoert
}
