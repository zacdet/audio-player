import Foundation
import Testing
import Kern

/// Testpunkt 2: Befehle rein, Zustand raus; die Audio-Engine ist ein Fake.
@MainActor
@Suite("Abspielsteuerung: Hörbücher")
struct AbspielsteuerungTests {
    let engine = FakeEngine()
    let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())

    private func buch(_ name: String, dauer: TimeInterval = 600) -> Buch {
        Buch(url: URL(fileURLWithPath: "/tmp/\(name).m4b"), pfad: "\(name).m4b", originalname: name, dauer: dauer)
    }

    @Test("Ein neues Buch beginnt am Anfang und spielt")
    func neuesBuch() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)

        steuerung.abspielen(buch("Effi Briest"))

        #expect(steuerung.buch?.name == "Effi Briest")
        #expect(steuerung.spielt)
        #expect(steuerung.position == 0)
        #expect(engine.geladen == URL(fileURLWithPath: "/tmp/Effi Briest.m4b"))
        #expect(engine.spielt)
    }

    @Test("30 s vor und 15 s zurück")
    func springen() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(buch("Effi Briest"))
        engine.laeuftBis(100)

        steuerung.vorspringen()
        #expect(steuerung.position == 130)
        #expect(engine.position == 130)

        steuerung.zurueckspringen()
        #expect(steuerung.position == 115)
        #expect(engine.position == 115)
    }

    @Test("Springen bleibt im Buch")
    func springenAmRand() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(buch("Effi Briest", dauer: 600))
        engine.laeuftBis(10)

        steuerung.zurueckspringen()
        #expect(steuerung.position == 0)

        engine.laeuftBis(590)
        steuerung.vorspringen()
        #expect(steuerung.position == 600)
    }

    @Test("Pause und weiter")
    func pauseUndWeiter() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(buch("Effi Briest"))

        steuerung.abspielenOderPausieren()
        #expect(steuerung.spielt == false)
        #expect(engine.spielt == false)

        steuerung.abspielenOderPausieren()
        #expect(steuerung.spielt)
        #expect(engine.spielt)
    }

    @Test("Spulen auf eine Stelle")
    func spulen() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(buch("Effi Briest"))

        steuerung.spulen(zu: 321)

        #expect(steuerung.position == 321)
        #expect(engine.position == 321)
    }

    @Test("Die Position wird je Buch gespeichert und wiederhergestellt")
    func positionJeBuch() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        let effi = buch("Effi Briest")
        let process = buch("Der Process")

        steuerung.abspielen(effi)
        engine.laeuftBis(200)
        steuerung.abspielen(process)
        engine.laeuftBis(50)
        steuerung.abspielen(effi)

        #expect(steuerung.position == 200)
        #expect(engine.position == 200)

        steuerung.abspielen(process)
        #expect(steuerung.position == 50)
    }

    @Test("Die Position übersteht einen Neustart der Steuerung")
    func positionNachNeustart() {
        let effi = buch("Effi Briest")
        let vorher = Abspielsteuerung(engine: engine, daten: daten)
        vorher.abspielen(effi)
        engine.laeuftBis(200)
        vorher.abspielenOderPausieren()

        let nachher = Abspielsteuerung(engine: FakeEngine(), daten: daten)
        nachher.abspielen(effi)

        #expect(nachher.position == 200)
    }

    @Test("Am Ende steht die Wiedergabe; ein erneuter Start beginnt von vorn")
    func ende() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        let effi = buch("Effi Briest", dauer: 600)
        steuerung.abspielen(effi)

        engine.endet()
        #expect(steuerung.spielt == false)
        #expect(steuerung.position == 600)

        steuerung.abspielenOderPausieren()
        #expect(steuerung.position == 0)
        #expect(steuerung.spielt)
    }

    @Test("Hält das System die Wiedergabe an (Anruf, Kopfhörer ab), zeigt die Steuerung Pause")
    func systemHaeltAn() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        let effi = buch("Effi Briest")
        steuerung.abspielen(effi)
        engine.laeuftBis(42)

        engine.wirdAngehalten()

        #expect(steuerung.spielt == false)
        #expect(daten.position(für: effi) == 42)
    }

    @Test("Das aktuelle Kapitel folgt der Position")
    func aktuellesKapitel() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        let mitKapiteln = Buch(
            url: URL(fileURLWithPath: "/tmp/k.m4b"), pfad: "k.m4b", originalname: "K", dauer: 300,
            kapitel: [
                Kapitel(name: "Eins", beginn: 0, ende: 100),
                Kapitel(name: "Zwei", beginn: 100, ende: 300),
            ]
        )
        steuerung.abspielen(mitKapiteln)

        engine.laeuftBis(150)

        #expect(steuerung.kapitel?.name == "Zwei")
        #expect(steuerung.kapitelnummer == 2)
    }
}

/// Merkt sich, was die Steuerung verlangt, und spielt Zeit auf Zuruf vor.
@MainActor
final class FakeEngine: AudioEngine {
    private(set) var geladen: URL?
    private(set) var spielt = false
    private(set) var position: TimeInterval = 0
    var beiFortschritt: ((TimeInterval) -> Void)?
    var beiEnde: (() -> Void)?
    var beiAnhalten: (() -> Void)?

    func laden(_ url: URL, ab position: TimeInterval) {
        geladen = url
        self.position = position
        spielt = false
    }

    func abspielen() { spielt = true }
    func pausieren() { spielt = false }
    func spulen(zu position: TimeInterval) { self.position = position }

    /// Die Wiedergabe ist bis `position` gelaufen.
    func laeuftBis(_ position: TimeInterval) {
        self.position = position
        beiFortschritt?(position)
    }

    /// Das System hat die Wiedergabe angehalten.
    func wirdAngehalten() {
        spielt = false
        beiAnhalten?()
    }

    /// Die Datei ist zu Ende.
    func endet() {
        spielt = false
        beiEnde?()
    }
}
