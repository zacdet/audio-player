import Foundation

/// Alles aus dem Speicher als Datei daneben, nur auf diesem Gerät. Sie ist die Rückversicherung, falls
/// iOS den abgeglichenen Speicher leert.
struct Bibliothekskopie: Codable, Hashable, Sendable {
    var geraet: String
    var buecher: [Fassung<Buchdaten>]
    var titel: [Fassung<Titeldaten>]
    var playlists: [Fassung<Playlist>]
    /// `Albumart.rawValue` je `Album.id`.
    var albumarten: [String: Fassung<String>]
    var albumsterne: [String: Fassung<Int>]
    var einstellungen: Einstellungswerte
    /// true, solange nach dem Zurückholen noch etwas aus dem Speicher verschwinden kann. Neue Felder hier
    /// und in den Inhalten müssen wie dieses optional sein, sonst ist eine ältere Kopie unlesbar.
    var offen: Bool?

    static func gelesen(von datei: URL) -> Bibliothekskopie? {
        guard let inhalt = try? Data(contentsOf: datei) else { return nil }
        return try? JSONDecoder().decode(Bibliothekskopie.self, from: inhalt)
    }

    func schreiben(nach datei: URL) throws {
        try JSONEncoder().encode(self).write(to: datei, options: .atomic)
    }
}
