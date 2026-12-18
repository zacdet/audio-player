import Foundation

/// Ein Hörbuch: genau eine Audiodatei im Quellordner `Hörbücher/`.
public struct Buch: Sendable, Hashable, Identifiable {
    /// Wo die Datei liegt.
    public let url: URL
    /// Pfad relativ zum Quellordner, z. B. `Die Testreihe/Band 2.m4b`.
    public let pfad: String
    /// Name ohne Korrektur: Album-Tag, sonst Titel-Tag (wenn es nicht der Autor ist), sonst der
    /// bereinigte Dateiname (`Buchname.ausDateiname`).
    public let originalname: String
    /// Der Originalname, wie Lauscher ihn vor #56 gebildet hat (Titel-Tag, sonst Dateiname ohne
    /// YouTube-ID); nil, wenn er mit `originalname` übereinstimmt. Daten aus der Zeit davor hängen
    /// an der Kennung mit diesem Namen (`fruehereKennung`).
    public let fruehererOriginalname: String?
    /// Autor ohne Korrektur: Interpret, sonst Albuminterpret, sonst Autor, sonst Komponist, sonst
    /// aus dem Dateinamen.
    public let originalautor: String?
    /// Wer das Buch liest: Tag `©nrt` (wie Apple Books), sonst `NARRATOR`; nil ohne Tag.
    public let sprecher: String?
    /// Gesamtlänge in Sekunden; 0, wenn die Datei nicht abspielbar ist.
    public let dauer: TimeInterval
    public let hatCover: Bool
    public let abspielbar: Bool
    /// Mindestens ein Kapitel, wenn das Buch abspielbar ist.
    public let kapitel: [Kapitel]
    /// Freiform-Tag `SERIES` der Datei, gleich aus welchem Namensraum.
    public let serieAusTag: String?
    /// Freiform-Tag `PART` der Datei, so wie er dort steht (z. B. „2“ oder „1.5“).
    public let teilAusTag: String?
    /// Was du in der App korrigiert hast; kommt aus den Bibliotheksdaten (`Bibliotheksdaten.korrigiert`).
    public var korrektur: Buchkorrektur

    public init(
        url: URL, pfad: String, originalname: String, fruehererOriginalname: String? = nil,
        autor: String? = nil, sprecher: String? = nil, dauer: TimeInterval,
        hatCover: Bool = false, abspielbar: Bool = true, kapitel: [Kapitel]? = nil,
        serieAusTag: String? = nil, teilAusTag: String? = nil, korrektur: Buchkorrektur = .keine
    ) {
        self.url = url
        self.pfad = pfad
        self.originalname = originalname
        self.fruehererOriginalname = fruehererOriginalname.flatMap {
            Buchkennung.normalisiert($0) == Buchkennung.normalisiert(originalname) ? nil : $0
        }
        self.originalautor = autor
        self.sprecher = sprecher
        self.dauer = dauer
        self.hatCover = hatCover
        self.abspielbar = abspielbar
        self.serieAusTag = serieAusTag
        self.teilAusTag = teilAusTag
        self.korrektur = korrektur
        // Marken ohne Länge (gleicher Start wie die nächste) wären nie das aktuelle Kapitel und
        // würden „Kapitel zurück“ festhalten.
        let mitLaenge = (kapitel ?? []).filter { $0.dauer > 0 }
        if !mitLaenge.isEmpty {
            self.kapitel = mitLaenge
        } else {
            self.kapitel = abspielbar ? [Kapitel(name: originalname, beginn: 0, ende: dauer)] : []
        }
    }

    public var id: String { pfad }

    /// Wie das Buch in der App heißt: deine Korrektur, sonst der Originalname.
    public var name: String { korrektur.name ?? originalname }

    /// Wer das Buch geschrieben hat: deine Korrektur, sonst der Autor aus der Datei.
    public var autor: String? { korrektur.autor ?? originalautor }

    /// Die Serie: deine Korrektur, sonst `SERIES`-Tag, sonst der Ordner, in dem die Datei direkt liegt.
    /// Bücher direkt im Quellordner haben ohne Tag und Korrektur keine Serie.
    public var serienname: String? {
        switch korrektur.serie {
        case .keine: return nil
        case let .serie(name): return name
        case nil: break
        }
        if let serieAusTag { return serieAusTag }
        let ordner = (pfad as NSString).deletingLastPathComponent
        return ordner.isEmpty ? nil : (ordner as NSString).lastPathComponent
    }

    /// Woran das Buch wiedererkannt wird, auch nach Umbenennen oder Verschieben.
    public var kennung: Buchkennung { Buchkennung(originalname: originalname, dauer: dauer) }

    /// Die Kennung vor #56, falls sie anders war; Daten von damals werden darüber noch gefunden.
    public var fruehereKennung: Buchkennung? {
        fruehererOriginalname.map { Buchkennung(originalname: $0, dauer: dauer) }
    }

    /// Ob die Datei Kapitelmarken hat; ohne sie ist das ganze Buch ein Kapitel.
    public var hatKapitelmarken: Bool { kapitel.count > 1 }

    /// Das Kapitel, in dem `position` liegt.
    public func kapitel(bei position: TimeInterval) -> Kapitel? {
        kapitelindex(bei: position).map { kapitel[$0] }
    }

    /// Wie jedes Kapitel in der Kapitelliste erscheint, wenn die Wiedergabe bei `position` steht.
    public func kapitelstaende(bei position: TimeInterval) -> [Kapitelstand] {
        let aktuell = kapitelindex(bei: position)
        return kapitel.indices.map { index in
            guard let aktuell else { return .spaeter }
            if index < aktuell { return .gehoert }
            return index == aktuell ? .aktuell : .spaeter
        }
    }

    /// Nummer des Kapitels, in dem `position` liegt, ab 1.
    public func kapitelnummer(bei position: TimeInterval) -> Int? {
        kapitelindex(bei: position).map { $0 + 1 }
    }

    /// Ob `position` am Ende des Buchs steht; ein Buch ohne Länge ist nie zu Ende.
    func istAmEnde(bei position: TimeInterval) -> Bool {
        dauer > 0 && position >= dauer
    }

    /// Index des Kapitels, in dem `position` liegt.
    func kapitelindex(bei position: TimeInterval) -> Int? {
        kapitel.lastIndex { $0.beginn <= position } ?? (kapitel.isEmpty ? nil : 0)
    }
}

/// Wo ein Kapitel relativ zur Position steht: davor, darin oder danach.
public enum Kapitelstand: Sendable, Hashable {
    case gehoert, aktuell, spaeter
}

/// Ein Abschnitt eines Buchs, aus den Kapitelmarken der Datei.
public struct Kapitel: Sendable, Hashable, Codable {
    /// Aus dem Titel der Kapitelmarke, sonst „Kapitel <n>“.
    public let name: String
    public let beginn: TimeInterval
    public let ende: TimeInterval

    public init(name: String, beginn: TimeInterval, ende: TimeInterval) {
        self.name = name
        self.beginn = beginn
        self.ende = ende
    }

    public var dauer: TimeInterval { ende - beginn }

    /// Wie viel des Kapitels bei `position` im Buch gehört ist, 0…1.
    public func anteilGehoert(bei position: TimeInterval) -> Double {
        guard dauer > 0 else { return position >= ende ? 1 : 0 }
        return ((position - beginn) / dauer).begrenzt(auf: 0...1)
    }
}
