import Foundation
import Observation

/// Der Speicherort: der eine Ordner, in dem `Musik/` und `Hörbücher/` liegen. Standard ist der
/// Dokumente-Ordner der App; wer will, wählt einen eigenen Ordner auf dem iPhone, der auch nach dem
/// Löschen der App bleibt. Alles, was Quellordner braucht, fragt hier danach.
///
/// Ist der eigene Ordner nicht erreichbar, sagt der Speicherort das und weicht nie still auf den
/// Standardordner aus. Die Wahl steht in einer eigenen Datei, nicht in den Bibliotheksdaten: Eine
/// Freigabe gilt nur auf diesem Gerät und gehört in keine Synchronisierung.
@MainActor
@Observable
public final class Speicherort {
    public enum Zustand: Sendable, Hashable {
        /// Der Dokumente-Ordner der App.
        case standard
        case eigener(name: String)
        /// Ein eigener Ordner ist gewählt, aber gerade nicht da oder nicht lesbar.
        case nichtErreichbar(name: String)
    }

    public private(set) var zustand: Zustand = .standard
    /// Der Ordner, in dem die Quellordner liegen; nil, solange er nicht erreichbar ist.
    public private(set) var basis: URL?
    /// Unterscheidet die gewählten Ordner voneinander; bleibt gleich, solange die Wahl gilt.
    public private(set) var kennung = Speicherort.standardkennung
    /// Zählt hoch, sobald die Dateien an einem anderen Ort liegen: anderer Ordner gewählt oder derselbe
    /// umbenannt. Alles, was noch auf Dateien am alten Ort zeigt, ist dann hinfällig.
    public private(set) var wechsel = 0
    public var erreichbar: Bool { basis != nil }
    /// Der Dokumente-Ordner der App: Standardordner und immer Ort des Eingangs (`Inbox`).
    public let dokumente: URL

    @ObservationIgnored private let speicher: URL
    @ObservationIgnored private let freigabe: any Ordnerfreigabe
    /// Der Ordner, dessen Zugriff gerade offen ist. Er bleibt es, solange der Ordner gilt: Die
    /// Wiedergabe öffnet Dateien auch bei gesperrtem iPhone.
    @ObservationIgnored private var offen: URL?

    /// Die letzte `basis`; bleibt stehen, während der Ordner nicht erreichbar ist.
    @ObservationIgnored private var letzterOrt: URL?

    private static let standardkennung = "standard"

    /// `speicher`: wo die App Eigenes ablegt (Application Support); dort liegen die Wahl und die
    /// Einlesestände.
    public init(dokumente: URL, speicher: URL, freigabe: any Ordnerfreigabe = Systemfreigabe()) {
        self.dokumente = dokumente
        self.speicher = speicher
        self.freigabe = freigabe
        pruefen()
    }

    /// Der Quellordner eines Modus. Wirft `OrdnerNichtErreichbar`, solange der eigene Ordner fehlt.
    public func quellordner(für modus: Modus) throws -> URL {
        guard let basis else { throw OrdnerNichtErreichbar() }
        return Quellordner.url(für: modus, in: basis)
    }

    /// Der Einlesestand eines Modus für genau diesen Ordner.
    public func einlesestand(für modus: Modus) -> Einlesestand {
        Einlesestand(für: modus, in: speicher, ordner: kennung == Self.standardkennung ? nil : kennung)
    }

    /// Sieht nach, ob der Speicherort da ist, und legt fehlende Quellordner darin an. Beim Start und bei
    /// jeder Rückkehr in die App: Dazwischen kann der Ordner verschwinden, wiederkommen oder umziehen.
    public func pruefen() {
        do {
            guard let wahl = try gemerkteWahl() else { return standardGilt() }
            do {
                try gilt(wahl)
            } catch {
                print("Speicherort nicht erreichbar: \(error)")
                nichtErreichbar(name: wahl.name, kennung: wahl.kennung)
            }
        } catch {
            print("Gemerkter Speicherort nicht lesbar: \(error)")
            nichtErreichbar(name: "Eigener Ordner", kennung: "unbekannt")
        }
    }

    /// Macht `ordner` zum Speicherort, legt darin die Quellordner an und merkt ihn. Wirft
    /// `Ordnerablehnung`, wenn er sich nicht eignet; dann bleibt alles, wie es war.
    public func waehle(_ ordner: URL) throws {
        let geoeffnet = freigabe.oeffnen(ordner)
        do {
            if ordner.istGleicherOrt(wie: dokumente) || ordner.liegt(unter: dokumente) { throw Ordnerablehnung.gehoertZurApp }
            if freigabe.lage(von: ordner).nichtAufDemIPhone { throw Ordnerablehnung.nichtAufDemIPhone }
            let bisher = try? gemerkteWahl()
            // Auch wenn er zuletzt nicht erreichbar war: Neu gewählt behält er seinen Einlesestand.
            let derselbe = bisher?.liegt(an: ordner) ?? false
            let wahl: Wahl
            do {
                // Zuerst: Scheitert danach etwas, gilt der bisherige Ordner weiter, und nichts ist vergessen.
                if !derselbe { try merkeFrueheren(bisher) }
                try Quellordner.pruefen(ordner)
                try Quellordner.anlegen(in: ordner)
                for modus in Modus.allCases { try Self.schreibprobe(in: Quellordner.url(für: modus, in: ordner)) }
                wahl = Wahl(
                    kennung: derselbe ? kennung : UUID().uuidString, name: Self.name(von: ordner),
                    pfad: ordner.path, merkzettel: try freigabe.merkzettel(für: ordner)
                )
                try merke(wahl)
            } catch {
                print("Ordner lässt sich nicht benutzen: \(error)")
                throw Ordnerablehnung.nichtBenutzbar
            }
            if !derselbe { vergissEinlesestand(von: bisher) }
            vergissFruehere(an: ordner)
            uebernimm(ordner, geoeffnet: geoeffnet, wahl: wahl)
        } catch {
            if geoeffnet { freigabe.schliessen(ordner) }
            throw error
        }
    }

    /// Ab jetzt gilt wieder der Dokumente-Ordner. Dateien im eigenen Ordner bleiben dort liegen.
    public func zurueckZumStandardordner() throws {
        let bisher = try? gemerkteWahl()
        try merkeFrueheren(bisher)
        do {
            try FileManager.default.removeItem(at: wahldatei)
        } catch CocoaError.fileNoSuchFile {}
        vergissEinlesestand(von: bisher)
        standardGilt()
    }

    // MARK: - Was gilt

    private func standardGilt() {
        do {
            try Quellordner.anlegen(in: dokumente)
        } catch {
            print("Quellordner konnten nicht angelegt werden: \(error)")
        }
        setze(.standard, basis: dokumente, kennung: Self.standardkennung)
        schliesseBisherigen()
    }

    private func gilt(_ gemerkt: Wahl) throws {
        let (ordner, geoeffnet, wahl) = try oeffne(gemerkt)
        do {
            // Erst jetzt, nachdem der Ordner da ist: `anlegen` würde einen gelöschten leer neu erschaffen.
            try Quellordner.anlegen(in: ordner)
        } catch {
            if geoeffnet { freigabe.schliessen(ordner) }
            throw error
        }
        // Scheitert das, gilt die bisherige Freigabe weiter; der nächste Start versucht es wieder.
        if wahl != gemerkt { try? merke(wahl) }
        uebernimm(ordner, geoeffnet: geoeffnet, wahl: wahl)
    }

    /// Findet den gemerkten Ordner und öffnet den Zugriff. Wirft, wenn er nicht da ist oder nicht mehr
    /// fest auf dem iPhone liegt. `wahl` nennt den heutigen Namen und Ort, mit erneuertem Merkzettel.
    private func oeffne(_ gemerkt: Wahl) throws -> (ordner: URL, geoeffnet: Bool, wahl: Wahl) {
        let (ordner, veraltet) = try freigabe.aufloesen(gemerkt.merkzettel)
        let geoeffnet = freigabe.oeffnen(ordner)
        do {
            let lage = freigabe.lage(von: ordner)
            guard !lage.nichtAufDemIPhone, !lage.imPapierkorb else { throw OrdnerNichtErreichbar() }
            try Quellordner.pruefen(ordner)
        } catch {
            if geoeffnet { freigabe.schliessen(ordner) }
            throw error
        }
        var wahl = gemerkt
        wahl.name = Self.name(von: ordner)
        wahl.pfad = ordner.path
        if veraltet, let neu = try? freigabe.merkzettel(für: ordner) { wahl.merkzettel = neu }
        return (ordner, geoeffnet, wahl)
    }

    private func uebernimm(_ ordner: URL, geoeffnet: Bool, wahl: Wahl) {
        schliesseBisherigen()
        offen = geoeffnet ? ordner : nil
        setze(.eigener(name: wahl.name), basis: ordner, kennung: wahl.kennung)
    }

    private func nichtErreichbar(name: String, kennung: String) {
        setze(.nichtErreichbar(name: name), basis: nil, kennung: kennung)
        schliesseBisherigen()
    }

    private func schliesseBisherigen() {
        if let offen { freigabe.schliessen(offen) }
        offen = nil
    }

    /// Setzt nur, was sich ändert, damit `pruefen` ohne Neuigkeit keine Ansicht neu aufbaut.
    private func setze(_ zustand: Zustand, basis: URL?, kennung: String) {
        // Derselbe Ort in anderer Schreibweise (`/var/…`, `/private/var/…`) ist keine Neuigkeit.
        let umgezogen = basis.map { letzterOrt?.istGleicherOrt(wie: $0) != true } ?? false
        if self.kennung != kennung || umgezogen { wechsel += 1 }
        let neu = umgezogen || basis == nil ? basis : letzterOrt
        if self.basis != neu { self.basis = neu }
        if let neu { letzterOrt = neu }
        if self.zustand != zustand { self.zustand = zustand }
        if self.kennung != kennung { self.kennung = kennung }
    }

    /// Wirft, wenn sich in `ordner` nichts anlegen lässt. `Quellordner.anlegen` merkt das nicht, wenn es
    /// die Quellordner schon gibt.
    private static func schreibprobe(in ordner: URL) throws {
        let probe = ordner.appendingPathComponent(".lauscher-\(UUID().uuidString)")
        try Data().write(to: probe)
        try FileManager.default.removeItem(at: probe)
    }

    private static func name(von ordner: URL) -> String {
        // So heißt „Auf meinem iPhone“ im Dateisystem; in der Auswahl ist es selbst wählbar.
        if ordner.lastPathComponent == "File Provider Storage" { return "Auf meinem iPhone" }
        return (try? ordner.resourceValues(forKeys: [.localizedNameKey]).localizedName) ?? ordner.lastPathComponent
    }

    // MARK: - Frühere Orte

    /// Ein Ort, an dem noch Dateien aus der Zeit vor einem Wechsel liegen können. Sein Zugriff ist offen,
    /// bis `schliesse` ihn beendet.
    struct FruehererOrt {
        let name: String
        let ordner: URL
        /// Nil beim Standardordner; der ist immer da und muss nicht gemerkt werden.
        fileprivate let kennung: String?
        fileprivate let geoeffnet: Bool
    }

    /// Alle anderen Orte, die gerade erreichbar sind: der Standardordner, wenn ein eigener Ordner gilt,
    /// und jeder früher gewählte Ordner, aus dem noch nicht alles verschoben ist. `fehlend`: die Namen
    /// derer, die es gerade nicht sind.
    func oeffneFruehere() -> (orte: [FruehererOrt], fehlend: [String]) {
        guard let basis else { return ([], []) }
        var orte: [FruehererOrt] = []
        if zustand != .standard {
            orte.append(FruehererOrt(name: "Standardordner", ordner: dokumente, kennung: nil, geoeffnet: false))
        }
        let gemerkt: Umzugsstand
        do {
            gemerkt = try umzugsstand()
        } catch {
            print("Frühere Orte nicht lesbar: \(error)")
            return (orte, ["Früherer Ordner"])
        }
        var stand = gemerkt
        var fehlend: [String] = []
        for (stelle, wahl) in gemerkt.fruehere.enumerated() {
            do {
                let (ordner, geoeffnet, heute) = try oeffne(wahl)
                // Inzwischen wieder der Speicherort.
                if ordner.istGleicherOrt(wie: basis) {
                    if geoeffnet { freigabe.schliessen(ordner) }
                    continue
                }
                stand.fruehere[stelle] = heute
                orte.append(FruehererOrt(name: heute.name, ordner: ordner, kennung: heute.kennung, geoeffnet: geoeffnet))
            } catch {
                fehlend.append(wahl.name)
            }
        }
        if stand != gemerkt { try? merke(stand) }
        return (orte, fehlend)
    }

    func schliesse(_ orte: [FruehererOrt]) {
        for ort in orte where ort.geoeffnet { freigabe.schliessen(ort.ordner) }
    }

    /// Erst wenn dort nichts mehr zu verschieben ist.
    func vergiss(_ ort: FruehererOrt) {
        guard let kennung = ort.kennung else { return }
        aendereUmzugsstand { $0.fruehere.removeAll { $0.kennung == kennung } }
    }

    /// Ob gerade ein Umzug läuft; steht es beim Start noch da, wurde die App mittendrin beendet.
    var umzugLaeuft: Bool {
        get { (try? umzugsstand())?.laeuft ?? false }
        set { aendereUmzugsstand { $0.laeuft = newValue } }
    }

    private struct Umzugsstand: Codable, Hashable {
        var fruehere: [Wahl] = []
        var laeuft = false
    }

    private var umzugsdatei: URL { speicher.appendingPathComponent("Umzug.plist") }

    /// Wirft, wenn die Datei da, aber unlesbar ist: Das darf nicht aussehen wie „kein früherer Ort“.
    private func umzugsstand() throws -> Umzugsstand {
        guard FileManager.default.fileExists(atPath: umzugsdatei.path) else { return Umzugsstand() }
        return try PropertyListDecoder().decode(Umzugsstand.self, from: Data(contentsOf: umzugsdatei))
    }

    /// Ändert nichts, wenn der bisherige Stand unlesbar ist; überschrieben wäre er verloren.
    private func aendereUmzugsstand(_ aenderung: (inout Umzugsstand) -> Void) {
        do {
            let bisher = try umzugsstand()
            var stand = bisher
            aenderung(&stand)
            if stand != bisher { try merke(stand) }
        } catch {
            print("Umzugsstand konnte nicht geändert werden: \(error)")
        }
    }

    private func merke(_ stand: Umzugsstand) throws {
        try FileManager.default.createDirectory(at: speicher, withIntermediateDirectories: true)
        try PropertyListEncoder().encode(stand).write(to: umzugsdatei, options: .atomic)
    }

    /// Wirft, wenn sich der Ort nicht merken lässt; dann darf auch kein anderer gelten.
    private func merkeFrueheren(_ wahl: Wahl?) throws {
        guard let wahl else { return }
        var stand: Umzugsstand
        do {
            stand = try umzugsstand()
        } catch is DecodingError {
            // Beschädigt: beiseitelegen statt überschreiben, sonst ließe sich nie wieder ein Ordner wählen.
            try FileManager.default.moveItem(at: umzugsdatei, to: speicher.appendingPathComponent("Umzug-\(UUID().uuidString).plist"))
            stand = Umzugsstand()
        }
        stand.fruehere.removeAll { $0.kennung == wahl.kennung || $0.liegt(an: URL(filePath: wahl.pfad)) }
        stand.fruehere.append(wahl)
        try merke(stand)
    }

    /// `ordner` ist wieder der Speicherort; seine frühere Freigabe wird nicht mehr gebraucht.
    private func vergissFruehere(an ordner: URL) {
        aendereUmzugsstand { $0.fruehere.removeAll { $0.liegt(an: ordner) } }
    }

    // MARK: - Gemerkte Wahl

    private struct Wahl: Codable, Hashable {
        let kennung: String
        /// Für den Hinweis, wenn der Ordner nicht mehr zu finden ist.
        var name: String
        /// Zuletzt bekannter Ort; daran wird derselbe Ordner erkannt, wenn der Merkzettel nicht mehr gilt.
        var pfad: String
        var merkzettel: Data

        func liegt(an ordner: URL) -> Bool { URL(filePath: pfad).istGleicherOrt(wie: ordner) }
    }

    private var wahldatei: URL { speicher.appendingPathComponent("Speicherort.plist") }

    /// Nil, wenn nie ein eigener Ordner gewählt wurde. Eine vorhandene, aber unlesbare Datei wirft: Sie
    /// darf nicht aussehen wie „kein eigener Ordner“.
    private func gemerkteWahl() throws -> Wahl? {
        guard FileManager.default.fileExists(atPath: wahldatei.path) else { return nil }
        return try PropertyListDecoder().decode(Wahl.self, from: Data(contentsOf: wahldatei))
    }

    private func merke(_ wahl: Wahl) throws {
        try FileManager.default.createDirectory(at: speicher, withIntermediateDirectories: true)
        try PropertyListEncoder().encode(wahl).write(to: wahldatei, options: .atomic)
    }

    /// Der Stand eines Ordners, der nicht mehr gilt; wieder gewählt bekommt er eine neue Kennung.
    private func vergissEinlesestand(von wahl: Wahl?) {
        guard let wahl else { return }
        Einlesestand.entferne(ordner: wahl.kennung, in: speicher)
    }
}

/// Warum ein Ordner nicht Speicherort werden kann.
public enum Ordnerablehnung: LocalizedError, Sendable, Hashable {
    /// iCloud Drive, ein anderer Anbieter, ein Netzlaufwerk oder ein Stick.
    case nichtAufDemIPhone
    /// Der Dokumente-Ordner der App oder ein Ordner darin.
    case gehoertZurApp
    /// Nicht lesbar oder nicht beschreibbar.
    case nichtBenutzbar

    public var errorDescription: String? {
        switch self {
        case .nichtAufDemIPhone:
            "Dieser Ordner liegt nicht fest auf dem iPhone, sondern zum Beispiel in iCloud Drive. Dort könnten Dateien beim Hören fehlen. Wähle einen Ordner unter „Auf meinem iPhone“."
        case .gehoertZurApp:
            "Dieser Ordner gehört zu Lauscher und verschwindet, wenn du die App löschst. Wähle oder erstelle einen anderen Ordner unter „Auf meinem iPhone“."
        case .nichtBenutzbar:
            "Lauscher kann in diesem Ordner nichts ablegen. Wähle einen anderen Ordner unter „Auf meinem iPhone“."
        }
    }
}
