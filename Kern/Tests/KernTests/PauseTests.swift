import Foundation
import Testing
import Kern

/// Testpunkt 2: Fortsetzen nach einer Pause. Engine und Uhr sind Fakes.
@MainActor
@Suite("Abspielsteuerung: Fortsetzen nach Pause")
struct PauseTests {
    let engine = FakeEngine()
    let uhr = FakeUhr()
    let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())
    let effi = Buch(url: URL(fileURLWithPath: "/tmp/e.m4b"), pfad: "e.m4b", originalname: "Effi Briest", dauer: 600)

    /// Spielt Effi bis 300 s und pausiert.
    private func gehoertBis300() -> Abspielsteuerung {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten, uhr: uhr)
        steuerung.abspielen(effi)
        engine.laeuftBis(300)
        steuerung.pausieren()
        return steuerung
    }

    @Test("Nach über einer Stunde Pause geht es 10 s zurück")
    func nachUeberEinerStunde() {
        let steuerung = gehoertBis300()

        uhr.vergeht(61 * 60)
        steuerung.abspielenOderPausieren()

        #expect(steuerung.position == 290)
        #expect(engine.position == 290)
        #expect(steuerung.spielt)
    }

    @Test("Nach 59 Minuten Pause geht es an derselben Stelle weiter")
    func nach59Minuten() {
        let steuerung = gehoertBis300()

        uhr.vergeht(59 * 60)
        steuerung.abspielenOderPausieren()

        #expect(steuerung.position == 300)
        #expect(engine.position == 300)
    }

    @Test("Auch nach einem Neustart der App: über eine Stunde Pause, 10 s zurück")
    func nachNeustart() {
        _ = gehoertBis300()

        uhr.vergeht(2 * 60 * 60)
        let nachher = Abspielsteuerung(engine: FakeEngine(), daten: daten, uhr: uhr)
        nachher.abspielen(effi)

        #expect(nachher.position == 290)
    }

    @Test("Läuft das Buch schon, springt ein erneutes Abspielen nicht zurück")
    func laeuftSchon() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten, uhr: uhr)
        steuerung.abspielen(effi)
        uhr.vergeht(2 * 60 * 60)
        engine.laeuftBis(300)

        steuerung.abspielen(effi)

        #expect(steuerung.position == 300)
    }

    @Test("Hielt das System die Wiedergabe an, zählt die Pause ab da; am Anfang bleibt es bei 0")
    func systemPauseAmAnfang() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten, uhr: uhr)
        steuerung.abspielen(effi)
        engine.laeuftBis(4)
        engine.wirdAngehalten()

        uhr.vergeht(61 * 60)
        steuerung.fortsetzen()

        #expect(steuerung.position == 0)
    }

    @Test("Wechsel aus einem laufenden Buch: das andere Buch springt nach langer Pause zurück")
    func wechselAusLaufendemBuch() {
        _ = gehoertBis300()
        uhr.vergeht(2 * 60 * 60)
        let process = Buch(url: URL(fileURLWithPath: "/tmp/p.m4b"), pfad: "p.m4b", originalname: "Der Process", dauer: 600)
        let steuerung = Abspielsteuerung(engine: engine, daten: daten, uhr: uhr)
        steuerung.abspielen(process)
        #expect(steuerung.spielt)

        steuerung.abspielen(effi)

        #expect(steuerung.position == 290)
        #expect(engine.position == 290)
    }

    @Test("Wer in der Pause eine Stelle wählt, hört genau dort weiter")
    func spulenInDerPause() {
        let steuerung = gehoertBis300()
        uhr.vergeht(2 * 60 * 60)

        steuerung.spulen(zu: 100)
        steuerung.fortsetzen()

        #expect(steuerung.position == 100)
    }
}

/// Eine Uhr, die nur auf Zuruf weitergeht.
@MainActor
final class FakeUhr: Uhr {
    private(set) var jetzt = Date(timeIntervalSince1970: 1_800_000_000)

    func vergeht(_ sekunden: TimeInterval) { jetzt += sekunden }
}
