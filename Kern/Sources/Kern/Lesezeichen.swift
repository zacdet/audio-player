import Foundation

/// Eine gemerkte Stelle in einem Buch, optional mit Notiz.
public struct Lesezeichen: Sendable, Hashable, Identifiable, Codable {
    public let id: UUID
    /// Stelle im Buch in Sekunden.
    public var position: TimeInterval
    /// Ohne Notiz nil, nie leer.
    public var notiz: String?
    public var erstellt: Date

    public init(id: UUID = UUID(), position: TimeInterval, notiz: String? = nil, erstellt: Date) {
        self.id = id
        self.position = position
        self.notiz = Self.bereinigt(notiz)
        self.erstellt = erstellt
    }

    /// Nur Leerzeichen oder leer zählt als keine Notiz.
    static func bereinigt(_ notiz: String?) -> String? {
        guard let text = notiz?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        return text
    }
}
