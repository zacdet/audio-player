import Foundation
import Testing
import Kern

/// Testpunkt 3: „Weiterhören“ ist das zuletzt gehörte Buch der Bibliothek, das nicht fertig ist.
@MainActor
@Suite("Weiterhören")
struct WeiterhoerenTests {
    let engine = FakeEngine()
    let uhr = FakeUhr()
    let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())

    private func buch(_ name: String) -> Buch {
        Buch(url: URL(fileURLWithPath: "/tmp/\(name).m4b"), pfad: "\(name).m4b", originalname: name, dauer: 600)
    }

    @Test("Ohne gehörtes Buch gibt es nichts weiterzuhören")
    func leer() {
        #expect(daten.weiterhoeren(aus: [buch("Effi Briest")]) == nil)
    }

    @Test("Das zuletzt gehörte Buch")
    func zuletzt() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten, uhr: uhr)
        steuerung.abspielen(buch("Effi Briest"))
        engine.laeuftBis(100)
        uhr.vergeht(60)
        steuerung.abspielen(buch("Der Process"))
        uhr.vergeht(60)
        engine.laeuftBis(50)
        steuerung.pausieren()

        let buecher = [buch("Effi Briest"), buch("Der Process"), buch("Der Schimmelreiter")]
        #expect(daten.weiterhoeren(aus: buecher)?.name == "Der Process")
    }

    @Test("Ein gehörtes Buch fällt heraus, dann kommt das davor")
    func gehoertFaelltHeraus() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten, uhr: uhr)
        steuerung.abspielen(buch("Effi Briest"))
        engine.laeuftBis(100)
        uhr.vergeht(60)
        steuerung.abspielen(buch("Der Process"))
        engine.endet()

        #expect(daten.weiterhoeren(aus: [buch("Effi Briest"), buch("Der Process")])?.name == "Effi Briest")
    }

    @Test("Nur Bücher, die noch in der Bibliothek sind")
    func nurVorhandene() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten, uhr: uhr)
        steuerung.abspielen(buch("Effi Briest"))
        engine.laeuftBis(100)
        uhr.vergeht(60)
        steuerung.abspielen(buch("Der Process"))
        engine.laeuftBis(100)
        steuerung.pausieren()

        #expect(daten.weiterhoeren(aus: [buch("Effi Briest")])?.name == "Effi Briest")
    }

    @Test("Von Hand neu gesetzt: nicht mehr unter Weiterhören")
    func neuGesetzt() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten, uhr: uhr)
        steuerung.abspielen(buch("Effi Briest"))
        engine.laeuftBis(100)
        steuerung.pausieren()

        steuerung.setzeStatus(.neu, für: buch("Effi Briest"))

        #expect(daten.weiterhoeren(aus: [buch("Effi Briest")]) == nil)
    }
}
