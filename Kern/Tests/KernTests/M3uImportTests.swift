import Foundation
import Testing
import Kern

/// Testpunkt 3: `.m3u`-Import. Einträge werden in der vorhandenen Bibliothek gefunden (relativer Pfad,
/// sonst Dateiname); es werden keine Audiodateien kopiert, und das Ergebnis ist eine normale Playlist.
@MainActor
@Suite("Bibliotheksdaten: m3u-Import")
struct M3uImportTests {
    private var fixtureMusik: URL {
        Bundle.module.resourceURL!.appendingPathComponent("Fixtures/Quellordner/Musik", isDirectory: true)
    }

    private func temporaererOrdner() throws -> URL {
        let ordner = FileManager.default.temporaryDirectory
            .appendingPathComponent("KernTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        return ordner
    }

    /// Legt `text` als Datei `name` in einen eigenen temporären Ordner.
    private func m3u(_ text: String, name: String = "Autofahrt.m3u", kodierung: String.Encoding = .utf8) throws -> URL {
        let datei = try temporaererOrdner().appendingPathComponent(name)
        try #require(text.data(using: kodierung)).write(to: datei)
        return datei
    }

    private func titel(_ pfad: String, name: String) -> Titel {
        Titel(url: URL(fileURLWithPath: "/tmp/\(pfad)"), pfad: pfad, name: name, kuenstler: "Band", album: "Album", dauer: 200)
    }

    @Test("Relative Pfade werden gefunden, in der Reihenfolge der Datei; Kommentare und Leerzeilen zählen nicht")
    func relativePfade() async throws {
        let musik = try await Bibliothek.musik(in: fixtureMusik)
        let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())
        let datei = try m3u(
            "#EXTM3U\r\n#EXTINF:2,Testband - Zweiter Titel\r\nTestalbum/02 Zweiter Titel.mp3\r\n\r\n"
                + "./Doppelalbum/a.m4a\r\n../Musik/Testalbum/01 Erster Titel.mp3\r\n"
        )

        let ergebnis = try daten.importiere(m3u: datei, aus: musik.titel)

        #expect(ergebnis.playlist.name == "Autofahrt")
        #expect(ergebnis.playlist.ausM3u)
        #expect(ergebnis.nichtGefunden.isEmpty)
        #expect(daten.titel(in: ergebnis.playlist, aus: musik.titel).map(\.name) == ["Zweiter Titel", "Drei", "Erster Titel"])
        #expect(daten.playlists.map(\.name) == ["Autofahrt"])
    }

    @Test("Absolute Mac-Pfade: nur der Dateiname passt, der Titel wird trotzdem gefunden")
    func absoluteMacPfade() async throws {
        let musik = try await Bibliothek.musik(in: fixtureMusik)
        let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())
        let datei = try m3u(
            "/Users/jemand/Music/Sammlung/Irgendein Album/02 Zweiter Titel.mp3\n"
                + "file:///Users/jemand/Music/Sammlung/Andere%20Platte/c.m4a\n"
        )

        let ergebnis = try daten.importiere(m3u: datei, aus: musik.titel)

        #expect(ergebnis.nichtGefunden.isEmpty)
        #expect(daten.titel(in: ergebnis.playlist, aus: musik.titel).map(\.pfad) == ["Testalbum/02 Zweiter Titel.mp3", "Doppelalbum/c.m4a"])
    }

    @Test("Nicht gefundene Einträge werden genannt, wie sie in der Datei stehen; die gefundenen kommen trotzdem")
    func nichtGefunden() async throws {
        let musik = try await Bibliothek.musik(in: fixtureMusik)
        let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())
        let datei = try m3u(
            "Testalbum/01 Erster Titel.mp3\nC:\\Musik\\Fehlt\\gibt es nicht.mp3\n/Users/jemand/Music/auch weg.flac\n"
        )

        let ergebnis = try daten.importiere(m3u: datei, aus: musik.titel)

        #expect(ergebnis.nichtGefunden == ["C:\\Musik\\Fehlt\\gibt es nicht.mp3", "/Users/jemand/Music/auch weg.flac"])
        #expect(daten.titel(in: ergebnis.playlist, aus: musik.titel).map(\.name) == ["Erster Titel"])
    }

    @Test("Gleicher Dateiname in zwei Ordnern: der Titel, dessen Ordner im Pfad steht")
    func gleicherDateiname() throws {
        let alle = [titel("Erstes Album/01.mp3", name: "Eins aus dem ersten"), titel("Zweites Album/01.mp3", name: "Eins aus dem zweiten")]
        let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())
        let datei = try m3u("/Users/jemand/Music/Zweites Album/01.mp3\nErstes Album/01.mp3\n")

        let ergebnis = try daten.importiere(m3u: datei, aus: alle)

        #expect(daten.titel(in: ergebnis.playlist, aus: alle).map(\.name) == ["Eins aus dem zweiten", "Eins aus dem ersten"])
    }

    @Test("Mehrdeutig: passt nur der Dateiname und gibt es ihn mehrfach, zählt der Eintrag als nicht gefunden")
    func mehrdeutigerDateiname() throws {
        let alle = [titel("Erstes Album/01.mp3", name: "Eins aus dem ersten"), titel("Zweites Album/01.mp3", name: "Eins aus dem zweiten")]
        let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())
        let datei = try m3u("/Users/jemand/Music/Drittes Album/01.mp3\n")

        let ergebnis = try daten.importiere(m3u: datei, aus: alle)

        #expect(daten.titel(in: ergebnis.playlist, aus: alle).isEmpty)
        #expect(ergebnis.nichtGefunden == ["/Users/jemand/Music/Drittes Album/01.mp3"])
    }

    @Test("Umlaute passen, ob zerlegt (wie auf dem Mac) oder nicht, und ohne Rücksicht auf Groß- und Kleinschreibung")
    func umlaute() throws {
        let alle = [titel("Märchen/Öde Straße.mp3", name: "Öde Straße")]
        let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())
        let datei = try m3u("/Users/jemand/Music/Ma\u{0308}rchen/o\u{0308}de Stra\u{00DF}e.mp3\n")

        let ergebnis = try daten.importiere(m3u: datei, aus: alle)

        #expect(ergebnis.nichtGefunden.isEmpty)
        #expect(daten.titel(in: ergebnis.playlist, aus: alle).map(\.name) == ["Öde Straße"])
    }

    @Test("Eine .m3u in Latin-1 wird gelesen; .m3u8 ist UTF-8")
    func kodierung() throws {
        let alle = [titel("Märchen/Öde Straße.mp3", name: "Öde Straße")]
        let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())

        let latin = try daten.importiere(m3u: try m3u("Märchen/Öde Straße.mp3\n", name: "Alt.m3u", kodierung: .isoLatin1), aus: alle)
        let utf8 = try daten.importiere(m3u: try m3u("\u{FEFF}Märchen/Öde Straße.mp3\n", name: "Neu.m3u8"), aus: alle)

        #expect(latin.nichtGefunden.isEmpty)
        #expect(utf8.nichtGefunden.isEmpty)
        #expect(utf8.playlist.name == "Neu")
    }

    @Test("Ein Titel, der mehrmals in der Datei steht, kommt einmal in die Playlist")
    func doppelt() async throws {
        let musik = try await Bibliothek.musik(in: fixtureMusik)
        let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())
        let datei = try m3u("Testalbum/01 Erster Titel.mp3\nDoppelalbum/a.m4a\n/irgendwo/01 Erster Titel.mp3\n")

        let ergebnis = try daten.importiere(m3u: datei, aus: musik.titel)

        #expect(ergebnis.nichtGefunden.isEmpty)
        #expect(daten.titel(in: ergebnis.playlist, aus: musik.titel).map(\.name) == ["Erster Titel", "Drei"])
    }

    @Test("Der Import kopiert nichts: im Quellordner entsteht keine Datei")
    func keineKopie() async throws {
        let ordner = try temporaererOrdner().appendingPathComponent("Musik", isDirectory: true)
        try FileManager.default.copyItem(at: fixtureMusik, to: ordner)
        defer { try? FileManager.default.removeItem(at: ordner.deletingLastPathComponent()) }
        let vorher = try inhalt(von: ordner)
        let musik = try await Bibliothek.musik(in: ordner)
        let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())

        let ergebnis = try daten.importiere(m3u: try m3u("Testalbum/01 Erster Titel.mp3\nDoppelalbum/d.flac\n"), aus: musik.titel)

        #expect(daten.titel(in: ergebnis.playlist, aus: musik.titel).count == 2)
        #expect(try inhalt(von: ordner) == vorher)
    }

    /// Alle Dateien und Ordner unter `ordner`, als relative Pfade.
    private func inhalt(von ordner: URL) throws -> Set<String> {
        let pfade = try #require(FileManager.default.subpathsOfDirectory(atPath: ordner.path) as [String]?)
        #expect(!pfade.isEmpty)
        return Set(pfade)
    }
}
