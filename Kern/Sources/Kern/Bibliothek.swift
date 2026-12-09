import AVFoundation
import Foundation
import UniformTypeIdentifiers

/// Liest einen Quellordner ein. Nur Tags und Ordnerlage zählen, keine Hilfsdateien.
public enum Bibliothek {
    /// Formate, die iOS selbst abspielt (README, „Formate“). Andere Audiodateien erscheinen als
    /// „nicht abspielbar“. Bewusst eine Liste statt `AVAsset.isPlayable`: macOS meldet etwa OGG als
    /// abspielbar, iOS spielt es nicht.
    private static let abspielbareEndungen: Set<String> = [
        "mp3", "m4a", "m4b", "aac", "mp4", "flac", "wav", "aif", "aiff", "aifc", "caf",
    ]

    /// Jede Audiodatei unter `ordner` (auch in Unterordnern) als Buch, nach Name sortiert.
    public static func buecher(in ordner: URL) async throws -> [Buch] {
        let wurzel = ordner.standardizedFileURL.resolvingSymlinksInPath()
        var buecher: [Buch] = []
        for datei in audiodateien(in: wurzel) {
            let pfad = relativerPfad(von: datei, unter: wurzel)
            buecher.append(await buch(aus: datei, pfad: pfad))
        }
        return buecher.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Das eingebettete Cover eines Buchs, falls vorhanden.
    public static func cover(von buch: Buch) async -> Data? {
        guard buch.abspielbar else { return nil }
        let metadaten = (try? await AVURLAsset(url: buch.url).load(.commonMetadata)) ?? []
        return await coverDaten(in: metadaten)
    }

    // MARK: - Einlesen

    private static func audiodateien(in ordner: URL) -> [URL] {
        guard let aufzaehlung = FileManager.default.enumerator(
            at: ordner,
            includingPropertiesForKeys: [.isRegularFileKey, .contentTypeKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else { return [] }
        return aufzaehlung.compactMap { $0 as? URL }.filter { url in
            let werte = try? url.resourceValues(forKeys: [.isRegularFileKey, .contentTypeKey])
            guard werte?.isRegularFile == true else { return false }
            let typ = werte?.contentType ?? UTType(filenameExtension: url.pathExtension)
            return typ?.conforms(to: .audio) == true
        }
    }

    private static func relativerPfad(von datei: URL, unter wurzel: URL) -> String {
        let voll = datei.standardizedFileURL.resolvingSymlinksInPath().path
        let basis = wurzel.path.hasSuffix("/") ? wurzel.path : wurzel.path + "/"
        return voll.hasPrefix(basis) ? String(voll.dropFirst(basis.count)) : datei.lastPathComponent
    }

    private static func buch(aus datei: URL, pfad: String) async -> Buch {
        let ausDateiname = Buchname.ausDateiname(datei.deletingPathExtension().lastPathComponent)
        let nichtAbspielbar = Buch(url: datei, pfad: pfad, originalname: ausDateiname, dauer: 0, abspielbar: false)
        guard abspielbareEndungen.contains(datei.pathExtension.lowercased()) else { return nichtAbspielbar }

        let asset = AVURLAsset(url: datei)
        guard let dauer = try? await asset.load(.duration).seconds, dauer.isFinite, dauer > 0 else {
            return nichtAbspielbar
        }
        let metadaten = (try? await asset.load(.commonMetadata)) ?? []
        let titel = await text(.commonIdentifierTitle, in: metadaten)
        var autor = await text(.commonIdentifierArtist, in: metadaten)
        if autor == nil { autor = await text(.commonIdentifierAuthor, in: metadaten) }
        let name = titel ?? ausDateiname
        let alleMetadaten = (try? await asset.load(.metadata)) ?? []

        return Buch(
            url: datei,
            pfad: pfad,
            originalname: name,
            autor: autor,
            dauer: dauer,
            hatCover: await coverDaten(in: metadaten) != nil,
            abspielbar: true,
            kapitel: await kapitel(von: asset, dauer: dauer),
            serieAusTag: await freiform("SERIES", in: alleMetadaten),
            teilAusTag: await freiform("PART", in: alleMetadaten)
        )
    }

    private static func text(_ kennung: AVMetadataIdentifier, in metadaten: [AVMetadataItem]) async -> String? {
        for eintrag in AVMetadataItem.metadataItems(from: metadaten, filteredByIdentifier: kennung) {
            if let wert = try? await eintrag.load(.stringValue)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !wert.isEmpty {
                return wert
            }
        }
        return nil
    }

    /// Ein iTunes-Freiform-Tag (`----:<Namensraum>:<name>`) aus beliebigem Namensraum, etwa
    /// `com.pilabor.tone:SERIES`. AVFoundation liefert ihn im Schlüsselraum `itlk` (iTunes Long Form)
    /// mit dem Schlüssel `<Namensraum>.<name>`.
    private static func freiform(_ name: String, in metadaten: [AVMetadataItem]) async -> String? {
        for eintrag in metadaten where eintrag.keySpace?.rawValue == "itlk" {
            guard let schluessel = eintrag.key as? String,
                  schluessel.split(separator: ".").last?.caseInsensitiveCompare(name) == .orderedSame,
                  let wert = try? await eintrag.load(.stringValue)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !wert.isEmpty
            else { continue }
            return wert
        }
        return nil
    }

    private static func coverDaten(in metadaten: [AVMetadataItem]) async -> Data? {
        for eintrag in AVMetadataItem.metadataItems(from: metadaten, filteredByIdentifier: .commonIdentifierArtwork) {
            if let daten = try? await eintrag.load(.dataValue), !daten.isEmpty {
                return daten
            }
        }
        return nil
    }

    private static func kapitel(von asset: AVURLAsset, dauer: TimeInterval) async -> [Kapitel]? {
        let sprachen = (try? await asset.load(.availableChapterLocales)) ?? []
        guard let sprache = sprachen.first,
              let gruppen = try? await asset.loadChapterMetadataGroups(
                  withTitleLocale: sprache, containingItemsWithCommonKeys: [.commonKeyTitle]
              ),
              !gruppen.isEmpty
        else { return nil }

        var ergebnis: [Kapitel] = []
        for (nummer, gruppe) in gruppen.enumerated() {
            let beginn = gruppe.timeRange.start.seconds
            let ende = min(gruppe.timeRange.end.seconds, dauer)
            let titel = await text(.commonIdentifierTitle, in: gruppe.items) ?? "Kapitel \(nummer + 1)"
            ergebnis.append(Kapitel(name: titel, beginn: beginn, ende: ende))
        }
        return ergebnis
    }
}

/// Wie ein Buch ohne Titel-Tag heißt.
enum Buchname {
    /// YouTube-IDs: elf Zeichen aus Buchstaben, Ziffern, `-` und `_` in eckigen Klammern.
    static func ausDateiname(_ dateiname: String) -> String {
        let ohneID = dateiname.replacing(/\s*\[[A-Za-z0-9_-]{11}\]/, with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return ohneID.isEmpty ? dateiname : ohneID
    }
}
