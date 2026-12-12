import Foundation
import Testing
import Kern

/// Testpunkt 1: Quellordner rein, Bücher raus.
@Suite("Bibliothek: Hörbücher einlesen")
struct BibliothekTests {
    private var hoerbuecher: URL {
        Bundle.module.resourceURL!.appendingPathComponent("Fixtures/Quellordner/Hörbücher", isDirectory: true)
    }

    private func buch(_ name: String, in buecher: [Buch]) throws -> Buch {
        try #require(buecher.first { $0.name == name }, "kein Buch „\(name)“ in \(buecher.map(\.name))")
    }

    @Test("Jede Audiodatei, auch in Unterordnern, ist ein Buch")
    func jedeDateiIstEinBuch() async throws {
        let buecher = try await Bibliothek.buecher(in: hoerbuecher)

        #expect(Set(buecher.map(\.name)) == ["Der zweite Band", "Die lose Folge", "Ohne Titel", "Kaputt"])
    }

    @Test("Name, Länge und Cover kommen aus der Datei")
    func angabenAusDerDatei() async throws {
        let buecher = try await Bibliothek.buecher(in: hoerbuecher)

        let band = try buch("Der zweite Band", in: buecher)
        #expect(abs(band.dauer - 3) < 0.2)
        #expect(band.hatCover == false)
        #expect(band.abspielbar)
        #expect(band.pfad == "Die Testreihe/Band 2 [dQw4w9WgXcQ].m4b")

        let lose = try buch("Die lose Folge", in: buecher)
        #expect(abs(lose.dauer - 2) < 0.2)
        #expect(lose.hatCover == false)

        let ohneTitel = try buch("Ohne Titel", in: buecher)
        #expect(abs(ohneTitel.dauer - 2) < 0.2)
        #expect(ohneTitel.hatCover)
        #expect(ohneTitel.abspielbar)
    }

    @Test("Der Sprecher kommt aus dem Tag ©nrt; ohne Tag hat ein Buch keinen")
    func sprecherAusTag() async throws {
        let buecher = try await Bibliothek.buecher(in: hoerbuecher)

        #expect(try buch("Der zweite Band", in: buecher).sprecher == "Max Leser")
        #expect(try buch("Die lose Folge", in: buecher).sprecher == nil)
    }

    @Test("Ohne Titel-Tag gilt der Dateiname ohne [YouTube-ID]")
    func nameAusDateiname() async throws {
        let buecher = try await Bibliothek.buecher(in: hoerbuecher)

        let buch = try buch("Ohne Titel", in: buecher)
        #expect(buch.pfad == "Ohne Titel [aBcDeFgHiJ0].mp3")
    }

    @Test("OGG ist nicht abspielbar, erscheint aber")
    func oggNichtAbspielbar() async throws {
        let buecher = try await Bibliothek.buecher(in: hoerbuecher)

        let ogg = try buch("Kaputt", in: buecher)
        #expect(ogg.abspielbar == false)
    }

    @Test("Kapitelmarken werden gelesen; ohne Marken ist das Buch ein Kapitel")
    func kapitel() async throws {
        let buecher = try await Bibliothek.buecher(in: hoerbuecher)

        let band = try buch("Der zweite Band", in: buecher)
        #expect(band.kapitel.map(\.name) == ["Erstes Kapitel", "Zweites Kapitel", "Drittes Kapitel"])
        #expect(band.kapitel.map(\.beginn) == [0, 1, 2])

        let lose = try buch("Die lose Folge", in: buecher)
        #expect(lose.kapitel.count == 1)
        #expect(lose.kapitel.first?.beginn == 0)
    }

    @Test("Eine MP3 ohne Kapitelmarken ist ein Kapitel über das ganze Buch")
    func mp3EinKapitel() async throws {
        let buecher = try await Bibliothek.buecher(in: hoerbuecher)

        let mp3 = try buch("Ohne Titel", in: buecher)
        #expect(mp3.kapitel.count == 1)
        #expect(mp3.hatKapitelmarken == false)
        #expect(mp3.kapitel.first?.beginn == 0)
        #expect(mp3.kapitel.first?.ende == mp3.dauer)
    }

    @Test("Dateien, die keine Audiodateien sind, erscheinen nicht")
    func keineFremdenDateien() async throws {
        let ordner = FileManager.default.temporaryDirectory
            .appendingPathComponent("KernTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: ordner) }
        try Data("x".utf8).write(to: ordner.appendingPathComponent(".DS_Store"))
        try Data("x".utf8).write(to: ordner.appendingPathComponent("cover.jpg"))
        try FileManager.default.copyItem(
            at: hoerbuecher.appendingPathComponent("Lose Folge.m4b"),
            to: ordner.appendingPathComponent("Lose Folge.m4b")
        )

        let buecher = try await Bibliothek.buecher(in: ordner)

        #expect(buecher.map(\.name) == ["Die lose Folge"])
    }
}
