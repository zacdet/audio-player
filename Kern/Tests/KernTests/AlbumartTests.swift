import Foundation
import Testing
import Kern

/// Single oder Album (#65): Regel aus Tags und Titelnamen, deine Wahl geht vor.
@Suite("Albumart: Single oder Album")
@MainActor
struct AlbumartTests {
    private func titel(_ name: String, album: String = "Album", jahr: Int? = nil) -> Titel {
        Titel(
            url: URL(fileURLWithPath: "/Musik/\(album)/\(name).mp3"), pfad: "\(album)/\(name).mp3", name: name,
            kuenstler: "Band", album: album, jahr: jahr, dauer: 180
        )
    }

    private func album(_ namen: [String], name: String = "Album") -> Album {
        Album(name: name, kuenstler: "Band", titel: namen.map { titel($0, album: name) })
    }

    @Test("Ein Titel ist eine Single")
    func einTitel() {
        #expect(album(["Song"]).artNachRegel == .single)
    }

    @Test("Versionen desselben Songs sind eine Single")
    func versionen() {
        let versionen = album([
            "Song", "Song (Acoustic)", "Song - Live", "Song [Extended Mix]", "song feat. Gast", "Song (Remix) - Radio Edit",
        ])
        #expect(versionen.artNachRegel == .single)
    }

    @Test("Verschiedene Songs sind ein Album")
    func verschiedeneSongs() {
        #expect(album(["Song", "Anderer Song"]).artNachRegel == .album)
        #expect(album(["Song", "Songs of Love"]).artNachRegel == .album)
    }

    @Test("Albumname „… - Single“ oder „(Single)“ macht es zur Single, „- EP“ zum Album")
    func albumname() {
        #expect(album(["Eins", "Zwei"], name: "Song - Single").artNachRegel == .single)
        #expect(album(["Eins", "Zwei"], name: "Song (Single)").artNachRegel == .single)
        #expect(album(["Eins"], name: "Song - EP").artNachRegel == .album)
    }

    @Test("Der MusicBrainz-Typ aus ID3, Vorbis und iTunes geht der Namensregel vor")
    func tags() async throws {
        let ordner = Bundle.module.resourceURL!.appendingPathComponent("Fixtures/Albumart", isDirectory: true)
        let bibliothek = try await Bibliothek.musik(in: ordner)
        let arten = Dictionary(uniqueKeysWithValues: bibliothek.alben.map { ($0.name, $0.artNachRegel) })

        #expect(arten["Tag Single MP3"] == .single)
        #expect(arten["Tag Single FLAC"] == .single)
        #expect(arten["Tag Single M4A"] == .single)
        #expect(arten["Tag Album"] == .album)
    }

    @Test("Deine Wahl geht der Regel vor, bleibt gespeichert und fällt weg, wenn sie der Regel gleicht")
    func eigeneWahl() {
        let speicher = SpeicherImArbeitsspeicher()
        let daten = Bibliotheksdaten(speicher: speicher)
        let ep = album(["Eins", "Zwei"], name: "Kleine EP")
        let single = album(["Song"], name: "Song")
        #expect(daten.art(von: ep) == .album)

        daten.setze(art: .single, von: ep)
        daten.setze(art: .album, von: single)
        #expect(daten.art(von: ep) == .single)
        #expect(daten.art(von: single) == .album)
        #expect(Bibliotheksdaten(speicher: speicher).art(von: ep) == .single, "nach Neustart")

        daten.setze(art: .single, von: single)
        #expect(speicher.albumarten().count == 1, "die Wahl gleich der Regel wird nicht gemerkt")
    }

    @Test("Alben und Singles getrennt, je nach Jahr, ohne Jahr am Ende")
    func trennen() {
        let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())
        let alben = [
            Album(name: "Spät", kuenstler: "Band", titel: [titel("A", album: "Spät", jahr: 2020), titel("B", album: "Spät")]),
            Album(name: "Früh", kuenstler: "Band", titel: [titel("A", album: "Früh", jahr: 2001), titel("C", album: "Früh")]),
            Album(name: "Ohne Jahr", kuenstler: "Band", titel: [titel("D", album: "Ohne Jahr"), titel("E", album: "Ohne Jahr")]),
            album(["Hit"], name: "Hit"),
        ]
        let (nurAlben, singles) = daten.getrennt(alben, nachJahr: true)
        #expect(nurAlben.map(\.name) == ["Früh", "Spät", "Ohne Jahr"])
        #expect(singles.map(\.name) == ["Hit"])
        #expect(daten.getrennt(alben, nachJahr: false).alben.map(\.name) == ["Spät", "Früh", "Ohne Jahr"])
    }
}
