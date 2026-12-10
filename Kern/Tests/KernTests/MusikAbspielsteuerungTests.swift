import Foundation
import Testing
import Kern

/// Testpunkt 2: Befehle rein, Zustand raus; die Audio-Engine ist ein Fake.
@MainActor
@Suite("Abspielsteuerung: Musik")
struct MusikAbspielsteuerungTests {
    let engine = FakeEngine()
    let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())

    private func titel(_ name: String, nummer: Int, dauer: TimeInterval = 200, abspielbar: Bool = true) -> Titel {
        Titel(
            url: URL(fileURLWithPath: "/tmp/Album/\(name).mp3"), pfad: "Album/\(name).mp3", name: name,
            kuenstler: "Band", album: "Album", titelnummer: nummer, dauer: abspielbar ? dauer : 0,
            abspielbar: abspielbar
        )
    }

    private var album: [Titel] { [titel("Eins", nummer: 1), titel("Zwei", nummer: 2), titel("Drei", nummer: 3)] }

    private func url(_ name: String) -> URL { URL(fileURLWithPath: "/tmp/Album/\(name).mp3") }

    @Test("Album abspielen: der erste Titel läuft, der zweite ist für lückenloses Weiterspielen vorgemerkt")
    func albumAbspielen() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)

        steuerung.abspielen(album)

        #expect(steuerung.titel?.name == "Eins")
        #expect(steuerung.spielt)
        #expect(steuerung.position == 0)
        #expect(engine.geladen == url("Eins"))
        #expect(engine.vorgemerkt == url("Zwei"))
        #expect(engine.spielt)
    }

    @Test("Ab einem gewählten Titel")
    func abTitel() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)

        steuerung.abspielen(album, ab: 1)

        #expect(steuerung.titel?.name == "Zwei")
        #expect(engine.geladen == url("Zwei"))
        #expect(engine.vorgemerkt == url("Drei"))
    }

    @Test("Ein Titel lädt die Engine als Musik")
    func titelAlsMusik() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)

        steuerung.abspielen(album)

        #expect(engine.geladenerModus == .musik)
    }

    @Test("Weiter springt zum nächsten Titel und spielt weiter")
    func weiter() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(album)
        engine.laeuftBis(50)

        steuerung.naechsterTitel()

        #expect(steuerung.titel?.name == "Zwei")
        #expect(steuerung.position == 0)
        #expect(steuerung.spielt)
        #expect(engine.geladen == url("Zwei"))
        #expect(engine.spielt)
        #expect(engine.vorgemerkt == url("Drei"))
    }

    @Test("Zurück: kurz nach dem Anfang zum vorigen Titel, sonst an den Anfang des Titels")
    func zurueck() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(album, ab: 1)
        engine.laeuftBis(40)

        steuerung.vorigerTitel()
        #expect(steuerung.titel?.name == "Zwei")
        #expect(steuerung.position == 0)
        #expect(engine.position == 0)

        engine.laeuftBis(2)
        steuerung.vorigerTitel()
        #expect(steuerung.titel?.name == "Eins")
        #expect(engine.geladen == url("Eins"))
        #expect(steuerung.spielt)

        steuerung.vorigerTitel()
        #expect(steuerung.titel?.name == "Eins")
        #expect(steuerung.position == 0)
    }

    @Test("Endet ein Titel, läuft der vorgemerkte ohne neues Laden weiter")
    func lueckenlos() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(album)
        let geladenVorher = engine.ladevorgaenge

        engine.wechselt()

        #expect(steuerung.titel?.name == "Zwei")
        #expect(steuerung.position == 0)
        #expect(steuerung.spielt)
        #expect(engine.ladevorgaenge == geladenVorher)
        #expect(engine.vorgemerkt == url("Drei"))
    }

    @Test("Ende des Albums: die Wiedergabe hält an und steht wieder beim ersten Titel")
    func endeDesAlbums() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(album, ab: 2)
        #expect(engine.vorgemerkt == nil)

        engine.endet()

        #expect(steuerung.spielt == false)
        #expect(steuerung.titel?.name == "Eins")
        #expect(steuerung.position == 0)
        #expect(engine.geladen == url("Eins"))
        #expect(engine.spielt == false)

        steuerung.abspielenOderPausieren()
        #expect(steuerung.spielt)
        #expect(steuerung.titel?.name == "Eins")
    }

    @Test("Weiter beim letzten Titel wirkt wie das Ende des Albums")
    func weiterAmEnde() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(album, ab: 2)

        steuerung.naechsterTitel()

        #expect(steuerung.spielt == false)
        #expect(steuerung.titel?.name == "Eins")
    }

    @Test("Nicht abspielbare Titel werden übersprungen")
    func nichtAbspielbar() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        let mitLuecke = [titel("Eins", nummer: 1), titel("Kaputt", nummer: 2, abspielbar: false), titel("Drei", nummer: 3)]

        steuerung.abspielen(mitLuecke)

        #expect(engine.vorgemerkt == url("Drei"))
        steuerung.naechsterTitel()
        #expect(steuerung.titel?.name == "Drei")
    }

    @Test("Ein gewählter nicht abspielbarer Titel startet beim nächsten abspielbaren")
    func gewaehltNichtAbspielbar() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        let mitLuecke = [titel("Eins", nummer: 1), titel("Kaputt", nummer: 2, abspielbar: false), titel("Drei", nummer: 3)]

        steuerung.abspielen(mitLuecke, ab: 1)

        #expect(steuerung.titel?.name == "Drei")
    }

    @Test("Steht ein Titel zweimal in der Liste, beginnt die Wiedergabe an der gewählten Stelle")
    func doppelterTitel() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        let liste = [titel("Eins", nummer: 1), titel("Zwei", nummer: 2), titel("Eins", nummer: 1)]

        steuerung.abspielen(liste, ab: 2)

        #expect(steuerung.titel?.name == "Eins")
        #expect(engine.vorgemerkt == nil, "die zweite „Eins“ ist die letzte der Liste")
    }

    @Test("Spulen bleibt im Titel")
    func spulen() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(album)

        steuerung.spulen(zu: 120)
        #expect(steuerung.position == 120)
        #expect(engine.position == 120)

        steuerung.spulen(zu: 500)
        #expect(steuerung.position == 200)
    }

    @Test("Zufällig spielt jeden Titel des Albums genau einmal")
    func zufaellig() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten, zufall: FesterZufall())

        steuerung.zufaelligAbspielen(album)

        #expect(steuerung.spielt)
        #expect(steuerung.shuffle, "der Shuffle-Knopf im Player zeigt es an")
        #expect(steuerung.folge.count == 3)
        #expect(Set(steuerung.folge.map(\.name)) == ["Eins", "Zwei", "Drei"])
        #expect(steuerung.titel == steuerung.folge.first)
        #expect(steuerung.folge.map(\.name) != ["Eins", "Zwei", "Drei"], "dieser Zufall mischt die Folge")
    }

    @Test("Musik nach einem Hörbuch: Position des Buchs bleibt, Musik spielt mit 1,0×")
    func musikNachBuch() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        let buch = Buch(url: URL(fileURLWithPath: "/tmp/Effi.m4b"), pfad: "Effi.m4b", originalname: "Effi", dauer: 600)
        steuerung.abspielen(buch)
        steuerung.setzeTempo(2)
        engine.laeuftBis(100)

        steuerung.abspielen(album)
        engine.laeuftBis(30)
        engine.wechselt()
        engine.laeuftBis(10)

        #expect(steuerung.buch == nil)
        #expect(engine.tempo == 1)
        #expect(daten.position(für: buch) == 100)
        #expect(daten.tempo(für: buch) == 2)
    }

    @Test("Ein Hörbuch nach Musik: kein Titel mehr geladen, nichts vorgemerkt")
    func buchNachMusik() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(album)
        let buch = Buch(url: URL(fileURLWithPath: "/tmp/Effi.m4b"), pfad: "Effi.m4b", originalname: "Effi", dauer: 600)

        steuerung.abspielen(buch)

        #expect(steuerung.titel == nil)
        #expect(steuerung.folge.isEmpty)
        #expect(engine.vorgemerkt == nil)
        #expect(steuerung.buch?.name == "Effi")
    }
}

/// Liefert immer dieselbe Folge von Zahlen, damit „Zufällig“ im Test vorhersagbar ist.
struct FesterZufall: RandomNumberGenerator {
    private var stand: UInt64 = 0x9E37_79B9_7F4A_7C15

    mutating func next() -> UInt64 {
        stand &+= 0x9E37_79B9_7F4A_7C15
        var z = stand
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
