import Foundation
import Observation

/// Nimmt Befehle (abspielen, Pause, springen, spulen) und liefert den Zustand der Wiedergabe.
/// Merkt die Position je Buch in den Bibliotheksdaten.
@MainActor
@Observable
public final class Abspielsteuerung {
    /// Sprungweiten im Hörbuch-Player.
    public static let sprungZurueck: TimeInterval = 15
    public static let sprungVor: TimeInterval = 30
    /// Während der Wiedergabe wird die Position höchstens so oft gespeichert; bei Pause, Sprung,
    /// Buchwechsel und Ende immer.
    static let speicherabstand: TimeInterval = 5
    /// So lange nach dem Kapitelanfang führt „Kapitel zurück“ ins vorige Kapitel statt an den
    /// Anfang des aktuellen, wie bei „Zurück“ in Musik-Playern.
    static let kapitelanfang: TimeInterval = 3

    public private(set) var buch: Buch?
    public private(set) var position: TimeInterval = 0
    public private(set) var spielt = false

    @ObservationIgnored private let engine: AudioEngine
    @ObservationIgnored private let daten: Bibliotheksdaten
    @ObservationIgnored private var gemerkt: TimeInterval?

    public init(engine: AudioEngine, daten: Bibliotheksdaten) {
        self.engine = engine
        self.daten = daten
        engine.beiFortschritt = { [weak self] position in self?.fortschritt(position) }
        engine.beiEnde = { [weak self] in self?.zuEnde() }
        engine.beiAnhalten = { [weak self] in self?.angehalten() }
    }

    /// Das Kapitel an der aktuellen Position.
    public var kapitel: Kapitel? { buch?.kapitel(bei: position) }

    /// Wie weit die Position im aktuellen Kapitel ist.
    public var positionImKapitel: TimeInterval {
        guard let kapitel else { return 0 }
        return (position - kapitel.beginn).begrenzt(auf: 0...kapitel.dauer)
    }

    /// Anteil des Buchs bis zur Position, 0…1.
    public var anteilGehoert: Double {
        guard let buch, buch.dauer > 0 else { return 0 }
        return (position / buch.dauer).begrenzt(auf: 0...1)
    }

    /// Nummer des aktuellen Kapitels, ab 1.
    public var kapitelnummer: Int? {
        guard let buch, let kapitel else { return nil }
        return buch.kapitel.firstIndex(of: kapitel).map { $0 + 1 }
    }

    /// Ob „Kapitel vor“ etwas tut.
    public var hatNaechstesKapitel: Bool {
        guard let buch, let nummer = kapitelnummer else { return false }
        return nummer < buch.kapitel.count
    }

    // MARK: - Befehle

    /// Spielt `buch` ab der gemerkten Position. Läuft es schon, spielt es einfach weiter.
    public func abspielen(_ buch: Buch) {
        guard buch.abspielbar else { return }
        if self.buch?.kennung != buch.kennung {
            merken()
            self.buch = buch
            position = daten.position(für: buch) ?? 0
            gemerkt = position
            engine.laden(buch.url, ab: position)
        } else if self.buch?.url != buch.url {
            // Dasselbe Buch, inzwischen umbenannt oder verschoben.
            self.buch = buch
            engine.laden(buch.url, ab: position)
        }
        fortsetzen()
    }

    public func fortsetzen() {
        guard let buch else { return }
        if position >= buch.dauer {
            spulen(zu: 0)
        }
        engine.abspielen()
        spielt = true
    }

    public func pausieren() {
        engine.pausieren()
        spielt = false
        merken()
    }

    public func abspielenOderPausieren() {
        spielt ? pausieren() : fortsetzen()
    }

    public func zurueckspringen() { spulen(zu: position - Self.sprungZurueck) }
    public func vorspringen() { spulen(zu: position + Self.sprungVor) }

    /// Springt an den Anfang des nächsten Kapitels.
    public func kapitelVor() {
        guard let buch, let nummer = kapitelnummer, hatNaechstesKapitel else { return }
        spulen(zu: buch.kapitel[nummer].beginn)
    }

    /// Springt an den Anfang des aktuellen Kapitels; steht die Position schon kurz dahinter, an den
    /// Anfang des vorigen.
    public func kapitelZurueck() {
        guard let buch, let kapitel, let nummer = kapitelnummer else { return }
        if positionImKapitel > Self.kapitelanfang || nummer == 1 {
            spulen(zu: kapitel.beginn)
        } else {
            spulen(zu: buch.kapitel[nummer - 2].beginn)
        }
    }

    /// Springt an den Anfang von `kapitel`.
    public func springe(zu kapitel: Kapitel) {
        spulen(zu: kapitel.beginn)
    }

    /// Springt an `ziel`, begrenzt auf das Buch.
    public func spulen(zu ziel: TimeInterval) {
        guard let buch else { return }
        position = ziel.begrenzt(auf: 0...buch.dauer)
        engine.spulen(zu: position)
        merken()
    }

    // MARK: - Meldungen der Engine

    private func fortschritt(_ neu: TimeInterval) {
        position = neu
        if abs(position - (gemerkt ?? -.infinity)) >= Self.speicherabstand {
            merken()
        }
    }

    private func angehalten() {
        spielt = false
        merken()
    }

    private func zuEnde() {
        position = buch?.dauer ?? position
        spielt = false
        merken()
    }

    private func merken() {
        guard let buch else { return }
        daten.merke(position: position, für: buch)
        gemerkt = position
    }
}

extension Comparable {
    func begrenzt(auf bereich: ClosedRange<Self>) -> Self {
        min(max(self, bereich.lowerBound), bereich.upperBound)
    }
}
