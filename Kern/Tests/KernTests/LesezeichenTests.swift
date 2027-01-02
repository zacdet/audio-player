import Foundation
import Testing
import Kern

/// Testpunkte 2 und 3: Lesezeichen über die Abspielsteuerung setzen, in den Bibliotheksdaten
/// wiederfinden; sie hängen am Buch, nicht am Pfad.
@MainActor
@Suite("Lesezeichen")
struct LesezeichenTests {
    let engine = FakeEngine()
    let uhr = FakeUhr()
    let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())
    let effi = Buch(url: URL(fileURLWithPath: "/tmp/e.m4b"), pfad: "e.m4b", originalname: "Effi Briest", dauer: 600)

    @Test("Lesezeichen an der aktuellen Stelle, mit und ohne Notiz, nach Position sortiert")
    func anlegen() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten, uhr: uhr)
        steuerung.abspielen(effi)
        engine.laeuftBis(300)
        steuerung.lesezeichenSetzen(notiz: "Hier fängt das Turnier an")
        engine.laeuftBis(120)
        steuerung.lesezeichenSetzen()

        let lesezeichen = daten.lesezeichen(für: effi)
        #expect(lesezeichen.map(\.position) == [120, 300])
        #expect(lesezeichen.map(\.notiz) == [nil, "Hier fängt das Turnier an"])
        #expect(lesezeichen.allSatisfy { $0.erstellt == uhr.jetzt })
    }

    @Test("Eine leere Notiz zählt als keine Notiz")
    func leereNotiz() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten, uhr: uhr)
        steuerung.abspielen(effi)
        steuerung.lesezeichenSetzen(notiz: "   ")

        #expect(daten.lesezeichen(für: effi).map(\.notiz) == [nil])
    }

    @Test("Löschen entfernt nur dieses Lesezeichen")
    func loeschen() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten, uhr: uhr)
        steuerung.abspielen(effi)
        engine.laeuftBis(100)
        steuerung.lesezeichenSetzen(notiz: "eins")
        engine.laeuftBis(200)
        steuerung.lesezeichenSetzen(notiz: "zwei")

        daten.loesche(daten.lesezeichen(für: effi)[0], für: effi)

        #expect(daten.lesezeichen(für: effi).map(\.notiz) == ["zwei"])
    }

    @Test("Die Notiz lässt sich ändern; Stelle, Datum und die anderen Lesezeichen bleiben")
    func notizAendern() {
        let eins = daten.setzeLesezeichen(bei: 100, notiz: "eins", erstellt: uhr.jetzt, für: effi)
        let zwei = daten.setzeLesezeichen(bei: 200, notiz: "zwei", erstellt: uhr.jetzt, für: effi)

        daten.setze(notiz: " Turnier ", von: eins, für: effi)

        let lesezeichen = daten.lesezeichen(für: effi)
        #expect(lesezeichen.map(\.id) == [eins.id, zwei.id])
        #expect(lesezeichen.map(\.position) == [100, 200])
        #expect(lesezeichen.map(\.erstellt) == [uhr.jetzt, uhr.jetzt])
        #expect(lesezeichen.map(\.notiz) == ["Turnier", "zwei"])

        daten.setze(notiz: "   ", von: eins, für: effi)
        #expect(daten.lesezeichen(für: effi).map(\.notiz) == [nil, "zwei"])
    }

    @Test("Ein Tipp auf ein Lesezeichen springt dorthin")
    func anspringen() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten, uhr: uhr)
        steuerung.abspielen(effi)
        engine.laeuftBis(250)
        steuerung.lesezeichenSetzen()
        engine.laeuftBis(400)

        steuerung.springen(zu: daten.lesezeichen(für: effi)[0])

        #expect(steuerung.position == 250)
        #expect(engine.position == 250)
    }

    @Test("Lesezeichen gehören zu ihrem Buch")
    func jeBuch() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten, uhr: uhr)
        steuerung.abspielen(effi)
        steuerung.lesezeichenSetzen()

        let anderes = Buch(url: URL(fileURLWithPath: "/tmp/p.m4b"), pfad: "p.m4b", originalname: "Der Process", dauer: 600)
        #expect(daten.lesezeichen(für: anderes).isEmpty)
    }
}

/// Testpunkt 3: Lesezeichen überstehen Umbenennen der Datei und einen Neustart mit SwiftData.
@MainActor
@Suite("Lesezeichen: Erkennung und Neustart")
struct LesezeichenErkennungTests {
    @Test("Lesezeichen bleiben nach Umbenennen der Datei erhalten")
    func umbenennen() async throws {
        let quelle = Bundle.module.resourceURL!
            .appendingPathComponent("Fixtures/Quellordner/Hörbücher", isDirectory: true)
        let ordner = FileManager.default.temporaryDirectory
            .appendingPathComponent("KernTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.copyItem(at: quelle, to: ordner)
        defer { try? FileManager.default.removeItem(at: ordner) }
        let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())
        let engine = FakeEngine()
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(try #require(try await Bibliothek.buecher(in: ordner).first { $0.name == "Der zweite Band" }))
        engine.laeuftBis(1.5)
        steuerung.lesezeichenSetzen(notiz: "Hier")

        try FileManager.default.moveItem(
            at: ordner.appendingPathComponent("Die Testreihe/Band 2 [dQw4w9WgXcQ].m4b"),
            to: ordner.appendingPathComponent("Die Testreihe/Zweiter Band.m4b")
        )

        let nachher = try #require(try await Bibliothek.buecher(in: ordner).first { $0.name == "Der zweite Band" })
        #expect(nachher.pfad == "Die Testreihe/Zweiter Band.m4b")
        #expect(daten.lesezeichen(für: nachher).map(\.position) == [1.5])
        #expect(daten.lesezeichen(für: nachher).map(\.notiz) == ["Hier"])
    }

    @Test("Lesezeichen überstehen einen Neustart mit SwiftData, auch nach Löschen und Bearbeiten")
    func neustartMitSwiftData() throws {
        let ablage = temporaereAblage()
        defer { wegraeumen(ablage) }
        let effi = Buch(url: URL(fileURLWithPath: "/tmp/e.m4b"), pfad: "e.m4b", originalname: "Effi Briest", dauer: 36_000)
        let am = Date(timeIntervalSince1970: 1_800_000_000)

        let vorher = Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage))
        vorher.merke(position: 900, für: effi)
        vorher.setzeLesezeichen(bei: 700, notiz: "Strand", erstellt: am, für: effi)
        let weg = vorher.setzeLesezeichen(bei: 100, erstellt: am, für: effi)
        vorher.setzeLesezeichen(bei: 300, erstellt: am, für: effi)
        vorher.loesche(weg, für: effi)
        vorher.setze(notiz: "Crampas", von: vorher.lesezeichen(für: effi)[1], für: effi)

        let nachher = Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage))
        let lesezeichen = nachher.lesezeichen(für: effi)
        #expect(lesezeichen.map(\.position) == [300, 700])
        #expect(lesezeichen.map(\.notiz) == [nil, "Crampas"])
        #expect(lesezeichen.map(\.erstellt) == [am, am])
        #expect(nachher.position(für: effi) == 900)
    }
}

/// Testpunkt 2: Die Stelle zählt, an der man das Lesezeichen angefangen hat zu setzen.
@MainActor
@Suite("Lesezeichen: Stelle beim Öffnen")
struct LesezeichenStelleTests {
    @Test("Läuft die Wiedergabe beim Notiz-Tippen weiter, gilt die Stelle vom Öffnen")
    func stelleVomOeffnen() {
        let engine = FakeEngine()
        let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        let effi = Buch(url: URL(fileURLWithPath: "/tmp/e.m4b"), pfad: "e.m4b", originalname: "Effi Briest", dauer: 600)
        steuerung.abspielen(effi)
        engine.laeuftBis(120)
        let stelle = steuerung.position
        engine.laeuftBis(140)

        steuerung.lesezeichenSetzen(bei: stelle, notiz: "Crampas")

        #expect(daten.lesezeichen(für: effi).map(\.position) == [120])
    }
}
