import Foundation
import Testing
import Kern

/// Testpunkt 3: Bibliotheksdaten merken Erscheinungsbild und Akzentfarbe der Einstellungen.
@MainActor
@Suite("Bibliotheksdaten: Erscheinungsbild und Akzentfarbe")
struct DarstellungTests {
    @Test("Ohne gespeicherte Wahl: System und Orange")
    func standard() {
        let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())
        #expect(daten.erscheinungsbild == .system)
        #expect(daten.akzentfarbe == .vorschlag(.orange))
        #expect(daten.akzentfarbe.farbwert == Farbwert(hex: "#D9531E"))
    }

    @Test("Die sechs Vorschläge in der Reihenfolge des Mockups")
    func vorschlaege() {
        #expect(Akzentvorschlag.allCases.map(\.bezeichnung) == ["Orange", "Blau", "Grün", "Violett", "Rot", "Schwarz"])
        #expect(Akzentvorschlag.allCases.map(\.farbwert.hex) == ["#D9531E", "#2F6FDB", "#3C7D5A", "#8A4FBF", "#C2364F", "#151514"])
    }

    @Test("Erscheinungsbild und Vorschlag überstehen einen Neustart mit SwiftData")
    func vorschlagNachNeustart() throws {
        let ablage = temporaereAblage()
        defer { wegraeumen(ablage) }

        let vorher = Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage))
        vorher.setze(erscheinungsbild: .dunkel)
        vorher.setze(akzentfarbe: .vorschlag(.violett))

        let nachher = Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage))
        #expect(nachher.erscheinungsbild == .dunkel)
        #expect(nachher.akzentfarbe == .vorschlag(.violett))
    }

    @Test("Eine eigene Farbe übersteht einen Neustart mit SwiftData")
    func eigeneFarbeNachNeustart() throws {
        let ablage = temporaereAblage()
        defer { wegraeumen(ablage) }

        let vorher = Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage))
        vorher.setze(erscheinungsbild: .hell)
        vorher.setze(akzentfarbe: .eigene(Farbwert(rot: 0x0E, gruen: 0x8C, blau: 0x8C)))

        let nachher = Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage))
        #expect(nachher.erscheinungsbild == .hell)
        #expect(nachher.akzentfarbe == .eigene(Farbwert(rot: 0x0E, gruen: 0x8C, blau: 0x8C)))
        #expect(nachher.akzentfarbe.farbwert.hex == "#0E8C8C")
    }

    @Test("Zurück auf System und auf einen Vorschlag übersteht ebenfalls einen Neustart")
    func zurueckNachNeustart() throws {
        let ablage = temporaereAblage()
        defer { wegraeumen(ablage) }

        let erst = Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage))
        erst.setze(erscheinungsbild: .dunkel)
        erst.setze(akzentfarbe: .eigene(Farbwert(rot: 1, gruen: 2, blau: 3)))

        let dann = Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage))
        dann.setze(erscheinungsbild: .system)
        dann.setze(akzentfarbe: .vorschlag(.blau))

        let zuletzt = Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage))
        #expect(zuletzt.erscheinungsbild == .system)
        #expect(zuletzt.akzentfarbe == .vorschlag(.blau))
    }

    @Test("Darstellung und letzter Modus liegen nebeneinander, keines überschreibt das andere")
    func nebenLetztemModus() throws {
        let ablage = temporaereAblage()
        defer { wegraeumen(ablage) }

        let vorher = Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage))
        vorher.merke(letzterModus: .hoerbuecher)
        vorher.setze(akzentfarbe: .vorschlag(.gruen))
        vorher.setze(erscheinungsbild: .dunkel)
        vorher.merke(letzterModus: .musik)

        let nachher = Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage))
        #expect(nachher.letzterModus == .musik)
        #expect(nachher.akzentfarbe == .vorschlag(.gruen))
        #expect(nachher.erscheinungsbild == .dunkel)
    }

    @Test("Eine eigene Farbe gleich einem Vorschlag gilt als dieser Vorschlag")
    func eigeneGleichVorschlag() {
        let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())
        daten.setze(akzentfarbe: .eigene(Farbwert(hex: "#2f6fdb")!))
        #expect(daten.akzentfarbe == .vorschlag(.blau))
    }

    @Test("Schwarz wird im Dunkeln hell, alle anderen Farben bleiben, wie gewählt")
    func imDunkeln() {
        #expect(Akzentfarbe.vorschlag(.schwarz).farbwert(dunkel: true).hex == "#F2F1EE")
        #expect(Akzentfarbe.vorschlag(.schwarz).farbwert(dunkel: false).hex == "#151514")
        #expect(Akzentfarbe.vorschlag(.orange).farbwert(dunkel: true).hex == "#D9531E")
        #expect(Akzentfarbe.eigene(Farbwert(hex: "#0E8C8C")!).farbwert(dunkel: true).hex == "#0E8C8C")
    }

    @Test("Auf hellen Akzentfarben steht dunkle Schrift, auf den Vorschlägen weiße")
    func schriftAufAkzent() {
        for vorschlag in Akzentvorschlag.allCases {
            #expect(!Akzentfarbe.vorschlag(vorschlag).farbwert(dunkel: false).istHell, "\(vorschlag)")
        }
        #expect(Akzentfarbe.vorschlag(.schwarz).farbwert(dunkel: true).istHell)
        #expect(Farbwert(hex: "#FFCC00")!.istHell)
        #expect(!Farbwert(hex: "#0E8C8C")!.istHell)
    }

    @Test("Farbwert aus Anteilen 0…1: gerundet und auf den sRGB-Bereich begrenzt")
    func farbwertAusAnteilen() {
        #expect(Farbwert(anteilRot: 0.5, gruen: 1.2, blau: -0.1).hex == "#80FF00")
        #expect(Farbwert(hex: "D9531E") == Farbwert(rot: 0xD9, gruen: 0x53, blau: 0x1E))
        #expect(Farbwert(hex: "#12345") == nil)
        #expect(Farbwert(hex: "#GG0000") == nil)
    }
}
