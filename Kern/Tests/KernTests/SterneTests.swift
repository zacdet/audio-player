import Foundation
import Testing
import Kern

/// Sterne für Alben und Hörbücher (#88): 0,5 bis 5 in halben Schritten.
@Suite("Sterne")
@MainActor
struct SterneTests {
    private let effi = Buch(url: URL(fileURLWithPath: "/tmp/e.m4b"), pfad: "e.m4b", originalname: "Effi Briest", dauer: 36_000)

    private var meddle: Album {
        let titel = Titel(
            url: URL(fileURLWithPath: "/Musik/Meddle/1.mp3"), pfad: "Meddle/1.mp3", name: "Echoes",
            kuenstler: "Pink Floyd", album: "Meddle", dauer: 60
        )
        return Album(name: "Meddle", kuenstler: "Pink Floyd", titel: [titel])
    }

    @Test("Nur halbe Schritte von 0,5 bis 5")
    func werte() {
        #expect(Sterne(halbe: 0) == nil)
        #expect(Sterne(halbe: 11) == nil)
        #expect(Sterne(halbe: 9)?.wert == 4.5)
        #expect(Sterne(halbe: 9)?.text == "4,5")
        #expect(Sterne(halbe: 8)?.text == "4")
        #expect(Sterne(wert: 3.4)?.halbe == 7, "gerundet auf halbe Sterne")
        #expect(Sterne(wert: 0.1) == nil)
    }

    @Test("Antippen eines Sterns: linke Hälfte halb, rechte ganz; derselbe Wert noch einmal löscht")
    func antippen() {
        #expect(Sterne.nachTipp(stern: 4, rechteHaelfte: false, bisher: nil)?.halbe == 7)
        #expect(Sterne.nachTipp(stern: 4, rechteHaelfte: true, bisher: nil)?.halbe == 8)
        #expect(Sterne.nachTipp(stern: 4, rechteHaelfte: true, bisher: Sterne(halbe: 8)) == nil)
        #expect(Sterne.nachTipp(stern: 1, rechteHaelfte: false, bisher: Sterne(halbe: 8))?.halbe == 1)
    }

    @Test("Bücher und Alben behalten ihre Sterne über einen Neustart mit SwiftData")
    func nachNeustart() throws {
        let ablage = temporaereAblage()
        defer { wegraeumen(ablage) }

        let vorher = Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage))
        vorher.merke(position: 900, für: effi)
        vorher.setze(sterne: Sterne(halbe: 9), von: effi)
        vorher.setze(sterne: Sterne(halbe: 5), von: meddle)

        let nachher = Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage))
        #expect(nachher.sterne(von: effi)?.halbe == 9)
        #expect(nachher.position(für: effi) == 900, "andere Buchdaten bleiben")
        #expect(nachher.sterne(von: meddle)?.halbe == 5)

        nachher.setze(sterne: nil, von: effi)
        nachher.setze(sterne: nil, von: meddle)
        let geloescht = Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage))
        #expect(geloescht.sterne(von: effi) == nil)
        #expect(geloescht.sterne(von: meddle) == nil)
    }

    @Test("Album-Sterne hängen an Albumkünstler und Name, ohne Groß-/Kleinschreibung")
    func albumKennung() {
        let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())
        daten.setze(sterne: Sterne(halbe: 10), von: meddle)
        let anders = Album(name: "meddle", kuenstler: "PINK FLOYD", titel: meddle.titel)
        #expect(daten.sterne(von: anders)?.halbe == 10)
    }
}
