import Foundation
import Testing
import Kern

/// Testpunkt 3: Bibliotheksdaten und Erkennung. Position hängt am Buch, nicht am Pfad.
@MainActor
@Suite("Bibliotheksdaten: Position je Buch")
struct BibliotheksdatenTests {
    /// Eine Kopie des Hörbücher-Fixtures, die der Test umbauen darf.
    private func eigenerQuellordner() throws -> URL {
        let quelle = Bundle.module.resourceURL!
            .appendingPathComponent("Fixtures/Quellordner/Hörbücher", isDirectory: true)
        let ziel = FileManager.default.temporaryDirectory
            .appendingPathComponent("KernTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.copyItem(at: quelle, to: ziel)
        return ziel
    }

    private func buch(_ name: String, in ordner: URL) async throws -> Buch {
        let buecher = try await Bibliothek.buecher(in: ordner)
        return try #require(buecher.first { $0.name == name })
    }

    /// Hört `name` bis `position`, pausiert, und gibt die Position nach einem Neustart zurück,
    /// nachdem `umbauen` die Dateien verändert hat.
    private func positionNachUmbau(
        _ name: String, bis position: TimeInterval, speicher: BuchdatenSpeicher,
        umbauen: (URL) throws -> Void, nachherName: String? = nil
    ) async throws -> TimeInterval {
        let ordner = try eigenerQuellordner()
        defer { try? FileManager.default.removeItem(at: ordner) }
        let engine = FakeEngine()
        let vorher = Abspielsteuerung(engine: engine, daten: Bibliotheksdaten(speicher: speicher))
        vorher.abspielen(try await buch(name, in: ordner))
        engine.laeuftBis(position)
        vorher.pausieren()

        try umbauen(ordner)

        let nachher = Abspielsteuerung(engine: FakeEngine(), daten: Bibliotheksdaten(speicher: speicher))
        nachher.abspielen(try await buch(nachherName ?? name, in: ordner))
        return nachher.position
    }

    @Test("Position bleibt nach Umbenennen der Datei erhalten")
    func umbenennen() async throws {
        let position = try await positionNachUmbau("Der zweite Band", bis: 1.5, speicher: SpeicherImArbeitsspeicher()) { ordner in
            try FileManager.default.moveItem(
                at: ordner.appendingPathComponent("Die Testreihe/Band 2 [dQw4w9WgXcQ].m4b"),
                to: ordner.appendingPathComponent("Die Testreihe/Zweiter Band.m4b")
            )
        }
        #expect(position == 1.5)
    }

    @Test("Position bleibt nach Verschieben der Datei erhalten")
    func verschieben() async throws {
        let position = try await positionNachUmbau("Ohne Titel", bis: 1.25, speicher: SpeicherImArbeitsspeicher()) { ordner in
            let neu = ordner.appendingPathComponent("Neuer Ordner", isDirectory: true)
            try FileManager.default.createDirectory(at: neu, withIntermediateDirectories: true)
            try FileManager.default.moveItem(
                at: ordner.appendingPathComponent("Ohne Titel [aBcDeFgHiJ0].mp3"),
                to: neu.appendingPathComponent("Ohne Titel [aBcDeFgHiJ0].mp3")
            )
        }
        #expect(position == 1.25)
    }

    @Test("Ein anderes Buch mit anderem Namen bekommt keine fremde Position")
    func fremdesBuch() async throws {
        let ordner = try eigenerQuellordner()
        defer { try? FileManager.default.removeItem(at: ordner) }
        let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())
        let engine = FakeEngine()
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(try await buch("Der zweite Band", in: ordner))
        engine.laeuftBis(1.5)
        steuerung.pausieren()

        #expect(daten.position(für: try await buch("Die lose Folge", in: ordner)) == nil)
    }

    @Test("Gleicher Name, Länge bis 1 Minute anders: dasselbe Buch; mehr: ein anderes")
    func erkennungUeberLaenge() {
        let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())
        func buch(_ name: String, _ dauer: TimeInterval) -> Buch {
            Buch(url: URL(fileURLWithPath: "/tmp/x.m4b"), pfad: "x.m4b", originalname: name, dauer: dauer)
        }
        daten.merke(position: 900, für: buch("Effi Briest", 36_000))

        #expect(daten.position(für: buch("effi  briest", 36_050)) == 900)
        #expect(daten.position(für: buch("Effi Briest", 36_100)) == nil)
    }

    @Test("Position übersteht einen Neustart mit SwiftData")
    func neustartMitSwiftData() async throws {
        let ablage = FileManager.default.temporaryDirectory
            .appendingPathComponent("KernTests-\(UUID().uuidString).store")
        defer {
            for endung in ["", "-shm", "-wal"] {
                try? FileManager.default.removeItem(atPath: ablage.path + endung)
            }
        }

        let position = try await positionNachUmbau(
            "Der zweite Band", bis: 2.25, speicher: try SwiftDataSpeicher(ablage: ablage)
        ) { ordner in
            try FileManager.default.moveItem(
                at: ordner.appendingPathComponent("Die Testreihe/Band 2 [dQw4w9WgXcQ].m4b"),
                to: ordner.appendingPathComponent("Band 2.m4b")
            )
        }
        #expect(position == 2.25)

        // Frisch geöffnete Ablage, wie nach einem Neustart der App.
        let neu = Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage))
        let ordner = try eigenerQuellordner()
        defer { try? FileManager.default.removeItem(at: ordner) }
        #expect(neu.position(für: try await buch("Der zweite Band", in: ordner)) == 2.25)
    }

    @Test("Tempo und Position überstehen gemeinsam einen Neustart mit SwiftData")
    func tempoNachNeustart() throws {
        let ablage = FileManager.default.temporaryDirectory
            .appendingPathComponent("KernTests-\(UUID().uuidString).store")
        defer {
            for endung in ["", "-shm", "-wal"] {
                try? FileManager.default.removeItem(atPath: ablage.path + endung)
            }
        }
        let effi = Buch(url: URL(fileURLWithPath: "/tmp/e.m4b"), pfad: "e.m4b", originalname: "Effi Briest", dauer: 36_000)

        let vorher = Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage))
        vorher.merke(tempo: 1.75, für: effi)
        vorher.merke(position: 900, für: effi)

        let nachher = Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage))
        #expect(nachher.tempo(für: effi) == 1.75)
        #expect(nachher.position(für: effi) == 900)
    }
}
