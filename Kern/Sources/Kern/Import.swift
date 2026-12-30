import Foundation

/// Import: Dateien aus einem anderen Ort (Teilen, „Öffnen in“, Dateiauswahl) in einen Quellordner
/// kopieren; aus dem Eingang (`Inbox`) verschieben. Der m3u-Import gehört nicht hierher, er kopiert
/// nichts (`Bibliotheksdaten.importiere`).
public enum Import {
    /// Was die Abfrage „Musik oder Hörbuch?“ vorauswählt: Hörbücher, wenn jede Datei eine `.m4b` ist
    /// (das übliche Hörbuchformat), sonst Musik. Eine Abfrage gilt für alle gemeinsam gewählten Dateien.
    public static func vorauswahl(für dateien: [URL]) -> Modus {
        let alleM4b = !dateien.isEmpty && dateien.allSatisfy { $0.pathExtension.lowercased() == "m4b" }
        return alleM4b ? .hoerbuecher : .musik
    }

    /// Kopiert `datei` in den Quellordner von `modus` unterhalb von `basis` (dem
    /// Speicherort) und gibt den Ort der Kopie zurück. `dokumente` ist der Dokumente-Ordner der App; darin
    /// liegt der Eingang, auch wenn der Speicherort ein eigener Ordner ist. Gibt es dort schon eine Datei dieses
    /// Namens, bleibt sie unverändert, und die Kopie heißt wie im Finder „Name 2.mp3“, „Name 3.mp3“, …
    @discardableResult
    public static func uebernehmen(_ datei: URL, nach modus: Modus, in basis: URL, dokumente: URL) throws -> URL {
        let ordner = Quellordner.url(für: modus, in: basis)
        // Aus dem eigenen Quellordner geöffnet (Dateien-App, „Öffnen in“): Die Datei ist schon da.
        if datei.liegt(unter: ordner) { return datei }
        // Im Eingang legt iOS Dateien ab, die eine andere App übergibt; er ist in der Dateien-App
        // sichtbar. Von dort wird verschoben statt kopiert, damit nichts doppelt liegen bleibt.
        let ausEingang = datei.liegt(unter: eingang(in: dokumente))
        let stamm = datei.deletingPathExtension().lastPathComponent
        let endung = datei.pathExtension
        var nummer = 1
        while true {
            let name = nummer == 1 ? stamm : "\(stamm) \(nummer)"
            let ziel = ordner.appendingPathComponent(endung.isEmpty ? name : "\(name).\(endung)")
            do {
                // Kein vorheriges `fileExists`: Scheitert das Kopieren an einer vorhandenen Datei,
                // kommt die nächste Nummer; so wird nie etwas überschrieben.
                if ausEingang {
                    try FileManager.default.moveItem(at: datei, to: ziel)
                } else {
                    try FileManager.default.copyItem(at: datei, to: ziel)
                }
                return ziel
            } catch CocoaError.fileWriteFileExists {
                nummer += 1
            }
        }
    }

    /// Für einen abgebrochenen Import: Was im Eingang lag, wird gelöscht, damit dort nichts liegen
    /// bleibt. Dateien von anderswo (Dateiauswahl, „Öffnen in“) bleiben unberührt.
    public static func verwerfen(_ dateien: [URL], dokumente: URL) {
        for datei in dateien where datei.liegt(unter: eingang(in: dokumente)) {
            try? FileManager.default.removeItem(at: datei)
        }
    }

    /// Hier legt iOS Dateien ab, die eine andere App übergibt.
    private static func eingang(in dokumente: URL) -> URL {
        dokumente.appendingPathComponent("Inbox", isDirectory: true)
    }
}

extension URL {
    /// Ob diese Datei irgendwo unterhalb von `ordner` liegt. Beide Seiten ohne Symlinks verglichen, weil
    /// iOS denselben Ort mal als `/var/…`, mal als `/private/var/…` liefert.
    func liegt(unter ordner: URL) -> Bool {
        let teile = ortsteile, ordnerTeile = ordner.ortsteile
        return teile.count > ordnerTeile.count && teile.starts(with: ordnerTeile)
    }

    /// Ob beide denselben Ort meinen, verglichen wie in `liegt(unter:)`.
    func istGleicherOrt(wie anderer: URL) -> Bool { ortsteile == anderer.ortsteile }

    private var ortsteile: [String] { standardizedFileURL.resolvingSymlinksInPath().pathComponents }
}
