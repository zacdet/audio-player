import Foundation
import Testing
import Kern

/// Titel und Autor eines Hörbuchs aus Tags und Dateiname (#56).
@Suite("Bibliothek: Titel und Autor erkennen")
struct TitelUndAutorTests {
    private var tags: URL {
        Bundle.module.resourceURL!.appendingPathComponent("Fixtures/Tags", isDirectory: true)
    }

    private func buch(_ datei: String) async throws -> Buch {
        let buecher = try await Bibliothek.buecher(in: tags)
        return try #require(buecher.first { $0.pfad == datei }, "keine Datei „\(datei)“ in \(buecher.map(\.pfad))")
    }

    @Test("MP3: Der Buchtitel steht im Album, im Titel-Tag nur ein Kapitel")
    func albumVorTitel() async throws {
        let buch = try await buch("Track 01.mp3")
        #expect(buch.name == "Das Buch im Album")
        #expect(buch.autor == "Bernd Buchmann")
    }

    @Test("M4B: Titel und Album gleich, es bleibt beim Titel")
    func m4bTitelGleichAlbum() async throws {
        let buch = try await buch("Weg.m4b")
        #expect(buch.name == "Der lange Weg")
        #expect(buch.autor == "Anna Autorin")
    }

    @Test("Steht im Titel-Tag der Interpret, gilt es nicht als Titel")
    func titelGleichInterpret() async throws {
        let buch = try await buch("Der stille See.mp3")
        #expect(buch.name == "Der stille See")
        #expect(buch.autor == "Clara Clausen")
    }

    @Test("Ohne Interpret ist der Albuminterpret der Autor")
    func albuminterpret() async throws {
        let buch = try await buch("Albuminterpret.mp3")
        #expect(buch.name == "Fremde Ufer")
        #expect(buch.autor == "Fritz Fährmann")
    }

    @Test("Ohne Interpret, Albuminterpret und Autor ist der Komponist der Autor")
    func komponist() async throws {
        let buch = try await buch("Komponist.m4b")
        #expect(buch.name == "Gesang der Steine")
        #expect(buch.autor == "Greta Gräber")
    }

    @Test("Ohne Tags: „Autor - Titel“ im Dateinamen wird getrennt")
    func dateinameAutorTitel() async throws {
        let buch = try await buch("Dora Dichter - Die Nachtreise.mp3")
        #expect(buch.name == "Die Nachtreise")
        #expect(buch.autor == "Dora Dichter")
    }

    @Test("Ohne Tags: „Titel Hörbuch Autor“ wird erkannt, Zusätze wie „(128 kbps)“ fallen weg")
    func dateinameTitelHoerbuchAutor() async throws {
        let buch = try await buch("Gespräche im Wald   Hörbuch Emil Erzähler (128 kbps).mp3")
        #expect(buch.name == "Gespräche im Wald")
        #expect(buch.autor == "Emil Erzähler")
    }

    @Test("Dateinamen in zerlegter Unicode-Form (ö als o + ¨) und mit „(Hörbuch)“", arguments: [
        ("Gespra\u{0308}che im Wald Ho\u{0308}rbuch Emil Erza\u{0308}hler", "Gespräche im Wald", "Emil Erzähler"),
        ("Emil Erzähler - Gespräche im Wald (Hörbuch)", "Gespräche im Wald", "Emil Erzähler"),
        ("Gespräche im Wald [Hörbuch]", "Gespräche im Wald", nil),
        ("Bindestrich-Titel ohne Autor", "Bindestrich-Titel ohne Autor", nil),
        ("01 - Band eins", "01 - Band eins", nil),
        ("Emil Erzähler - Gespräche im Wald Hörbuch", "Gespräche im Wald", "Emil Erzähler"),
    ] as [(String, String, String?)])
    func dateinamen(dateiname: String, titel: String, autor: String?) async throws {
        let ordner = FileManager.default.temporaryDirectory
            .appendingPathComponent("KernTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: ordner) }
        try FileManager.default.copyItem(
            at: tags.appendingPathComponent("Dora Dichter - Die Nachtreise.mp3"),
            to: ordner.appendingPathComponent(dateiname + ".mp3")
        )

        let buch = try #require(try await Bibliothek.buecher(in: ordner).first)

        #expect(buch.name.precomposedStringWithCanonicalMapping == titel)
        #expect(buch.autor?.precomposedStringWithCanonicalMapping == autor)
    }
}
