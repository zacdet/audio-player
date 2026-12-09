import Foundation

/// Die Ordner `Musik/` und `Hörbücher/` im Dokumente-Ordner der App.
/// Wo eine Datei liegt, entscheidet, zu welchem Modus sie gehört.
public enum Quellordner {
    /// Der Quellordner eines Modus unterhalb von `basis` (in der App: der Dokumente-Ordner).
    public static func url(für modus: Modus, in basis: URL) -> URL {
        basis.appendingPathComponent(ordnername(für: modus), isDirectory: true)
    }

    /// Fest, unabhängig von der Bezeichnung in der App: Die Ordner gehören den Dateien des Menschen.
    private static func ordnername(für modus: Modus) -> String {
        switch modus {
        case .musik: "Musik"
        case .hoerbuecher: "Hörbücher"
        }
    }

    /// Legt die fehlenden Quellordner an; vorhandene bleiben samt Inhalt unverändert.
    public static func anlegen(in basis: URL) throws {
        for modus in Modus.allCases {
            try FileManager.default.createDirectory(
                at: url(für: modus, in: basis),
                withIntermediateDirectories: true
            )
        }
    }
}
