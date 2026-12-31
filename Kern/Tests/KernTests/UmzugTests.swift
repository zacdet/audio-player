import Foundation
import Testing
@testable import Kern

/// Der Umzug (#115): vorhandene Dateien an den neuen Speicherort verschieben, ohne je eine zu verlieren.
@MainActor
@Suite("Umzug")
struct UmzugTests {
    let wurzel = FileManager.default.temporaryDirectory
        .appendingPathComponent("KernTests-\(UUID().uuidString)", isDirectory: true)
        .resolvingSymlinksInPath()
    let freigabe = FakeFreigabe()
    let dateien = StoerbareDateien()

    init() throws {
        for ordner in [dokumente, eigener, anderer] {
            try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        }
    }

    private var dokumente: URL { wurzel.appendingPathComponent("Container/Documents", isDirectory: true) }
    private var speicher: URL { wurzel.appendingPathComponent("Container/Application Support", isDirectory: true) }
    private var eigener: URL { wurzel.appendingPathComponent("Auf meinem iPhone/Meine Musik", isDirectory: true) }
    private var anderer: URL { wurzel.appendingPathComponent("Auf meinem iPhone/Anderer", isDirectory: true) }

    /// Jeder Aufruf ist ein App-Start mit demselben Speicher.
    private func start() -> (ort: Speicherort, umzug: Umzug) {
        let ort = Speicherort(dokumente: dokumente, speicher: speicher, freigabe: freigabe)
        return (ort, Umzug(speicherort: ort, dateien: dateien))
    }

    private func aufraeumen() { try? FileManager.default.removeItem(at: wurzel) }

    private func lege(_ inhalt: String, _ pfad: String, in ordner: URL) throws {
        let datei = ordner.appendingPathComponent(pfad)
        try FileManager.default.createDirectory(at: datei.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(inhalt.utf8).write(to: datei)
    }

    /// Alle Dateien unter `ordner` samt Inhalt, auch versteckte: zeigt Verlorenes, Doppeltes und Reste.
    private func bestand(_ ordner: URL) -> [String: String] {
        var ergebnis: [String: String] = [:]
        for pfad in FileManager.default.enumerator(atPath: ordner.path)?.allObjects as? [String] ?? [] {
            var istOrdner: ObjCBool = false
            let datei = ordner.appendingPathComponent(pfad)
            guard FileManager.default.fileExists(atPath: datei.path, isDirectory: &istOrdner), !istOrdner.boolValue else { continue }
            ergebnis[pfad.precomposedStringWithCanonicalMapping] = (try? String(contentsOf: datei, encoding: .utf8)) ?? "?"
        }
        return ergebnis
    }

    private func gibt(_ ordner: URL, _ pfad: String) -> Bool {
        FileManager.default.fileExists(atPath: ordner.appendingPathComponent(pfad).path)
    }

    private let sammlung = [
        "Musik/Album/01.mp3": "eins", "Musik/Album/02.mp3": "zwei", "Musik/Album/cover.jpg": "bild",
        "Musik/Lose.mp3": "lose", "Hörbücher/Serie/Band 1/Buch.m4b": "buch",
    ]

    private func legeSammlung(in ordner: URL) throws {
        for (pfad, inhalt) in sammlung { try lege(inhalt, pfad, in: ordner) }
    }

    // MARK: - Verschieben

    @Test("Nach der Wahl werden die vorhandenen Dateien angeboten und samt Unterordnern und Covern verschoben")
    func verschieben() async throws {
        defer { aufraeumen() }
        try legeSammlung(in: dokumente)
        try lege("geteilt", "Inbox/Geteilt.mp3", in: dokumente)
        let (ort, umzug) = start()
        try ort.waehle(eigener)

        await umzug.anbieten()
        #expect(umzug.fragt)
        #expect(umzug.angebot?.anzahl == 5)
        #expect(umzug.angebot?.orte == ["Standardordner"])

        await umzug.starten()

        #expect(bestand(eigener) == sammlung)
        #expect(bestand(dokumente) == ["Inbox/Geteilt.mp3": "geteilt"])
        #expect(umzug.ergebnis == Umzug.Ergebnis(verschoben: 5))
        #expect(umzug.angebot == nil)
        // Leere Unterordner gehen mit, die Quellordner bleiben.
        #expect(!gibt(dokumente, "Musik/Album"))
        #expect(!gibt(dokumente, "Hörbücher/Serie"))
        #expect(gibt(dokumente, "Musik") && gibt(dokumente, "Hörbücher"))
    }

    @Test("Ohne Dateien am alten Ort wird nichts angeboten")
    func nichtsZuTun() async throws {
        defer { aufraeumen() }
        let (ort, umzug) = start()
        await umzug.anbieten()
        #expect(!umzug.fragt)
        try ort.waehle(eigener)
        await umzug.anbieten()
        #expect(!umzug.fragt)
        #expect(umzug.angebot == nil)
    }

    @Test("Der Fortschritt zählt jede Datei und endet bei allen")
    func fortschritt() async throws {
        defer { aufraeumen() }
        try legeSammlung(in: dokumente)
        let (ort, umzug) = start()
        try ort.waehle(eigener)
        let gesehen = Mitschrift()
        dateien.vorKopie = { _ in
            aufMain { gesehen.staende.append(umzug.fortschritt?.erledigt ?? -1) }
        }

        await umzug.starten()

        #expect(gesehen.staende == [0, 1, 2, 3, 4])
        #expect(umzug.fortschritt == nil)
        #expect(umzug.laeufe == 1)
    }

    @Test("Das Änderungsdatum bleibt")
    func aenderungsdatum() async throws {
        defer { aufraeumen() }
        try lege("x", "Musik/Alt.mp3", in: dokumente)
        let datum = Date(timeIntervalSince1970: 1_000_000_000)
        try FileManager.default.setAttributes([.modificationDate: datum], ofItemAtPath: dokumente.appendingPathComponent("Musik/Alt.mp3").path)
        let (ort, umzug) = start()
        try ort.waehle(eigener)

        await umzug.starten()

        let werte = try FileManager.default.attributesOfItem(atPath: eigener.appendingPathComponent("Musik/Alt.mp3").path)
        #expect(werte[.modificationDate] as? Date == datum)
    }

    // MARK: - Zwischen eigenen Ordnern

    @Test("Zwischen zwei eigenen Ordnern: Der alte bleibt gemerkt, auch über einen Neustart, bis alles verschoben ist")
    func zwischenEigenen() async throws {
        defer { aufraeumen() }
        try start().ort.waehle(eigener)
        try legeSammlung(in: eigener)
        try start().ort.waehle(anderer)

        let (_, umzug) = start()
        await umzug.suchen()
        #expect(umzug.angebot?.orte == ["Meine Musik"])
        #expect(!umzug.fragt)
        #expect(freigabe.offen == 3, "je Start einer, keiner für das Nachsehen")
        dateien.vorKopie = { [freigabe] _ in aufMain { #expect(freigabe.offen == 4) } }

        await umzug.starten()

        #expect(bestand(anderer) == sammlung)
        #expect(bestand(eigener).isEmpty)
        #expect(freigabe.offen == 3)
        // Erledigt: Was später dort landet, geht Lauscher nichts mehr an.
        try lege("neu", "Musik/Neu.mp3", in: eigener)
        let danach = start().umzug
        await danach.suchen()
        #expect(danach.angebot == nil)
    }

    @Test("Zurück zum Standardordner bietet die Dateien des eigenen Ordners an")
    func zurueck() async throws {
        defer { aufraeumen() }
        let (ort, umzug) = start()
        try ort.waehle(eigener)
        try legeSammlung(in: eigener)
        try ort.zurueckZumStandardordner()

        await umzug.starten()

        #expect(bestand(dokumente) == sammlung)
        #expect(bestand(eigener).isEmpty)
    }

    @Test("Mehrere alte Orte: Alles kommt an, auch aus dem, der gerade noch fehlte")
    func mehrereOrte() async throws {
        defer { aufraeumen() }
        try lege("standard", "Musik/A.mp3", in: dokumente)
        let (ort, umzug) = start()
        try ort.waehle(eigener)
        try lege("eigener", "Musik/B.mp3", in: eigener)
        try ort.waehle(anderer)
        let beiseite = wurzel.appendingPathComponent("Beiseite")
        try FileManager.default.moveItem(at: eigener, to: beiseite)

        await umzug.starten()
        #expect(bestand(anderer) == ["Musik/A.mp3": "standard"])

        try FileManager.default.moveItem(at: beiseite, to: eigener)
        await umzug.starten()
        #expect(bestand(anderer) == ["Musik/A.mp3": "standard", "Musik/B.mp3": "eigener"])
    }

    @Test("Liegt der neue Ordner im alten Quellordner, bleibt unberührt, was schon richtig liegt")
    func neuerImAlten() async throws {
        defer { aufraeumen() }
        let (ort, umzug) = start()
        try ort.waehle(eigener)
        let innen = eigener.appendingPathComponent("Musik", isDirectory: true)
        try lege("alt", "Musik/Alt.mp3", in: eigener)
        try lege("schon da", "Musik/Neu.mp3", in: innen)
        try ort.waehle(innen)

        await umzug.starten()

        #expect(bestand(eigener) == ["Musik/Musik/Alt.mp3": "alt", "Musik/Musik/Neu.mp3": "schon da"])
        #expect(umzug.ergebnis == Umzug.Ergebnis(verschoben: 1))
    }

    @Test("Zeigt der neue Quellordner auf den alten, wird nichts gelöscht")
    func derselbeOrdnerUeberVerweis() async throws {
        defer { aufraeumen() }
        try legeSammlung(in: dokumente)
        for name in ["Musik", "Hörbücher"] {
            try FileManager.default.createSymbolicLink(
                at: eigener.appendingPathComponent(name), withDestinationURL: dokumente.appendingPathComponent(name)
            )
        }
        let (ort, umzug) = start()
        try ort.waehle(eigener)

        await umzug.starten()

        #expect(bestand(dokumente) == sammlung)
    }

    @Test("Zeigt nur ein Unterordner am Ziel auf den alten, bleiben seine Dateien auch dann erhalten")
    func unterordnerUeberVerweis() async throws {
        defer { aufraeumen() }
        try legeSammlung(in: dokumente)
        try FileManager.default.createDirectory(at: eigener.appendingPathComponent("Musik"), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(
            at: eigener.appendingPathComponent("Musik/Album"), withDestinationURL: dokumente.appendingPathComponent("Musik/Album")
        )
        let (ort, umzug) = start()
        try ort.waehle(eigener)

        await umzug.starten()

        #expect(bestand(dokumente) == sammlung.filter { $0.key.hasPrefix("Musik/Album/") })
        #expect(umzug.ergebnis?.verschoben == 2)
        #expect(umzug.ergebnis?.offen.count == 3)
    }

    @Test("Ist der Speicherort nicht erreichbar, sagt das Ergebnis es, und nichts geschieht")
    func zielFehlt() async throws {
        defer { aufraeumen() }
        try legeSammlung(in: dokumente)
        let (ort, umzug) = start()
        try ort.waehle(eigener)
        try FileManager.default.removeItem(at: eigener)
        ort.pruefen()

        await umzug.starten()

        #expect(umzug.ergebnis == Umzug.Ergebnis(abbruch: .ordnerNichtErreichbar))
        #expect(bestand(dokumente) == sammlung)
    }

    // MARK: - Namensgleichheit

    @Test("Liegt am Ziel schon dieselbe Datei, entsteht keine zweite")
    func inhaltsgleich() async throws {
        defer { aufraeumen() }
        try lege("eins", "Musik/Lied.mp3", in: dokumente)
        try lege("eins", "Musik/Lied.mp3", in: eigener)
        let (ort, umzug) = start()
        try ort.waehle(eigener)

        await umzug.starten()

        #expect(bestand(eigener) == ["Musik/Lied.mp3": "eins"])
        #expect(bestand(dokumente).isEmpty)
        #expect(umzug.ergebnis == Umzug.Ergebnis(verschoben: 1))
    }

    @Test("Eine andere Datei desselben Namens bleibt; ein Cover kommt mit Nummer daneben, auch nach einem Abbruch nur einmal")
    func anderesCover() async throws {
        defer { aufraeumen() }
        try lege("alt", "Musik/A/cover.jpg", in: dokumente)
        try lege("neu", "Musik/A/cover.jpg", in: eigener)
        let (ort, umzug) = start()
        try ort.waehle(eigener)
        dateien.loeschenScheitert = true

        await umzug.starten()
        #expect(umzug.ergebnis?.offen.map(\.grund) == [.nichtGeloescht])
        dateien.loeschenScheitert = false
        await umzug.starten()

        #expect(bestand(eigener) == ["Musik/A/cover.jpg": "neu", "Musik/A/cover 2.jpg": "alt"])
        #expect(bestand(dokumente).isEmpty)
    }

    private static let fixtures = Bundle.module.resourceURL!.appendingPathComponent("Fixtures/Quellordner")

    @Test("Mit Tags darf eine Audiodatei anders heißen; ohne Tags hinge ihr Fortschritt am Namen, also bleibt sie liegen")
    func andereAudiodatei() async throws {
        defer { aufraeumen() }
        let mitTags = "Musik/Testalbum/01 Erster Titel.mp3", ohneTags = "Musik/Lose Dateien/ohne tags.mp3"
        for pfad in [mitTags, ohneTags] {
            try lege("andere", pfad, in: eigener)
            try lege("", pfad, in: dokumente)
            let ziel = dokumente.appendingPathComponent(pfad)
            try FileManager.default.removeItem(at: ziel)
            try FileManager.default.copyItem(at: Self.fixtures.appendingPathComponent(pfad), to: ziel)
        }
        let (ort, umzug) = start()
        try ort.waehle(eigener)

        await umzug.starten()

        #expect(Set(bestand(eigener).keys) == [mitTags, ohneTags, "Musik/Testalbum/01 Erster Titel 2.mp3"])
        #expect(bestand(eigener)[mitTags] == "andere" && bestand(eigener)[ohneTags] == "andere")
        #expect(Set(bestand(dokumente).keys) == [ohneTags])
        #expect(umzug.ergebnis == Umzug.Ergebnis(
            verschoben: 1, offen: [.init(name: "ohne tags.mp3", ordner: "Standardordner", grund: .nameVergeben)]
        ))
        #expect(umzug.angebot?.anzahl == 1)
    }

    // MARK: - Fehler und Abbruch

    @Test("App beendet, nachdem die Kopie liegt, aber bevor das Original weg ist: Der nächste Start fragt und macht weiter")
    func appBeendet() async throws {
        defer { aufraeumen() }
        try legeSammlung(in: dokumente)
        let (ort, umzug) = start()
        try ort.waehle(eigener)
        // Beim dritten Löschen bleibt die App stehen und kommt nie zurück.
        dateien.haengtBeimLoeschen = 3
        let lauf = Task { await umzug.starten() }
        await dateien.haengt()

        // Neuer Start; Reste einer halben Kopie liegen noch herum.
        dateien.haengtBeimLoeschen = nil
        try lege("halb", ".lauscher-umzug/x/Halb.mp3", in: eigener)
        let zusammen = bestand(eigener).merging(bestand(dokumente)) { a, _ in a }
        #expect(Set(zusammen.values).isSuperset(of: sammlung.values))
        let (_, danach) = start()
        await danach.beimStart()
        #expect(danach.fragt)
        #expect(danach.angebot?.unterbrochen == true)
        #expect(danach.angebot?.anzahl == 3)

        await danach.starten()

        #expect(bestand(eigener) == sammlung)
        #expect(bestand(dokumente).isEmpty)
        let spaeter = start().umzug
        await spaeter.beimStart()
        #expect(!spaeter.fragt)
        dateien.weiter()
        await lauf.value
        #expect(bestand(eigener) == sammlung)
    }

    @Test("Auch nach einem Absturz bleiben am alten Ort keine leeren Albumordner zurück")
    func leereOrdnerNachAbsturz() async throws {
        defer { aufraeumen() }
        try lege("a", "Musik/A/1.mp3", in: dokumente)
        try lege("b", "Musik/B/1.mp3", in: dokumente)
        let (ort, umzug) = start()
        try ort.waehle(eigener)
        dateien.haengtBeimLoeschen = 2
        let lauf = Task { await umzug.starten() }
        await dateien.haengt()
        dateien.haengtBeimLoeschen = nil

        await start().umzug.starten()

        #expect(!gibt(dokumente, "Musik/A") && !gibt(dokumente, "Musik/B"))
        dateien.weiter()
        await lauf.value
    }

    @Test("Abgelehnt: Der nächste Start fragt nicht wieder, bietet es aber weiter an")
    func abgelehnt() async throws {
        defer { aufraeumen() }
        try legeSammlung(in: dokumente)
        let (ort, umzug) = start()
        try ort.waehle(eigener)
        await umzug.anbieten()
        umzug.spaeter()

        let danach = start().umzug
        await danach.beimStart()

        #expect(!danach.fragt)
        #expect(danach.angebot?.anzahl == 5)
    }

    @Test("Anhalten: Verschobenes bleibt am neuen Ort, der Rest am alten; danach geht es weiter")
    func anhalten() async throws {
        defer { aufraeumen() }
        try legeSammlung(in: dokumente)
        let (ort, umzug) = start()
        try ort.waehle(eigener)
        dateien.vorKopie = { nummer in if nummer == 3 { aufMain { umzug.anhalten() } } }

        await umzug.starten()

        #expect(umzug.ergebnis == Umzug.Ergebnis(verschoben: 2, uebrig: 3, abbruch: .angehalten))
        #expect(bestand(eigener).count == 2)
        #expect(bestand(dokumente).count == 3)
        #expect(umzug.angebot?.anzahl == 3)

        dateien.vorKopie = nil
        await umzug.starten()
        #expect(bestand(eigener) == sammlung)
        #expect(bestand(dokumente).isEmpty)
    }

    @Test("Speicher voll mitten im Kopieren: Die halbe Kopie ist weg, das Original da, der Rest bleibt")
    func platzVoll() async throws {
        defer { aufraeumen() }
        try legeSammlung(in: dokumente)
        let (ort, umzug) = start()
        try ort.waehle(eigener)
        dateien.kopie = { nummer, von, nach in
            guard nummer == 3 else { return try FileManager.default.copyItem(at: von, to: nach) }
            try Data("ha".utf8).write(to: nach)
            throw CocoaError(.fileWriteOutOfSpace)
        }

        await umzug.starten()

        #expect(umzug.ergebnis == Umzug.Ergebnis(verschoben: 2, uebrig: 3, abbruch: .platzVoll))
        #expect(bestand(eigener).merging(bestand(dokumente)) { a, _ in a + " doppelt" } == sammlung)
    }

    @Test("Reicht der Platz nicht für die größte Datei, beginnt nichts; für alle zusammen muss er nicht reichen")
    func platzVorher() async throws {
        defer { aufraeumen() }
        try legeSammlung(in: dokumente)
        let (ort, umzug) = start()
        try ort.waehle(eigener)
        dateien.frei = Umzug.reserve + 1

        await umzug.anbieten()
        #expect(umzug.angebot?.fehlenderPlatz == 3)
        await umzug.starten()
        #expect(umzug.ergebnis == nil)
        #expect(bestand(dokumente) == sammlung)
        #expect(bestand(eigener).isEmpty)

        dateien.frei = Umzug.reserve + 4
        await umzug.starten()
        #expect(bestand(eigener) == sammlung)
    }

    @Test("Eine falsche Kopie zählt nicht: Das Original bleibt, die übrigen gehen trotzdem")
    func falscheKopie() async throws {
        defer { aufraeumen() }
        try legeSammlung(in: dokumente)
        let (ort, umzug) = start()
        try ort.waehle(eigener)
        dateien.kopie = { _, von, nach in
            if von.lastPathComponent == "Lose.mp3" { return try Data("losE".utf8).write(to: nach) }
            try FileManager.default.copyItem(at: von, to: nach)
        }

        await umzug.starten()

        #expect(bestand(dokumente) == ["Musik/Lose.mp3": "lose"])
        #expect(bestand(eigener).count == 4)
        #expect(umzug.ergebnis == Umzug.Ergebnis(
            verschoben: 4, offen: [.init(name: "Lose.mp3", ordner: "Standardordner", grund: .nichtKopiert)]
        ))
    }

    @Test("Ändert sich das Original während des Kopierens, bleibt es liegen")
    func originalGeaendert() async throws {
        defer { aufraeumen() }
        try lege("kurz", "Musik/Lied.mp3", in: dokumente)
        let (ort, umzug) = start()
        try ort.waehle(eigener)
        dateien.kopie = { _, von, nach in
            try Data("länger".utf8).write(to: von)
            try FileManager.default.copyItem(at: von, to: nach)
        }

        await umzug.starten()

        #expect(bestand(dokumente) == ["Musik/Lied.mp3": "länger"])
        #expect(bestand(eigener).isEmpty)
        #expect(umzug.ergebnis?.offen.map(\.grund) == [.nichtKopiert])
    }

    @Test("Verschwindet einer der Ordner unterwegs, hört der Umzug auf und legt ihn nicht neu an", arguments: [true, false])
    func ordnerWeg(ziel: Bool) async throws {
        defer { aufraeumen() }
        let (ort, umzug) = start()
        try ort.waehle(eigener)
        try legeSammlung(in: eigener)
        try ort.waehle(anderer)
        let weg = ziel ? anderer : eigener
        let beiseite = wurzel.appendingPathComponent("Beiseite")
        dateien.vorKopie = { nummer in
            if nummer == 3 { try? FileManager.default.moveItem(at: weg, to: beiseite) }
        }

        await umzug.starten()

        #expect(umzug.ergebnis == Umzug.Ergebnis(verschoben: 2, uebrig: 3, abbruch: .ordnerNichtErreichbar))
        #expect(!FileManager.default.fileExists(atPath: weg.path))

        dateien.vorKopie = nil
        try FileManager.default.moveItem(at: beiseite, to: weg)
        ort.pruefen()
        await umzug.starten()
        #expect(bestand(anderer) == sammlung)
        #expect(bestand(eigener).isEmpty)
    }

    @Test("Ein Unterordner, der sich nicht lesen lässt, wird gemeldet, und der alte Ort bleibt gemerkt")
    func unlesbarerUnterordner() async throws {
        defer { aufraeumen() }
        let (ort, umzug) = start()
        try ort.waehle(eigener)
        try lege("a", "Musik/A.mp3", in: eigener)
        try lege("b", "Musik/Zu/B.mp3", in: eigener)
        let zu = eigener.appendingPathComponent("Musik/Zu").path
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: zu)
        try ort.waehle(anderer)

        await umzug.starten()
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: zu)

        #expect(umzug.ergebnis == Umzug.Ergebnis(
            verschoben: 1, offen: [.init(name: "Zu", ordner: "Meine Musik", grund: .nichtLesbar)]
        ))
        #expect(umzug.angebot?.orte == ["Meine Musik"], "bleibt in den Einstellungen erreichbar")
        await umzug.starten()
        #expect(bestand(anderer) == ["Musik/A.mp3": "a", "Musik/Zu/B.mp3": "b"])
    }

    @Test("Wird das Original nach dem Vergleich ersetzt, bleibt die neue Fassung")
    func originalErsetzt() async throws {
        defer { aufraeumen() }
        try lege("alt", "Musik/Lied.mp3", in: dokumente)
        try lege("alt", "Musik/Lied.mp3", in: eigener)
        let (ort, umzug) = start()
        try ort.waehle(eigener)
        let original = dokumente.appendingPathComponent("Musik/Lied.mp3")
        dateien.vorPruefung = { try? Data("neu!".utf8).write(to: original) }

        await umzug.starten()

        #expect(bestand(dokumente) == ["Musik/Lied.mp3": "neu!"])
        #expect(umzug.ergebnis?.offen.map(\.grund) == [.nichtKopiert])
    }

    @Test("Fehlt ein früherer Ordner, heißt es nicht „alles verschoben“, und er bleibt gemerkt")
    func fruehererFehlt() async throws {
        defer { aufraeumen() }
        let (ort, umzug) = start()
        try ort.waehle(eigener)
        try legeSammlung(in: eigener)
        try ort.waehle(anderer)
        let beiseite = wurzel.appendingPathComponent("Beiseite")
        try FileManager.default.moveItem(at: eigener, to: beiseite)

        await umzug.starten()

        #expect(umzug.ergebnis == Umzug.Ergebnis(fehlend: ["Meine Musik"]))
        try FileManager.default.moveItem(at: beiseite, to: eigener)
        await umzug.suchen()
        #expect(umzug.angebot?.anzahl == 5)
        #expect(umzug.fehlend.isEmpty)
    }

    @Test("Ein früherer Ordner, der wieder Speicherort ist, fehlt nicht, auch wenn seine alte Freigabe nicht mehr gilt")
    func fruehererWiederGewaehlt() async throws {
        defer { aufraeumen() }
        let (ort, umzug) = start()
        try ort.waehle(eigener)
        try ort.waehle(anderer)
        freigabe.ungueltig = [1]
        try ort.waehle(eigener)

        await umzug.suchen()

        #expect(umzug.fehlend.isEmpty)
    }

    @Test("Kommt während des Umzugs am alten Ort etwas dazu, bleibt er gemerkt")
    func neuesWaehrenddessen() async throws {
        defer { aufraeumen() }
        let (ort, umzug) = start()
        try ort.waehle(eigener)
        try lege("a", "Musik/A.mp3", in: eigener)
        try ort.waehle(anderer)
        let neu = eigener.appendingPathComponent("Musik/Neu.mp3")
        dateien.vorKopie = { _ in try? Data("neu".utf8).write(to: neu) }

        await umzug.starten()

        #expect(umzug.ergebnis == Umzug.Ergebnis(verschoben: 1, uebrig: 1))
        #expect(umzug.angebot?.anzahl == 1)
        dateien.vorKopie = nil
        await umzug.starten()
        #expect(bestand(anderer) == ["Musik/A.mp3": "a", "Musik/Neu.mp3": "neu"])
    }

    @Test("Sind die gemerkten Orte unlesbar, sagt das Ergebnis es, und nichts wird überschrieben")
    func unlesbarGemerkt() async throws {
        defer { aufraeumen() }
        let (ort, umzug) = start()
        try ort.waehle(eigener)
        try lege("a", "Musik/A.mp3", in: dokumente)
        let gemerkt = speicher.appendingPathComponent("Umzug.plist")
        try Data("kaputt".utf8).write(to: gemerkt)

        await umzug.starten()

        #expect(umzug.ergebnis == Umzug.Ergebnis(verschoben: 1, fehlend: ["Früherer Ordner"]))
        #expect(try Data(contentsOf: gemerkt) == Data("kaputt".utf8))
        // Einen anderen Ordner zu wählen, geht trotzdem.
        try ort.waehle(anderer)
        try lege("b", "Musik/B.mp3", in: eigener)
        await umzug.starten()
        #expect(bestand(anderer) == ["Musik/A.mp3": "a", "Musik/B.mp3": "b"])
    }

    @Test("Anhalten wirkt auch, während noch gezählt wird")
    func anhaltenBeimPlanen() async throws {
        defer { aufraeumen() }
        try legeSammlung(in: dokumente)
        let (ort, umzug) = start()
        try ort.waehle(eigener)
        let lauf = Task { await umzug.starten() }
        while !umzug.laeuft { await Task.yield() }

        umzug.anhalten()
        await lauf.value

        #expect(umzug.ergebnis == Umzug.Ergebnis(uebrig: 5, abbruch: .angehalten))
        #expect(bestand(dokumente) == sammlung)
    }

    @Test("Nach einem Absturz abgelehnt: Der nächste Start fragt nicht noch einmal; halbe Kopien sind überall weg")
    func absturzAbgelehnt() async throws {
        defer { aufraeumen() }
        let (ort, umzug) = start()
        try ort.waehle(eigener)
        try legeSammlung(in: dokumente)
        ort.umzugLaeuft = true
        try lege("halb", ".lauscher-umzug/x/Halb.mp3", in: eigener)
        try ort.waehle(anderer)
        await umzug.beimStart()
        #expect(umzug.fragt)
        #expect(bestand(eigener).isEmpty)

        umzug.spaeter()

        let danach = start().umzug
        await danach.beimStart()
        #expect(!danach.fragt)
        #expect(danach.angebot?.anzahl == 5)
    }

    // MARK: - Daten

    @Test("Fortschritt, Lesezeichen, Bewertungen und Playlists hängen danach an denselben Dateien")
    func datenBleiben() async throws {
        defer { aufraeumen() }
        try FileManager.default.removeItem(at: dokumente)
        try FileManager.default.copyItem(at: Self.fixtures, to: dokumente)
        let (ort, umzug) = start()
        let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())
        let buecherVorher = try await Bibliothek.buecher(in: ort.quellordner(für: .hoerbuecher))
        let titelVorher = try await Bibliothek.musik(in: ort.quellordner(für: .musik)).titel
        for (nummer, buch) in buecherVorher.enumerated() where buch.abspielbar {
            daten.merke(position: 0.1 * Double(nummer + 1), für: buch)
            _ = daten.setzeLesezeichen(bei: 0.2, erstellt: .now, für: buch)
        }
        for titel in titelVorher { daten.setzeBewertung(.gefaelltMir, für: titel) }
        let playlist = daten.legePlaylistAn(name: "Alle", titel: titelVorher)
        try ort.waehle(eigener)

        await umzug.starten()

        let buecher = try await Bibliothek.buecher(in: ort.quellordner(für: .hoerbuecher))
        let titel = try await Bibliothek.musik(in: ort.quellordner(für: .musik)).titel
        #expect(buecher.map(\.kennung) == buecherVorher.map(\.kennung))
        #expect(titel.map(\.kennung) == titelVorher.map(\.kennung))
        #expect(titel.map(\.hatCover) == titelVorher.map(\.hatCover))
        for (nummer, buch) in buecher.enumerated() where buch.abspielbar {
            #expect(daten.position(für: buch) == 0.1 * Double(nummer + 1))
            #expect(daten.lesezeichen(für: buch).count == 1)
        }
        #expect(titel.allSatisfy { daten.bewertung(für: $0) == .gefaelltMir })
        #expect(daten.titel(in: playlist, aus: titel).count == titel.count)
    }
}

/// Die echten Dateien, an jeder Stelle störbar.
final class StoerbareDateien: Umzugsdateien, @unchecked Sendable {
    /// Vor der wievielten Kopie (ab 1) etwas geschieht.
    var vorKopie: (@Sendable (Int) -> Void)?
    var kopie: (@Sendable (Int, URL, URL) throws -> Void)?
    var loeschenScheitert = false
    /// Nach dem Vergleich, unmittelbar bevor das Original noch einmal angesehen wird.
    var vorPruefung: (@Sendable () -> Void)?
    /// Beim wievielten Löschen der Lauf stehen bleibt, bis `weiter()` kommt.
    var haengtBeimLoeschen: Int?
    var frei: Int64?
    private var kopien = 0
    private var geloescht = 0
    private let steht = AsyncStream.makeStream(of: Void.self)
    private let losgelassen = DispatchSemaphore(value: 0)
    private let echte = Systemdateien()

    func kopiere(_ datei: URL, nach ziel: URL) throws {
        kopien += 1
        vorKopie?(kopien)
        if let kopie { try kopie(kopien, datei, ziel) } else { try echte.kopiere(datei, nach: ziel) }
    }

    func loesche(_ datei: URL) throws {
        geloescht += 1
        if geloescht == haengtBeimLoeschen {
            steht.continuation.yield()
            losgelassen.wait()
        }
        if loeschenScheitert { throw CocoaError(.fileWriteNoPermission) }
        try echte.loesche(datei)
    }

    func schreibeFest(_ datei: URL) throws {
        try echte.schreibeFest(datei)
        vorPruefung?()
    }

    func freierPlatz(in ordner: URL) -> Int64? { frei }

    func haengt() async { for await _ in steht.stream { return } }
    func weiter() { losgelassen.signal() }
}

@MainActor private final class Mitschrift { var staende: [Int] = [] }

/// Aus dem Umzug heraus, der nebenher läuft, kurz auf den Main Actor.
private func aufMain(_ tun: @MainActor () -> Void) {
    DispatchQueue.main.sync { MainActor.assumeIsolated(tun) }
}
