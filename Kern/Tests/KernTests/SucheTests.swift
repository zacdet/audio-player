import Foundation
import Testing
import Kern

/// Die Suche über die eingelesene Bibliothek: Sie findet nur Inhalte des aktiven Modus.
@Suite("Suche je Modus")
struct SucheTests {
    private let buecher = [
        Buch(url: URL(fileURLWithPath: "/tmp/Nacht.m4b"), pfad: "Die lange Nacht.m4b", originalname: "Die lange Nacht", autor: "Erika Muster", dauer: 600),
        Buch(url: URL(fileURLWithPath: "/tmp/Effi.m4b"), pfad: "Effi Briest.m4b", originalname: "Effi Briest", autor: "Theodor Fontane", sprecher: "Gert Westphal", dauer: 600),
    ]

    private let musik = Musikbibliothek(titel: [
        Titel(url: URL(fileURLWithPath: "/tmp/a.mp3"), pfad: "Tag/01 Nachtlied.mp3", name: "Nachtlied", kuenstler: "Die Band", album: "Tag und Traum", titelnummer: 1, dauer: 200),
        Titel(url: URL(fileURLWithPath: "/tmp/b.mp3"), pfad: "Tag/02 Morgen.mp3", name: "Morgen", kuenstler: "Die Band", album: "Tag und Traum", titelnummer: 2, dauer: 200),
        Titel(url: URL(fileURLWithPath: "/tmp/c.mp3"), pfad: "Nacht/01 Stille.mp3", name: "Stille", kuenstler: "Chor Süd", album: "Nachtmusik", titelnummer: 1, dauer: 200),
    ])

    @Test("Derselbe Suchbegriff findet im Modus Hörbücher nur Bücher, im Modus Musik nur Musik")
    func nurAktiverModus() {
        let imHoerbuch = Suche.treffer(für: "nacht", im: .hoerbuecher, buecher: buecher, musik: musik)
        let inMusik = Suche.treffer(für: "nacht", im: .musik, buecher: buecher, musik: musik)

        #expect(imHoerbuch == .hoerbuecher(buecher: [buecher[0]]))
        #expect(inMusik == .musik(
            kuenstler: [], alben: [musik.alben.first { $0.name == "Nachtmusik" }!],
            titel: [musik.titel.first { $0.name == "Nachtlied" }!, musik.titel.first { $0.name == "Stille" }!]
        ))
    }

    @Test("Bücher werden auch über den Sprecher gefunden")
    func sprecher() {
        #expect(Suche.treffer(für: "westphal", im: .hoerbuecher, buecher: buecher, musik: musik) == .hoerbuecher(buecher: [buecher[1]]))
    }

    @Test("Mehrere Wörter müssen alle vorkommen, gleich in welchem Feld; Groß- und Kleinschreibung und Akzente zählen nicht")
    func mehrereWoerter() {
        #expect(Suche.treffer(für: "fontane EFFI", im: .hoerbuecher, buecher: buecher, musik: musik) == .hoerbuecher(buecher: [buecher[1]]))
        let chor = Suche.treffer(für: "chor sud", im: .musik, buecher: buecher, musik: musik)
        #expect(chor == .musik(
            kuenstler: [musik.kuenstler.first { $0.name == "Chor Süd" }!],
            alben: [musik.alben.first { $0.name == "Nachtmusik" }!],
            titel: [musik.titel.first { $0.name == "Stille" }!]
        ))
    }

    @Test("Ein leerer Suchbegriff findet nichts")
    func leer() {
        let ergebnis = Suche.treffer(für: "  ", im: .musik, buecher: buecher, musik: musik)

        #expect(ergebnis.istLeer)
        #expect(ergebnis == .musik(kuenstler: [], alben: [], titel: []))
    }
}
