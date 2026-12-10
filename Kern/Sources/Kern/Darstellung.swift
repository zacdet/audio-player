import Foundation

/// Hell und Dunkel: wie das iPhone (System) oder fest gewählt.
public enum Erscheinungsbild: String, CaseIterable, Sendable {
    case system
    case hell
    case dunkel

    /// Wie die Wahl in den Einstellungen heißt.
    public var bezeichnung: String {
        switch self {
        case .system: "System"
        case .hell: "Hell"
        case .dunkel: "Dunkel"
        }
    }
}

/// Eine Farbe im sRGB-Raum, je Kanal 0…255.
public struct Farbwert: Sendable, Hashable {
    public var rot: Int
    public var gruen: Int
    public var blau: Int

    public init(rot: Int, gruen: Int, blau: Int) {
        self.rot = Self.begrenzt(rot)
        self.gruen = Self.begrenzt(gruen)
        self.blau = Self.begrenzt(blau)
    }

    /// Aus Anteilen 0…1, wie Farbwähler sie liefern; gerundet, Werte außerhalb von sRGB begrenzt.
    public init(anteilRot rot: Double, gruen: Double, blau: Double) {
        self.init(rot: Self.kanal(rot), gruen: Self.kanal(gruen), blau: Self.kanal(blau))
    }

    /// Aus `#RRGGBB` oder `RRGGBB`; nil bei anderem Text.
    public init?(hex: String) {
        let ziffern = hex.hasPrefix("#") ? hex.dropFirst() : Substring(hex)
        guard ziffern.count == 6, ziffern.allSatisfy(\.isHexDigit), let zahl = Int(ziffern, radix: 16) else { return nil }
        self.init(rot: zahl >> 16 & 0xFF, gruen: zahl >> 8 & 0xFF, blau: zahl & 0xFF)
    }

    /// `#RRGGBB` in Großbuchstaben.
    public var hex: String {
        String(format: "#%02X%02X%02X", rot, gruen, blau)
    }

    /// Die Kanäle als Anteile 0…1.
    public var anteile: (rot: Double, gruen: Double, blau: Double) {
        (Double(rot) / 255, Double(gruen) / 255, Double(blau) / 255)
    }

    private static func begrenzt(_ wert: Int) -> Int { min(max(wert, 0), 255) }

    private static func kanal(_ anteil: Double) -> Int {
        anteil.isFinite ? Int((min(max(anteil, 0), 1) * 255).rounded()) : 0
    }
}

/// Die sechs Vorschläge der Einstellungen, in dieser Reihenfolge.
public enum Akzentvorschlag: String, CaseIterable, Sendable {
    case orange
    case blau
    case gruen
    case violett
    case rot
    case schwarz

    public var bezeichnung: String {
        switch self {
        case .orange: "Orange"
        case .blau: "Blau"
        case .gruen: "Grün"
        case .violett: "Violett"
        case .rot: "Rot"
        case .schwarz: "Schwarz"
        }
    }

    public var farbwert: Farbwert {
        switch self {
        case .orange: Farbwert(rot: 0xD9, gruen: 0x53, blau: 0x1E)
        case .blau: Farbwert(rot: 0x2F, gruen: 0x6F, blau: 0xDB)
        case .gruen: Farbwert(rot: 0x3C, gruen: 0x7D, blau: 0x5A)
        case .violett: Farbwert(rot: 0x8A, gruen: 0x4F, blau: 0xBF)
        case .rot: Farbwert(rot: 0xC2, gruen: 0x36, blau: 0x4F)
        case .schwarz: Farbwert(rot: 0x15, gruen: 0x15, blau: 0x14)
        }
    }
}

/// Die Akzentfarbe der App: einer der Vorschläge oder eine eigene aus dem Farbwähler.
public enum Akzentfarbe: Sendable, Hashable {
    case vorschlag(Akzentvorschlag)
    case eigene(Farbwert)

    /// Orange, wie im Mockup.
    public static let standard = Akzentfarbe.vorschlag(.orange)

    public var farbwert: Farbwert {
        switch self {
        case let .vorschlag(vorschlag): vorschlag.farbwert
        case let .eigene(farbwert): farbwert
        }
    }

    /// Eine eigene Farbe, die genau einem Vorschlag gleicht, gilt als dieser Vorschlag.
    var vereinheitlicht: Akzentfarbe {
        guard case let .eigene(farbwert) = self,
              let vorschlag = Akzentvorschlag.allCases.first(where: { $0.farbwert == farbwert }) else { return self }
        return .vorschlag(vorschlag)
    }

    /// Zum Speichern: der Name des Vorschlags oder `#RRGGBB`.
    var gespeichert: String {
        switch self {
        case let .vorschlag(vorschlag): vorschlag.rawValue
        case let .eigene(farbwert): farbwert.hex
        }
    }

    /// Aus dem gespeicherten Text; nil bei unbekanntem.
    init?(gespeichert text: String) {
        if let vorschlag = Akzentvorschlag(rawValue: text) {
            self = .vorschlag(vorschlag)
        } else if let farbwert = Farbwert(hex: text) {
            self = Akzentfarbe.eigene(farbwert).vereinheitlicht
        } else {
            return nil
        }
    }
}

/// Erscheinungsbild und Akzentfarbe, wie die Einstellungen sie festlegen.
public struct Darstellung: Sendable, Hashable {
    public var erscheinungsbild: Erscheinungsbild
    public var akzentfarbe: Akzentfarbe

    public init(erscheinungsbild: Erscheinungsbild = .system, akzentfarbe: Akzentfarbe = .standard) {
        self.erscheinungsbild = erscheinungsbild
        self.akzentfarbe = akzentfarbe
    }

    /// Ohne gespeicherte Wahl: System und Orange.
    public static let standard = Darstellung()
}
