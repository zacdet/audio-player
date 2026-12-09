import Foundation
import Testing
import Kern

/// Testpunkt 3: Bibliotheksdaten. Eigene Playlists hängen an der Titelkennung, nicht am Pfad.
@MainActor
@Suite("Bibliotheksdaten: eigene Playlists")
struct PlaylistTests {
    private func titel(_ name: String, nummer: Int = 1, pfad: String? = nil) -> Titel {
        let pfad = pfad ?? "Album/\(name).mp3"
        return Titel(
            url: URL(fileURLWithPath: "/tmp/\(pfad)"), pfad: pfad, name: name, kuenstler: "Band", album: "Album",
            titelnummer: nummer, dauer: 200
        )
    }

    @Test("Eine neue Playlist ist leer; hinzugefügte Titel stehen in der Reihenfolge des Hinzufügens darin")
    func anlegenUndHinzufuegen() {
        let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())
        let alle = ["Anton", "Berta", "Cäsar"].enumerated().map { titel($1, nummer: $0 + 1) }

        let playlist = daten.legePlaylistAn(name: "Zum Arbeiten")
        #expect(daten.playlists.map(\.name) == ["Zum Arbeiten"])
        #expect(daten.titel(in: playlist, aus: alle).isEmpty)

        daten.fuegeHinzu(alle[2], zu: playlist)
        daten.fuegeHinzu(alle[0], zu: playlist)
        #expect(daten.titel(in: playlist, aus: alle).map(\.name) == ["Cäsar", "Anton"])
    }

    @Test("Ein Titel steht höchstens einmal in einer Playlist")
    func keineDoppelten() {
        let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())
        let anton = titel("Anton")
        let playlist = daten.legePlaylistAn(name: "Ruhig")

        #expect(daten.fuegeHinzu(anton, zu: playlist))
        #expect(daten.enthaelt(playlist, anton))
        #expect(!daten.fuegeHinzu(anton, zu: playlist))
        #expect(daten.titel(in: playlist, aus: [anton]).map(\.name) == ["Anton"])
    }

    @Test("Sortieren: die Titel stehen danach in der neuen Reihenfolge")
    func sortieren() {
        let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())
        let alle = ["Anton", "Berta", "Cäsar"].enumerated().map { titel($1, nummer: $0 + 1) }
        let playlist = daten.legePlaylistAn(name: "Ruhig", titel: alle)

        let zeilen = daten.zeilen(in: playlist, aus: alle)
        daten.ordne(playlist, neu: [zeilen[2].eintrag, zeilen[0].eintrag, zeilen[1].eintrag])
        #expect(daten.titel(in: playlist, aus: alle).map(\.name) == ["Cäsar", "Anton", "Berta"])

        daten.entferne(zeilen[0].eintrag, aus: playlist)
        #expect(daten.titel(in: playlist, aus: alle).map(\.name) == ["Cäsar", "Berta"])
    }

    @Test("Fehlt die Datei eines Eintrags gerade, bleibt er beim Sortieren an seinem Platz und kommt zurück")
    func fehlenderEintragBleibt() {
        let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())
        let alle = ["Anton", "Berta", "Cäsar"].enumerated().map { titel($1, nummer: $0 + 1) }
        let playlist = daten.legePlaylistAn(name: "Ruhig", titel: alle)

        // Berta fehlt gerade in der Bibliothek.
        let ohneBerta = [alle[0], alle[2]]
        let zeilen = daten.zeilen(in: playlist, aus: ohneBerta)
        #expect(zeilen.map(\.titel.name) == ["Anton", "Cäsar"])
        daten.ordne(playlist, neu: [zeilen[1].eintrag, zeilen[0].eintrag])

        #expect(daten.titel(in: playlist, aus: alle).map(\.name) == ["Cäsar", "Berta", "Anton"])
    }

    @Test("Playlists stehen nach Name; umbenannt behält eine Playlist ihre Titel, gelöscht ist sie weg")
    func umbenennenUndLoeschen() {
        let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())
        let anton = titel("Anton")
        let zug = daten.legePlaylistAn(name: "Zugfahrt", titel: [anton])
        let arbeit = daten.legePlaylistAn(name: "  Arbeit ")
        let leer = daten.legePlaylistAn(name: "")
        #expect(daten.playlists.map(\.name) == ["Arbeit", "Neue Playlist", "Zugfahrt"])

        daten.benenne(zug, um: "Autofahrt")
        daten.benenne(arbeit, um: "   ")
        #expect(daten.playlists.map(\.name) == ["Arbeit", "Autofahrt", "Neue Playlist"])
        #expect(daten.titel(in: zug, aus: [anton]).map(\.name) == ["Anton"])

        daten.loesche(leer)
        #expect(daten.playlists.map(\.name) == ["Arbeit", "Autofahrt"])
        #expect(!daten.fuegeHinzu(anton, zu: leer))
        #expect(daten.playlists.map(\.name) == ["Arbeit", "Autofahrt"])
    }

    @Test("Playlists und ihre Reihenfolge überstehen Umbenennen und Verschieben der Datei und einen Neustart mit SwiftData")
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
        let playlist = daten.legePlaylistAn(name: "Autofahrt")
        for name in ["Zweiter Titel", "Eins", "Erster Titel"] {
            daten.fuegeHinzu(try #require(vorher.titel.first { $0.name == name }), zu: playlist)
        }
        let zeilen = daten.zeilen(in: playlist, aus: vorher.titel)
        daten.ordne(playlist, neu: [zeilen[1].eintrag, zeilen[0].eintrag, zeilen[2].eintrag])
        daten.loesche(daten.legePlaylistAn(name: "Gelöscht"))

        try FileManager.default.createDirectory(at: ordner.appendingPathComponent("Woanders"), withIntermediateDirectories: true)
        try FileManager.default.moveItem(
            at: ordner.appendingPathComponent("Testalbum/02 Zweiter Titel.mp3"),
            to: ordner.appendingPathComponent("Woanders/umbenannt.mp3")
        )

        // Frisch geöffnete Ablage und neu eingelesener Ordner, wie nach einem Neustart der App.
        let nachher = try await Bibliothek.musik(in: ordner)
        let neu = Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage))
        let wieder = try #require(neu.playlists.first)
        #expect(neu.playlists.map(\.name) == ["Autofahrt"])
        let titel = neu.titel(in: wieder, aus: nachher.titel)
        #expect(titel.map(\.name) == ["Eins", "Zweiter Titel", "Erster Titel"])
        #expect(titel.map(\.pfad)[1] == "Woanders/umbenannt.mp3")
    }
}
