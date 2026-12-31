import Foundation

/// Der Einlesestand eines Quellordners: was Lauscher beim letzten Einlesen je Datei gelesen hat,
/// samt Größe und Änderungsdatum der Datei. Damit erscheint die Bibliothek beim Start sofort, und
/// geöffnet werden nur Dateien, die neu sind oder sich geändert haben.
///
/// Eine eigene Datei im Speicher der App, nicht in SwiftData: Der Stand lässt sich jederzeit aus den
/// Dateien neu bilden und gehört deshalb weder in die Datensicherung noch in eine spätere
/// Synchronisierung (ADR 0002). Pfade stehen darin relativ zum Quellordner, denn der Pfad des
/// App-Containers kann sich mit jedem Aufspielen ändern.
public struct Einlesestand: Sendable, Hashable {
    /// Wo der Stand liegt.
    public let datei: URL

    public init(datei: URL) {
        self.datei = datei
    }

    /// Der Stand eines Modus unterhalb von `basis` (in der App: Application Support). Dort und nicht
    /// in `Caches`, weil iOS `Caches` bei knappem Speicher leert und dann wieder alles gelesen würde.
    /// `ordner`: Kennung eines eigenen Ordners; ohne sie der Stand des Standardordners.
    public init(für modus: Modus, in basis: URL, ordner: String? = nil) {
        self.init(datei: Self.ablage(in: basis, ordner: ordner).appendingPathComponent("\(modus.rawValue).plist"))
    }

    /// Entfernt die Stände beider Modi für einen eigenen Ordner.
    static func entferne(ordner: String, in basis: URL) {
        try? FileManager.default.removeItem(at: ablage(in: basis, ordner: ordner))
    }

    private static func ablage(in basis: URL, ordner: String?) -> URL {
        let alle = basis.appendingPathComponent("Einlesestand", isDirectory: true)
        return ordner.map { alle.appendingPathComponent($0, isDirectory: true) } ?? alle
    }

    /// Hochzählen, sobald `Bibliothek` aus derselben Datei etwas anderes liest (neuer Tag, andere
    /// Regel, neues Feld): Ein Stand mit anderer Version gilt als nicht vorhanden, dann wird einmal
    /// alles neu gelesen.
    static let version = 1
}

/// Ein eingelesener Quellordner und was dafür zu tun war.
public struct Abgleich<Inhalt: Sendable>: Sendable {
    public let inhalt: Inhalt
    /// Relative Pfade der Dateien, die geöffnet wurden, weil sie neu oder geändert waren oder weil
    /// alles neu gelesen wurde.
    public let gelesen: [String]
    /// Relative Pfade im Einlesestand, deren Datei es nicht mehr gibt.
    public let entfernt: [String]
}

/// Woran eine unveränderte Datei erkannt wird, ohne sie zu öffnen.
struct Dateistempel: Codable, Hashable, Sendable {
    let groesse: Int
    let geaendert: Date
}

/// Eine Audiodatei im Quellordner, wie die Aufzählung sie findet.
struct Fund: Sendable {
    let url: URL
    /// Relativ zum Quellordner.
    let pfad: String
    /// Nil, wenn das Dateisystem Größe oder Datum nicht nennt; dann wird die Datei immer gelesen.
    let stempel: Dateistempel?
}

/// Was der Einlesestand je Datei festhält. `Angaben` ist alles, was aus der Datei gelesen wurde.
struct GemerkteDatei<Angaben: Codable & Hashable & Sendable>: Codable, Hashable, Sendable {
    let stempel: Dateistempel
    var angaben: Angaben
}

private struct GemerkterOrdner<Angaben: Codable & Hashable & Sendable>: Codable {
    let version: Int
    /// Nach relativem Pfad.
    let dateien: [String: GemerkteDatei<Angaben>]
}

extension Einlesestand {
    /// Der gemerkte Stand; nil, wenn es keinen gibt, er nicht lesbar ist oder eine andere Version hat.
    func laden<Angaben>(_: Angaben.Type = Angaben.self) -> [String: GemerkteDatei<Angaben>]? {
        guard let daten = try? Data(contentsOf: datei),
              let ordner = try? PropertyListDecoder().decode(GemerkterOrdner<Angaben>.self, from: daten),
              ordner.version == Self.version
        else { return nil }
        return ordner.dateien
    }

    /// Binäre Property List (Längen und Daten bleiben bitgenau), in einem Zug ersetzt. Der Ordner ist
    /// von der Datensicherung ausgenommen. Scheitert das Schreiben, wird beim nächsten Mal mehr gelesen.
    func speichern<Angaben>(_ dateien: [String: GemerkteDatei<Angaben>]) {
        let kodierer = PropertyListEncoder()
        kodierer.outputFormat = .binary
        do {
            var ordner = datei.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
            var werte = URLResourceValues()
            werte.isExcludedFromBackup = true
            try? ordner.setResourceValues(werte)
            try kodierer.encode(GemerkterOrdner(version: Self.version, dateien: dateien)).write(to: datei, options: .atomic)
        } catch {
            print("Einlesestand konnte nicht gespeichert werden: \(error)")
        }
    }
}

extension Bibliothek {
    /// Wie viele Dateien gleichzeitig geöffnet werden. Gemessen (#83): Vier zugleich
    /// lesen rund dreimal so schnell wie eine nach der anderen, acht kaum schneller als vier.
    static let lesebreite = 4

    /// Was `lesen` zurückgibt: die Angaben, und ob sie gemerkt werden dürfen. Nicht gemerkt wird, was
    /// sich beim nächsten Mal anders lesen könnte (Datei gerade nicht lesbar, Einlesen abgebrochen).
    typealias Gelesen<Angaben> = (angaben: Angaben, merken: Bool)

    /// Gleicht den Quellordner `wurzel` mit `stand` ab: Dateien mit gleichem Pfad, gleicher Größe und
    /// gleichem Änderungsdatum behalten ihre gemerkten Angaben, alle anderen liest `lesen`, höchstens
    /// `lesebreite` zugleich. `auffrischen` ergänzt, was nicht an der Datei selbst hängt (Ordnercover).
    /// Das Ergebnis steht in der Reihenfolge der relativen Pfade.
    ///
    /// Wird die Aufgabe abgebrochen, merkt sich der Stand, was bis dahin fertig gelesen war, und der
    /// Aufruf wirft `CancellationError`; das nächste Einlesen macht dort weiter. Ist der Quellordner nicht
    /// erreichbar, wirft er `OrdnerNichtErreichbar`, und der Stand bleibt unverändert.
    static func abgleichen<Angaben: Codable & Hashable & Sendable>(
        wurzel: URL, stand: Einlesestand?, allesNeu: Bool,
        lesen: @escaping @Sendable (Fund) async -> Gelesen<Angaben>,
        auffrischen: (Fund, Angaben) -> Angaben = { $1 }
    ) async throws -> Abgleich<[(fund: Fund, angaben: Angaben)]> {
        try Quellordner.pruefen(wurzel)
        let funde = funde(in: wurzel)
        let gemerkt: [String: GemerkteDatei<Angaben>]? = stand?.laden()
        let nutzbar = allesNeu ? [:] : gemerkt ?? [:]

        var angaben = [Angaben?](repeating: nil, count: funde.count)
        var merken = [Bool](repeating: false, count: funde.count)
        var offen: [Int] = []
        for (stelle, fund) in funde.enumerated() {
            if let stempel = fund.stempel, let bekannt = nutzbar[fund.pfad], bekannt.stempel == stempel {
                angaben[stelle] = bekannt.angaben
                merken[stelle] = true
            } else {
                offen.append(stelle)
            }
        }

        await withTaskGroup(of: (Int, Gelesen<Angaben>).self) { gruppe in
            var wartend = offen.makeIterator()
            func naechste() -> Int? { Task.isCancelled ? nil : wartend.next() }
            for _ in 0..<lesebreite {
                guard let stelle = naechste() else { break }
                gruppe.addTask { (stelle, await lesen(funde[stelle])) }
            }
            for await (stelle, gelesen) in gruppe {
                // Nach einem Abbruch scheitert das Laden und sähe aus wie „nicht abspielbar“.
                if !Task.isCancelled {
                    angaben[stelle] = gelesen.angaben
                    merken[stelle] = gelesen.merken
                }
                if let stelle = naechste() {
                    gruppe.addTask { (stelle, await lesen(funde[stelle])) }
                }
            }
        }

        // Ging der Ordner während des Lesens verloren, wären die Lücken keine gelöschten Dateien.
        try Quellordner.pruefen(wurzel)

        var ergebnis: [(fund: Fund, angaben: Angaben)] = []
        var neuerStand: [String: GemerkteDatei<Angaben>] = [:]
        for (stelle, fund) in funde.enumerated() {
            guard let gelesen = angaben[stelle] else { continue }
            let frisch = auffrischen(fund, gelesen)
            ergebnis.append((fund, frisch))
            if merken[stelle], let stempel = fund.stempel {
                neuerStand[fund.pfad] = GemerkteDatei(stempel: stempel, angaben: frisch)
            }
        }
        if let stand, neuerStand != gemerkt { stand.speichern(neuerStand) }
        try Task.checkCancellation()

        let vorhanden = Set(funde.map(\.pfad))
        return Abgleich(
            inhalt: ergebnis,
            gelesen: offen.map { funde[$0].pfad },
            entfernt: (gemerkt ?? [:]).keys.filter { !vorhanden.contains($0) }.sorted()
        )
    }

    /// Der gemerkte Stand unter dem heutigen Ort `wurzel`, in der Reihenfolge der relativen Pfade,
    /// ohne eine Datei anzufassen. Nil ohne brauchbaren Stand.
    static func gemerkt<Angaben: Codable & Hashable & Sendable>(
        in wurzel: URL, stand: Einlesestand
    ) -> [(fund: Fund, angaben: Angaben)]? {
        guard let dateien: [String: GemerkteDatei<Angaben>] = stand.laden() else { return nil }
        return dateien.sorted { $0.key < $1.key }.map { pfad, datei in
            (Fund(url: wurzel.appending(path: pfad, directoryHint: .notDirectory), pfad: pfad, stempel: datei.stempel), datei.angaben)
        }
    }
}
