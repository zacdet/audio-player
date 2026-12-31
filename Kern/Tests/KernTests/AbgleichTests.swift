import Foundation
import Testing
@testable import Kern

/// Was passiert, wenn aus iCloud ein anderer Stand ankommt, während Lauscher offen ist (#116).
@MainActor
@Suite("Abgleich: Wiedergabe und frühere Kennung")
struct AbgleichTests {
    let engine = FakeEngine()
    let uhr = FakeUhr()
    let speicher = SpeicherImArbeitsspeicher()
    let daten: Bibliotheksdaten
    let steuerung: Abspielsteuerung
    let effi = Buch(url: URL(fileURLWithPath: "/tmp/e.m4b"), pfad: "e.m4b", originalname: "Effi Briest", dauer: 600)

    init() {
        daten = Bibliotheksdaten(speicher: speicher)
        steuerung = Abspielsteuerung(engine: engine, daten: daten, uhr: uhr)
    }

    /// Ein anderes Gerät hat Effi bis `position` gehört; die Änderung kommt an.
    private func kommtAn(position: TimeInterval, tempo: Double = 1.5, name: String? = "Effi") {
        speicher.speichere(
            Buchdaten(
                kennung: effi.kennung, position: position, tempo: tempo, zuletztGehoert: uhr.jetzt, status: .angefangen,
                korrektur: Buchkorrektur(name: name)
            ),
            statt: [effi.kennung]
        )
        speicher.beiAbgleich?()
    }

    @Test("Läuft das Buch, springt nichts; die laufende Stelle bleibt und wird gemerkt")
    func laufend() {
        steuerung.abspielen(effi)
        engine.laeuftBis(300)

        kommtAn(position: 500)

        #expect(steuerung.spielt)
        #expect(steuerung.position == 300)
        #expect(engine.position == 300)
        #expect(steuerung.tempo == 1)
        #expect(steuerung.buch?.name == "Effi")
        engine.laeuftBis(306)
        #expect(daten.position(für: effi) == 306)
    }

    @Test("Ist das Buch pausiert, gilt die neue Stelle, und das nächste Merken überschreibt sie nicht")
    func pausiert() {
        steuerung.abspielen(effi)
        engine.laeuftBis(300)
        steuerung.pausieren()

        kommtAn(position: 500)

        #expect(!steuerung.spielt)
        #expect(steuerung.position == 500)
        #expect(engine.position == 500)
        #expect(steuerung.tempo == 1.5)
        steuerung.allesEntladen()
        #expect(daten.position(für: effi) == 500)
    }

    @Test("Frisch installiert und nur geöffnet, nicht gehört: Der leere Stand überschreibt nichts")
    func nurGeladen() {
        steuerung.laden(.buch(effi))
        speicher.speichere(
            Buchdaten(kennung: effi.kennung, position: 500, zuletztGehoert: uhr.jetzt, status: .angefangen), statt: []
        )

        // Das Buch wird abgelöst, noch bevor die Änderung gemeldet ist.
        steuerung.allesEntladen()

        #expect(daten.position(für: effi) == 500)
    }

    @Test("Auf einem anderen Gerät gelöscht: Das laufende Buch spielt weiter")
    func woandersGeloescht() {
        steuerung.abspielen(effi)
        engine.laeuftBis(300)

        speicher.loescheBuchdaten(effi.kennung)
        speicher.beiAbgleich?()

        #expect(steuerung.spielt)
        #expect(steuerung.position == 300)
    }

    // MARK: - Frühere Kennung

    private let heute = Buch(
        url: URL(fileURLWithPath: "/tmp/1.mp3"), pfad: "1.mp3", originalname: "Das Buch im Album", fruehererOriginalname: "Kapitel 1", dauer: 3600
    )

    /// Unter heutiger Kennung kurz gehört, unter der früheren liegt der Stand aus der Sicherung.
    private func zweiKennungen() {
        speicher.speichere(Buchdaten(kennung: heute.kennung, position: 30, zuletztGehoert: Date(timeIntervalSince1970: 2000), status: .angefangen), statt: [])
        speicher.speichere(
            Buchdaten(
                kennung: heute.fruehereKennung!, position: 900, tempo: 2, zuletztGehoert: Date(timeIntervalSince1970: 1000),
                lesezeichen: [Lesezeichen(position: 700, erstellt: Date(timeIntervalSince1970: 900))], status: .angefangen, halbeSterne: 8
            ),
            statt: []
        )
    }

    @Test("Einträge unter heutiger und früherer Kennung werden zu einem")
    func fruehereKennung() {
        zweiKennungen()

        steuerung.vereinigeFruehere(aus: [heute, effi])

        #expect(speicher.alleBuchdaten().map(\.kennung) == [heute.kennung])
        #expect(daten.position(für: heute) == 30)
        #expect(daten.tempo(für: heute) == 2)
        #expect(daten.lesezeichen(für: heute).map(\.position) == [700])
        #expect(daten.sterne(von: heute)?.halbe == 8)
    }

    @Test("Könnte der frühere Eintrag einem anderen Buch gehören, bleibt er stehen")
    func fruehereKennungMehrdeutig() {
        let heisstSo = Buch(url: URL(fileURLWithPath: "/tmp/2.mp3"), pfad: "2.mp3", originalname: "Kapitel 1", dauer: 3610)
        let hiessAuchSo = Buch(
            url: URL(fileURLWithPath: "/tmp/3.mp3"), pfad: "3.mp3", originalname: "Anderes Album", fruehererOriginalname: "Kapitel 1", dauer: 3590
        )
        for anderes in [heisstSo, hiessAuchSo] {
            zweiKennungen()

            steuerung.vereinigeFruehere(aus: [heute, anderes])

            #expect(speicher.alleBuchdaten().count == 2)
            #expect(daten.position(für: anderes) == 900)
            for eintrag in speicher.alleBuchdaten() { speicher.loescheBuchdaten(eintrag.kennung) }
        }
    }

    @Test("Zwei Dateien desselben Buchs sind keine Mehrdeutigkeit")
    func zweiDateienEinBuch() {
        zweiKennungen()
        var kopie = heute
        kopie = Buch(url: URL(fileURLWithPath: "/tmp/k.mp3"), pfad: "k.mp3", originalname: heute.originalname, fruehererOriginalname: "Kapitel 1", dauer: 3600)

        steuerung.vereinigeFruehere(aus: [heute, kopie])

        #expect(speicher.alleBuchdaten().count == 1)
    }

    @Test("Beim Löschen verschwindet auch der Eintrag unter der früheren Kennung, wenn ihn kein anderes Buch braucht")
    func loeschen() {
        zweiKennungen()
        let anderes = Buch(url: URL(fileURLWithPath: "/tmp/2.mp3"), pfad: "2.mp3", originalname: "Kapitel 1", dauer: 3610)

        daten.vergiss(heute, bleibende: [anderes])
        #expect(speicher.alleBuchdaten().map(\.kennung) == [heute.fruehereKennung!])

        speicher.loescheBuchdaten(heute.fruehereKennung!)
        zweiKennungen()
        daten.vergiss(heute, bleibende: [effi])
        #expect(speicher.alleBuchdaten().isEmpty)
    }
}
