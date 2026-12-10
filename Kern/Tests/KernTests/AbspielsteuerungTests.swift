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

    @Test("Ein Buch lädt die Engine als Hörbuch, damit Sprache bei hohem Tempo klar bleibt")
    func buchAlsHoerbuch() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)

        steuerung.abspielen(buch("Effi Briest"))

        #expect(engine.geladenerModus == .hoerbuecher)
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

    /// Drei Kapitel: 0–100, 100–300, 300–400.
    private var dreiKapitel: Buch {
        Buch(
            url: URL(fileURLWithPath: "/tmp/drei.m4b"), pfad: "drei.m4b", originalname: "Drei", dauer: 400,
            kapitel: [
                Kapitel(name: "Eins", beginn: 0, ende: 100),
                Kapitel(name: "Zwei", beginn: 100, ende: 300),
                Kapitel(name: "Drei", beginn: 300, ende: 400),
            ]
        )
    }

    @Test("Kapitel vor springt an den Anfang des nächsten Kapitels")
    func kapitelVor() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        let buch = dreiKapitel
        steuerung.abspielen(buch)
        engine.laeuftBis(40)

        steuerung.kapitelVor()

        #expect(steuerung.position == 100)
        #expect(engine.position == 100)
        #expect(steuerung.kapitelnummer == 2)
        #expect(steuerung.positionImKapitel == 0)
        #expect(steuerung.anteilGehoert == 0.25)
        #expect(daten.position(für: buch) == 100)
    }

    @Test("Kapitel zurück: mitten im Kapitel an dessen Anfang, kurz nach dem Anfang ins vorige Kapitel")
    func kapitelZurueck() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(dreiKapitel)
        engine.laeuftBis(250)

        steuerung.kapitelZurueck()
        #expect(steuerung.position == 100)
        #expect(engine.position == 100)
        #expect(steuerung.kapitelnummer == 2)

        engine.laeuftBis(102)
        steuerung.kapitelZurueck()
        #expect(steuerung.position == 0)
        #expect(steuerung.kapitelnummer == 1)
    }

    @Test("Kapitelsprünge bleiben im Buch")
    func kapitelAmRand() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(dreiKapitel)
        engine.laeuftBis(1)

        steuerung.kapitelZurueck()
        #expect(steuerung.position == 0)

        #expect(steuerung.hatNaechstesKapitel)
        engine.laeuftBis(350)
        #expect(steuerung.hatNaechstesKapitel == false)
        steuerung.kapitelVor()
        #expect(steuerung.position == 350)
        #expect(steuerung.kapitelnummer == 3)
    }

    @Test("Position im Kapitel und im Buch")
    func positionImKapitelUndBuch() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(dreiKapitel)

        engine.laeuftBis(150)
        #expect(steuerung.positionImKapitel == 50)
        #expect(steuerung.anteilGehoert == 0.375)

        engine.laeuftBis(400)
        #expect(steuerung.kapitelnummer == 3)
        #expect(steuerung.positionImKapitel == 100)
        #expect(steuerung.anteilGehoert == 1)
    }

    @Test("Ein Kapitel aus der Kapitelliste wählen")
    func kapitelWaehlen() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        let buch = dreiKapitel
        steuerung.abspielen(buch)
        engine.laeuftBis(40)

        steuerung.springen(zu: buch.kapitel[2])

        #expect(steuerung.position == 300)
        #expect(engine.position == 300)
        #expect(steuerung.kapitelnummer == 3)
    }

    @Test("Ein Kapitel ohne Länge fängt Kapitel zurück nicht ein")
    func kapitelOhneLaenge() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        let buch = Buch(
            url: URL(fileURLWithPath: "/tmp/leer.m4b"), pfad: "leer.m4b", originalname: "Leer", dauer: 200,
            kapitel: [
                Kapitel(name: "A", beginn: 0, ende: 100),
                Kapitel(name: "Leer", beginn: 100, ende: 100),
                Kapitel(name: "C", beginn: 100, ende: 200),
            ]
        )
        steuerung.abspielen(buch)
        engine.laeuftBis(101)

        steuerung.kapitelZurueck()

        #expect(steuerung.position == 0)
        #expect(steuerung.kapitel?.name == "A")
        #expect(steuerung.kapitelnummer == 1)
        #expect(buch.kapitel.map(\.name) == ["A", "C"])
    }

    @Test("Ohne Kapitelmarken springt Kapitel zurück an den Anfang, Kapitel vor bleibt stehen")
    func kapitelOhneMarken() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(buch("Effi Briest", dauer: 600))
        engine.laeuftBis(200)

        #expect(steuerung.hatNaechstesKapitel == false)
        steuerung.kapitelVor()
        #expect(steuerung.position == 200)

        steuerung.kapitelZurueck()
        #expect(steuerung.position == 0)
    }
}

/// Merkt sich, was die Steuerung verlangt, und spielt Zeit auf Zuruf vor.
@MainActor
final class FakeEngine: AudioEngine {
    private(set) var geladen: URL?
    private(set) var geladenerModus: Modus?
    private(set) var spielt = false
    private(set) var position: TimeInterval = 0
    private(set) var tempo: Double = 1
    private(set) var vorgemerkt: URL?
    /// Wie lange zur Vormerkung übergeblendet wird; 0: lückenlos.
    private(set) var vorgemerktUeberblenden: TimeInterval = 0
    /// Wie lange beim letzten `laden` die laufende Datei ausklingt.
    private(set) var geladenUeberblenden: TimeInterval = 0
    /// Wie oft `laden` aufgerufen wurde.
    private(set) var ladevorgaenge = 0
    var beiFortschritt: ((TimeInterval) -> Void)?
    var beiEnde: (() -> Void)?
    var beiAnhalten: (() -> Void)?
    var beiWechsel: (() -> Void)?

    func laden(_ url: URL, als modus: Modus, ab position: TimeInterval, ueberblenden: TimeInterval) {
        geladen = url
        geladenerModus = modus
        geladenUeberblenden = ueberblenden
        vorgemerkt = nil
        vorgemerktUeberblenden = 0
        ladevorgaenge += 1
        self.position = position
        spielt = false
    }

    func vormerken(_ url: URL?, ueberblenden: TimeInterval) {
        vorgemerkt = url
        vorgemerktUeberblenden = url == nil ? 0 : ueberblenden
    }

    func entladen() {
        geladen = nil
        vorgemerkt = nil
        spielt = false
        position = 0
    }

    func abspielen() { spielt = true }
    func pausieren() { spielt = false }
    func spulen(zu position: TimeInterval) { self.position = position }
    func setzeTempo(_ tempo: Double) { self.tempo = tempo }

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

    /// Die Datei ist zu Ende, die vorgemerkte läuft ohne Lücke weiter.
    func wechselt() {
        guard let vorgemerkt else { return endet() }
        geladen = vorgemerkt
        self.vorgemerkt = nil
        position = 0
        beiWechsel?()
    }

    /// Die Datei ist zu Ende, und nichts war vorgemerkt.
    func endet() {
        spielt = false
        beiEnde?()
    }
}
