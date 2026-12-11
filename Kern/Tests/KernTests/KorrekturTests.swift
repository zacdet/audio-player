import Foundation
import Testing
import Kern

/// Testpunkt 1, Korrekturen: Vorrang Korrektur → Tags → Ordner/Dateiname.
@MainActor
@Suite("Bibliothek: Vorrang der Korrekturen")
struct KorrekturVorrangTests {
    private var hoerbuecher: URL {
        Bundle.module.resourceURL!.appendingPathComponent("Fixtures/Quellordner/Hörbücher", isDirectory: true)
    }

    /// Die Bücher des Fixtures mit den Korrekturen aus `daten`.
    private func buecher(_ daten: Bibliotheksdaten) async throws -> [Buch] {
        daten.korrigiert(try await Bibliothek.buecher(in: hoerbuecher))
    }

    private func buch(_ pfad: String, in buecher: [Buch]) throws -> Buch {
        try #require(buecher.first { $0.pfad == pfad }, "kein Buch unter „\(pfad)“")
    }

    private let band2 = "Die Testreihe/Band 2 [dQw4w9WgXcQ].m4b"
    private let ohneTitel = "Ohne Titel [aBcDeFgHiJ0].mp3"

    @Test("Name: Korrektur vor Titel-Tag vor Dateiname")
    func name() async throws {
        let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())
        let vorher = try await buecher(daten)
        // Ohne Korrektur: Titel-Tag bzw. Dateiname ohne YouTube-ID.
        #expect(try buch(band2, in: vorher).name == "Der zweite Band")
        #expect(try buch(ohneTitel, in: vorher).name == "Ohne Titel")

        daten.benenne(try buch(band2, in: vorher), um: "Band zwei")
        daten.benenne(try buch(ohneTitel, in: vorher), um: "Stille")

        let nachher = try await buecher(daten)
        #expect(try buch(band2, in: nachher).name == "Band zwei")
        #expect(try buch(band2, in: nachher).originalname == "Der zweite Band")
        #expect(try buch(ohneTitel, in: nachher).name == "Stille")
    }

    @Test("Serie: Korrektur vor SERIES-Tag vor Ordner; neu Zugeordnete kommen ans Ende")
    func serie() async throws {
        let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())
        let vorher = try await buecher(daten)
        // Ohne Korrektur: „Band 2“ liegt im Ordner „Die Testreihe“, sein Tag sagt „Die Tagreihe“.
        #expect(Bibliothek.serien(aus: vorher).map(\.name) == ["Die Tagreihe"])

        // „Ohne Titel“ hat weder Tag noch Ordner und kommt ans Ende der Tagreihe.
        daten.fuegeHinzu(try buch(ohneTitel, in: vorher), zuSerie: "Die Tagreihe", in: vorher)
        let mitDreien = Bibliothek.serien(aus: try await buecher(daten))
        #expect(mitDreien.map(\.name) == ["Die Tagreihe"])
        #expect(mitDreien.first?.buecher.map(\.name) == ["Die lose Folge", "Der zweite Band", "Ohne Titel"])

        // Eine Korrektur schlägt das SERIES-Tag.
        daten.fuegeHinzu(try buch(band2, in: vorher), zuSerie: "Andere Reihe", in: try await buecher(daten))
        let serien = Bibliothek.serien(aus: try await buecher(daten))
        #expect(serien.map(\.name) == ["Andere Reihe", "Die Tagreihe"])
        #expect(serien.first?.buecher.map(\.name) == ["Der zweite Band"])
        #expect(serien.last?.buecher.map(\.name) == ["Die lose Folge", "Ohne Titel"])
    }

    @Test("Aus der Serie entfernt bleibt ein Buch ohne Serie, gleich ob Tag oder Ordner")
    func ausSerieEntfernen() async throws {
        let ordner = FileManager.default.temporaryDirectory
            .appendingPathComponent("KernTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: ordner) }
        for pfad in ["Ordnerreihe/1 Eins.mp3", "Ordnerreihe/2 Zwei.mp3"] {
            let ziel = ordner.appendingPathComponent(pfad)
            try FileManager.default.createDirectory(at: ziel.deletingLastPathComponent(), withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: hoerbuecher.appendingPathComponent(ohneTitel), to: ziel)
        }
        try FileManager.default.copyItem(
            at: hoerbuecher.appendingPathComponent("Lose Folge.m4b"), to: ordner.appendingPathComponent("Lose Folge.m4b")
        )
        let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())
        let vorher = try await Bibliothek.buecher(in: ordner)
        #expect(Bibliothek.serien(aus: vorher).map(\.name) == ["Die Tagreihe", "Ordnerreihe"])

        daten.entferneAusSerie(try buch("Ordnerreihe/1 Eins.mp3", in: vorher))
        daten.entferneAusSerie(try buch("Lose Folge.m4b", in: vorher))

        let nachher = daten.korrigiert(try await Bibliothek.buecher(in: ordner))
        #expect(Bibliothek.serien(aus: nachher).map(\.name) == ["Ordnerreihe"])
        #expect(Bibliothek.serien(aus: nachher).first?.buecher.map(\.pfad) == ["Ordnerreihe/2 Zwei.mp3"])
        // „Ordnerreihe“ hat nur noch einen Band und erscheint deshalb als Buch.
        #expect(Bibliothek.eintraege(aus: nachher).map(\.name) == ["1 Eins", "2 Zwei", "Die lose Folge"])
    }

    @Test("Reihenfolge: deine Reihenfolge vor PART-Tag vor Nummer im Dateinamen")
    func reihenfolge() async throws {
        let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())
        let vorher = try await buecher(daten)
        let tagreihe = try #require(Bibliothek.serien(aus: vorher).first)
        #expect(tagreihe.buecher.map(\.name) == ["Die lose Folge", "Der zweite Band"])

        daten.ordne(baende: tagreihe.buecher.reversed())

        let nachher = Bibliothek.serien(aus: try await buecher(daten))
        #expect(nachher.first?.buecher.map(\.name) == ["Der zweite Band", "Die lose Folge"])
    }

    @Test("Nach deiner Reihenfolge neu hinzugekommene Bände stehen hinten, auch mit kleiner Nummer")
    func neuerBandNachUmsortieren() {
        let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())
        func band(_ pfad: String, teil: String? = nil) -> Buch {
            Buch(
                url: URL(fileURLWithPath: "/Hörbücher/\(pfad)"), pfad: pfad,
                originalname: (pfad as NSString).lastPathComponent, dauer: 60, teilAusTag: teil
            )
        }
        let eins = band("Reihe/1 Eins.mp3"), zwei = band("Reihe/2 Zwei.mp3"), drei = band("Reihe/3 Drei.mp3")
        daten.ordne(baende: [drei, eins, zwei])

        // Später kommt eine Datei mit Nummer 1 dazu; deine Reihenfolge bleibt vorn.
        let serien = Bibliothek.serien(aus: daten.korrigiert([eins, zwei, drei, band("Reihe/Neu.mp3", teil: "1")]))

        #expect(serien.first?.buecher.map(\.pfad) == [
            "Reihe/3 Drei.mp3", "Reihe/1 Eins.mp3", "Reihe/2 Zwei.mp3", "Reihe/Neu.mp3",
        ])
    }
}

/// Testpunkt 3, Korrekturen in den Bibliotheksdaten: Sie hängen an der Buchkennung aus dem
/// Originalnamen und ändern die Datei nie.
@MainActor
@Suite("Bibliotheksdaten: Korrekturen")
struct KorrekturDatenTests {
    /// Eine Kopie des Hörbücher-Fixtures, die der Test umbauen darf.
    private func eigenerQuellordner() throws -> URL {
        let quelle = Bundle.module.resourceURL!
            .appendingPathComponent("Fixtures/Quellordner/Hörbücher", isDirectory: true)
        let ziel = FileManager.default.temporaryDirectory
            .appendingPathComponent("KernTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.copyItem(at: quelle, to: ziel)
        return ziel
    }

    private func buch(_ originalname: String, in ordner: URL, daten: Bibliotheksdaten) async throws -> Buch {
        let buecher = daten.korrigiert(try await Bibliothek.buecher(in: ordner))
        return try #require(buecher.first { $0.originalname == originalname })
    }

    @Test("Korrekturen überstehen Neustart, Neu-Einlesen und Umbenennen der Datei")
    func nachNeustartUndUmbenennen() async throws {
        let ablage = temporaereAblage()
        defer { wegraeumen(ablage) }
        let ordner = try eigenerQuellordner()
        defer { try? FileManager.default.removeItem(at: ordner) }

        let vorher = Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage))
        let alle = vorher.korrigiert(try await Bibliothek.buecher(in: ordner))
        let band = try await buch("Der zweite Band", in: ordner, daten: vorher)
        let lose = try await buch("Die lose Folge", in: ordner, daten: vorher)
        vorher.benenne(band, um: "Band zwei")
        vorher.fuegeHinzu(try await buch("Ohne Titel", in: ordner, daten: vorher), zuSerie: "Die Tagreihe", in: alle)
        let tagreihe = try #require(Bibliothek.serien(aus: vorher.korrigiert(try await Bibliothek.buecher(in: ordner))).first)
        #expect(tagreihe.buecher.map(\.originalname) == ["Die lose Folge", "Der zweite Band", "Ohne Titel"])
        vorher.ordne(baende: [tagreihe.buecher[1], tagreihe.buecher[2], tagreihe.buecher[0]])
        vorher.entferneAusSerie(lose)

        try FileManager.default.moveItem(
            at: ordner.appendingPathComponent("Die Testreihe/Band 2 [dQw4w9WgXcQ].m4b"),
            to: ordner.appendingPathComponent("Zweiter Band.m4b")
        )

        // Frisch geöffnete Ablage und neu eingelesener Ordner, wie nach einem Neustart der App.
        let nachher = Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage))
        let buecher = nachher.korrigiert(try await Bibliothek.buecher(in: ordner))
        #expect(buecher.first { $0.pfad == "Zweiter Band.m4b" }?.name == "Band zwei")
        let serien = Bibliothek.serien(aus: buecher)
        #expect(serien.map(\.name) == ["Die Tagreihe"])
        #expect(serien.first?.buecher.map(\.name) == ["Band zwei", "Ohne Titel"])
        #expect(buecher.first { $0.originalname == "Die lose Folge" }?.serienname == nil)
    }

    @Test("Erkennung nutzt nach dem Umbenennen in der App weiter den Originalnamen")
    func erkennungUeberOriginalname() async throws {
        let ordner = try eigenerQuellordner()
        defer { try? FileManager.default.removeItem(at: ordner) }
        let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())
        let vorher = try await buch("Der zweite Band", in: ordner, daten: daten)
        daten.merke(position: 1.5, für: vorher)

        daten.benenne(vorher, um: "Band zwei")
        let umbenannt = try await buch("Der zweite Band", in: ordner, daten: daten)
        #expect(umbenannt.name == "Band zwei")
        #expect(umbenannt.kennung == vorher.kennung)
        #expect(umbenannt.kennung == Buchkennung(originalname: "Der zweite Band", dauer: vorher.dauer))
        #expect(daten.position(für: umbenannt) == 1.5)

        // Eine zweite Korrektur trifft denselben Eintrag, statt einen neuen anzulegen.
        daten.benenne(umbenannt, um: "Band 2")
        let nochmal = try await buch("Der zweite Band", in: ordner, daten: daten)
        #expect(nochmal.name == "Band 2")
        #expect(daten.position(für: nochmal) == 1.5)

        // Leer oder der Originalname hebt die Korrektur auf.
        daten.benenne(nochmal, um: "  ")
        #expect(try await buch("Der zweite Band", in: ordner, daten: daten).name == "Der zweite Band")
    }

    @Test("Player und Mini-Player zeigen den neuen Namen, auch für das geladene Buch")
    func geladenesBuchUmbenennen() async throws {
        let ordner = try eigenerQuellordner()
        defer { try? FileManager.default.removeItem(at: ordner) }
        let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())
        let steuerung = Abspielsteuerung(engine: FakeEngine(), daten: daten)
        steuerung.wechsleModus(zu: .hoerbuecher)
        let band = try await buch("Der zweite Band", in: ordner, daten: daten)
        let lose = try await buch("Die lose Folge", in: ordner, daten: daten)

        // Nach einem Neustart: nur im Mini-Player, nicht geladen.
        steuerung.zuletztGespielt(lose)
        steuerung.benenne(lose, um: "Lose")
        #expect(steuerung.miniPlayer?.inhalt.name == "Lose")

        steuerung.abspielen(band)
        steuerung.benenne(band, um: "Band zwei")
        #expect(steuerung.buch?.name == "Band zwei")
        #expect(steuerung.miniPlayer?.inhalt.name == "Band zwei")
    }

    @Test("Korrekturen ändern die Datei nicht")
    func dateiUnveraendert() async throws {
        let ordner = try eigenerQuellordner()
        defer { try? FileManager.default.removeItem(at: ordner) }
        let pfad = "Die Testreihe/Band 2 [dQw4w9WgXcQ].m4b"
        let datei = ordner.appendingPathComponent(pfad)
        let inhaltVorher = try Data(contentsOf: datei)
        let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())
        let band = try await buch("Der zweite Band", in: ordner, daten: daten)

        daten.benenne(band, um: "Band zwei")
        daten.fuegeHinzu(band, zuSerie: "Andere Reihe", in: [band])
        daten.entferneAusSerie(band)

        #expect(try Data(contentsOf: datei) == inhaltVorher)
        let neuEingelesen = try #require(try await Bibliothek.buecher(in: ordner).first { $0.pfad == pfad })
        #expect(neuEingelesen.originalname == "Der zweite Band")
        #expect(neuEingelesen.serieAusTag == "Die Tagreihe")
    }
}
