import Foundation

/// Wie die App auf einen Ordner außerhalb ihres eigenen Speichers zugreift und ihn sich merkt. In der
/// App `Systemfreigabe`, in Tests eine Attrappe.
@MainActor
public protocol Ordnerfreigabe {
    /// Womit sich `ordner` nach einem Neustart wiederfinden lässt; der Zugriff muss dafür offen sein.
    func merkzettel(für ordner: URL) throws -> Data
    /// Der Ordner zum Merkzettel. `veraltet`: gilt noch, sollte aber erneuert werden.
    func aufloesen(_ merkzettel: Data) throws -> (ordner: URL, veraltet: Bool)
    /// Öffnet den Zugriff; nur nach `true` gehört ein `schliessen` dazu.
    func oeffnen(_ ordner: URL) -> Bool
    func schliessen(_ ordner: URL)
    func lage(von ordner: URL) -> Ordnerlage
}

/// Was über den Ort eines Ordners bekannt ist; nil: das System sagt es nicht.
public struct Ordnerlage: Sendable, Hashable {
    let pfad: String
    let inICloud: Bool?
    /// Falsch bei Netzlaufwerken.
    let lokal: Bool?
    /// Wahr bei USB-Sticks und Speicherkarten.
    let wechselbar: Bool?

    public init(pfad: String, inICloud: Bool? = nil, lokal: Bool? = nil, wechselbar: Bool? = nil) {
        self.pfad = pfad
        self.inICloud = inICloud
        self.lokal = lokal
        self.wechselbar = wechselbar
    }

    /// In iCloud Drive, bei einem anderen Anbieter, im Netz oder auf einem Stick: Dort können Dateien
    /// jederzeit fehlen oder erst geladen werden müssen. Abgelehnt wird, was sich als solcher Ort zu
    /// erkennen gibt, statt nur bekannte Orte zu erlauben: Wo „Auf meinem iPhone“ liegt, ist nirgends
    /// zugesichert.
    var nichtAufDemIPhone: Bool {
        let anbieterordner: Set = ["Mobile Documents", "CloudStorage"]
        return inICloud == true || lokal == false || wechselbar == true
            || pfad.split(separator: "/").contains { anbieterordner.contains(String($0)) }
    }

    /// Im Papierkorb der Dateien-App; dort löscht iOS ihn später endgültig.
    var imPapierkorb: Bool { pfad.split(separator: "/").contains(".Trash") }
}

/// Freigaben des Systems: Bookmarks und „security-scoped“ Zugriff.
public struct Systemfreigabe: Ordnerfreigabe {
    public init() {}

    public func merkzettel(für ordner: URL) throws -> Data {
        try ordner.bookmarkData()
    }

    public func aufloesen(_ merkzettel: Data) throws -> (ordner: URL, veraltet: Bool) {
        var veraltet = false
        // Ohne die Option öffnet schon das Auflösen den Zugriff, und kein `schliessen` gehörte dazu.
        let ordner = try URL(
            resolvingBookmarkData: merkzettel, options: .withoutImplicitStartAccessing, bookmarkDataIsStale: &veraltet
        )
        return (ordner, veraltet)
    }

    public func oeffnen(_ ordner: URL) -> Bool { ordner.startAccessingSecurityScopedResource() }
    public func schliessen(_ ordner: URL) { ordner.stopAccessingSecurityScopedResource() }

    public func lage(von ordner: URL) -> Ordnerlage {
        let werte = try? ordner.resourceValues(forKeys: [.isUbiquitousItemKey, .volumeIsLocalKey, .volumeIsRemovableKey])
        return Ordnerlage(
            pfad: ordner.resolvingSymlinksInPath().path, inICloud: werte?.isUbiquitousItem,
            lokal: werte?.volumeIsLocal, wechselbar: werte?.volumeIsRemovable
        )
    }
}
