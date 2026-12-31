import Foundation

/// Ein Musikstück: eine Audiodatei im Quellordner `Musik/`. Geordnet wird nur nach Tags.
public struct Titel: Sendable, Hashable, Identifiable {
    /// So heißen Künstler und Album, wenn die Datei sie nicht nennt.
    public static let unbekannt = "Unbekannt"

    /// Wo die Datei liegt.
    public let url: URL
    /// Pfad relativ zum Quellordner, z. B. `Testalbum/01 Erster Titel.mp3`.
    public let pfad: String
    /// Titel-Tag, sonst der Dateiname ohne Endung.
    public let name: String
    /// Künstler-Tag, sonst „Unbekannt“.
    public let kuenstler: String
    /// Albumkünstler-Tag; fehlt er, gilt der Künstler.
    public let albumkuenstler: String?
    /// Album-Tag, sonst der Ordner, in dem die Datei liegt (direkt im Quellordner: „Unbekannt“).
    public let album: String
    public let titelnummer: Int?
    public let cdNummer: Int?
    /// Erscheinungsjahr aus dem Datums-Tag, nil ohne Tag.
    public let jahr: Int?
    /// MusicBrainz-Typ der Veröffentlichung („single“, „album“, „ep“ …), nil ohne Tag.
    public let veroeffentlichungstyp: String?
    /// Länge in Sekunden; 0, wenn die Datei nicht abspielbar ist.
    public let dauer: TimeInterval
    public let abspielbar: Bool
    /// Ob die Datei ein Cover enthält.
    let hatEingebettetesCover: Bool
    /// `cover.jpg` oder `folder.jpg` im Ordner der Datei, falls vorhanden.
    let ordnercover: URL?

    public init(
        url: URL, pfad: String, name: String, kuenstler: String = Titel.unbekannt, albumkuenstler: String? = nil,
        album: String = Titel.unbekannt, titelnummer: Int? = nil, cdNummer: Int? = nil, jahr: Int? = nil, veroeffentlichungstyp: String? = nil, dauer: TimeInterval,
        abspielbar: Bool = true, hatEingebettetesCover: Bool = false, ordnercover: URL? = nil
    ) {
        self.url = url
        self.pfad = pfad
        self.name = name
        self.kuenstler = kuenstler
        self.albumkuenstler = albumkuenstler
        self.album = album
        self.titelnummer = titelnummer
        self.cdNummer = cdNummer
        self.jahr = jahr
        self.veroeffentlichungstyp = veroeffentlichungstyp
        self.dauer = dauer
        self.abspielbar = abspielbar
        self.hatEingebettetesCover = hatEingebettetesCover
        self.ordnercover = ordnercover
    }

    public var id: String { pfad }

    /// Eingebettetes Cover oder Ordnercover.
    public var hatCover: Bool { hatEingebettetesCover || ordnercover != nil }

    /// Unter wem das Album steht: Albumkünstler, sonst Künstler.
    public var kuenstlerDesAlbums: String { albumkuenstler ?? kuenstler }

    /// Woran der Titel wiedererkannt wird, auch nach Umbenennen oder Verschieben.
    public var kennung: Titelkennung {
        Titelkennung(kuenstler: kuenstler, album: album, titelnummer: titelnummer, name: name, dauer: dauer)
    }
}

/// Woran ein Titel wiedererkannt wird (Spec, „Erkennung“): Künstler, Album, Titelnummer, Titel und
/// Dauer. Daten hängen an dieser Kennung, nicht am Pfad.
public struct Titelkennung: Sendable, Hashable, Codable {
    public let kuenstler: String
    public let album: String
    public let titelnummer: Int?
    public let name: String
    public let dauer: TimeInterval

    /// Wie weit die Länge abweichen darf: neu kodierte Dateien sind oft Bruchteile einer Sekunde
    /// länger oder kürzer.
    public static let toleranz: TimeInterval = 2

    public init(kuenstler: String, album: String, titelnummer: Int?, name: String, dauer: TimeInterval) {
        self.kuenstler = Buchkennung.normalisiert(kuenstler)
        self.album = Buchkennung.normalisiert(album)
        self.titelnummer = titelnummer
        self.name = Buchkennung.normalisiert(name)
        self.dauer = dauer
    }

    /// Ob `andere` denselben Titel meint.
    public func passt(zu andere: Titelkennung) -> Bool {
        kuenstler == andere.kuenstler && album == andere.album && titelnummer == andere.titelnummer
            && name == andere.name && abs(dauer - andere.dauer) <= Self.toleranz
    }
}

/// Die Titel eines Albums, in der Reihenfolge von CD- und Titelnummer.
public struct Album: Sendable, Hashable, Identifiable {
    public let name: String
    /// Albumkünstler, sonst Künstler des ersten Titels.
    public let kuenstler: String
    public let titel: [Titel]

    public init(name: String, kuenstler: String, titel: [Titel]) {
        self.name = name
        self.kuenstler = kuenstler
        self.titel = titel
    }

    public var id: String { Buchkennung.normalisiert(kuenstler) + "\u{1F}" + Buchkennung.normalisiert(name) }

    /// Ob ein Titel des Albums ein Cover hat.
    public var hatCover: Bool { titel.contains(where: \.hatCover) }

    /// Erscheinungsjahr: das früheste seiner Titel, nil wenn keiner eins nennt.
    public var jahr: Int? { titel.compactMap(\.jahr).min() }

    /// Gesamtlänge aller Titel; nicht abspielbare zählen mit 0.
    public var dauer: TimeInterval { titel.reduce(0) { $0 + $1.dauer } }
}

/// Ein Albumkünstler mit seinen Alben.
public struct Kuenstler: Sendable, Hashable, Identifiable {
    public let name: String
    public let alben: [Album]

    public init(name: String, alben: [Album]) {
        self.name = name
        self.alben = alben
    }

    public var id: String { Buchkennung.normalisiert(name) }
}

/// Der eingelesene Quellordner `Musik/`.
public struct Musikbibliothek: Sendable, Hashable {
    /// Nach Name.
    public let alben: [Album]
    /// Nach Name.
    public let kuenstler: [Kuenstler]
    /// Alle Titel nach Name, auch nicht abspielbare.
    public let titel: [Titel]

    public static let leer = Musikbibliothek(titel: [])

    /// Ordnet `titel` zu Alben (gleicher Albumname und Albumkünstler) und Künstlern.
    public init(titel: [Titel]) {
        self.titel = titel.sorted { Self.vor($0.name, $1.name) }

        var gruppen: [String: [Titel]] = [:]
        for eintrag in titel {
            let schluessel = Album(name: eintrag.album, kuenstler: eintrag.kuenstlerDesAlbums, titel: []).id
            gruppen[schluessel, default: []].append(eintrag)
        }
        alben = gruppen.values.map { gruppe in
            let sortiert = gruppe.sorted(by: Self.albumfolge)
            return Album(name: sortiert[0].album, kuenstler: sortiert[0].kuenstlerDesAlbums, titel: sortiert)
        }
        .sorted { $0.name == $1.name ? Self.vor($0.kuenstler, $1.kuenstler) : Self.vor($0.name, $1.name) }

        // Gemeinschaftsalben („A & B“) stehen bei jedem Beteiligten (`Kuenstlername.teile`).
        // Bekannt sind Albumkünstler und die Teile nach `;` („Serj T; Serart“ macht „Serj T“ bekannt).
        let bekannt = Set(alben.flatMap { [$0.kuenstler] + Kuenstlername.harteTeile(von: $0.kuenstler) }
            .map(Buchkennung.normalisiert))
        var jeKuenstler: [String: (name: String, alben: [Album])] = [:]
        for album in alben {
            for teil in Kuenstlername.teile(von: album.kuenstler, bekannt: bekannt) {
                jeKuenstler[Buchkennung.normalisiert(teil), default: (teil, [])].alben.append(album)
            }
        }
        kuenstler = jeKuenstler.values
            .map { Kuenstler(name: $0.name, alben: $0.alben) }
            .sorted { Self.vor($0.name, $1.name) }
    }

    /// Wohin „Gehe zu Künstler“ führt: zum Künstler des Titels; hat er kein eigenes Album, zum ersten
    /// seiner Teile („A, B“, „A feat. B“), der eins hat; sonst ebenso über den Albumkünstler und seine Teile. Nil bei
    /// Künstler „Unbekannt“ (auch wenn ein Albumkünstler bekannt ist), denn gezeigt wird der Künstler
    /// des Titels.
    public func kuenstler(von titel: Titel) -> Kuenstler? {
        guard Buchkennung.normalisiert(titel.kuenstler) != Buchkennung.normalisiert(Titel.unbekannt) else { return nil }
        return kuenstler(aus: [titel.kuenstler, titel.kuenstlerDesAlbums])
    }

    /// Wohin der Künstlername in der Albumansicht führt; nil bei „Unbekannt“.
    public func kuenstler(von album: Album) -> Kuenstler? {
        kuenstler(aus: [album.kuenstler])
    }

    /// Der erste Künstler der Bibliothek, der einem der Namen oder einem seiner Teile entspricht.
    private func kuenstler(aus namen: [String]) -> Kuenstler? {
        let unbekannt = Buchkennung.normalisiert(Titel.unbekannt)
        for name in namen {
            let teile = Kuenstlername.alleTeile(von: name)
            for kandidat in teile.count > 1 ? [name] + teile : [name] {
                let id = Buchkennung.normalisiert(kandidat)
                guard id != unbekannt else { continue }
                if let treffer = kuenstler.first(where: { $0.id == id }) { return treffer }
            }
        }
        return nil
    }

    /// Wohin „Gehe zu Album“ führt: das Album mit dem Albumnamen und Albumkünstler des Titels.
    public func album(von titel: Titel) -> Album? {
        let id = Album(name: titel.album, kuenstler: titel.kuenstlerDesAlbums, titel: []).id
        return alben.first { $0.id == id }
    }

    private static func vor(_ links: String, _ rechts: String) -> Bool {
        links.localizedStandardCompare(rechts) == .orderedAscending
    }

    /// CD, dann Titelnummer; Titel ohne Nummer danach, nach Dateiname.
    private static func albumfolge(_ links: Titel, _ rechts: Titel) -> Bool {
        let cdLinks = links.cdNummer ?? 1, cdRechts = rechts.cdNummer ?? 1
        if cdLinks != cdRechts { return cdLinks < cdRechts }
        switch (links.titelnummer, rechts.titelnummer) {
        case let (l?, r?) where l != r: return l < r
        case (.some, nil): return true
        case (nil, .some): return false
        default: return vor(links.pfad, rechts.pfad)
        }
    }
}
