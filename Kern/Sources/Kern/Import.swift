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

    /// Kopiert `datei` in den Quellordner von `modus` unterhalb von `basis` (in der App: der
    /// Dokumente-Ordner) und gibt den Ort der Kopie zurück. Gibt es dort schon eine Datei dieses
    /// Namens, bleibt sie unverändert, und die Kopie heißt wie im Finder „Name 2.mp3“, „Name 3.mp3“, …
    @discardableResult
    public static func uebernehmen(_ datei: URL, nach modus: Modus, in basis: URL) throws -> URL {
        let ordner = Quellordner.url(für: modus, in: basis)
        // Aus dem eigenen Quellordner geöffnet (Dateien-App, „Öffnen in“): Die Datei ist schon da.
        if liegt(datei, unter: ordner) { return datei }
        // Im Eingang legt iOS Dateien ab, die eine andere App übergibt; er ist in der Dateien-App
        // sichtbar. Von dort wird verschoben statt kopiert, damit nichts doppelt liegen bleibt.
        let ausEingang = liegt(datei, unter: eingang(in: basis))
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
    public static func verwerfen(_ dateien: [URL], in basis: URL) {
        for datei in dateien where liegt(datei, unter: eingang(in: basis)) {
            try? FileManager.default.removeItem(at: datei)
        }
    }

    /// Hier legt iOS Dateien ab, die eine andere App übergibt.
    private static func eingang(in basis: URL) -> URL {
        basis.appendingPathComponent("Inbox", isDirectory: true)
    }

    /// Ob `datei` irgendwo unterhalb von `ordner` liegt. Beide Seiten ohne Symlinks verglichen, weil
    /// iOS denselben Ort mal als `/var/…`, mal als `/private/var/…` liefert.
    private static func liegt(_ datei: URL, unter ordner: URL) -> Bool {
        let dateiTeile = datei.standardizedFileURL.resolvingSymlinksInPath().pathComponents
        let ordnerTeile = ordner.standardizedFileURL.resolvingSymlinksInPath().pathComponents
        return dateiTeile.count > ordnerTeile.count && Array(dateiTeile.prefix(ordnerTeile.count)) == ordnerTeile
    }
}
