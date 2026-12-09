import Foundation

/// Was die App je Buch merkt. Hängt an der Buchkennung, nicht am Pfad (ADR 0002).
public struct Buchdaten: Sendable, Hashable {
    public var kennung: Buchkennung
    public var position: TimeInterval
    /// Wiedergabetempo des Buchs, 1 = normal.
    public var tempo: Double
    /// Wann das Buch zuletzt lief; nil, solange es nie lief.
    public var zuletztGehoert: Date?

    public init(kennung: Buchkennung, position: TimeInterval = 0, tempo: Double = 1, zuletztGehoert: Date? = nil) {
        self.kennung = kennung
        self.position = position
        self.tempo = tempo
        self.zuletztGehoert = zuletztGehoert
    }
}

/// Speicher für Buchdaten ohne eigene Logik. Welcher Eintrag zu welchem Buch gehört, entscheidet
/// `Bibliotheksdaten`.
@MainActor
public protocol BuchdatenSpeicher: AnyObject {
    func alleBuchdaten() -> [Buchdaten]
    /// Ersetzt den Eintrag mit der Kennung `alt` (oder legt einen neuen an, wenn `alt` nil ist).
    func speichere(_ daten: Buchdaten, statt alt: Buchkennung?)
}

/// Fortschritt, Tempo und letzte Wiedergabe je Buch, wiedererkannt über die Buchkennung.
@MainActor
public final class Bibliotheksdaten {
    private let speicher: BuchdatenSpeicher

    public init(speicher: BuchdatenSpeicher) {
        self.speicher = speicher
    }

    /// Die gemerkte Position eines Buchs, auch wenn die Datei inzwischen anders heißt oder liegt.
    public func position(für buch: Buch) -> TimeInterval? {
        eintrag(für: buch.kennung)?.position
    }

    /// `zuletztGehoert`: Das Buch lief bis zu diesem Zeitpunkt; ohne Angabe bleibt der alte Wert.
    public func merke(position: TimeInterval, zuletztGehoert: Date? = nil, für buch: Buch) {
        aendere(buch) { daten in
            daten.position = position
            if let zuletztGehoert { daten.zuletztGehoert = zuletztGehoert }
        }
    }

    /// Wann das Buch zuletzt lief.
    public func zuletztGehoert(_ buch: Buch) -> Date? {
        eintrag(für: buch.kennung)?.zuletztGehoert
    }

    /// Das gemerkte Tempo eines Buchs.
    public func tempo(für buch: Buch) -> Double? {
        eintrag(für: buch.kennung)?.tempo
    }

    public func merke(tempo: Double, für buch: Buch) {
        aendere(buch) { $0.tempo = tempo }
    }

    /// Ändert den Eintrag des Buchs (oder legt ihn an) und behält, was die Änderung nicht berührt.
    /// Der Eintrag bekommt dabei die heutige Kennung des Buchs.
    private func aendere(_ buch: Buch, _ aenderung: (inout Buchdaten) -> Void) {
        let alt = eintrag(für: buch.kennung)
        var neu = alt ?? Buchdaten(kennung: buch.kennung)
        neu.kennung = buch.kennung
        aenderung(&neu)
        guard neu != alt else { return }
        speicher.speichere(neu, statt: alt?.kennung)
    }

    private func eintrag(für kennung: Buchkennung) -> Buchdaten? {
        let passende = speicher.alleBuchdaten().filter { $0.kennung.passt(zu: kennung) }
        return passende.min { abs($0.kennung.dauer - kennung.dauer) < abs($1.kennung.dauer - kennung.dauer) }
    }
}

/// Buchdaten nur im Arbeitsspeicher: für Tests und Vorschauen.
@MainActor
public final class SpeicherImArbeitsspeicher: BuchdatenSpeicher {
    private var eintraege: [Buchdaten] = []

    public init() {}

    public func alleBuchdaten() -> [Buchdaten] { eintraege }

    public func speichere(_ daten: Buchdaten, statt alt: Buchkennung?) {
        if let alt, let index = eintraege.firstIndex(where: { $0.kennung == alt }) {
            eintraege[index] = daten
        } else {
            eintraege.append(daten)
        }
    }
}
