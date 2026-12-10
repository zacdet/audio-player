import Foundation

/// Ergebnis eines `.m3u`-Imports: die neue Playlist und die Zeilen der Datei, zu denen es in der
/// Bibliothek keinen Titel gibt.
public struct M3uImport: Sendable, Hashable {
    public let playlist: Playlist
    /// Wie sie in der Datei stehen, in deren Reihenfolge.
    public let nichtGefunden: [String]
}

extension Bibliotheksdaten {
    /// Importiert eine `.m3u`- bzw. `.m3u8`-Datei einmalig als Playlist, benannt nach der Datei. Jeder
    /// Eintrag wird unter `titel` (der Bibliothek) gesucht: über den Pfad, so weit er von hinten
    /// übereinstimmt, mindestens im Dateinamen; mehrdeutige Einträge gelten als nicht gefunden. Liest nur die Datei; Audiodateien werden nicht kopiert.
    public func importiere(m3u datei: URL, aus titel: [Titel], erstellt: Date = .now) throws -> M3uImport {
        let zeilen = M3u.eintraege(in: try M3u.text(von: datei))
        let suche = M3u.Suche(titel: titel)
        var gefunden: [Titel] = []
        var nichtGefunden: [String] = []
        for zeile in zeilen {
            if let treffer = suche.titel(zu: zeile) {
                gefunden.append(treffer)
            } else {
                nichtGefunden.append(zeile)
            }
        }
        let name = datei.deletingPathExtension().lastPathComponent
        let playlist = legePlaylistAn(name: name, titel: gefunden, ausM3u: true, erstellt: erstellt)
        return M3uImport(playlist: playlist, nichtGefunden: nichtGefunden)
    }
}

/// Lesen und Auflösen von `.m3u`-Dateien.
enum M3u {
    /// UTF-8 (auch mit BOM), sonst Latin-1, wie ältere Programme `.m3u` schreiben.
    static func text(von datei: URL) throws -> String {
        let daten = try Data(contentsOf: datei)
        let text = String(data: daten, encoding: .utf8) ?? String(data: daten, encoding: .isoLatin1) ?? ""
        return text.hasPrefix("\u{FEFF}") ? String(text.dropFirst()) : text
    }

    /// Die Pfadzeilen: ohne Leerzeilen und ohne Zeilen mit `#` (Kopf, `#EXTINF`).
    static func eintraege(in text: String) -> [String] {
        text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("#") }
    }

    /// Sucht Einträge unter den Titeln der Bibliothek.
    struct Suche {
        /// Je Titel die Bestandteile seines Pfads, verglichen ohne Groß-/Kleinschreibung und Zerlegung.
        private let kandidaten: [(titel: Titel, teile: [String])]
        /// Kandidaten je Dateiname, damit nicht jeder Eintrag alle Titel durchgeht.
        private let jeDateiname: [String: [Int]]

        init(titel: [Titel]) {
            let sortiert = titel.sorted { $0.pfad.localizedStandardCompare($1.pfad) == .orderedAscending }
            kandidaten = sortiert.map { ($0, M3u.teile($0.pfad)) }
            var jeDateiname: [String: [Int]] = [:]
            for (index, kandidat) in kandidaten.enumerated() {
                guard let datei = kandidat.teile.last else { continue }
                jeDateiname[datei, default: []].append(index)
            }
            self.jeDateiname = jeDateiname
        }

        /// Der Titel, dessen Pfad von hinten am weitesten mit dem Eintrag übereinstimmt; mindestens der
        /// Dateiname muss passen. Passen mehrere gleich weit, ist der Eintrag mehrdeutig und bleibt
        /// ungefunden, statt still einen von ihnen zu nehmen.
        func titel(zu eintrag: String) -> Titel? {
            let teile = M3u.teile(M3u.pfad(aus: eintrag))
            guard let datei = teile.last else { return nil }
            let passende = (jeDateiname[datei] ?? []).map { index in
                (index, Self.gemeinsamesEnde(teile, kandidaten[index].teile))
            }
            guard let laengste = passende.map(\.1).max() else { return nil }
            let beste = passende.filter { $0.1 == laengste }
            return beste.count == 1 ? kandidaten[beste[0].0].titel : nil
        }

        private static func gemeinsamesEnde(_ links: [String], _ rechts: [String]) -> Int {
            zip(links.reversed(), rechts.reversed()).prefix { $0 == $1 }.count
        }
    }

    /// Der Pfad eines Eintrags: `file://`-Adressen entschlüsselt, Windows-Trenner zu `/`.
    static func pfad(aus eintrag: String) -> String {
        if eintrag.lowercased().hasPrefix("file:"), let url = URL(string: eintrag), url.isFileURL {
            return url.path(percentEncoded: false)
        }
        return eintrag.replacingOccurrences(of: "\\", with: "/")
    }

    /// Bestandteile eines Pfads ohne `.`, `..`, Laufwerk und leere Teile, verglichen ohne Groß-/
    /// Kleinschreibung und unabhängig davon, ob Umlaute zerlegt sind (wie in Pfaden vom Mac).
    static func teile(_ pfad: String) -> [String] {
        pfad.split(separator: "/")
            .map { $0.precomposedStringWithCanonicalMapping.folding(options: [.caseInsensitive], locale: nil) }
            .filter { $0 != "." && $0 != ".." && !($0.count == 2 && $0.hasSuffix(":")) }
    }
}
