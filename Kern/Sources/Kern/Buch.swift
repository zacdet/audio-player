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

    public init(
        url: URL, pfad: String, originalname: String, autor: String? = nil, dauer: TimeInterval,
        hatCover: Bool = false, abspielbar: Bool = true, kapitel: [Kapitel]? = nil
    ) {
        self.url = url
        self.pfad = pfad
        self.originalname = originalname
        self.autor = autor
        self.dauer = dauer
        self.hatCover = hatCover
        self.abspielbar = abspielbar
        self.kapitel = kapitel ?? (abspielbar ? [Kapitel(name: originalname, beginn: 0, ende: dauer)] : [])
    }

    public var id: String { pfad }

    /// Wie das Buch in der App heißt. Korrekturen kommen mit einem späteren Ticket.
    public var name: String { originalname }

    /// Woran das Buch wiedererkannt wird, auch nach Umbenennen oder Verschieben.
    public var kennung: Buchkennung { Buchkennung(originalname: originalname, dauer: dauer) }

    /// Ob die Datei Kapitelmarken hat; ohne sie ist das ganze Buch ein Kapitel.
    public var hatKapitelmarken: Bool { kapitel.count > 1 }

    /// Das Kapitel, in dem `position` liegt.
    public func kapitel(bei position: TimeInterval) -> Kapitel? {
        kapitel.last { $0.beginn <= position } ?? kapitel.first
    }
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
