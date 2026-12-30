import Foundation
import Testing
@testable import Kern

/// Der Speicherort (#114): Standardordner oder ein eigener Ordner, gemerkt über Neustarts hinweg.
@MainActor
@Suite("Speicherort")
struct SpeicherortTests {
    let wurzel = FileManager.default.temporaryDirectory
        .appendingPathComponent("KernTests-\(UUID().uuidString)", isDirectory: true)
    let freigabe = FakeFreigabe()

    init() throws {
        for ordner in [dokumente, eigener] {
            try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        }
    }

    private var dokumente: URL { wurzel.appendingPathComponent("Container/Documents", isDirectory: true) }
    private var speicher: URL { wurzel.appendingPathComponent("Container/Application Support", isDirectory: true) }
    private var eigener: URL { wurzel.appendingPathComponent("Auf meinem iPhone/Lauscher Musik", isDirectory: true) }

    /// Jeder Aufruf ist ein App-Start mit demselben Speicher.
    private func start() -> Speicherort {
        Speicherort(dokumente: dokumente, speicher: speicher, freigabe: freigabe)
    }

    private func aufraeumen() { try? FileManager.default.removeItem(at: wurzel) }

    private func gibt(_ ordner: URL, _ pfad: String = "") -> Bool {
        FileManager.default.fileExists(atPath: ordner.appendingPathComponent(pfad).path)
    }

    // MARK: - Standard

    @Test("Ohne Wahl gilt der Dokumente-Ordner, mit dem Einlesestand am bisherigen Ort")
    func standard() throws {
        defer { aufraeumen() }
        let ort = start()

        #expect(ort.zustand == .standard)
        #expect(try ort.quellordner(für: .musik).path == dokumente.appendingPathComponent("Musik").path)
        #expect(gibt(dokumente, "Musik") && gibt(dokumente, "Hörbücher"))
        #expect(ort.einlesestand(für: .musik).datei.path == speicher.appendingPathComponent("Einlesestand/musik.plist").path)
    }

    // MARK: - Eigener Ordner

    @Test("Ein gewählter Ordner bekommt Musik/ und Hörbücher/ und gilt nach einem Neustart")
    func waehlenUndNeustart() throws {
        defer { aufraeumen() }
        try start().waehle(eigener)
        #expect(gibt(eigener, "Musik") && gibt(eigener, "Hörbücher"))

        let danach = start()

        #expect(danach.zustand == .eigener(name: "Lauscher Musik"))
        #expect(try danach.quellordner(für: .hoerbuecher).path == eigener.appendingPathComponent("Hörbücher").path)
    }

    @Test("Die Freigabe des Systems merkt den Ordner, auch wenn er umbenannt wird")
    func echteFreigabe() throws {
        defer { aufraeumen() }
        try Speicherort(dokumente: dokumente, speicher: speicher).waehle(eigener)
        let neu = eigener.deletingLastPathComponent().appendingPathComponent("Umbenannt", isDirectory: true)
        try FileManager.default.moveItem(at: eigener, to: neu)

        let danach = Speicherort(dokumente: dokumente, speicher: speicher)

        #expect(danach.zustand == .eigener(name: "Umbenannt"))
        #expect(try danach.quellordner(für: .musik).istGleicherOrt(wie: neu.appendingPathComponent("Musik")))
    }

    @Test("Wer „Auf meinem iPhone“ selbst wählt, sieht diesen Namen statt des internen")
    func ganzOben() throws {
        defer { aufraeumen() }
        let oben = wurzel.appendingPathComponent("File Provider Storage", isDirectory: true)
        try FileManager.default.createDirectory(at: oben, withIntermediateDirectories: true)
        let ort = start()

        try ort.waehle(oben)

        #expect(ort.zustand == .eigener(name: "Auf meinem iPhone"))
    }

    @Test("Eine veraltete Freigabe wird erneuert und gemerkt")
    func veralteteFreigabe() throws {
        defer { aufraeumen() }
        try start().waehle(eigener)
        freigabe.veraltet = true
        #expect(start().zustand == .eigener(name: "Lauscher Musik"))
        #expect(freigabe.erstellt == 2)

        // Die erste Freigabe gilt nicht mehr, die erneuerte schon.
        freigabe.veraltet = false
        freigabe.ungueltig = [1]
        #expect(start().zustand == .eigener(name: "Lauscher Musik"))
    }

    @Test("Der Zugriff bleibt offen, solange der Ordner gilt, und endet mit dem Wechsel")
    func zugriffOffen() throws {
        defer { aufraeumen() }
        let ort = start()
        try ort.waehle(eigener)
        ort.pruefen()
        #expect(freigabe.offen == 1)

        try ort.zurueckZumStandardordner()
        #expect(freigabe.offen == 0)
    }

    // MARK: - Zurück

    @Test("Zurück zum Standardordner: gilt nach dem Neustart, Dateien im eigenen Ordner bleiben")
    func zurueck() throws {
        defer { aufraeumen() }
        let ort = start()
        try ort.waehle(eigener)
        let lied = eigener.appendingPathComponent("Musik/Lied.mp3")
        try Data("x".utf8).write(to: lied)

        try ort.zurueckZumStandardordner()

        #expect(ort.zustand == .standard)
        #expect(start().zustand == .standard)
        #expect(gibt(lied))
    }

    // MARK: - Nicht erreichbar

    @Test("Ein verschwundener Ordner ist nicht erreichbar, wird nicht neu angelegt und nicht vergessen")
    func verschwunden() throws {
        defer { aufraeumen() }
        let ort = start()
        try ort.waehle(eigener)
        let beiseite = wurzel.appendingPathComponent("Beiseite")
        try FileManager.default.moveItem(at: eigener, to: beiseite)

        ort.pruefen()

        for ort in [ort, start()] {
            #expect(ort.zustand == .nichtErreichbar(name: "Lauscher Musik"))
            #expect(throws: OrdnerNichtErreichbar.self) { try ort.quellordner(für: .musik) }
        }
        #expect(!gibt(eigener))

        try FileManager.default.moveItem(at: beiseite, to: eigener)
        ort.pruefen()
        #expect(ort.zustand == .eigener(name: "Lauscher Musik"))
    }

    @Test("Eine ungültige Freigabe heißt nicht erreichbar, nicht Standardordner")
    func ungueltigeFreigabe() throws {
        defer { aufraeumen() }
        try start().waehle(eigener)
        freigabe.ungueltig = [1]

        #expect(start().zustand == .nichtErreichbar(name: "Lauscher Musik"))
    }

    @Test("Ist die gemerkte Wahl unlesbar, gilt nicht still der Standardordner")
    func unlesbareWahl() throws {
        defer { aufraeumen() }
        try start().waehle(eigener)
        try Data("kaputt".utf8).write(to: speicher.appendingPathComponent("Speicherort.plist"))

        #expect(start().zustand == .nichtErreichbar(name: "Eigener Ordner"))
    }

    @Test("Liegt der Ordner im Papierkorb der Dateien-App, gilt er als nicht erreichbar")
    func imPapierkorb() throws {
        defer { aufraeumen() }
        let ort = start()
        try ort.waehle(eigener)
        let papierkorb = wurzel.appendingPathComponent("Auf meinem iPhone/.Trash/Lauscher Musik", isDirectory: true)
        try FileManager.default.createDirectory(at: papierkorb, withIntermediateDirectories: true)
        freigabe.umgezogen = papierkorb

        ort.pruefen()

        #expect(ort.zustand == .nichtErreichbar(name: "Lauscher Musik"))
    }

    // MARK: - Einlesestand

    @Test("Jeder Ordner hat seinen eigenen Einlesestand; er bleibt, solange der Ordner nicht erreichbar ist")
    func einlesestandJeOrdner() throws {
        defer { aufraeumen() }
        let ort = start()
        let standard = ort.einlesestand(für: .musik)
        try ort.waehle(eigener)
        let ersterStand = ort.einlesestand(für: .musik)
        #expect(ersterStand != standard)
        #expect(start().einlesestand(für: .musik) == ersterStand)

        freigabe.ungueltig = [1]
        #expect(start().einlesestand(für: .musik) == ersterStand)
        freigabe.ungueltig = []

        let anderer = wurzel.appendingPathComponent("Auf meinem iPhone/Anderer", isDirectory: true)
        try FileManager.default.createDirectory(at: anderer, withIntermediateDirectories: true)
        try ort.waehle(anderer)
        #expect(ort.einlesestand(für: .musik) != ersterStand)

        try ort.zurueckZumStandardordner()
        #expect(ort.einlesestand(für: .musik) == standard)
    }

    @Test("Derselbe Ordner noch einmal gewählt behält seinen Einlesestand")
    func derselbeOrdner() throws {
        defer { aufraeumen() }
        let ort = start()
        try ort.waehle(eigener)
        let stand = ort.einlesestand(für: .musik)

        try ort.waehle(eigener)

        #expect(ort.einlesestand(für: .musik) == stand)
        #expect(freigabe.offen == 1)
    }

    @Test("Nicht erreichbar und denselben Ordner neu gewählt: Der Einlesestand bleibt")
    func derselbeOrdnerNachAusfall() throws {
        defer { aufraeumen() }
        try start().waehle(eigener)
        freigabe.ungueltig = [1]
        let ort = start()
        let stand = ort.einlesestand(für: .musik)

        try ort.waehle(eigener)

        #expect(ort.zustand == .eigener(name: "Lauscher Musik"))
        #expect(ort.einlesestand(für: .musik) == stand)
    }

    // MARK: - Wechsel

    @Test("Als Wechsel zählt, was Dateien an einen anderen Ort bringt: Wahl, Umbenennen, Rückkehr")
    func wechsel() throws {
        defer { aufraeumen() }
        let ort = start()
        var zuletzt = ort.wechsel
        func gewechselt() -> Bool {
            defer { zuletzt = ort.wechsel }
            return ort.wechsel != zuletzt
        }
        ort.pruefen()
        #expect(!gewechselt())
        try ort.waehle(eigener)
        #expect(gewechselt())
        try ort.waehle(eigener)
        ort.pruefen()
        #expect(!gewechselt())

        // Weg und unverändert wieder da: dieselben Dateien.
        freigabe.ungueltig = [1, 2]
        ort.pruefen()
        freigabe.ungueltig = []
        ort.pruefen()
        #expect(ort.erreichbar)
        #expect(!gewechselt())

        let neu = wurzel.appendingPathComponent("Auf meinem iPhone/Umbenannt", isDirectory: true)
        try FileManager.default.moveItem(at: eigener, to: neu)
        freigabe.umgezogen = neu
        ort.pruefen()
        #expect(gewechselt())

        try ort.zurueckZumStandardordner()
        #expect(gewechselt())
    }

    // MARK: - Abgelehnt

    @Test("Ein Ordner, in den sich nichts schreiben lässt, wird abgelehnt, auch mit Quellordnern darin")
    func nurLesbar() throws {
        defer { aufraeumen() }
        try Quellordner.anlegen(in: eigener)
        let quellordner = Modus.allCases.map { Quellordner.url(für: $0, in: eigener) }
        for ordner in quellordner + [eigener] {
            try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: ordner.path)
        }
        defer {
            for ordner in [eigener] + quellordner {
                try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: ordner.path)
            }
        }
        let ort = start()

        #expect(throws: Ordnerablehnung.nichtBenutzbar) { try ort.waehle(eigener) }
        #expect(ort.zustand == .standard)
    }

    @Test("Ein abgelehnter Ordner ändert nichts, und darin entsteht nichts")
    func abgelehnt() throws {
        defer { aufraeumen() }
        let ort = start()
        freigabe.inICloud = true

        #expect(throws: Ordnerablehnung.nichtAufDemIPhone) { try ort.waehle(eigener) }

        #expect(ort.zustand == .standard)
        #expect(start().zustand == .standard)
        #expect(!gibt(eigener, "Musik"))
        #expect(freigabe.offen == 0)
    }

    @Test("Der Ordner der App selbst und Ordner darin werden abgelehnt: Sie verschwinden mit der App")
    func eigenerAppOrdner() throws {
        defer { aufraeumen() }
        let ort = start()
        #expect(throws: Ordnerablehnung.gehoertZurApp) { try ort.waehle(dokumente) }
        #expect(throws: Ordnerablehnung.gehoertZurApp) { try ort.waehle(dokumente.appendingPathComponent("Musik")) }
        #expect(ort.zustand == .standard)
    }

    @Test("Was nicht auf dem iPhone liegt, wird erkannt", arguments: [
        (Ordnerlage(pfad: "/private/var/mobile/Library/Mobile Documents/com~apple~CloudDocs/Musik"), true),
        (Ordnerlage(pfad: "/private/var/mobile/Library/CloudStorage/Anbieter/Musik"), true),
        (Ordnerlage(pfad: "/private/var/mobile/Irgendwo/Musik", inICloud: true), true),
        (Ordnerlage(pfad: "/private/var/mobile/Irgendwo/Musik", lokal: false), true),
        (Ordnerlage(pfad: "/private/var/mobile/Irgendwo/Musik", wechselbar: true), true),
        (Ordnerlage(pfad: "/private/var/mobile/Containers/Shared/AppGroup/0A1B/File Provider Storage/Musik"), false),
        (Ordnerlage(pfad: "/private/var/mobile/Containers/Shared/AppGroup/0A1B/File Provider Storage/Musik", inICloud: false, lokal: true, wechselbar: false), false),
    ])
    func lage(lage: Ordnerlage, abgelehnt: Bool) {
        #expect(lage.nichtAufDemIPhone == abgelehnt)
    }
}

/// Beim Wechsel des Speicherorts gehören alle geladenen Dateien zum alten Ordner.
@MainActor
@Suite("Wiedergabe beim Wechsel des Speicherorts")
struct SpeicherortWiedergabeTests {
    let engine = FakeEngine()
    let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())
    private let buch = Buch(url: URL(filePath: "/alt/Hörbücher/Effi.m4b"), pfad: "Effi.m4b", originalname: "Effi", dauer: 3600)
    private let lied = Titel(url: URL(filePath: "/alt/Musik/Lied.mp3"), pfad: "Lied.mp3", name: "Lied", kuenstler: "Band", album: "Album", dauer: 200)

    @Test("Das laufende Buch hält an, seine Stelle bleibt gemerkt, nichts bleibt geladen")
    func buchEntladen() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen([lied], ab: 0)
        steuerung.anhaengen(lied)
        steuerung.abspielen(buch)
        engine.laeuftBis(301)

        steuerung.allesEntladen()

        #expect(!steuerung.spielt)
        #expect(engine.geladen == nil)
        #expect(steuerung.geladen == nil)
        #expect(steuerung.warteschlange.isEmpty)
        for modus in Modus.allCases {
            steuerung.wechsleModus(zu: modus)
            #expect(steuerung.miniPlayer == nil)
        }
        #expect(daten.position(für: buch) == 301)
    }

    @Test("Danach zeigt der Mini-Player das zuletzt gehörte Buch aus dem neuen Ordner")
    func buchAusNeuemOrdner() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.wechsleModus(zu: .hoerbuecher)
        steuerung.abspielen(buch)
        steuerung.allesEntladen()
        let neu = Buch(url: URL(filePath: "/neu/Hörbücher/Effi.m4b"), pfad: "Effi.m4b", originalname: "Effi", dauer: 3600)

        steuerung.zuletztGespielt(neu)

        #expect(steuerung.miniPlayer?.inhalt == .buch(neu))
    }
}

/// Freigaben als Nummern: 1 für die erste, 2 für die nächste, …
final class FakeFreigabe: Ordnerfreigabe {
    var veraltet = false
    var ungueltig: Set<Int> = []
    var inICloud = false
    /// Hierhin zeigt jede Freigabe, seit der Ordner verschoben wurde.
    var umgezogen: URL?
    private(set) var erstellt = 0
    private(set) var offen = 0
    private var ordner: [Int: URL] = [:]

    func merkzettel(für ordner: URL) throws -> Data {
        erstellt += 1
        self.ordner[erstellt] = ordner
        return Data("\(erstellt)".utf8)
    }

    func aufloesen(_ merkzettel: Data) throws -> (ordner: URL, veraltet: Bool) {
        guard let nummer = Int(String(decoding: merkzettel, as: UTF8.self)), !ungueltig.contains(nummer),
              let ziel = ordner[nummer]
        else { throw CocoaError(.fileNoSuchFile) }
        return (umgezogen ?? ziel, veraltet)
    }

    func oeffnen(_ ordner: URL) -> Bool { offen += 1; return true }
    func schliessen(_ ordner: URL) { offen -= 1 }
    func lage(von ordner: URL) -> Ordnerlage { Ordnerlage(pfad: ordner.path, inICloud: inICloud) }
}
