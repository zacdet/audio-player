import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
import Kern

/// Eigene Cover für Playlists: Bibliotheksdaten legen sie als Datei im Speicher der App ab, nicht in
/// den Playlistdaten (ADR 0002: Sync nur Metadaten).
@MainActor
@Suite("Bibliotheksdaten: Cover eigener Playlists")
struct PlaylistcoverTests {
    @Test("Ein gesetztes Cover lässt sich wieder lesen")
    func setzenUndLesen() throws {
        let ordner = temporaererCoverordner()
        defer { try? FileManager.default.removeItem(at: ordner) }
        let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher(), coverordner: ordner)
        let playlist = daten.legePlaylistAn(name: "Ruhig")
        #expect(daten.cover(von: playlist) == nil)

        try daten.setzeCover(bild(breite: 40, hoehe: 40), für: playlist)

        #expect(daten.cover(von: playlist) != nil)
    }

    @Test("Ein Querformat wird mittig quadratisch zugeschnitten, ein großes Bild auf 600 × 600 verkleinert")
    func quadratischUndKlein() throws {
        let ordner = temporaererCoverordner()
        defer { try? FileManager.default.removeItem(at: ordner) }
        let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher(), coverordner: ordner)
        let klein = daten.legePlaylistAn(name: "Klein")
        let gross = daten.legePlaylistAn(name: "Groß")

        try daten.setzeCover(bild(breite: 300, hoehe: 200), für: klein)
        try daten.setzeCover(bild(breite: 1600, hoehe: 1200), für: gross)

        let kleinGroesse = try #require(daten.cover(von: klein).flatMap(groesse(von:)))
        let grossGroesse = try #require(daten.cover(von: gross).flatMap(groesse(von:)))
        #expect(kleinGroesse == (200, 200))
        #expect(grossGroesse == (600, 600))
    }

    @Test("Was kein Bild ist, wird abgelehnt; ein altes Cover bleibt")
    func keinBild() throws {
        let ordner = temporaererCoverordner()
        defer { try? FileManager.default.removeItem(at: ordner) }
        let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher(), coverordner: ordner)
        let playlist = daten.legePlaylistAn(name: "Ruhig")
        try daten.setzeCover(bild(breite: 40, hoehe: 40), für: playlist)

        #expect(throws: (any Error).self) { try daten.setzeCover(Data("kein Bild".utf8), für: playlist) }
        #expect(daten.cover(von: playlist).flatMap(groesse(von:)) != nil)
    }

    @Test("Ein neues Cover ersetzt das alte; nach „Cover entfernen“ hat die Playlist keins mehr")
    func ersetzenUndEntfernen() throws {
        let ordner = temporaererCoverordner()
        defer { try? FileManager.default.removeItem(at: ordner) }
        let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher(), coverordner: ordner)
        let playlist = daten.legePlaylistAn(name: "Ruhig")
        try daten.setzeCover(bild(breite: 40, hoehe: 40, rot: 1), für: playlist)
        let altes = daten.cover(von: playlist)

        try daten.setzeCover(bild(breite: 40, hoehe: 40, rot: 0), für: playlist)
        #expect(daten.cover(von: playlist) != nil)
        #expect(daten.cover(von: playlist) != altes)

        daten.entferneCover(von: playlist)
        #expect(daten.cover(von: playlist) == nil)
    }

    @Test("Wird die Playlist gelöscht, verschwindet ihr Cover auch aus dem Ordner; andere bleiben")
    func loeschenRaeumtAuf() throws {
        let ordner = temporaererCoverordner()
        defer { try? FileManager.default.removeItem(at: ordner) }
        let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher(), coverordner: ordner)
        let weg = daten.legePlaylistAn(name: "Weg")
        let bleibt = daten.legePlaylistAn(name: "Bleibt")
        try daten.setzeCover(bild(breite: 40, hoehe: 40), für: weg)
        try daten.setzeCover(bild(breite: 40, hoehe: 40), für: bleibt)

        daten.loesche(weg)

        #expect(daten.cover(von: weg) == nil)
        #expect(daten.cover(von: bleibt) != nil)
        let dateien = try FileManager.default.contentsOfDirectory(atPath: ordner.path)
        #expect(dateien == ["\(bleibt.id.uuidString).jpg"])
    }

    @Test("Für eine schon gelöschte Playlist wird kein Cover abgelegt")
    func geloeschtePlaylist() throws {
        let ordner = temporaererCoverordner()
        defer { try? FileManager.default.removeItem(at: ordner) }
        let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher(), coverordner: ordner)
        let playlist = daten.legePlaylistAn(name: "Weg")
        daten.loesche(playlist)

        try daten.setzeCover(bild(breite: 40, hoehe: 40), für: playlist)

        #expect(daten.cover(von: playlist) == nil)
        #expect((try? FileManager.default.contentsOfDirectory(atPath: ordner.path)) ?? [] == [])
    }
}

/// Ein leerer Ordner im temporären Verzeichnis, den der Test selbst wieder entfernt.
func temporaererCoverordner() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("KernTests-Cover-\(UUID().uuidString)")
}

/// Ein einfarbiges PNG der Größe `breite` × `hoehe`, wie es die Fotoauswahl liefern könnte.
func bild(breite: Int, hoehe: Int, rot: CGFloat = 1) -> Data {
    let kontext = CGContext(
        data: nil, width: breite, height: hoehe, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    kontext.setFillColor(red: rot, green: 0.2, blue: 0.2, alpha: 1)
    kontext.fill(CGRect(x: 0, y: 0, width: breite, height: hoehe))
    let daten = NSMutableData()
    let ziel = CGImageDestinationCreateWithData(daten, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(ziel, kontext.makeImage()!, nil)
    CGImageDestinationFinalize(ziel)
    return daten as Data
}

/// Breite und Höhe der Bilddaten in Pixeln.
func groesse(von daten: Data) -> (breite: Int, hoehe: Int)? {
    guard let quelle = CGImageSourceCreateWithData(daten as CFData, nil),
          let bild = CGImageSourceCreateImageAtIndex(quelle, 0, nil) else { return nil }
    return (bild.width, bild.height)
}
