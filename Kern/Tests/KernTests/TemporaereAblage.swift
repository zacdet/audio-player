import Foundation

/// Ort für eine SwiftData-Ablage im temporären Ordner; der Test räumt sie mit
/// `wegraeumen(_:)` in einem `defer` wieder weg.
func temporaereAblage() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("KernTests-\(UUID().uuidString).store")
}

/// Löscht die Ablage samt den Begleitdateien von SQLite und der lokalen Kopie.
func wegraeumen(_ ablage: URL) {
    for endung in ["", "-shm", "-wal", ".kopie"] {
        try? FileManager.default.removeItem(atPath: ablage.path + endung)
    }
}
