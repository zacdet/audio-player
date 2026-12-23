import Foundation
import Testing
import Kern

/// „Gehe zu Künstler“ und „Gehe zu Album“: Welcher Künstler und welches Album gehören zu einem Titel?
@Suite("Gehe zu Künstler und Album")
struct GeheZuTests {
    private func titel(
        _ name: String, kuenstler: String = Titel.unbekannt, albumkuenstler: String? = nil,
        album: String = Titel.unbekannt
    ) -> Titel {
        Titel(
            url: URL(fileURLWithPath: "/Musik/\(album)/\(name).mp3"), pfad: "\(album)/\(name).mp3", name: name,
            kuenstler: kuenstler, albumkuenstler: albumkuenstler, album: album, dauer: 60
        )
    }

    @Test("Der Künstler des Titels, auch bei anderer Schreibweise")
    func kuenstlerDesTitels() throws {
        let eins = titel("Eins", kuenstler: "Testband", album: "Testalbum")
        let musik = Musikbibliothek(titel: [eins, titel("Zwei", kuenstler: "Andere", album: "B")])

        let gefunden = try #require(musik.kuenstler(von: titel("Eins", kuenstler: "testband ", album: "Testalbum")))
        #expect(gefunden.name == "Testband")
        #expect(musik.kuenstler(von: eins)?.name == "Testband")
    }

    @Test("Gastkünstler eines Albums: der Künstler, wenn er eigene Alben hat")
    func gastMitEigenemAlbum() {
        let gast = titel("Gast", kuenstler: "Gastsängerin", albumkuenstler: "Testband", album: "Testalbum")
        let eigenes = titel("Solo", kuenstler: "Gastsängerin", album: "Solo")
        let musik = Musikbibliothek(titel: [gast, eigenes])

        #expect(musik.kuenstler(von: gast)?.name == "Gastsängerin")
    }

    @Test("Künstler ohne eigenes Album: der Albumkünstler")
    func gastOhneEigenesAlbum() {
        let gast = titel("Gast", kuenstler: "Gastsängerin", albumkuenstler: "Verschiedene", album: "Kompilation")
        let musik = Musikbibliothek(titel: [gast])

        #expect(musik.kuenstler(von: gast)?.name == "Verschiedene")
    }

    @Test("Künstler „Unbekannt“: kein Ziel, auch wenn es einen Albumkünstler gibt")
    func unbekannt() {
        let ohne = titel("Ohne")
        let mitAlbumkuenstler = titel("Mit", albumkuenstler: "Verschiedene", album: "Kompilation")
        let musik = Musikbibliothek(titel: [ohne, mitAlbumkuenstler])

        #expect(musik.kuenstler(von: ohne) == nil)
        #expect(musik.kuenstler(von: mitAlbumkuenstler) == nil)
    }

    @Test("Albumkünstler „Unbekannt“ ist kein Ersatzziel")
    func albumkuenstlerUnbekannt() {
        let gast = titel("Gast", kuenstler: "Gastsängerin", albumkuenstler: Titel.unbekannt, album: "Lose")
        let musik = Musikbibliothek(titel: [gast])

        #expect(musik.kuenstler(von: gast) == nil)
    }

    @Test("Titel nicht mehr in der Bibliothek: kein Ziel")
    func geloescht() {
        let musik = Musikbibliothek(titel: [titel("Eins", kuenstler: "Testband", album: "Testalbum")])

        #expect(musik.kuenstler(von: titel("Weg", kuenstler: "Weg", album: "Weg")) == nil)
        #expect(musik.album(von: titel("Weg", kuenstler: "Weg", album: "Weg")) == nil)
    }

    @Test("Das Album des Titels, unter dem Albumkünstler")
    func album() throws {
        let gast = titel("Gast", kuenstler: "Gastsängerin", albumkuenstler: "Testband", album: "Testalbum")
        let eins = titel("Eins", kuenstler: "Testband", album: "Testalbum")
        let gleichnamig = titel("Fremd", kuenstler: "Andere", album: "Testalbum")
        let musik = Musikbibliothek(titel: [gast, eins, gleichnamig])

        let gefunden = try #require(musik.album(von: gast))
        #expect(gefunden.kuenstler == "Testband")
        #expect(gefunden.titel.map(\.name).sorted() == ["Eins", "Gast"])
        #expect(musik.album(von: gleichnamig)?.kuenstler == "Andere")
    }

    @Test("Album ohne Tag („Unbekannt“) ist trotzdem ein Ziel")
    func albumUnbekannt() {
        let lose = titel("Lose")
        let musik = Musikbibliothek(titel: [lose])

        #expect(musik.album(von: lose)?.name == Titel.unbekannt)
    }

    @Test("Vom Album zum Künstler, auch bei mehreren; bei „Unbekannt“ nirgendwohin")
    func vomAlbumZumKuenstler() throws {
        let musik = Musikbibliothek(titel: [
            titel("Eins", kuenstler: "Testband", album: "Testalbum"),
            titel("Zwei", kuenstler: Titel.unbekannt, album: "Ohne"),
        ])
        let testalbum = try #require(musik.alben.first { $0.name == "Testalbum" })
        let ohne = try #require(musik.alben.first { $0.name == "Ohne" })
        #expect(musik.kuenstler(von: testalbum)?.name == "Testband")
        #expect(musik.kuenstler(von: ohne) == nil)
        #expect(musik.kuenstler(von: Album(name: "Neu", kuenstler: "Testband, Gast", titel: []))?.name == "Testband")
    }
}
