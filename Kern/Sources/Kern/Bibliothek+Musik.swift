import AVFoundation
import Foundation

extension Bibliothek {
    /// Jede Audiodatei unter `ordner` (auch in Unterordnern) als Titel, geordnet nach Tags.
    public static func musik(in ordner: URL) async throws -> Musikbibliothek {
        let wurzel = ordner.standardizedFileURL.resolvingSymlinksInPath()
        var ordnercover: [URL: URL?] = [:]
        var titel: [Titel] = []
        for datei in audiodateien(in: wurzel) {
            let verzeichnis = datei.deletingLastPathComponent()
            if ordnercover[verzeichnis] == nil {
                ordnercover[verzeichnis] = .some(Self.ordnercover(in: verzeichnis))
            }
            titel.append(await Self.titel(
                aus: datei,
                pfad: relativerPfad(von: datei, unter: wurzel),
                ordnercover: ordnercover[verzeichnis] ?? nil
            ))
        }
        return Musikbibliothek(titel: titel)
    }

    /// Das Cover eines Titels: eingebettet, sonst das Ordnercover.
    public static func cover(von titel: Titel) async -> Data? {
        if titel.hatEingebettetesCover {
            let metadaten = (try? await AVURLAsset(url: titel.url).load(.commonMetadata)) ?? []
            if let daten = await coverDaten(in: metadaten) { return daten }
        }
        return titel.ordnercover.flatMap { try? Data(contentsOf: $0) }
    }

    /// Das Cover eines Albums: ein Ordnercover (`cover.jpg`, `folder.jpg`) hat Vorrang, auch wenn die
    /// Titel eigene Cover eingebettet haben (z. B. Kompilationen); sonst das des ersten Titels mit Cover.
    public static func cover(von album: Album) async -> Data? {
        if let ordnercover = album.titel.lazy.compactMap(\.ordnercover).first,
           let daten = try? Data(contentsOf: ordnercover) {
            return daten
        }
        guard let titel = album.titel.first(where: \.hatCover) else { return nil }
        return await cover(von: titel)
    }

    // MARK: - Einlesen

    /// Dateinamen, die als Ordnercover gelten, ohne Groß-/Kleinschreibung.
    static let ordnercoverNamen: Set<String> = ["cover.jpg", "cover.jpeg", "folder.jpg", "folder.jpeg"]

    private static func ordnercover(in ordner: URL) -> URL? {
        let inhalt = (try? FileManager.default.contentsOfDirectory(at: ordner, includingPropertiesForKeys: nil)) ?? []
        // cover.* vor folder.*, falls beide da sind.
        return inhalt
            .filter { ordnercoverNamen.contains($0.lastPathComponent.lowercased()) }
            .min { $0.lastPathComponent.lowercased() < $1.lastPathComponent.lowercased() }
    }

    private static func titel(aus datei: URL, pfad: String, ordnercover: URL?) async -> Titel {
        let dateiname = datei.deletingPathExtension().lastPathComponent
        let ordnername = (pfad as NSString).deletingLastPathComponent
        let albumAusOrdner = ordnername.isEmpty ? Titel.unbekannt : (ordnername as NSString).lastPathComponent
        let nichtAbspielbar = Titel(
            url: datei, pfad: pfad, name: dateiname, album: albumAusOrdner, dauer: 0, abspielbar: false,
            ordnercover: ordnercover
        )
        guard abspielbareEndungen.contains(datei.pathExtension.lowercased()) else { return nichtAbspielbar }

        let asset = AVURLAsset(url: datei)
        guard let dauer = try? await asset.load(.duration).seconds, dauer.isFinite, dauer > 0 else {
            return nichtAbspielbar
        }
        let allgemein = (try? await asset.load(.commonMetadata)) ?? []
        let alle = (try? await asset.load(.metadata)) ?? []
        let name = await text(.commonIdentifierTitle, sonst: Tag.titel, in: allgemein, alle)
        let kuenstler = await text(.commonIdentifierArtist, sonst: Tag.kuenstler, in: allgemein, alle)
        let album = await text(.commonIdentifierAlbumName, sonst: Tag.album, in: allgemein, alle)
        return Titel(
            url: datei,
            pfad: pfad,
            name: name ?? dateiname,
            kuenstler: kuenstler ?? Titel.unbekannt,
            albumkuenstler: await text(Tag.albumkuenstler, in: alle),
            album: album ?? albumAusOrdner,
            titelnummer: await nummer(Tag.titelnummer, in: alle),
            cdNummer: await nummer(Tag.cdNummer, in: alle),
            jahr: await jahr(in: allgemein, alle),
            veroeffentlichungstyp: await veroeffentlichungstyp(in: alle),
            dauer: dauer,
            abspielbar: true,
            hatEingebettetesCover: await coverDaten(in: allgemein) != nil,
            ordnercover: ordnercover
        )
    }

    /// Tags ohne gemeinsamen Schlüssel in AVFoundation, je Format anders: ID3 (MP3), iTunes (M4A)
    /// und Vorbis-Kommentar (FLAC). Vorbis-Kommentare fehlen auch in den gemeinsamen Metadaten.
    enum Tag {
        static let titel = ["vorb/TITLE"]
        static let kuenstler = ["vorb/ARTIST"]
        static let album = ["vorb/ALBUM"]
        static let albumkuenstler = ["id3/TPE2", "itsk/aART", "vorb/ALBUMARTIST", "vorb/ALBUM ARTIST"]
        static let titelnummer = ["id3/TRCK", "itsk/trkn", "vorb/TRACKNUMBER"]
        static let cdNummer = ["id3/TPOS", "itsk/disk", "vorb/DISCNUMBER"]
        static let komponist = ["id3/TCOM", "itsk/%A9wrt", "vorb/COMPOSER"]
        static let sprecher = ["itsk/%A9nrt", "vorb/NARRATOR"]
        static let veroeffentlichungstyp = ["vorb/RELEASETYPE", "vorb/MUSICBRAINZ_ALBUMTYPE"]
        static let datum = ["id3/TDRC", "id3/TYER", "id3/TDRL", "itsk/%A9day", "vorb/DATE", "vorb/YEAR"]
    }

    /// MusicBrainz-Typ: Vorbis-Kommentar, iTunes-Freiform-Tag oder ID3 `TXXX` mit dieser Beschreibung.
    private static func veroeffentlichungstyp(in alle: [AVMetadataItem]) async -> String? {
        if let wert = await text(Tag.veroeffentlichungstyp, in: alle) { return wert }
        if let wert = await freiform("MusicBrainz Album Type", in: alle) { return wert }
        for eintrag in eintraege(["id3/TXXX"], in: alle) {
            let zusatz = (try? await eintrag.load(.extraAttributes)) ?? [:]
            guard let beschreibung = zusatz[.info] as? String,
                  ["musicbrainz album type", "releasetype"].contains(beschreibung.lowercased()),
                  let wert = try? await eintrag.load(.stringValue)?.trimmingCharacters(in: .whitespaces),
                  !wert.isEmpty
            else { continue }
            return wert
        }
        return nil
    }

    /// Die Jahreszahl vorn im Datums-Tag („2003“, „2003-05-01“); nil ohne Tag oder bei anderem Text.
    private static func jahr(in allgemein: [AVMetadataItem], _ alle: [AVMetadataItem]) async -> Int? {
        let texte = [await text(.commonIdentifierCreationDate, in: allgemein), await text(Tag.datum, in: alle)]
        for text in texte.compactMap({ $0 }) {
            let ziffern = text.prefix(4)
            if ziffern.count == 4, ziffern.allSatisfy(\.isASCII), ziffern.allSatisfy(\.isNumber),
               let zahl = Int(ziffern), zahl > 0 {
                return zahl
            }
        }
        return nil
    }

    /// Ein gemeinsamer Tag, sonst einer der formatabhängigen.
    private static func text(
        _ gemeinsam: AVMetadataIdentifier, sonst kennungen: [String],
        in allgemein: [AVMetadataItem], _ alle: [AVMetadataItem]
    ) async -> String? {
        if let wert = await text(gemeinsam, in: allgemein) { return wert }
        return await text(kennungen, in: alle)
    }

    private static func eintraege(_ kennungen: [String], in metadaten: [AVMetadataItem]) -> [AVMetadataItem] {
        kennungen.flatMap { kennung in
            metadaten.filter { $0.identifier?.rawValue.caseInsensitiveCompare(kennung) == .orderedSame }
        }
    }

    static func text(_ kennungen: [String], in metadaten: [AVMetadataItem]) async -> String? {
        for eintrag in eintraege(kennungen, in: metadaten) {
            if let wert = try? await eintrag.load(.stringValue)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !wert.isEmpty {
                return wert
            }
        }
        return nil
    }

    /// „3/12“ oder „3“ als Text; bei iTunes zwei Bytes ab Stelle 2 (`trkn`, `disk`). 0 zählt als keine.
    private static func nummer(_ kennungen: [String], in metadaten: [AVMetadataItem]) async -> Int? {
        for eintrag in eintraege(kennungen, in: metadaten) {
            if let text = try? await eintrag.load(.stringValue),
               let zahl = Int(text.split(separator: "/").first?.trimmingCharacters(in: .whitespaces) ?? ""),
               zahl > 0 {
                return zahl
            }
            if let daten = try? await eintrag.load(.dataValue), daten.count >= 4 {
                let bytes = [UInt8](daten)
                let zahl = Int(bytes[2]) << 8 | Int(bytes[3])
                if zahl > 0 { return zahl }
            }
        }
        return nil
    }
}
