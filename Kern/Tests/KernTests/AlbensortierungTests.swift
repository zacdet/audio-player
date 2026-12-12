import Foundation
import Testing
import Kern

@Suite("Alben sortieren: A–Z, Interpret, Jahr")
struct AlbensortierungTests {
    private func album(_ name: String, _ kuenstler: String, _ jahr: Int?) -> Album {
        let titel = Titel(
            url: URL(fileURLWithPath: "/Musik/\(name)/1.mp3"), pfad: "\(name)/1.mp3", name: "Eins",
            kuenstler: kuenstler, album: name, jahr: jahr, dauer: 60
        )
        return Album(name: name, kuenstler: kuenstler, titel: [titel])
    }

    private var alben: [Album] {
        [
            album("Meddle", "Pink Floyd", 1971),
            album("Animals", "Pink Floyd", 1977),
            album("Ohne", "Abba", nil),
            album("Arrival", "Abba", 1976),
            album("Zebra", "Zappa", 1971),
        ]
    }

    @Test("A–Z nach Name")
    func name() {
        #expect(Albensortierung.name.sortiert(alben).map(\.name) == ["Animals", "Arrival", "Meddle", "Ohne", "Zebra"])
    }

    @Test("Interpret, darin älteste zuerst, ohne Jahr am Ende")
    func interpret() {
        #expect(Albensortierung.interpret.sortiert(alben).map(\.name) == ["Arrival", "Ohne", "Meddle", "Animals", "Zebra"])
    }

    @Test("Jahr in beide Richtungen, gleiches Jahr nach Name, ohne Jahr am Ende")
    func jahr() {
        #expect(Albensortierung.jahrAufsteigend.sortiert(alben).map(\.name) == ["Meddle", "Zebra", "Arrival", "Animals", "Ohne"])
        #expect(Albensortierung.jahrAbsteigend.sortiert(alben).map(\.name) == ["Animals", "Arrival", "Meddle", "Zebra", "Ohne"])
    }
}
