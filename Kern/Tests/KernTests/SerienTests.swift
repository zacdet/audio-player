import Foundation
import Testing
import Kern

/// Testpunkt 1, Serien: aus Ordner und Tags, in fester Reihenfolge.
@Suite("Bibliothek: Serien")
struct SerienTests {
    private var hoerbuecher: URL {
        Bundle.module.resourceURL!.appendingPathComponent("Fixtures/Quellordner/Hörbücher", isDirectory: true)
    }

    /// Eine MP3 ohne Titel- und Serien-Tags, als Vorlage für Bücher unter beliebigen Pfaden.
    private var ohneTags: URL { hoerbuecher.appendingPathComponent("Ohne Titel [aBcDeFgHiJ0].mp3") }

    /// Ein frischer Quellordner mit Kopien von `ohneTags` unter den angegebenen relativen Pfaden.
    private func quellordner(mit pfaden: [String]) throws -> URL {
        let ordner = FileManager.default.temporaryDirectory
            .appendingPathComponent("KernTests-\(UUID().uuidString)", isDirectory: true)
        for pfad in pfaden {
            let ziel = ordner.appendingPathComponent(pfad)
            try FileManager.default.createDirectory(
                at: ziel.deletingLastPathComponent(), withIntermediateDirectories: true
            )
            try FileManager.default.copyItem(at: ohneTags, to: ziel)
        }
        return ordner
    }

    private func buch(_ pfad: String, serie: String? = nil, teil: String? = nil, autor: String? = nil) -> Buch {
        Buch(
            url: URL(fileURLWithPath: "/Hörbücher/\(pfad)"), pfad: pfad,
            originalname: (pfad as NSString).lastPathComponent, autor: autor, dauer: 60,
            serieAusTag: serie, teilAusTag: teil
        )
    }

    @Test("Ein Ordner mit Büchern ist eine Serie; nur der direkte Ordner zählt")
    func ordnerErgibtSerie() async throws {
        let ordner = try quellordner(mit: [
            "Erika Muster/Die Ordnerreihe/1 Anfang.mp3",
            "Erika Muster/Die Ordnerreihe/2 Ende.mp3",
            "Erika Muster/Sammelband.mp3",
            "Einzeln.mp3",
        ])
        defer { try? FileManager.default.removeItem(at: ordner) }

        let serien = Bibliothek.serien(aus: try await Bibliothek.buecher(in: ordner))

        // „Erika Muster“ ist nur für das Buch eine Serie, das direkt darin liegt; die Bände in
        // „Die Ordnerreihe“ gehören nicht dazu. „Einzeln“ liegt im Quellordner selbst: keine Serie.
        #expect(serien.map(\.name) == ["Die Ordnerreihe", "Erika Muster"])
        #expect(serien.first?.buecher.map(\.pfad) == [
            "Erika Muster/Die Ordnerreihe/1 Anfang.mp3",
            "Erika Muster/Die Ordnerreihe/2 Ende.mp3",
        ])
        #expect(serien.last?.buecher.map(\.pfad) == ["Erika Muster/Sammelband.mp3"])
    }

    @Test("SERIES und PART aus der M4B gehen dem Ordner vor")
    func tagsVorOrdner() async throws {
        let serien = Bibliothek.serien(aus: try await Bibliothek.buecher(in: hoerbuecher))

        // „Band 2“ liegt im Ordner „Die Testreihe“, sein Tag nennt aber „Die Tagreihe“, Teil 2;
        // „Lose Folge“ liegt ohne Ordner und ist laut Tag Teil 1 derselben Serie.
        #expect(serien.map(\.name) == ["Die Tagreihe"])
        #expect(serien.first?.buecher.map(\.name) == ["Die lose Folge", "Der zweite Band"])
    }

    @Test("Reihenfolge: PART, sonst Nummer am Anfang des Dateinamens")
    func reihenfolgeTeilVorDateinummer() {
        let serien = Bibliothek.serien(aus: [
            buch("Reihe/3 Drei.mp3"),
            buch("Reihe/Zwei.mp3", teil: "2"),
            buch("Reihe/1 Eins.mp3"),
            buch("Reihe/Vier.mp3", teil: "4"),
        ])

        #expect(serien.first?.buecher.map(\.pfad) == [
            "Reihe/1 Eins.mp3", "Reihe/Zwei.mp3", "Reihe/3 Drei.mp3", "Reihe/Vier.mp3",
        ])
    }

    @Test("Ohne Nummer gilt die natürliche Sortierung: „2“ vor „10“")
    func reihenfolgeNatuerlich() {
        let serien = Bibliothek.serien(aus: [
            buch("Reihe/Band 10.mp3"),
            buch("Reihe/Band 2.mp3"),
            buch("Reihe/Band 1.mp3"),
        ])

        #expect(serien.first?.buecher.map(\.pfad) == ["Reihe/Band 1.mp3", "Reihe/Band 2.mp3", "Reihe/Band 10.mp3"])
    }

    @Test("Bücher mit Nummer kommen vor Büchern ohne")
    func nummerVorOhneNummer() {
        let serien = Bibliothek.serien(aus: [
            buch("Reihe/Anhang.mp3"),
            buch("Reihe/Zwischenspiel.mp3", teil: "1.5"),
            buch("Reihe/2 Zwei.mp3"),
            buch("Reihe/1 Eins.mp3"),
        ])

        #expect(serien.first?.buecher.map(\.pfad) == [
            "Reihe/1 Eins.mp3", "Reihe/Zwischenspiel.mp3", "Reihe/2 Zwei.mp3", "Reihe/Anhang.mp3",
        ])
    }

    @Test("Die Hörbuchliste zeigt Serien und Bücher ohne Serie, nach Name")
    func eintraege() {
        let eintraege = Bibliothek.eintraege(aus: [
            buch("Zebra.mp3"),
            buch("Reihe/1 Eins.mp3"),
            buch("Reihe/2 Zwei.mp3"),
            buch("Anfang.mp3"),
            buch("Ohne Ordner.mp3", serie: "Mittelreihe"),
            buch("Mehr Ohne Ordner.mp3", serie: "Mittelreihe"),
        ])

        #expect(eintraege.map(\.name) == ["Anfang.mp3", "Mittelreihe", "Reihe", "Zebra.mp3"])
    }

    @Test("Eine Serie mit nur einem Band erscheint in der Hörbuchliste als Buch")
    func einBandIstKeineSerie() {
        let eintraege = Bibliothek.eintraege(aus: [
            buch("Dante Alighieri/Die göttliche Komödie.mp3"),
            buch("Allein.mp3", serie: "Tagreihe"),
            buch("Reihe/1 Eins.mp3"),
            buch("Reihe/2 Zwei.mp3"),
        ])

        #expect(eintraege.map(\.id) == [
            "buch:Allein.mp3", "buch:Dante Alighieri/Die göttliche Komödie.mp3", "serie:Reihe",
        ])
    }

    @Test("Nach Autor: Autor, dann Name; Serien nach dem Autor des ersten Bands; ohne Autor am Ende")
    func nachAutor() {
        let eintraege = Bibliothek.eintraege(aus: [
            buch("Zebra.mp3", autor: "Anna"),
            buch("Ohne Autor.mp3"),
            buch("Reihe/1 Eins.mp3", autor: "Bert"),
            buch("Reihe/2 Zwei.mp3", autor: "Bert"),
            buch("Anfang.mp3", autor: "Carla"),
            buch("Mitte.mp3", autor: "anna"),
        ], sortiert: .autor)

        #expect(eintraege.map(\.name) == ["Mitte.mp3", "Zebra.mp3", "Reihe", "Anfang.mp3", "Ohne Autor.mp3"])
        #expect(eintraege.map(\.autor) == ["anna", "Anna", "Bert", "Carla", nil])
    }

    @Test("Autoren: Werke je Autor nach Titel, Serien beim Autor des ersten Bands, ohne Autor am Ende")
    func autoren() {
        let autoren = Bibliothek.autoren(aus: [
            buch("Zebra.mp3", autor: "Anna"),
            buch("Ohne Autor.mp3"),
            buch("Reihe/1 Eins.mp3", autor: "Bert"),
            buch("Reihe/2 Zwei.mp3", autor: "Bert"),
            buch("Anfang.mp3", autor: "Anna"),
            buch("Mitte.mp3", autor: "Bert"),
        ])

        #expect(autoren.map(\.name) == ["Anna", "Bert", "Unbekannt"])
        #expect(autoren[0].eintraege.map(\.name) == ["Anfang.mp3", "Zebra.mp3"])
        #expect(autoren[1].eintraege.map(\.id) == ["buch:Mitte.mp3", "serie:Reihe"])
        #expect(autoren[1].buecher.count == 3)
        #expect(autoren[2].eintraege.map(\.name) == ["Ohne Autor.mp3"])
    }
}
