import Foundation
import Testing
import Kern

/// Testpunkt 1: Quellordner `Musik/` rein, Alben, Künstler und Titel raus.
@Suite("Bibliothek: Musik einlesen")
struct MusikbibliothekTests {
    private var musik: URL {
        Bundle.module.resourceURL!.appendingPathComponent("Fixtures/Quellordner/Musik", isDirectory: true)
    }

    private func temporaererOrdner() throws -> URL {
        let ordner = FileManager.default.temporaryDirectory
            .appendingPathComponent("KernTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        return ordner
    }

    private func album(_ name: String, in bibliothek: Musikbibliothek) throws -> Album {
        try #require(bibliothek.alben.first { $0.name == name }, "kein Album „\(name)“ in \(bibliothek.alben.map(\.name))")
    }

    @Test("Alben nach Name, mit Albumkünstler")
    func alben() async throws {
        let bibliothek = try await Bibliothek.musik(in: musik)

        #expect(bibliothek.alben.map(\.name) == ["Doppelalbum", "Kompilation", "Lose Dateien", "Testalbum"])
        #expect(bibliothek.alben.map(\.kuenstler) == ["Verschiedene", "Verschiedene", "Unbekannt", "Testband"])
    }

    @Test("Titelreihenfolge im Album: CD-Nummer, dann Titelnummer, nicht der Dateiname")
    func titelreihenfolge() async throws {
        let bibliothek = try await Bibliothek.musik(in: musik)

        let doppel = try album("Doppelalbum", in: bibliothek)
        #expect(doppel.titel.map(\.name) == ["Eins", "Zwei", "Drei", "Vier"])
        #expect(doppel.titel.map(\.cdNummer) == [1, 1, 2, 2])
        #expect(doppel.titel.map(\.titelnummer) == [1, 2, 1, 2])

        let test = try album("Testalbum", in: bibliothek)
        #expect(test.titel.map(\.name) == ["Erster Titel", "Zweiter Titel"])
    }

    @Test("Erscheinungsjahr aus ID3, iTunes und Vorbis; das Album hat das früheste seiner Titel")
    func erscheinungsjahr() async throws {
        let bibliothek = try await Bibliothek.musik(in: musik)

        let jahre = Dictionary(uniqueKeysWithValues: bibliothek.titel.map { ($0.name, $0.jahr) })
        #expect(jahre["Erster Titel"] == 2024, "ID3")
        #expect(jahre["Zweiter Titel"] == .some(nil), "ohne Tag")
        #expect(jahre["Drei"] == 2003, "iTunes, volles Datum")
        #expect(jahre["Eins"] == 2001, "iTunes")
        #expect(jahre["Vier"] == 2002, "Vorbis")

        #expect(try album("Testalbum", in: bibliothek).jahr == 2024)
        #expect(try album("Doppelalbum", in: bibliothek).jahr == 2001)
        #expect(try album("Kompilation", in: bibliothek).jahr == nil)
    }

    @Test("Ein Titel kennt Künstler und Albumkünstler getrennt")
    func kuenstlerJeTitel() async throws {
        let bibliothek = try await Bibliothek.musik(in: musik)

        let zweiter = try #require(bibliothek.titel.first { $0.name == "Zweiter Titel" })
        #expect(zweiter.kuenstler == "Gastsängerin")
        #expect(zweiter.album == "Testalbum")
        #expect(abs(zweiter.dauer - 2) < 0.2)
    }

    @Test("Cover: eingebettet, sonst cover.jpg oder folder.jpg im Ordner, sonst keines")
    func cover() async throws {
        let bibliothek = try await Bibliothek.musik(in: musik)

        #expect(try album("Testalbum", in: bibliothek).hatCover)
        #expect(try album("Doppelalbum", in: bibliothek).hatCover)
        #expect(try album("Lose Dateien", in: bibliothek).hatCover)
        let titel = Dictionary(uniqueKeysWithValues: bibliothek.titel.map { ($0.name, $0.hatCover) })
        #expect(titel["Erster Titel"] == true)
        #expect(titel["Zweiter Titel"] == false)
        #expect(titel["Eins"] == true)

        let doppel = try album("Doppelalbum", in: bibliothek)
        let daten = try #require(await Bibliothek.cover(von: doppel))
        #expect(daten.starts(with: [0xFF, 0xD8]), "cover.jpg ist ein JPEG")
    }

    @Test("Album-Cover: Ordnercover vor dem eingebetteten Cover der Titel; der Titel behält seins")
    func albumcoverAusOrdner() async throws {
        let bibliothek = try await Bibliothek.musik(in: musik)

        let kompilation = try album("Kompilation", in: bibliothek)
        let albumcover = try #require(await Bibliothek.cover(von: kompilation))
        #expect(albumcover.starts(with: [0xFF, 0xD8]), "cover.jpg (JPEG) ist das Album-Cover")

        let hit = try #require(bibliothek.titel.first { $0.name == "Hit" })
        let titelcover = try #require(await Bibliothek.cover(von: hit))
        #expect(titelcover.starts(with: [0x89, 0x50, 0x4E, 0x47]), "der Titel zeigt sein eingebettetes PNG")
    }

    @Test("Künstler nach Albumkünstler, mit ihren Alben")
    func kuenstler() async throws {
        let bibliothek = try await Bibliothek.musik(in: musik)

        #expect(bibliothek.kuenstler.map(\.name) == ["Testband", "Unbekannt", "Verschiedene"])
        #expect(bibliothek.kuenstler.first?.alben.map(\.name) == ["Testalbum"])
    }

    @Test("Alle Titel nach Name")
    func titel() async throws {
        let bibliothek = try await Bibliothek.musik(in: musik)

        #expect(bibliothek.titel.map(\.name) == [
            "Drei", "Eins", "Erster Titel", "Hit", "ohne tags", "stueck", "Vier", "Zwei", "Zweiter Titel",
        ])
    }

    @Test("Ohne Tags: Dateiname als Titel, „Unbekannt“ als Künstler, Ordnername als Album")
    func ohneTags() async throws {
        let bibliothek = try await Bibliothek.musik(in: musik)

        let ohne = try #require(bibliothek.titel.first { $0.pfad == "Lose Dateien/ohne tags.mp3" })
        #expect(ohne.name == "ohne tags")
        #expect(ohne.kuenstler == "Unbekannt")
        #expect(ohne.album == "Lose Dateien")
        #expect(ohne.titelnummer == nil)
        #expect(ohne.abspielbar)
    }

    @Test("OGG erscheint als nicht abspielbar")
    func oggNichtAbspielbar() async throws {
        let bibliothek = try await Bibliothek.musik(in: musik)

        let ogg = try #require(bibliothek.titel.first { $0.pfad == "Lose Dateien/stueck.ogg" })
        #expect(ogg.abspielbar == false)
        #expect(try album("Lose Dateien", in: bibliothek).titel.map(\.name) == ["ohne tags", "stueck"])
    }

    @Test("Ohne Tags direkt im Quellordner: Album „Unbekannt“")
    func ohneTagsImQuellordner() async throws {
        let ordner = try temporaererOrdner()
        defer { try? FileManager.default.removeItem(at: ordner) }
        try FileManager.default.copyItem(
            at: musik.appendingPathComponent("Lose Dateien/ohne tags.mp3"),
            to: ordner.appendingPathComponent("lied.mp3")
        )

        let bibliothek = try await Bibliothek.musik(in: ordner)

        #expect(bibliothek.titel.map(\.album) == ["Unbekannt"])
        #expect(bibliothek.alben.map(\.name) == ["Unbekannt"])
    }

    @Test("Ein Titel wird nach Umbenennen und Verschieben wiedererkannt, ein anderer nicht")
    func erkennung() async throws {
        let ordner = try temporaererOrdner()
        defer { try? FileManager.default.removeItem(at: ordner) }
        let vorher = try #require(try await Bibliothek.musik(in: musik).titel.first { $0.name == "Zweiter Titel" })
        try FileManager.default.createDirectory(at: ordner.appendingPathComponent("Woanders"), withIntermediateDirectories: true)
        try FileManager.default.copyItem(
            at: musik.appendingPathComponent("Testalbum/02 Zweiter Titel.mp3"),
            to: ordner.appendingPathComponent("Woanders/umbenannt.mp3")
        )

        let nachher = try #require(try await Bibliothek.musik(in: ordner).titel.first)

        #expect(nachher.pfad == "Woanders/umbenannt.mp3")
        #expect(nachher.kennung.passt(zu: vorher.kennung))
        let erster = try #require(try await Bibliothek.musik(in: musik).titel.first { $0.name == "Erster Titel" })
        #expect(!nachher.kennung.passt(zu: erster.kennung))
    }
}
