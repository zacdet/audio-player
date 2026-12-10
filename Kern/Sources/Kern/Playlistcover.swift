import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Die Cover eigener Playlists als Dateien `<id>.jpg` in einem Ordner im Speicher der App. Sie
/// gehören nicht zu den Playlistdaten, damit der spätere Sync klein bleibt (ADR 0002).
final class Playlistcover {
    let ordner: URL
    /// Schon gelesene Cover (nil: keins), damit Ansichten die Datei nicht bei jeder Änderung der
    /// Bibliotheksdaten neu lesen, etwa wenn beim Hören alle paar Sekunden die Position gemerkt wird.
    private var gelesen: [UUID: Data?] = [:]

    init(ordner: URL) {
        self.ordner = ordner
    }
    /// Kantenlänge eines Covers in Pixeln höchstens; kleinere Bilder bleiben so klein.
    static let kante = 600

    enum Fehler: Error {
        case keinBild
    }

    func daten(für id: UUID) -> Data? {
        if let bekannt = gelesen[id] { return bekannt }
        let daten = try? Data(contentsOf: datei(für: id))
        gelesen[id] = .some(daten)
        return daten
    }

    /// Schneidet das Bild mittig quadratisch zu, verkleinert es und legt es als JPEG ab.
    func lege(_ bild: Data, für id: UUID) throws {
        let jpeg = try Self.quadratischesJPEG(aus: bild)
        try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        try jpeg.write(to: datei(für: id), options: .atomic)
        gelesen[id] = jpeg
    }

    /// Fehlt die Datei schon, ist das kein Fehler.
    func entferne(für id: UUID) {
        try? FileManager.default.removeItem(at: datei(für: id))
        gelesen[id] = .some(nil)
    }

    private func datei(für id: UUID) -> URL {
        ordner.appendingPathComponent("\(id.uuidString).jpg")
    }

    /// Liest jedes Format, das ImageIO kennt (auch HEIC aus der Fotoauswahl), dreht nach der
    /// EXIF-Ausrichtung und gibt ein JPEG von höchstens `kante` × `kante` zurück.
    private static func quadratischesJPEG(aus daten: Data) throws -> Data {
        guard let quelle = CGImageSourceCreateWithData(daten as CFData, nil),
              let eigenschaften = CGImageSourceCopyPropertiesAtIndex(quelle, 0, nil) as? [CFString: Any],
              let breite = eigenschaften[kCGImagePropertyPixelWidth] as? Int,
              let hoehe = eigenschaften[kCGImagePropertyPixelHeight] as? Int,
              breite > 0, hoehe > 0
        else { throw Fehler.keinBild }
        // Schon beim Lesen verkleinern, sodass die kurze Seite noch mindestens `kante` misst.
        let kurz = min(breite, hoehe), lang = max(breite, hoehe)
        let lesegroesse = kurz > kante ? Int((Double(kante) * Double(lang) / Double(kurz)).rounded(.up)) : lang
        let optionen: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: lesegroesse,
        ]
        guard let gelesen = CGImageSourceCreateThumbnailAtIndex(quelle, 0, optionen as CFDictionary)
        else { throw Fehler.keinBild }

        let seite = min(gelesen.width, gelesen.height)
        let ausschnitt = CGRect(
            x: (gelesen.width - seite) / 2, y: (gelesen.height - seite) / 2, width: seite, height: seite
        )
        guard let quadrat = gelesen.cropping(to: ausschnitt) else { throw Fehler.keinBild }
        let ziel = min(seite, kante)
        guard let kontext = CGContext(
            data: nil, width: ziel, height: ziel, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { throw Fehler.keinBild }
        kontext.interpolationQuality = .high
        kontext.draw(quadrat, in: CGRect(x: 0, y: 0, width: ziel, height: ziel))
        guard let fertig = kontext.makeImage() else { throw Fehler.keinBild }

        let jpeg = NSMutableData()
        guard let schreiber = CGImageDestinationCreateWithData(jpeg, UTType.jpeg.identifier as CFString, 1, nil)
        else { throw Fehler.keinBild }
        CGImageDestinationAddImage(schreiber, fertig, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
        guard CGImageDestinationFinalize(schreiber) else { throw Fehler.keinBild }
        return jpeg as Data
    }
}
