import Foundation

/// Ein Hörbuch: genau eine Audiodatei im Quellordner `Hörbücher/`.
public struct Buch: Sendable, Hashable, Identifiable {
    /// Wo die Datei liegt.
    public let url: URL
    /// Pfad relativ zum Quellordner, z. B. `Die Testreihe/Band 2.m4b`.
    public let pfad: String
    /// Name ohne Korrektur: Titel-Tag, sonst Dateiname ohne YouTube-ID.
    public let originalname: String
    public let autor: String?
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
        url: URL, pfad: String, originalname: String, autor: String? = nil, dauer: TimeInterval,
        hatCover: Bool = false, abspielbar: Bool = true, kapitel: [Kapitel]? = nil,
        serieAusTag: String? = nil, teilAusTag: String? = nil, korrektur: Buchkorrektur = .keine
    ) {
        self.url = url
        self.pfad = pfad
        self.originalname = originalname
        self.autor = autor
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
public struct Kapitel: Sendable, Hashable {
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
