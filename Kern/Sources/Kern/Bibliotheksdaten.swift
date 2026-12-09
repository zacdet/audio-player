import Foundation
import Observation

/// Was die App je Buch merkt. Hängt an der Buchkennung, nicht am Pfad (ADR 0002).
public struct Buchdaten: Sendable, Hashable {
    public var kennung: Buchkennung
    public var position: TimeInterval
    /// Wiedergabetempo des Buchs, 1 = normal.
    public var tempo: Double
    /// Wann das Buch zuletzt lief; nil, solange es nie lief.
    public var zuletztGehoert: Date?
    /// In beliebiger Reihenfolge; `Bibliotheksdaten` sortiert nach Position.
    public var lesezeichen: [Lesezeichen]
    /// nil bei Daten von vor dem Status; dann leitet `Bibliotheksdaten` ihn aus der Position ab.
    public var status: Buchstatus?

    public init(
        kennung: Buchkennung, position: TimeInterval = 0, tempo: Double = 1, zuletztGehoert: Date? = nil,
        lesezeichen: [Lesezeichen] = [], status: Buchstatus? = nil
    ) {
        self.kennung = kennung
        self.position = position
        self.tempo = tempo
        self.zuletztGehoert = zuletztGehoert
        self.lesezeichen = lesezeichen
        self.status = status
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

/// Fortschritt, Tempo, letzte Wiedergabe und Lesezeichen je Buch, wiedererkannt über die Buchkennung.
///
/// Beobachtbar: Ansichten, die hier lesen, erneuern sich nach jeder Änderung.
@MainActor
@Observable
public final class Bibliotheksdaten {
    @ObservationIgnored private let speicher: BuchdatenSpeicher
    /// Zählt Änderungen, damit Lesende sie beobachten; der Inhalt liegt im Speicher.
    private var stand = 0

    public init(speicher: BuchdatenSpeicher) {
        self.speicher = speicher
    }

    /// Die gemerkte Position eines Buchs, auch wenn die Datei inzwischen anders heißt oder liegt.
    public func position(für buch: Buch) -> TimeInterval? {
        eintrag(für: buch.kennung)?.position
    }

    /// `zuletztGehoert`: Das Buch lief bis zu diesem Zeitpunkt; ohne Angabe bleibt der alte Wert.
    /// Der Status folgt: am Ende gehört, nach Hören oder mit Fortschritt angefangen, sonst wie bisher.
    public func merke(position: TimeInterval, zuletztGehoert: Date? = nil, für buch: Buch) {
        aendere(buch) { daten in
            daten.position = position
            if let zuletztGehoert { daten.zuletztGehoert = zuletztGehoert }
            if buch.dauer > 0, position >= buch.dauer {
                daten.status = .gehoert
            } else if zuletztGehoert != nil || position > 0 {
                daten.status = .angefangen
            }
        }
    }

    // MARK: - Status

    /// Der Status eines Buchs; ohne Daten neu.
    public func status(für buch: Buch) -> Buchstatus {
        guard let daten = eintrag(für: buch.kennung) else { return .neu }
        if let status = daten.status { return status }
        if buch.dauer > 0, daten.position >= buch.dauer { return .gehoert }
        return daten.position > 0 || daten.zuletztGehoert != nil ? .angefangen : .neu
    }

    /// Setzt den Status von Hand. Neu beginnt das Buch vorn und vergisst, wann es lief; gehört
    /// steht es am Ende; angefangen beginnt ein gehörtes Buch vorn.
    public func setzeStatus(_ status: Buchstatus, für buch: Buch) {
        aendere(buch) { daten in
            daten.status = status
            switch status {
            case .neu:
                daten.position = 0
                daten.zuletztGehoert = nil
            case .gehoert:
                daten.position = buch.dauer
            case .angefangen:
                if daten.position >= buch.dauer { daten.position = 0 }
            }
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

    // MARK: - Weiterhören

    /// Das Buch aus `buecher`, das zuletzt lief und angefangen ist; gehörte und neue zählen nicht.
    public func weiterhoeren(aus buecher: [Buch]) -> Buch? {
        let kandidaten = buecher.compactMap { buch -> (Buch, Date)? in
            guard status(für: buch) == .angefangen, let zuletzt = zuletztGehoert(buch) else { return nil }
            return (buch, zuletzt)
        }
        return kandidaten.max { $0.1 < $1.1 }?.0
    }

    // MARK: - Lesezeichen

    /// Die Lesezeichen eines Buchs, nach Position.
    public func lesezeichen(für buch: Buch) -> [Lesezeichen] {
        (eintrag(für: buch.kennung)?.lesezeichen ?? []).sorted { $0.position < $1.position }
    }

    /// Setzt ein Lesezeichen bei `position`; eine leere Notiz zählt als keine.
    @discardableResult
    public func setzeLesezeichen(bei position: TimeInterval, notiz: String? = nil, erstellt: Date, für buch: Buch) -> Lesezeichen {
        let neu = Lesezeichen(position: position, notiz: notiz, erstellt: erstellt)
        aendere(buch) { $0.lesezeichen.append(neu) }
        return neu
    }

    public func loesche(_ lesezeichen: Lesezeichen, für buch: Buch) {
        aendere(buch) { $0.lesezeichen.removeAll { $0.id == lesezeichen.id } }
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
        stand += 1
    }

    private func eintrag(für kennung: Buchkennung) -> Buchdaten? {
        _ = stand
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
