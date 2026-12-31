import Foundation

/// Die Ordner `Musik/` und `Hörbücher/` im Speicherort (`Speicherort`).
/// Wo eine Datei liegt, entscheidet, zu welchem Modus sie gehört.
public enum Quellordner {
    /// Der Quellordner eines Modus unterhalb von `basis` (in der App: der Speicherort).
    public static func url(für modus: Modus, in basis: URL) -> URL {
        basis.appendingPathComponent(ordnername(für: modus), isDirectory: true)
    }

    /// Fest, unabhängig von der Bezeichnung in der App: Die Ordner gehören den Dateien des Menschen.
    static func ordnername(für modus: Modus) -> String {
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

    /// Wie im Finder, wenn der Name vergeben ist: „Name.mp3“, „Name 2.mp3“, „Name 3.mp3“, …
    static func dateiname(_ name: String, nummer: Int) -> String {
        guard nummer > 1 else { return name }
        let endung = (name as NSString).pathExtension
        let stamm = "\((name as NSString).deletingPathExtension) \(nummer)"
        return endung.isEmpty ? stamm : "\(stamm).\(endung)"
    }

    /// Wirft `OrdnerNichtErreichbar`, wenn sich `ordner` nicht auflisten lässt. Wer aus dem Ordner liest
    /// oder darin löscht, fragt das vorher: Ein fehlender Ordner sähe sonst aus wie ein leerer.
    static func pruefen(_ ordner: URL) throws {
        do {
            _ = try FileManager.default.contentsOfDirectory(atPath: ordner.path)
        } catch {
            throw OrdnerNichtErreichbar()
        }
    }

    /// Der Quellordner, unter dem `datei` mit dem relativen Pfad `pfad` liegt.
    static func wurzel(von datei: URL, pfad: String) -> URL {
        pfad.split(separator: "/").reduce(datei) { ort, _ in ort.deletingLastPathComponent() }
    }
}

/// Der Speicherort oder ein Quellordner darin ist gerade nicht da oder nicht lesbar. Das heißt nicht,
/// dass er leer ist: Einlesestand und Bibliotheksdaten bleiben dann, wie sie sind.
public struct OrdnerNichtErreichbar: LocalizedError {
    public init() {}
    public var errorDescription: String? { "Der Ordner mit deinen Dateien ist gerade nicht erreichbar." }
}
