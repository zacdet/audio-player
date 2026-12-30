import Foundation
import Testing
import Kern

@Suite("Import")
struct ImportTests {
    /// Ein Dokumente-Ordner mit `Musik/` und `Hörbücher/` und daneben ein Ordner „anderswo“, aus dem
    /// importiert wird (wie die Dateien-App oder eine andere App).
    private struct Ablage {
        let dokumente: URL
        let anderswo: URL

        init() throws {
            let wurzel = FileManager.default.temporaryDirectory
                .appendingPathComponent("KernTests-\(UUID().uuidString)", isDirectory: true)
            dokumente = wurzel.appendingPathComponent("Dokumente", isDirectory: true)
            anderswo = wurzel.appendingPathComponent("Anderswo", isDirectory: true)
            try FileManager.default.createDirectory(at: anderswo, withIntermediateDirectories: true)
            try Quellordner.anlegen(in: dokumente)
        }

        func datei(_ name: String, inhalt: String, in ordner: URL? = nil) throws -> URL {
            let url = (ordner ?? anderswo).appendingPathComponent(name)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(inhalt.utf8).write(to: url)
            return url
        }

        func inhalt(von modus: Modus) throws -> [String: String] {
            let ordner = Quellordner.url(für: modus, in: dokumente)
            var ergebnis: [String: String] = [:]
            for name in try FileManager.default.contentsOfDirectory(atPath: ordner.path) {
                ergebnis[name] = String(decoding: try Data(contentsOf: ordner.appendingPathComponent(name)), as: UTF8.self)
            }
            return ergebnis
        }

        func wegraeumen() {
            try? FileManager.default.removeItem(at: dokumente.deletingLastPathComponent())
        }
    }

    @Test("Die Kopie landet im gewählten Quellordner, das Original bleibt")
    func kopieImGewaehltenQuellordner() throws {
        let ablage = try Ablage()
        defer { ablage.wegraeumen() }
        let quelle = try ablage.datei("Feuerkelch.mp3", inhalt: "buch")

        try Import.uebernehmen(quelle, nach: .hoerbuecher, in: ablage.dokumente, dokumente: ablage.dokumente)

        #expect(try ablage.inhalt(von: .hoerbuecher) == ["Feuerkelch.mp3": "buch"])
        #expect(try ablage.inhalt(von: .musik) == [:])
        #expect(FileManager.default.fileExists(atPath: quelle.path))
    }

    @Test("Namenskonflikt: Die vorhandene Datei bleibt, die neue bekommt eine Nummer wie im Finder")
    func namenskonfliktBehaeltBeide() throws {
        let ablage = try Ablage()
        defer { ablage.wegraeumen() }
        let musik = Quellordner.url(für: .musik, in: ablage.dokumente)
        _ = try ablage.datei("Lied.mp3", inhalt: "alt", in: musik)
        _ = try ablage.datei("Lied 2.mp3", inhalt: "auch alt", in: musik)

        let ziel = try Import.uebernehmen(try ablage.datei("Lied.mp3", inhalt: "neu"), nach: .musik, in: ablage.dokumente, dokumente: ablage.dokumente)

        #expect(try ablage.inhalt(von: .musik) == ["Lied.mp3": "alt", "Lied 2.mp3": "auch alt", "Lied 3.mp3": "neu"])
        #expect(ziel.lastPathComponent == "Lied 3.mp3")
    }

    @Test("Liegt die Datei schon im gewählten Quellordner (aus der Dateien-App geöffnet), entsteht keine zweite")
    func schonImQuellordner() throws {
        let ablage = try Ablage()
        defer { ablage.wegraeumen() }
        let hoerbuecher = Quellordner.url(für: .hoerbuecher, in: ablage.dokumente)
        let buch = try ablage.datei("Reihe/Band 1.m4b", inhalt: "buch", in: hoerbuecher)

        let ziel = try Import.uebernehmen(buch, nach: .hoerbuecher, in: ablage.dokumente, dokumente: ablage.dokumente)

        #expect(try FileManager.default.contentsOfDirectory(atPath: hoerbuecher.appendingPathComponent("Reihe").path) == ["Band 1.m4b"])
        #expect(try FileManager.default.contentsOfDirectory(atPath: hoerbuecher.path) == ["Reihe"])
        #expect(ziel.resolvingSymlinksInPath() == buch.resolvingSymlinksInPath())
    }

    @Test("Aus dem Eingang (Inbox, dort legt iOS geteilte Dateien ab) wird verschoben, damit dort nichts liegen bleibt")
    func ausDemEingangOhneRest() throws {
        let ablage = try Ablage()
        defer { ablage.wegraeumen() }
        let eingang = ablage.dokumente.appendingPathComponent("Inbox", isDirectory: true)
        let geteilt = try ablage.datei("Feuerkelch.m4b", inhalt: "buch", in: eingang)

        try Import.uebernehmen(geteilt, nach: .hoerbuecher, in: ablage.dokumente, dokumente: ablage.dokumente)

        #expect(try ablage.inhalt(von: .hoerbuecher) == ["Feuerkelch.m4b": "buch"])
        #expect(!FileManager.default.fileExists(atPath: geteilt.path))
    }

    @Test("Abgebrochen: Was im Eingang lag, wird entfernt; Dateien von anderswo bleiben unberührt")
    func verwerfenRaeumtNurDenEingang() throws {
        let ablage = try Ablage()
        defer { ablage.wegraeumen() }
        let eingang = ablage.dokumente.appendingPathComponent("Inbox", isDirectory: true)
        let geteilt = try ablage.datei("Feuerkelch.m4b", inhalt: "buch", in: eingang)
        let gewaehlt = try ablage.datei("Lied.mp3", inhalt: "lied")

        Import.verwerfen([geteilt, gewaehlt], dokumente: ablage.dokumente)

        #expect(!FileManager.default.fileExists(atPath: geteilt.path))
        #expect(FileManager.default.fileExists(atPath: gewaehlt.path))
    }

    @Test("Vorauswahl: .m4b ist ein Hörbuch, alles andere Musik", arguments: [
        ("Feuerkelch.m4b", Modus.hoerbuecher),
        ("FEUERKELCH.M4B", .hoerbuecher),
        ("Lange Lesung.mp3", .musik),
        ("Lied.m4a", .musik),
        ("Lied.flac", .musik),
        ("ohne Endung", .musik),
    ])
    func vorauswahlNachEndung(name: String, erwartet: Modus) {
        #expect(Import.vorauswahl(für: [URL(fileURLWithPath: "/irgendwo/\(name)")]) == erwartet)
    }

    @Test("Vorauswahl für mehrere Dateien: Hörbuch nur, wenn alle .m4b sind")
    func vorauswahlFuerMehrere() {
        let buch1 = URL(fileURLWithPath: "/a/Band 1.m4b")
        let buch2 = URL(fileURLWithPath: "/a/Band 2.m4b")
        let lied = URL(fileURLWithPath: "/a/Lied.mp3")

        #expect(Import.vorauswahl(für: [buch1, buch2]) == .hoerbuecher)
        #expect(Import.vorauswahl(für: [buch1, lied]) == .musik)
    }

    @Test("Mit eigenem Ordner als Speicherort: Aus dem Eingang im Dokumente-Ordner wird dorthin verschoben")
    func ausEingangInEigenenOrdner() throws {
        let ablage = try Ablage()
        defer { ablage.wegraeumen() }
        let eigener = ablage.anderswo.appendingPathComponent("Lauscher", isDirectory: true)
        try Quellordner.anlegen(in: eigener)
        let geteilt = try ablage.datei("Lied.mp3", inhalt: "lied", in: ablage.dokumente.appendingPathComponent("Inbox"))

        let ziel = try Import.uebernehmen(geteilt, nach: .musik, in: eigener, dokumente: ablage.dokumente)

        #expect(ziel.path == eigener.appendingPathComponent("Musik/Lied.mp3").path)
        #expect(FileManager.default.fileExists(atPath: ziel.path))
        #expect(!FileManager.default.fileExists(atPath: geteilt.path))
        #expect(try ablage.inhalt(von: .musik) == [:])
    }
}
