import AVFoundation
import Foundation
import UniformTypeIdentifiers

/// Liest einen Quellordner ein. Nur Tags und Ordnerlage zählen, keine Hilfsdateien.
public enum Bibliothek {
    /// Formate, die iOS selbst abspielt (README, „Formate“). Andere Audiodateien erscheinen als
    /// „nicht abspielbar“. Bewusst eine Liste statt `AVAsset.isPlayable`: macOS meldet etwa OGG als
    /// abspielbar, iOS spielt es nicht.
    static let abspielbareEndungen: Set<String> = [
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

    static func audiodateien(in ordner: URL) -> [URL] {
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

    static func relativerPfad(von datei: URL, unter wurzel: URL) -> String {
        let voll = datei.standardizedFileURL.resolvingSymlinksInPath().path
        let basis = wurzel.path.hasSuffix("/") ? wurzel.path : wurzel.path + "/"
        return voll.hasPrefix(basis) ? String(voll.dropFirst(basis.count)) : datei.lastPathComponent
    }

    private static func buch(aus datei: URL, pfad: String) async -> Buch {
        let dateiname = datei.deletingPathExtension().lastPathComponent
        let ausDateiname = Buchname.ausDateiname(dateiname)
        let nichtAbspielbar = Buch(
            url: datei, pfad: pfad, originalname: ausDateiname.titel,
            fruehererOriginalname: Buchname.ohneYouTubeID(dateiname), autor: ausDateiname.autor, dauer: 0,
            abspielbar: false
        )
        guard abspielbareEndungen.contains(datei.pathExtension.lowercased()) else { return nichtAbspielbar }

        let asset = AVURLAsset(url: datei)
        guard let dauer = try? await asset.load(.duration).seconds, dauer.isFinite, dauer > 0 else {
            return nichtAbspielbar
        }
        let metadaten = (try? await asset.load(.commonMetadata)) ?? []
        let album = await text(.commonIdentifierAlbumName, in: metadaten)
        let titel = await text(.commonIdentifierTitle, in: metadaten)
        let alleMetadaten = (try? await asset.load(.metadata)) ?? []
        // Interpret, sonst Albuminterpret, sonst Autor, sonst Komponist.
        var autor = await text(.commonIdentifierArtist, in: metadaten)
        if autor == nil { autor = await text(Tag.albumkuenstler, in: alleMetadaten) }
        if autor == nil { autor = await text(.commonIdentifierAuthor, in: metadaten) }
        if autor == nil { autor = await text(Tag.komponist, in: alleMetadaten) }
        if autor == nil { autor = ausDateiname.autor }
        let titelIstAutor = titel.map { titel in
            autor.map { Buchkennung.normalisiert($0) == Buchkennung.normalisiert(titel) } ?? false
        } ?? false
        let name = album ?? (titelIstAutor ? nil : titel) ?? ausDateiname.titel

        return Buch(
            url: datei,
            pfad: pfad,
            originalname: name,
            fruehererOriginalname: titel ?? Buchname.ohneYouTubeID(dateiname),
            autor: autor,
            sprecher: await sprecher(in: alleMetadaten),
            dauer: dauer,
            hatCover: await coverDaten(in: metadaten) != nil,
            abspielbar: true,
            kapitel: await kapitel(von: asset, dauer: dauer),
            serieAusTag: await freiform("SERIES", in: alleMetadaten),
            teilAusTag: await freiform("PART", in: alleMetadaten)
        )
    }

    /// iTunes-Atom `©nrt`, sonst Vorbis-Kommentar oder Freiform-Tag `NARRATOR`.
    private static func sprecher(in metadaten: [AVMetadataItem]) async -> String? {
        if let wert = await text(Tag.sprecher, in: metadaten) { return wert }
        return await freiform("NARRATOR", in: metadaten)
    }

    static func text(_ kennung: AVMetadataIdentifier, in metadaten: [AVMetadataItem]) async -> String? {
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
    static func freiform(_ name: String, in metadaten: [AVMetadataItem]) async -> String? {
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

    static func coverDaten(in metadaten: [AVMetadataItem]) async -> Data? {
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

/// Was der Dateiname eines Buchs über Titel und Autor sagt, für Dateien ohne Tags.
enum Buchname {
    struct Erkannt: Equatable {
        let titel: String
        let autor: String?
    }

    /// Bereinigt den Dateinamen (ohne Endung) und trennt den Autor ab, wo er zu erkennen ist:
    /// „Autor - Titel“ und „Titel Hörbuch Autor“. Zusätze in Klammern wie „(Hörbuch)“ oder
    /// „(128 kbps)“ und YouTube-IDs fallen weg.
    static func ausDateiname(_ dateiname: String) -> Erkannt {
        let bereinigt = ohneLeerraum(ohneZusaetze(ohneYouTubeID(dateiname)))
        if let erkannt = trenneAnHoerbuch(bereinigt) {
            // „Autor - Titel Hörbuch“: links von „Hörbuch“ steht noch der Autor.
            if erkannt.autor == nil, let mitAutor = trenneAnBindestrich(erkannt.titel) { return mitAutor }
            return erkannt
        }
        if let erkannt = trenneAnBindestrich(bereinigt) { return erkannt }
        return Erkannt(titel: bereinigt.isEmpty ? dateiname : bereinigt, autor: nil)
    }

    /// Der Name, den Lauscher bis #56 aus dem Dateinamen gebildet hat: nur ohne YouTube-ID. Bleibt
    /// unverändert, weil frühere Buchkennungen daran hängen (`Buch.fruehereKennung`).
    /// YouTube-IDs: elf Zeichen aus Buchstaben, Ziffern, `-` und `_` in eckigen Klammern.
    static func ohneYouTubeID(_ dateiname: String) -> String {
        let ohneID = dateiname.replacing(/\s*\[[A-Za-z0-9_-]{11}\]/, with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return ohneID.isEmpty ? dateiname : ohneID
    }

    /// Wörter, an denen ein Klammerzusatz als Zusatz erkannt wird, nicht als Teil des Titels.
    private static let zusatzwoerter = ["hörbuch", "audiobook", "kbps", "ungekürzt", "gekürzt"]

    private static func ohneZusaetze(_ text: String) -> String {
        text.replacing(/\s*[\(\[][^\)\]]*[\)\]]/) { treffer in
            let inhalt = String(treffer.output)
            let istZusatz = zusatzwoerter.contains {
                inhalt.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil
            }
            return istZusatz ? "" : inhalt
        }
    }

    private static func ohneLeerraum(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// „Titel Hörbuch Autor“: das Wort „Hörbuch“ trennt; links der Titel, rechts der Autor.
    private static func trenneAnHoerbuch(_ text: String) -> Erkannt? {
        let woerter = text.split(separator: " ").map(String.init)
        guard let stelle = woerter.firstIndex(where: {
            $0.compare("hörbuch", options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
        }) else { return nil }
        let titel = ohneRandstriche(woerter[..<stelle].joined(separator: " "))
        let autor = ohneRandstriche(woerter[(stelle + 1)...].joined(separator: " "))
        guard !titel.isEmpty else { return nil }
        return Erkannt(titel: titel, autor: autor.isEmpty ? nil : autor)
    }

    /// „Autor - Titel“: nur ein Bindestrich mit Leerzeichen davor und danach trennt, und nur, wenn
    /// links Buchstaben stehen; „01 - Band eins“ ist eine Nummer, kein Autor.
    private static func trenneAnBindestrich(_ text: String) -> Erkannt? {
        guard let strich = text.range(of: " - ") else { return nil }
        let autor = ohneRandstriche(String(text[..<strich.lowerBound]))
        let titel = ohneRandstriche(String(text[strich.upperBound...]))
        guard autor.contains(where: \.isLetter), !titel.isEmpty else { return nil }
        return Erkannt(titel: titel, autor: autor)
    }

    private static func ohneRandstriche(_ text: String) -> String {
        text.trimmingCharacters(in: CharacterSet(charactersIn: "-–— ").union(.whitespaces))
    }
}
