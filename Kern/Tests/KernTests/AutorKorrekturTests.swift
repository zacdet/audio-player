import Foundation
import Testing
import Kern

/// „Autor ändern…“: Die Korrektur geht den Tags vor, wie beim Namen (#56).
@MainActor
@Suite("Bibliotheksdaten: Autor korrigieren")
struct AutorKorrekturTests {
    private let buch = Buch(
        url: URL(fileURLWithPath: "/tmp/Wald.mp3"), pfad: "Wald.mp3", originalname: "Gespräche im Wald",
        autor: "Hörbuch", dauer: 600
    )

    @Test("Die Korrektur geht vor, der Autor aus der Datei bleibt bekannt")
    func korrekturVorTag() {
        let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())

        daten.setzeAutor("Emil Erzähler", für: buch)

        let korrigiert = daten.korrigiert(buch)
        #expect(korrigiert.autor == "Emil Erzähler")
        #expect(korrigiert.originalautor == "Hörbuch")
        #expect(korrigiert.name == "Gespräche im Wald")
    }

    @Test("Leer oder gleich dem Autor aus der Datei hebt die Korrektur auf")
    func aufheben() {
        let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())
        daten.setzeAutor("Emil Erzähler", für: buch)

        daten.setzeAutor("  ", für: buch)
        #expect(daten.korrigiert(buch).autor == "Hörbuch")
        #expect(daten.korrigiert(buch).korrektur == .keine)

        daten.setzeAutor("Emil Erzähler", für: buch)
        daten.setzeAutor("Hörbuch", für: buch)
        #expect(daten.korrigiert(buch).korrektur == .keine)
    }

    @Test("Die Suche findet das Buch über den korrigierten Autor")
    func suche() {
        let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())
        daten.setzeAutor("Emil Erzähler", für: buch)
        let buecher = daten.korrigiert([buch])

        let treffer = Suche.treffer(for: "erzahler", buecher: buecher)

        #expect(treffer.map(\.pfad) == ["Wald.mp3"])
    }

    @Test("Der Player zeigt den neuen Autor, auch für das geladene Buch")
    func geladenesBuch() {
        let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())
        let steuerung = Abspielsteuerung(engine: FakeEngine(), daten: daten)
        steuerung.wechsleModus(zu: .hoerbuecher)
        steuerung.abspielen(buch)

        steuerung.setzeAutor("Emil Erzähler", für: buch)

        #expect(steuerung.buch?.autor == "Emil Erzähler")
    }

    @Test("Die Korrektur übersteht einen Neustart")
    func neustart() throws {
        let ablage = temporaereAblage()
        defer { wegraeumen(ablage) }
        Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage)).setzeAutor("Emil Erzähler", für: buch)

        let neu = Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage))
        #expect(neu.korrigiert(buch).autor == "Emil Erzähler")
    }
}

private extension Suche {
    static func treffer(for begriff: String, buecher: [Buch]) -> [Buch] {
        guard case let .hoerbuecher(gefunden) = treffer(für: begriff, im: .hoerbuecher, buecher: buecher, musik: Musikbibliothek(titel: []))
        else { return [] }
        return gefunden
    }
}
