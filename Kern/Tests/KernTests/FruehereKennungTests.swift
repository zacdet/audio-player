import Foundation
import Testing
import Kern

/// Seit #56 heißen manche Bücher anders als vorher (Album statt Titel-Tag, bereinigter Dateiname).
/// Ihre Daten hängen noch an der früheren Kennung und dürfen nicht verloren gehen.
@MainActor
@Suite("Bibliotheksdaten: Daten unter der früheren Kennung")
struct FruehereKennungTests {
    private let url = URL(fileURLWithPath: "/tmp/Track 01.mp3")

    /// Das Buch, wie Lauscher es vor #56 eingelesen hat.
    private var vorher: Buch {
        Buch(url: url, pfad: "Track 01.mp3", originalname: "Kapitel 1", dauer: 3600)
    }

    /// Dasselbe Buch heute: Name aus dem Album, der frühere Name bleibt bekannt.
    private var heute: Buch {
        Buch(url: url, pfad: "Track 01.mp3", originalname: "Das Buch im Album", fruehererOriginalname: "Kapitel 1", dauer: 3600)
    }

    private func merkeAlles(_ daten: Bibliotheksdaten) {
        daten.merke(position: 600, zuletztGehoert: Date(timeIntervalSince1970: 1000), für: vorher)
        daten.merke(tempo: 1.5, für: vorher)
        _ = daten.setzeLesezeichen(bei: 120, notiz: "Stelle", erstellt: Date(timeIntervalSince1970: 900), für: vorher)
        daten.fuegeHinzu(vorher, zuSerie: "Meine Reihe", in: [vorher])
    }

    private func pruefeAlles(_ daten: Bibliotheksdaten) {
        #expect(daten.position(für: heute) == 600)
        #expect(daten.tempo(für: heute) == 1.5)
        #expect(daten.status(für: heute) == .angefangen)
        #expect(daten.lesezeichen(für: heute).map(\.notiz) == ["Stelle"])
        #expect(daten.korrigiert(heute).serienname == "Meine Reihe")
        #expect(daten.weiterhoeren(aus: [heute])?.pfad == "Track 01.mp3")
    }

    @Test("Fortschritt, Lesezeichen und Korrekturen unter der früheren Kennung gelten weiter")
    func rueckgriff() {
        let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())
        merkeAlles(daten)

        pruefeAlles(daten)
    }

    @Test("Die nächste Änderung zieht den Eintrag auf die neue Kennung um, ohne etwas zu verlieren")
    func umzug() {
        let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())
        merkeAlles(daten)

        daten.merke(position: 700, für: heute)

        // Ohne früheren Namen gefunden: Der Eintrag hängt jetzt an der neuen Kennung.
        let nurHeute = Buch(url: url, pfad: "Track 01.mp3", originalname: "Das Buch im Album", dauer: 3600)
        #expect(daten.position(für: nurHeute) == 700)
        #expect(daten.lesezeichen(für: nurHeute).count == 1)
        #expect(daten.korrigiert(nurHeute).serienname == "Meine Reihe")
    }

    @Test("Auch nach einem Neustart mit der echten Ablage")
    func swiftData() throws {
        let ablage = temporaereAblage()
        defer { wegraeumen(ablage) }
        merkeAlles(Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage)))

        pruefeAlles(Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage)))
    }

    @Test("Beim Einlesen kennt das Buch seinen früheren Namen: Titel-Tag, sonst Dateiname ohne YouTube-ID")
    func fruehererNameBeimEinlesen() async throws {
        let tags = Bundle.module.resourceURL!.appendingPathComponent("Fixtures/Tags", isDirectory: true)
        let buecher = try await Bibliothek.buecher(in: tags)
        let jePfad = Dictionary(uniqueKeysWithValues: buecher.map { ($0.pfad, $0) })

        #expect(jePfad["Track 01.mp3"]?.fruehererOriginalname == "Kapitel 1")
        #expect(jePfad["Der stille See.mp3"]?.fruehererOriginalname == "Clara Clausen")
        #expect(jePfad["Dora Dichter - Die Nachtreise.mp3"]?.fruehererOriginalname == "Dora Dichter - Die Nachtreise")
        // Name unverändert: keine frühere Kennung nötig.
        #expect(jePfad["Weg.m4b"]?.fruehererOriginalname == nil)
    }
}
