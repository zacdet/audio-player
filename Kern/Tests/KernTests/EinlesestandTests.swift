import Foundation
import Testing
import Kern

/// Der Einlesestand: Was beim letzten Mal gelesen wurde, wird nicht noch einmal gelesen.
@Suite("Einlesestand")
struct EinlesestandTests {
    /// Eine Kopie der Fixture-Quellordner in einem eigenen Ordner, daneben der Ort für den Stand.
    private struct Ablage {
        let wurzel: URL
        var dokumente: URL

        init() throws {
            wurzel = FileManager.default.temporaryDirectory
                .appendingPathComponent("KernTests-\(UUID().uuidString)", isDirectory: true)
            dokumente = wurzel.appendingPathComponent("Container-A/Documents", isDirectory: true)
            try FileManager.default.createDirectory(at: dokumente.deletingLastPathComponent(), withIntermediateDirectories: true)
            try FileManager.default.copyItem(
                at: Bundle.module.resourceURL!.appendingPathComponent("Fixtures/Quellordner", isDirectory: true),
                to: dokumente
            )
        }

        var musik: URL { Quellordner.url(für: .musik, in: dokumente) }
        var hoerbuecher: URL { Quellordner.url(für: .hoerbuecher, in: dokumente) }
        func stand(_ modus: Modus) -> Einlesestand { Einlesestand(für: modus, in: wurzel.appendingPathComponent("Speicher")) }

        /// Wie nach dem Aufspielen: derselbe Inhalt unter einem anderen Container-Pfad.
        mutating func containerWechseln() throws {
            let neu = wurzel.appendingPathComponent("Container-B/Documents", isDirectory: true)
            try FileManager.default.createDirectory(at: neu.deletingLastPathComponent(), withIntermediateDirectories: true)
            try FileManager.default.moveItem(at: dokumente, to: neu)
            dokumente = neu
        }

        func wegraeumen() { try? FileManager.default.removeItem(at: wurzel) }
    }

    private let erster = "Testalbum/01 Erster Titel.mp3"
    private let zweiter = "Testalbum/02 Zweiter Titel.mp3"
    private let band = "Die Testreihe/Band 2 [dQw4w9WgXcQ].m4b"

    // MARK: - Nicht erreichbar

    @Test("Fehlt der Quellordner, wirft das Einlesen, und der Stand bleibt", arguments: [false, true])
    func fehlenderQuellordnerLaesstStand(allesNeu: Bool) async throws {
        let ablage = try Ablage()
        defer { ablage.wegraeumen() }
        _ = try await Bibliothek.musik(in: ablage.musik, stand: ablage.stand(.musik))
        _ = try await Bibliothek.buecher(in: ablage.hoerbuecher, stand: ablage.stand(.hoerbuecher))
        let vorher = try Modus.allCases.map { try Data(contentsOf: ablage.stand($0).datei) }
        try FileManager.default.removeItem(at: ablage.dokumente)

        await #expect(throws: (any Error).self) {
            try await Bibliothek.musik(in: ablage.musik, stand: ablage.stand(.musik), allesNeu: allesNeu)
        }
        await #expect(throws: (any Error).self) {
            try await Bibliothek.buecher(in: ablage.hoerbuecher, stand: ablage.stand(.hoerbuecher), allesNeu: allesNeu)
        }

        #expect(try Modus.allCases.map { try Data(contentsOf: ablage.stand($0).datei) } == vorher)
    }

    // MARK: - Unverändert

    @Test("Ohne Stand wird jede Datei gelesen, danach keine mehr")
    func unveraenderterOrdnerLiestNichts() async throws {
        let ablage = try Ablage()
        defer { ablage.wegraeumen() }

        let zuerst = try await Bibliothek.musik(in: ablage.musik, stand: ablage.stand(.musik))
        #expect(zuerst.gelesen.count == zuerst.inhalt.titel.count)
        #expect(zuerst.gelesen.contains(erster))

        let danach = try await Bibliothek.musik(in: ablage.musik, stand: ablage.stand(.musik))
        #expect(danach.gelesen.isEmpty)
        #expect(danach.entfernt.isEmpty)

        let buecher = try await Bibliothek.buecher(in: ablage.hoerbuecher, stand: ablage.stand(.hoerbuecher))
        #expect(buecher.gelesen.count == buecher.inhalt.count)
        #expect(try await Bibliothek.buecher(in: ablage.hoerbuecher, stand: ablage.stand(.hoerbuecher)).gelesen.isEmpty)
    }

    @Test("Aus dem Stand kommt dasselbe wie aus den Dateien: Musik")
    func musikAusStandGleichtDemEinlesen() async throws {
        let ablage = try Ablage()
        defer { ablage.wegraeumen() }
        let voll = try await Bibliothek.musik(in: ablage.musik)

        _ = try await Bibliothek.musik(in: ablage.musik, stand: ablage.stand(.musik))
        let abgeglichen = try await Bibliothek.musik(in: ablage.musik, stand: ablage.stand(.musik))
        let gemerkt = await Bibliothek.gemerkteMusik(in: ablage.musik, stand: ablage.stand(.musik))

        #expect(abgeglichen.gelesen.isEmpty)
        #expect(abgeglichen.inhalt == voll)
        #expect(gemerkt == voll)
        #expect(abgeglichen.inhalt.titel.map(\.kennung) == voll.titel.map(\.kennung))
        // Auch was nicht in `==` der Alben auffällt: Cover gibt es weiter.
        let kompilation = try #require(gemerkt?.alben.first { $0.name == "Kompilation" || $0.titel.contains { $0.pfad.hasPrefix("Kompilation/") } })
        #expect(await Bibliothek.cover(von: kompilation) != nil)
    }

    @Test("Aus dem Stand kommt dasselbe wie aus den Dateien: Hörbücher, samt Kennung und Kapiteln")
    func buecherAusStandGleichenDemEinlesen() async throws {
        let ablage = try Ablage()
        defer { ablage.wegraeumen() }
        let voll = try await Bibliothek.buecher(in: ablage.hoerbuecher)

        _ = try await Bibliothek.buecher(in: ablage.hoerbuecher, stand: ablage.stand(.hoerbuecher))
        let abgeglichen = try await Bibliothek.buecher(in: ablage.hoerbuecher, stand: ablage.stand(.hoerbuecher))
        let gemerkt = await Bibliothek.gemerkteBuecher(in: ablage.hoerbuecher, stand: ablage.stand(.hoerbuecher))

        #expect(abgeglichen.gelesen.isEmpty)
        #expect(abgeglichen.inhalt == voll)
        #expect(gemerkt == voll)
        #expect(abgeglichen.inhalt.map(\.kennung) == voll.map(\.kennung))
        #expect(abgeglichen.inhalt.map(\.fruehereKennung) == voll.map(\.fruehereKennung))
        #expect(abgeglichen.inhalt.first { $0.pfad == band }?.kapitel.count == 3)
    }

    @Test("Korrekturen und Daten an der Kennung finden ein Buch aus dem Stand wieder")
    @MainActor func korrekturHaeltAmBuchAusDemStand() async throws {
        let ablage = try Ablage()
        defer { ablage.wegraeumen() }
        let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())
        let frisch = try #require(try await Bibliothek.buecher(in: ablage.hoerbuecher).first { $0.pfad == band })
        daten.benenne(frisch, um: "Mein Name")

        _ = try await Bibliothek.buecher(in: ablage.hoerbuecher, stand: ablage.stand(.hoerbuecher))
        let gemerkt = try #require(await Bibliothek.gemerkteBuecher(in: ablage.hoerbuecher, stand: ablage.stand(.hoerbuecher)))

        #expect(daten.korrigiert(gemerkt).first { $0.pfad == band }?.name == "Mein Name")
    }

    // MARK: - Änderungen

    @Test("Eine geänderte Datei wird neu gelesen, die anderen nicht")
    func geaenderteDatei() async throws {
        let ablage = try Ablage()
        defer { ablage.wegraeumen() }
        _ = try await Bibliothek.musik(in: ablage.musik, stand: ablage.stand(.musik))

        // Der Inhalt des zweiten Titels an der Stelle des ersten, mit neuem Änderungsdatum.
        let datei = ablage.musik.appendingPathComponent(erster)
        try FileManager.default.removeItem(at: datei)
        try FileManager.default.copyItem(at: ablage.musik.appendingPathComponent(zweiter), to: datei)
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: 100)], ofItemAtPath: datei.path)

        let danach = try await Bibliothek.musik(in: ablage.musik, stand: ablage.stand(.musik))
        #expect(danach.gelesen == [erster])
        #expect(danach.inhalt.titel.first { $0.pfad == erster }?.name == "Zweiter Titel")
        #expect(danach.inhalt == (try await Bibliothek.musik(in: ablage.musik)))
        #expect(try await Bibliothek.musik(in: ablage.musik, stand: ablage.stand(.musik)).gelesen.isEmpty)
    }

    @Test("Nur das Änderungsdatum ist neu: Die Datei wird neu gelesen")
    func neuesAenderungsdatum() async throws {
        let ablage = try Ablage()
        defer { ablage.wegraeumen() }
        _ = try await Bibliothek.buecher(in: ablage.hoerbuecher, stand: ablage.stand(.hoerbuecher))

        let datei = ablage.hoerbuecher.appendingPathComponent(band)
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: 100)], ofItemAtPath: datei.path)

        #expect(try await Bibliothek.buecher(in: ablage.hoerbuecher, stand: ablage.stand(.hoerbuecher)).gelesen == [band])
    }

    @Test("Eine neue Datei wird gelesen, die anderen nicht")
    func neueDatei() async throws {
        let ablage = try Ablage()
        defer { ablage.wegraeumen() }
        _ = try await Bibliothek.musik(in: ablage.musik, stand: ablage.stand(.musik))

        let neu = "Neu/Kopie.mp3"
        try FileManager.default.createDirectory(at: ablage.musik.appendingPathComponent("Neu"), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: ablage.musik.appendingPathComponent(erster), to: ablage.musik.appendingPathComponent(neu))

        let danach = try await Bibliothek.musik(in: ablage.musik, stand: ablage.stand(.musik))
        #expect(danach.gelesen == [neu])
        #expect(danach.inhalt.titel.contains { $0.pfad == neu })
        #expect(await Bibliothek.gemerkteMusik(in: ablage.musik, stand: ablage.stand(.musik)) == danach.inhalt)
    }

    @Test("Eine gelöschte Datei verschwindet, gelesen wird nichts")
    func geloeschteDatei() async throws {
        let ablage = try Ablage()
        defer { ablage.wegraeumen() }
        _ = try await Bibliothek.buecher(in: ablage.hoerbuecher, stand: ablage.stand(.hoerbuecher))

        try FileManager.default.removeItem(at: ablage.hoerbuecher.appendingPathComponent(band))

        let danach = try await Bibliothek.buecher(in: ablage.hoerbuecher, stand: ablage.stand(.hoerbuecher))
        #expect(danach.gelesen.isEmpty)
        #expect(danach.entfernt == [band])
        #expect(!danach.inhalt.contains { $0.pfad == band })
        let gemerkt = try #require(await Bibliothek.gemerkteBuecher(in: ablage.hoerbuecher, stand: ablage.stand(.hoerbuecher)))
        #expect(!gemerkt.contains { $0.pfad == band })
    }

    @Test("Ein Ordnercover, das dazukommt oder verschwindet, gilt ohne neues Lesen der Titel")
    func ordnercoverOhneNeuesLesen() async throws {
        let ablage = try Ablage()
        defer { ablage.wegraeumen() }
        let zuerst = try await Bibliothek.musik(in: ablage.musik, stand: ablage.stand(.musik))
        let ohne = try #require(zuerst.inhalt.titel.first { $0.pfad == zweiter })
        #expect(!ohne.hatCover)

        let cover = ablage.musik.appendingPathComponent("Testalbum/cover.jpg")
        try FileManager.default.copyItem(at: ablage.musik.appendingPathComponent("Kompilation/cover.jpg"), to: cover)
        let mit = try await Bibliothek.musik(in: ablage.musik, stand: ablage.stand(.musik))
        #expect(mit.gelesen.isEmpty)
        #expect(mit.inhalt.titel.first { $0.pfad == zweiter }?.hatCover == true)
        #expect(mit.inhalt == (try await Bibliothek.musik(in: ablage.musik)))

        try FileManager.default.removeItem(at: cover)
        let wiederOhne = try await Bibliothek.musik(in: ablage.musik, stand: ablage.stand(.musik))
        #expect(wiederOhne.gelesen.isEmpty)
        #expect(wiederOhne.inhalt == zuerst.inhalt)
    }

    // MARK: - Aufspielen

    @Test("Nach einem Wechsel des Container-Pfads wird nichts gelesen, und alles zeigt auf den neuen Ort")
    func pfadwechselDesContainers() async throws {
        var ablage = try Ablage()
        defer { ablage.wegraeumen() }
        _ = try await Bibliothek.musik(in: ablage.musik, stand: ablage.stand(.musik))
        _ = try await Bibliothek.buecher(in: ablage.hoerbuecher, stand: ablage.stand(.hoerbuecher))

        try ablage.containerWechseln()

        let gemerkt = try #require(await Bibliothek.gemerkteMusik(in: ablage.musik, stand: ablage.stand(.musik)))
        let musik = try await Bibliothek.musik(in: ablage.musik, stand: ablage.stand(.musik))
        #expect(musik.gelesen.isEmpty)
        #expect(musik.inhalt == (try await Bibliothek.musik(in: ablage.musik)))
        #expect(gemerkt == musik.inhalt)
        #expect(gemerkt.titel.allSatisfy { $0.url.path.contains("/Container-B/") && FileManager.default.fileExists(atPath: $0.url.path) })
        let kompilation = try #require(gemerkt.alben.first { $0.titel.contains { $0.pfad.hasPrefix("Kompilation/") } })
        #expect(await Bibliothek.cover(von: kompilation) != nil)

        let buecher = try await Bibliothek.buecher(in: ablage.hoerbuecher, stand: ablage.stand(.hoerbuecher))
        #expect(buecher.gelesen.isEmpty)
        #expect(buecher.inhalt == (try await Bibliothek.buecher(in: ablage.hoerbuecher)))
        #expect(buecher.inhalt.allSatisfy { $0.url.path.contains("/Container-B/") })
    }

    // MARK: - Unbrauchbarer Stand

    @Test("Ein kaputter Stand führt zu vollem Einlesen und wird ersetzt")
    func kaputterStand() async throws {
        let ablage = try Ablage()
        defer { ablage.wegraeumen() }
        let stand = ablage.stand(.musik)
        let zuerst = try await Bibliothek.musik(in: ablage.musik, stand: stand)

        try Data("kein Stand".utf8).write(to: stand.datei)

        #expect(await Bibliothek.gemerkteMusik(in: ablage.musik, stand: stand) == nil)
        let danach = try await Bibliothek.musik(in: ablage.musik, stand: stand)
        #expect(danach.gelesen.count == zuerst.inhalt.titel.count)
        #expect(danach.inhalt == zuerst.inhalt)
        #expect(try await Bibliothek.musik(in: ablage.musik, stand: stand).gelesen.isEmpty)
    }

    @Test("Ein Stand mit anderer Version führt zu vollem Einlesen")
    func alterStand() async throws {
        let ablage = try Ablage()
        defer { ablage.wegraeumen() }
        let stand = ablage.stand(.hoerbuecher)
        let zuerst = try await Bibliothek.buecher(in: ablage.hoerbuecher, stand: stand)

        // Derselbe Stand, nur mit einer Version, die es nicht gibt.
        var inhalt = try #require(try PropertyListSerialization.propertyList(from: Data(contentsOf: stand.datei), format: nil) as? [String: Any])
        inhalt["version"] = 0
        try PropertyListSerialization.data(fromPropertyList: inhalt, format: .binary, options: 0).write(to: stand.datei)

        #expect(await Bibliothek.gemerkteBuecher(in: ablage.hoerbuecher, stand: stand) == nil)
        let danach = try await Bibliothek.buecher(in: ablage.hoerbuecher, stand: stand)
        #expect(danach.gelesen.count == zuerst.inhalt.count)
        #expect(danach.inhalt == zuerst.inhalt)
    }

    @Test("Ohne Stand gibt es nichts Gemerktes")
    func keinStand() async throws {
        let ablage = try Ablage()
        defer { ablage.wegraeumen() }

        #expect(await Bibliothek.gemerkteMusik(in: ablage.musik, stand: ablage.stand(.musik)) == nil)
        #expect(await Bibliothek.gemerkteBuecher(in: ablage.hoerbuecher, stand: ablage.stand(.hoerbuecher)) == nil)
    }

    @Test("„Alles neu“ liest jede Datei trotz Stand")
    func allesNeu() async throws {
        let ablage = try Ablage()
        defer { ablage.wegraeumen() }
        let zuerst = try await Bibliothek.musik(in: ablage.musik, stand: ablage.stand(.musik))

        let neu = try await Bibliothek.musik(in: ablage.musik, stand: ablage.stand(.musik), allesNeu: true)
        #expect(neu.gelesen.count == zuerst.inhalt.titel.count)
        #expect(neu.inhalt == zuerst.inhalt)
        #expect(try await Bibliothek.musik(in: ablage.musik, stand: ablage.stand(.musik)).gelesen.isEmpty)
    }

    // MARK: - Abbruch

    @Test("Ein abgebrochenes Einlesen merkt sich nichts Falsches", arguments: [0, 2, 5, 10, 20, 40, 80])
    func abbruchVerdirbtDenStandNicht(nachMillisekunden: Int) async throws {
        let ablage = try Ablage()
        defer { ablage.wegraeumen() }
        let voll = try await Bibliothek.musik(in: ablage.musik)
        let musik = ablage.musik, stand = ablage.stand(.musik)

        // Je nach Wartezeit trifft der Abbruch vor, mitten in oder nach dem Lesen.
        let aufgabe = Task { try await Bibliothek.musik(in: musik, stand: stand) }
        try await Task.sleep(for: .milliseconds(nachMillisekunden))
        aufgabe.cancel()
        if let ergebnis = try? await aufgabe.value {
            #expect(ergebnis.inhalt == voll)
        }

        // Was der Abbruch vom Stand übrig ließ, ist richtig oder fehlt; der Rest wird nachgelesen.
        if let gemerkt = await Bibliothek.gemerkteMusik(in: musik, stand: stand) {
            #expect(gemerkt.titel.allSatisfy { voll.titel.contains($0) })
        }
        #expect(try await Bibliothek.musik(in: musik, stand: stand).inhalt == voll)
    }

    @Test("Vor dem Lesen abgebrochen: Der Aufruf wirft, statt Unvollständiges zu liefern")
    func abbruchWirft() async throws {
        let ablage = try Ablage()
        defer { ablage.wegraeumen() }
        let musik = ablage.musik, stand = ablage.stand(.musik)

        let aufgabe = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await Bibliothek.musik(in: musik, stand: stand)
        }
        await #expect(throws: CancellationError.self) { try await aufgabe.value }
    }
}
