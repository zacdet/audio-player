import Foundation
import Testing
import Kern

/// Alben mehrerer Albumkünstler („A & B“, „A; B“) stehen bei jedem beteiligten Künstler.
@Suite("Gemeinschaftsalben")
struct GemeinschaftsalbenTests {
    private func titel(_ name: String, kuenstler: String, albumkuenstler: String? = nil, album: String) -> Titel {
        Titel(
            url: URL(fileURLWithPath: "/Musik/\(album)/\(name).mp3"), pfad: "\(album)/\(name).mp3", name: name,
            kuenstler: kuenstler, albumkuenstler: albumkuenstler, album: album, dauer: 60
        )
    }

    private func alben(_ musik: Musikbibliothek, von name: String) -> [String]? {
        musik.kuenstler.first { $0.name == name }?.alben.map(\.name).sorted()
    }

    @Test("„A & B“ steht unter A und B, wenn A ein eigenes Album hat; „A & B“ ist kein eigener Künstler")
    func zerlegtWennTeilBekannt() {
        let musik = Musikbibliothek(titel: [
            titel("Solo", kuenstler: "Tom Mac", album: "Allein"),
            titel("Duett", kuenstler: "Tom Mac & Adam Cal", album: "Zusammen"),
            titel("Trio", kuenstler: "Tom Mac, Nova Rock & Brand Hart", album: "Zu dritt"),
        ])

        #expect(musik.kuenstler.map(\.name) == ["Adam Cal", "Brand Hart", "Nova Rock", "Tom Mac"])
        #expect(alben(musik, von: "Tom Mac") == ["Allein", "Zu dritt", "Zusammen"])
        #expect(alben(musik, von: "Adam Cal") == ["Zusammen"])
        #expect(alben(musik, von: "Nova Rock") == ["Zu dritt"])
        // Das Album selbst behält den vollen Namen.
        #expect(musik.alben.first { $0.name == "Zusammen" }?.kuenstler == "Tom Mac & Adam Cal")
    }

    @Test("Bandnamen mit „&“ bleiben ganz, wenn kein Teil ein eigenes Album hat")
    func bandBleibtGanz() {
        let musik = Musikbibliothek(titel: [
            titel("Lied", kuenstler: "Angus & Julia Stone", album: "Platte"),
            titel("Lied", kuenstler: "Swiss & Die Andern", album: "Anders"),
        ])

        #expect(musik.kuenstler.map(\.name) == ["Angus & Julia Stone", "Swiss & Die Andern"])
    }

    @Test("„;“ trennt immer, auch ohne eigenes Album eines Teils")
    func semikolonTrenntImmer() {
        let musik = Musikbibliothek(titel: [
            titel("Lied", kuenstler: "Serj T", albumkuenstler: "Serj T; Serart", album: "Projekt"),
        ])

        #expect(musik.kuenstler.map(\.name) == ["Serart", "Serj T"])
        #expect(alben(musik, von: "Serart") == ["Projekt"])
    }

    @Test("Ein Teil nach „;“ zählt als bekannt: „Serj T & Gast“ zerfällt, auch ohne Album nur von „Serj T“")
    func semikolonTeilIstBekannt() {
        let musik = Musikbibliothek(titel: [
            titel("Lied", kuenstler: "Serj T", albumkuenstler: "Serj T; Serart", album: "Projekt"),
            titel("Duett", kuenstler: "Serj T & Gast", album: "Zu zweit"),
        ])

        #expect(alben(musik, von: "Serj T") == ["Projekt", "Zu zweit"])
        #expect(alben(musik, von: "Gast") == ["Zu zweit"])
    }

    @Test("Gehe zu Künstler bei „A feat. B“ findet B, wenn nur B Alben hat")
    func geheZuBeiFeat() {
        let gast = titel("Gast", kuenstler: "Neue Stimme feat. Eminem", albumkuenstler: "Verschiedene", album: "Charts")
        let musik = Musikbibliothek(titel: [gast, titel("Solo", kuenstler: "Eminem", album: "Allein")])

        #expect(musik.kuenstler(von: gast)?.name == "Eminem")
    }

    @Test("Gehe zu Künstler bei „A, B“: der erste Teil, der ein Künstler der Bibliothek ist")
    func geheZuBeiMehrerenKuenstlern() {
        let gast = titel("Gast", kuenstler: "Gastsängerin, Eminem", albumkuenstler: "Verschiedene", album: "Charts")
        let musik = Musikbibliothek(titel: [gast, titel("Solo", kuenstler: "Eminem", album: "Allein")])

        #expect(musik.kuenstler(von: gast)?.name == "Eminem")
    }
}
