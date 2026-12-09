import Foundation

/// Was die App je Buch merkt. Hängt an der Buchkennung, nicht am Pfad (ADR 0002).
public struct Buchdaten: Sendable, Hashable {
    public var kennung: Buchkennung
    public var position: TimeInterval

    public init(kennung: Buchkennung, position: TimeInterval) {
        self.kennung = kennung
        self.position = position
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

/// Fortschritt je Buch, wiedererkannt über die Buchkennung.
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

    public func merke(position: TimeInterval, für buch: Buch) {
        let alt = eintrag(für: buch.kennung)
        guard alt?.position != position || alt?.kennung != buch.kennung else { return }
        speicher.speichere(Buchdaten(kennung: buch.kennung, position: position), statt: alt?.kennung)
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
