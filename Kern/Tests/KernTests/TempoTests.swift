import Foundation
import Testing
import Kern

/// Testpunkt 2: Tempo je Buch. Befehle rein, Zustand raus; Engine und Uhr sind Fakes.
@MainActor
@Suite("Abspielsteuerung: Tempo")
struct TempoTests {
    let engine = FakeEngine()
    let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())

    private func buch(_ name: String, dauer: TimeInterval = 600) -> Buch {
        Buch(url: URL(fileURLWithPath: "/tmp/\(name).m4b"), pfad: "\(name).m4b", originalname: name, dauer: dauer)
    }

    @Test("Schneller und langsamer in Schritten von 0,25")
    func schritte() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(buch("Effi Briest"))
        #expect(steuerung.tempo == 1)

        steuerung.schneller()
        #expect(steuerung.tempo == 1.25)
        #expect(engine.tempo == 1.25)

        steuerung.langsamer()
        steuerung.langsamer()
        #expect(steuerung.tempo == 0.75)
        #expect(engine.tempo == 0.75)
    }

    @Test("Das Tempo bleibt zwischen 0,5× und 3,0×")
    func grenzen() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(buch("Effi Briest"))

        for _ in 0..<20 { steuerung.schneller() }
        #expect(steuerung.tempo == 3.0)

        for _ in 0..<20 { steuerung.langsamer() }
        #expect(steuerung.tempo == 0.5)
        #expect(engine.tempo == 0.5)

        steuerung.setzeTempo(7)
        #expect(steuerung.tempo == 3.0)
        steuerung.setzeTempo(0.1)
        #expect(steuerung.tempo == 0.5)
    }

    @Test("Ein gewähltes Tempo landet auf dem nächsten Schritt von 0,25")
    func vorschlaegeUndRaster() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(buch("Effi Briest"))

        steuerung.setzeTempo(2)
        #expect(steuerung.tempo == 2)
        steuerung.setzeTempo(1.4)
        #expect(steuerung.tempo == 1.5)
        steuerung.setzeTempo(1.1)
        #expect(steuerung.tempo == 1)
    }

    @Test("Jedes Buch hat sein eigenes Tempo, auch nach einem Neustart")
    func tempoJeBuch() {
        let effi = buch("Effi Briest")
        let process = buch("Der Process")
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)

        steuerung.abspielen(effi)
        steuerung.setzeTempo(2)
        engine.laeuftBis(100)
        steuerung.abspielen(process)
        #expect(steuerung.tempo == 1)
        #expect(engine.tempo == 1)
        steuerung.setzeTempo(1.5)

        steuerung.abspielen(effi)
        #expect(steuerung.tempo == 2)
        #expect(engine.tempo == 2)
        #expect(steuerung.position == 100)

        let neueEngine = FakeEngine()
        let nachher = Abspielsteuerung(engine: neueEngine, daten: daten)
        nachher.abspielen(process)
        #expect(nachher.tempo == 1.5)
        #expect(neueEngine.tempo == 1.5)
    }

    @Test("Restzeit beim gewählten Tempo")
    func restzeit() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(buch("Effi Briest", dauer: 600))
        engine.laeuftBis(300)
        #expect(steuerung.restzeitBeiTempo == 300)

        steuerung.setzeTempo(1.5)
        #expect(steuerung.restzeitBeiTempo == 200)

        steuerung.setzeTempo(3)
        #expect(steuerung.restzeitBeiTempo == 100)
    }

    @Test("Restzeit eines Buchs, das gerade nicht läuft, beim gemerkten Tempo")
    func restzeitOhneWiedergabe() {
        let effi = buch("Effi Briest", dauer: 600)
        #expect(daten.restzeit(von: effi, ab: 300) == 300, "ohne gemerktes Tempo 1×")

        daten.merke(tempo: 1.5, für: effi)
        #expect(daten.restzeit(von: effi, ab: 300) == 200)
        #expect(daten.restzeit(von: effi, ab: 700) == 0, "nie negativ")
    }
}
