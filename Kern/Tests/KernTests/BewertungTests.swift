import Foundation
import Testing
import Kern

/// Testpunkt 3: Bibliotheksdaten. Die Bewertung hängt an der Titelkennung, nicht am Pfad.
@MainActor
@Suite("Bibliotheksdaten: Bewertung")
struct BewertungTests {
    private func titel(_ name: String, dauer: TimeInterval = 200, pfad: String? = nil) -> Titel {
        let pfad = pfad ?? "Album/\(name).mp3"
        return Titel(
            url: URL(fileURLWithPath: "/tmp/\(pfad)"), pfad: pfad, name: name, kuenstler: "Band", album: "Album",
            titelnummer: 1, dauer: dauer
        )
    }

    @Test("Ohne Bewertung ist ein Titel neutral; gesetzt gilt sie, aufgehoben ist er wieder neutral")
    func setzenUndAufheben() {
        let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())
        let eins = titel("Eins")
        #expect(daten.bewertung(für: eins) == nil)

        daten.setzeBewertung(.gefaelltMir, für: eins)
        #expect(daten.bewertung(für: eins) == .gefaelltMir)

        daten.setzeBewertung(.gefaelltMirNicht, für: eins)
        #expect(daten.bewertung(für: eins) == .gefaelltMirNicht)

        daten.setzeBewertung(nil, für: eins)
        #expect(daten.bewertung(für: eins) == nil)
    }

    @Test("Die Bewertung übersteht Umbenennen und Verschieben der Datei und einen Neustart mit SwiftData")
    func umbenennenUndNeustart() async throws {
        let musik = Bundle.module.resourceURL!.appendingPathComponent("Fixtures/Quellordner/Musik", isDirectory: true)
        let ordner = FileManager.default.temporaryDirectory
            .appendingPathComponent("KernTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.copyItem(at: musik, to: ordner)
        defer { try? FileManager.default.removeItem(at: ordner) }
        let ablage = temporaereAblage()
        defer { wegraeumen(ablage) }

        let vorher = try await Bibliothek.musik(in: ordner)
        let daten = Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage))
        daten.setzeBewertung(.gefaelltMirNicht, für: try #require(vorher.titel.first { $0.name == "Zweiter Titel" }))
        daten.setzeBewertung(.gefaelltMir, für: try #require(vorher.titel.first { $0.name == "Eins" }))

        try FileManager.default.createDirectory(at: ordner.appendingPathComponent("Woanders"), withIntermediateDirectories: true)
        try FileManager.default.moveItem(
            at: ordner.appendingPathComponent("Testalbum/02 Zweiter Titel.mp3"),
            to: ordner.appendingPathComponent("Woanders/umbenannt.mp3")
        )

        // Frisch geöffnete Ablage und neu eingelesener Ordner, wie nach einem Neustart der App.
        let nachher = try await Bibliothek.musik(in: ordner)
        let neu = Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage))
        let zweiter = try #require(nachher.titel.first { $0.name == "Zweiter Titel" })
        #expect(zweiter.pfad == "Woanders/umbenannt.mp3")
        #expect(neu.bewertung(für: zweiter) == .gefaelltMirNicht)
        #expect(neu.bewertung(für: try #require(nachher.titel.first { $0.name == "Eins" })) == .gefaelltMir)
        #expect(neu.bewertung(für: try #require(nachher.titel.first { $0.name == "Erster Titel" })) == nil)
    }

    @Test("Automatische Playlists: die Titel mit der Bewertung, in der Reihenfolge der Bibliothek")
    func automatischePlaylists() {
        let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())
        let alle = ["Anton", "Berta", "Cäsar", "Dora"].map { titel($0) }
        daten.setzeBewertung(.gefaelltMir, für: alle[2])
        daten.setzeBewertung(.gefaelltMirNicht, für: alle[1])
        daten.setzeBewertung(.gefaelltMir, für: alle[0])

        #expect(daten.titel(mit: .gefaelltMir, aus: alle).map(\.name) == ["Anton", "Cäsar"])
        #expect(daten.titel(mit: .gefaelltMirNicht, aus: alle).map(\.name) == ["Berta"])

        daten.setzeBewertung(nil, für: alle[0])
        #expect(daten.titel(mit: .gefaelltMir, aus: alle).map(\.name) == ["Cäsar"])
    }
}
