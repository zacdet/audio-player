import Foundation
import Testing
import Kern

/// Testpunkt 2: Moduswechsel und Mini-Player; die Audio-Engine ist ein Fake.
@MainActor
@Suite("Abspielsteuerung: Modus und Mini-Player")
struct MiniPlayerTests {
    let engine = FakeEngine()
    let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())

    private let effi = Buch(url: URL(fileURLWithPath: "/tmp/Effi.m4b"), pfad: "Effi.m4b", originalname: "Effi", dauer: 600)

    private func titel(_ name: String, nummer: Int) -> Titel {
        Titel(
            url: URL(fileURLWithPath: "/tmp/Album/\(name).mp3"), pfad: "Album/\(name).mp3", name: name,
            kuenstler: "Band", album: "Album", titelnummer: nummer, dauer: 200
        )
    }

    private var album: [Titel] { [titel("Eins", nummer: 1), titel("Zwei", nummer: 2), titel("Drei", nummer: 3)] }

    @Test("Läuft etwas im aktiven Modus, zeigt der Mini-Player genau das")
    func laeuftGleicherModus() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.wechsleModus(zu: .musik)

        steuerung.abspielen(album, ab: 1)
        engine.laeuftBis(40)

        #expect(steuerung.miniPlayer?.inhalt == .titel(album[1]))
        #expect(steuerung.miniPlayer?.spielt == true)
        #expect(steuerung.miniPlayer?.position == 40)
    }

    @Test("Läuft etwas im anderen Modus, zeigt der Mini-Player trotzdem das Laufende")
    func laeuftAndererModus() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.wechsleModus(zu: .hoerbuecher)
        steuerung.abspielen(effi)
        engine.laeuftBis(100)
        steuerung.pausieren()
        steuerung.wechsleModus(zu: .musik)
        steuerung.abspielen(album)
        engine.laeuftBis(30)

        steuerung.wechsleModus(zu: .hoerbuecher)

        #expect(steuerung.miniPlayer?.inhalt == .titel(album[0]))
        #expect(steuerung.miniPlayer?.spielt == true)
        #expect(steuerung.miniPlayer?.position == 30)
    }

    @Test("Läuft nichts, zeigt der Mini-Player das zuletzt Gespielte des aktiven Modus, auch pausiert")
    func laeuftNichtGleicherModus() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.wechsleModus(zu: .hoerbuecher)
        steuerung.abspielen(effi)
        engine.laeuftBis(100)

        steuerung.pausieren()

        #expect(steuerung.miniPlayer?.inhalt == .buch(effi))
        #expect(steuerung.miniPlayer?.spielt == false)
        #expect(steuerung.miniPlayer?.position == 100)
    }

    @Test("Läuft nichts, und das Pausierte ist aus dem anderen Modus: das zuletzt Gespielte des aktiven Modus")
    func laeuftNichtAndererModus() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.wechsleModus(zu: .hoerbuecher)
        steuerung.abspielen(effi)
        engine.laeuftBis(100)
        steuerung.wechsleModus(zu: .musik)
        steuerung.abspielen(album, ab: 1)
        engine.laeuftBis(30)
        steuerung.pausieren()

        steuerung.wechsleModus(zu: .hoerbuecher)

        #expect(steuerung.miniPlayer?.inhalt == .buch(effi))
        #expect(steuerung.miniPlayer?.spielt == false)
        #expect(steuerung.miniPlayer?.position == 100)
        #expect(steuerung.titel == album[1], "der Moduswechsel lädt nichts um")
    }

    @Test("Hat der aktive Modus noch nichts gespielt, bleibt das Pausierte aus dem anderen Modus stehen")
    func nichtsImAktivenModus() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.wechsleModus(zu: .musik)
        steuerung.abspielen(album)
        engine.laeuftBis(30)
        steuerung.pausieren()

        steuerung.wechsleModus(zu: .hoerbuecher)

        #expect(steuerung.miniPlayer?.inhalt == .titel(album[0]))
        #expect(steuerung.miniPlayer?.spielt == false)
    }

    @Test("Play im anderen Modus pausiert das laufende Buch; seine Position bleibt, und es setzt dort fort")
    func playAnderesModusBuch() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.wechsleModus(zu: .hoerbuecher)
        steuerung.abspielen(effi)
        engine.laeuftBis(100)
        steuerung.wechsleModus(zu: .musik)
        #expect(steuerung.spielt, "der Moduswechsel pausiert nichts")
        #expect(engine.spielt)

        steuerung.abspielen(album)

        #expect(engine.geladen == album[0].url, "es läuft nie beides")
        #expect(steuerung.buch == nil)
        #expect(daten.position(für: effi) == 100)

        steuerung.pausieren()
        steuerung.wechsleModus(zu: .hoerbuecher)
        #expect(steuerung.miniPlayer?.inhalt == .buch(effi))
        steuerung.laden(.buch(effi))
        steuerung.abspielenOderPausieren()

        #expect(steuerung.buch == effi)
        #expect(steuerung.position == 100)
        #expect(engine.geladen == effi.url)
        #expect(engine.position == 100)
        #expect(engine.spielt)
    }

    @Test("Play im anderen Modus pausiert die laufende Musik; sie setzt beim selben Titel und derselben Stelle fort")
    func playAnderesModusMusik() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.wechsleModus(zu: .musik)
        steuerung.abspielen(album, ab: 1)
        engine.laeuftBis(30)
        steuerung.wechsleModus(zu: .hoerbuecher)

        steuerung.abspielen(effi)

        #expect(engine.geladen == effi.url, "es läuft nie beides")
        #expect(steuerung.titel == nil)

        steuerung.pausieren()
        steuerung.wechsleModus(zu: .musik)
        #expect(steuerung.miniPlayer?.inhalt == .titel(album[1]))
        #expect(steuerung.miniPlayer?.position == 30)
        steuerung.laden(.titel(album[1]))
        steuerung.abspielenOderPausieren()

        #expect(steuerung.titel == album[1])
        #expect(steuerung.folge == album)
        #expect(steuerung.position == 30)
        #expect(steuerung.spielt)
        #expect(engine.geladen == album[1].url)
        #expect(engine.position == 30)
        #expect(engine.vorgemerkt == album[2].url, "die Folge geht danach weiter")
    }

    @Test("Laden aus dem Mini-Player startet nichts; das Geladene wird zum Gezeigten")
    func ladenOhneAbspielen() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.wechsleModus(zu: .hoerbuecher)
        steuerung.abspielen(effi)
        engine.laeuftBis(100)
        steuerung.abspielen(album)
        steuerung.pausieren()
        steuerung.wechsleModus(zu: .hoerbuecher)

        steuerung.laden(.buch(effi))

        #expect(steuerung.buch == effi)
        #expect(steuerung.spielt == false)
        #expect(engine.spielt == false)
        #expect(engine.position == 100)
        #expect(steuerung.miniPlayer?.inhalt == .buch(effi))
    }

    @Test("Laden des schon Geladenen ändert nichts")
    func ladenGeladenes() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(album, ab: 1)
        engine.laeuftBis(30)
        let vorher = engine.ladevorgaenge

        steuerung.laden(.titel(album[1]))

        #expect(engine.ladevorgaenge == vorher)
        #expect(steuerung.spielt)
        #expect(steuerung.position == 30)
    }

    @Test("Nach dem Neueinlesen findet der Mini-Player die gemerkte Musik über den Pfad wieder")
    func musikNachNeueinlesen() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(album, ab: 1)
        engine.laeuftBis(30)
        steuerung.abspielen(effi)
        steuerung.pausieren()
        let neuEingelesen = Titel(
            url: album[1].url, pfad: album[1].pfad, name: "Zwei", kuenstler: "Band", album: "Album",
            titelnummer: 2, dauer: 200, hatEingebettetesCover: true
        )

        steuerung.laden(.titel(neuEingelesen))

        #expect(steuerung.position == 30)
        #expect(steuerung.folge == album)
    }

    @Test("Ein Titel mit demselben Pfad wie der geladene lädt nicht neu")
    func ladenGeladenerTitelNeuEingelesen() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(album, ab: 1)
        engine.laeuftBis(30)
        let vorher = engine.ladevorgaenge
        let neuEingelesen = Titel(
            url: album[1].url, pfad: album[1].pfad, name: "Zwei", kuenstler: "Band", album: "Album",
            titelnummer: 2, dauer: 200, hatEingebettetesCover: true
        )

        steuerung.laden(.titel(neuEingelesen))

        #expect(engine.ladevorgaenge == vorher)
        #expect(steuerung.position == 30)
    }

    @Test("Nach einem Neustart zeigt der Mini-Player im Modus Hörbücher das zuletzt gehörte Buch")
    func buchNachNeustart() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.wechsleModus(zu: .hoerbuecher)

        steuerung.zuletztGespielt(effi)

        #expect(steuerung.miniPlayer?.inhalt == .buch(effi))
        #expect(steuerung.buch == nil, "gezeigt, nicht geladen")
        #expect(engine.geladen == nil)
    }

    @Test("Das zuletzt gehörte Buch nach dem Neustart verdrängt nichts, was in dieser Sitzung lief")
    func buchNachNeustartVerdraengtNichts() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        let anderes = Buch(url: URL(fileURLWithPath: "/tmp/Anderes.m4b"), pfad: "Anderes.m4b", originalname: "Anderes", dauer: 300)
        steuerung.wechsleModus(zu: .hoerbuecher)
        steuerung.abspielen(anderes)
        steuerung.pausieren()

        steuerung.zuletztGespielt(effi)

        #expect(steuerung.miniPlayer?.inhalt == .buch(anderes))
    }

    @Test("Ohne je etwas gespielt zu haben, zeigt der Mini-Player nichts")
    func nochNichtsGespielt() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)

        #expect(steuerung.miniPlayer == nil)
    }
}

/// Testpunkt 3: Der zuletzt benutzte Modus steht in den Bibliotheksdaten.
@MainActor
@Suite("Bibliotheksdaten: letzter Modus")
struct LetzterModusTests {
    @Test("Ohne gemerkten Modus öffnet die App in Musik")
    func ohneGemerktenModus() {
        let steuerung = Abspielsteuerung(engine: FakeEngine(), daten: Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher()))

        #expect(steuerung.aktiverModus == .musik)
    }

    @Test("Der zuletzt benutzte Modus übersteht einen Neustart mit SwiftData")
    func nachNeustart() throws {
        let ablage = temporaereAblage()
        defer { wegraeumen(ablage) }
        let vorher = Abspielsteuerung(engine: FakeEngine(), daten: Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage)))

        vorher.wechsleModus(zu: .hoerbuecher)

        let nachher = Abspielsteuerung(engine: FakeEngine(), daten: Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage)))
        #expect(nachher.aktiverModus == .hoerbuecher)

        nachher.wechsleModus(zu: .musik)
        let danach = Abspielsteuerung(engine: FakeEngine(), daten: Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage)))
        #expect(danach.aktiverModus == .musik)
    }
}
