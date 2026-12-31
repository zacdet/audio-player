import Foundation

/// Eine eigene Playlist: selbst angelegt oder einmalig aus einer `.m3u`-Datei importiert. Die Einträge
/// hängen an der Titelkennung, nicht am Pfad; ein Titel steht höchstens einmal darin.
public struct Playlist: Sendable, Hashable, Identifiable, Codable {
    public let id: UUID
    public var name: String
    /// In der Reihenfolge der Playlist, auch Einträge, deren Datei gerade fehlt.
    public var eintraege: [Playlisteintrag]
    /// Ob sie aus einer `.m3u`-Datei importiert wurde; danach ist sie eine normale Playlist.
    public var ausM3u: Bool
    public var erstellt: Date

    public init(id: UUID = UUID(), name: String, eintraege: [Playlisteintrag] = [], ausM3u: Bool = false, erstellt: Date) {
        self.id = id
        self.name = name
        self.eintraege = eintraege
        self.ausM3u = ausM3u
        self.erstellt = erstellt
    }
}

/// Ein Titel in einer Playlist, wiedererkannt über seine Kennung.
public struct Playlisteintrag: Sendable, Hashable, Identifiable, Codable {
    public let id: UUID
    public let kennung: Titelkennung

    public init(id: UUID = UUID(), kennung: Titelkennung) {
        self.id = id
        self.kennung = kennung
    }
}

/// Ein Eintrag einer Playlist mit dem Titel, der ihm in der Bibliothek entspricht.
public struct Playlistzeile: Sendable, Hashable, Identifiable {
    public let eintrag: Playlisteintrag
    public let titel: Titel

    public var id: UUID { eintrag.id }
}
