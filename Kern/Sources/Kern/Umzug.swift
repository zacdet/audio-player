import Foundation
import Observation

/// Der Umzug: verschiebt die Dateien aus den Quellordnern früherer Speicherorte in den heutigen.
/// Je Datei kopieren, Kopie prüfen, erst dann das Original löschen (`Umzugslauf`). Ein früherer Ort
/// bleibt gemerkt, bis dort nichts mehr zu verschieben ist; jeder neue Lauf macht weiter, wo der
/// letzte aufgehört hat.
@MainActor
@Observable
public final class Umzug {
    /// Was an früheren Orten noch liegt.
    public struct Angebot: Sendable, Hashable {
        public let anzahl: Int
        public let bytes: Int64
        /// Die Namen der Orte, an denen etwas liegt.
        public let orte: [String]
        /// Wie viele Bytes frei werden müssen, bevor es losgehen kann; 0, wenn der Platz reicht.
        public let fehlenderPlatz: Int64
        /// Der letzte Lauf endete, weil die App beendet wurde.
        public let unterbrochen: Bool
    }

    public struct Fortschritt: Sendable, Hashable {
        public var erledigt = 0
        public let gesamt: Int
        public var bytes: Int64 = 0
        public let gesamtBytes: Int64

        /// Nach Größe, damit ein langes Hörbuch mehr zählt als ein Cover.
        public var anteil: Double { gesamtBytes > 0 ? Double(bytes) / Double(gesamtBytes) : 0 }
    }

    /// Warum etwas am alten Ort geblieben ist.
    public enum Grund: Sendable, Hashable {
        /// Am neuen Ort liegt eine andere Datei desselben Namens, und unter einem anderen Namen fände
        /// Lauscher Fortschritt und Bewertung nicht wieder.
        case nameVergeben
        case nichtKopiert
        /// Die Kopie ist da, das Original ließ sich nicht entfernen.
        case nichtGeloescht
        /// Ein Unterordner, der sich nicht öffnen lässt.
        case nichtLesbar
    }

    /// Eine Datei (oder ein Unterordner), die nicht verschoben werden konnte.
    public struct Offen: Sendable, Hashable {
        public let name: String
        /// Der Speicherort, an dem sie noch liegt.
        public let ordner: String
        public let grund: Grund
    }

    /// Warum der Lauf vor dem Ende aufhörte.
    public enum Abbruch: Sendable, Hashable {
        case angehalten, platzVoll, ordnerNichtErreichbar
    }

    public struct Ergebnis: Sendable, Hashable {
        public var verschoben: Int
        public var offen: [Offen]
        /// Nach einem Abbruch: so viele Dateien kamen nicht mehr an die Reihe.
        public var uebrig: Int
        public var abbruch: Abbruch?

        public init(verschoben: Int = 0, offen: [Offen] = [], uebrig: Int = 0, abbruch: Abbruch? = nil) {
            self.verschoben = verschoben
            self.offen = offen
            self.uebrig = uebrig
            self.abbruch = abbruch
        }
    }

    public private(set) var angebot: Angebot?
    /// Nil, solange nichts läuft.
    public private(set) var fortschritt: Fortschritt?
    /// Vom letzten Lauf; nil, bis einer zu Ende ist.
    public private(set) var ergebnis: Ergebnis?
    /// Ob die Frage „Dateien verschieben?“ offen ist, samt Fortschritt und Ergebnis danach.
    public var fragt = false
    /// Zählt beendete Läufe; danach ist die Bibliothek neu einzulesen.
    public private(set) var laeufe = 0
    public var laeuft: Bool { fortschritt != nil }

    /// So viel bleibt mindestens frei, zusätzlich zur größten Datei.
    static let reserve: Int64 = 50_000_000

    @ObservationIgnored private let speicherort: Speicherort
    @ObservationIgnored private let dateien: any Umzugsdateien
    @ObservationIgnored private var aufgabe: Task<Umzugslauf.Ausgang, Never>?

    public convenience init(speicherort: Speicherort) {
        self.init(speicherort: speicherort, dateien: Systemdateien())
    }

    init(speicherort: Speicherort, dateien: any Umzugsdateien) {
        self.speicherort = speicherort
        self.dateien = dateien
    }

    /// Nach der Wahl eines Speicherorts: fragt, wenn an einem früheren noch etwas liegt.
    public func anbieten() async {
        guard !laeuft else { return }
        ergebnis = nil
        await suchen()
        if angebot != nil { fragt = true }
    }

    /// Von Hand: öffnet die Frage zu dem, was `suchen` gefunden hat.
    public func fragen() {
        if !laeuft { ergebnis = nil }
        fragt = true
    }

    /// Beim Start der App: fragt nur, wenn sie mitten in einem Umzug beendet wurde.
    public func beimStart() async {
        await suchen()
        if angebot?.unterbrochen == true { fragt = true }
    }

    /// Sieht nach, was an früheren Orten liegt, ohne zu fragen.
    public func suchen() async {
        guard !laeuft else { return }
        guard let basis = speicherort.basis else {
            angebot = nil
            return
        }
        // Hier, bevor der erste Lauf beginnen kann: Halbe Kopien eines abgebrochenen Laufs. Ihre
        // Originale gibt es noch, gelöscht wird eins erst, wenn seine Kopie hier heraus ist.
        Umzugslauf.raeumeAuf(in: basis)
        let wechsel = speicherort.wechsel
        let (orte, alleDa) = speicherort.oeffneFruehere()
        defer { speicherort.schliesse(orte) }
        let plan = await Umzugslauf.plane(quellen: orte.map { ($0.name, $0.ordner) }, ziel: basis)
        // Inzwischen begann ein Lauf, oder ein anderer Ordner gilt: Dann sieht der nächste Aufruf nach.
        guard !laeuft, speicherort.wechsel == wechsel else { return }
        uebernimm(plan, basis: basis, alleDa: alleDa)
    }

    /// Verschiebt alles, was `suchen` fände. Reicht der Platz nicht einmal für die größte Datei, beginnt
    /// nichts, und das Angebot sagt, wie viel fehlt. Kehrt zurück, wenn der Lauf zu Ende ist.
    public func starten() async {
        guard !laeuft else { return }
        guard let basis = speicherort.basis else {
            ergebnis = Ergebnis(abbruch: .ordnerNichtErreichbar)
            return
        }
        // Sofort, damit kein zweiter Lauf beginnt, während dieser noch plant.
        fortschritt = Fortschritt(gesamt: 0, gesamtBytes: 0)
        ergebnis = nil
        Umzugslauf.raeumeAuf(in: basis)
        let (orte, alleDa) = speicherort.oeffneFruehere()
        let quellen = orte.map { ($0.name, $0.ordner) }
        let plan = await Umzugslauf.plane(quellen: quellen, ziel: basis)
        guard fehlenderPlatz(für: plan, in: basis) == 0, !plan.istLeer else {
            speicherort.schliesse(orte)
            fortschritt = nil
            if plan.istLeer { ergebnis = Ergebnis() }
            uebernimm(plan, basis: basis, alleDa: alleDa)
            return
        }

        speicherort.umzugLaeuft = true
        fortschritt = Fortschritt(gesamt: plan.gut.count, gesamtBytes: plan.bytes)
        let lauf = Umzugslauf(plan: plan, ziel: basis, dateien: dateien) { [weak self] stand in
            self?.fortschritt = stand
        }
        let aufgabe = Task.detached { await lauf.ausfuehren() }
        self.aufgabe = aufgabe
        let ausgang = await aufgabe.value
        self.aufgabe = nil

        for stelle in ausgang.leer { speicherort.vergiss(orte[stelle]) }
        speicherort.schliesse(orte)
        speicherort.umzugLaeuft = false
        ergebnis = ausgang.ergebnis
        laeufe += 1
        fortschritt = nil
        await suchen()
    }

    /// Hört nach der Datei auf, die gerade an der Reihe ist. Verschobenes bleibt am neuen Ort.
    public func anhalten() {
        aufgabe?.cancel()
    }

    private func uebernimm(_ plan: Umzugslauf.Plan, basis: URL, alleDa: Bool) {
        let unterbrochen = speicherort.umzugLaeuft
        let neu = plan.gut.isEmpty ? nil : Angebot(
            anzahl: plan.gut.count, bytes: plan.bytes, orte: plan.orte,
            fehlenderPlatz: fehlenderPlatz(für: plan, in: basis), unterbrochen: unterbrochen
        )
        if neu != angebot { angebot = neu }
        // Fehlt gerade ein Ort, kann dort noch etwas warten.
        if plan.istLeer, alleDa { speicherort.umzugLaeuft = false }
    }

    private func fehlenderPlatz(für plan: Umzugslauf.Plan, in basis: URL) -> Int64 {
        guard plan.groessteKopie > 0, let frei = dateien.freierPlatz(in: basis) else { return 0 }
        return max(0, plan.groessteKopie + Self.reserve - frei)
    }
}
