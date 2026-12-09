import Foundation
import Testing
import Kern

/// Kapitel eines Buchs: Fortschritt je Kapitel und Stand in der Kapitelliste.
@Suite("Buch: Kapitel")
struct BuchTests {
    /// Drei Kapitel: 0–100, 100–300, 300–400.
    private let buch = Buch(
        url: URL(fileURLWithPath: "/tmp/drei.m4b"), pfad: "drei.m4b", originalname: "Drei", dauer: 400,
        kapitel: [
            Kapitel(name: "Eins", beginn: 0, ende: 100),
            Kapitel(name: "Zwei", beginn: 100, ende: 300),
            Kapitel(name: "Drei", beginn: 300, ende: 400),
        ]
    )

    @Test("Gehörte Kapitel sind ganz gefüllt, das aktuelle anteilig, spätere nicht")
    func anteilJeKapitel() {
        #expect(buch.kapitel.map { $0.anteilGehoert(bei: 150) } == [1, 0.25, 0])
        #expect(buch.kapitel.map { $0.anteilGehoert(bei: 0) } == [0, 0, 0])
        #expect(buch.kapitel.map { $0.anteilGehoert(bei: 400) } == [1, 1, 1])
    }

    @Test("In der Kapitelliste: davor gehört, das an der Position aktuell, danach später")
    func standJeKapitel() {
        #expect(buch.kapitelstaende(bei: 150) == [.gehoert, .aktuell, .spaeter])
        #expect(buch.kapitelstaende(bei: 0) == [.aktuell, .spaeter, .spaeter])
        #expect(buch.kapitelstaende(bei: 400) == [.gehoert, .gehoert, .aktuell])
    }
}
