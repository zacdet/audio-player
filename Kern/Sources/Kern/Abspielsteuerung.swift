import Foundation
import Observation

/// Nimmt Befehle (abspielen, Pause, springen, spulen) und liefert den Zustand der Wiedergabe.
/// Merkt die Position je Buch in den Bibliotheksdaten.
@MainActor
@Observable
public final class Abspielsteuerung {
    /// Sprungweiten im Hörbuch-Player.
    public static let zurueck: TimeInterval = 15
    public static let vor: TimeInterval = 30

    public private(set) var buch: Buch?
    public private(set) var position: TimeInterval = 0
    public private(set) var spielt = false

    @ObservationIgnored private let engine: AudioEngine
    @ObservationIgnored private let daten: Bibliotheksdaten

    public init(engine: AudioEngine, daten: Bibliotheksdaten) {
        self.engine = engine
        self.daten = daten
        engine.beiFortschritt = { [weak self] position in self?.fortschritt(position) }
        engine.beiEnde = { [weak self] in self?.zuEnde() }
    }

    /// Das Kapitel an der aktuellen Position.
    public var kapitel: Kapitel? { buch?.kapitel(bei: position) }

    /// Nummer des aktuellen Kapitels, ab 1.
    public var kapitelnummer: Int? {
        guard let buch, let kapitel else { return nil }
        return buch.kapitel.firstIndex(of: kapitel).map { $0 + 1 }
    }

    // MARK: - Befehle

    /// Spielt `buch` ab der gemerkten Position. Läuft es schon, spielt es einfach weiter.
    public func abspielen(_ buch: Buch) {
        guard buch.abspielbar else { return }
        if self.buch?.kennung != buch.kennung {
            merken()
            self.buch = buch
            position = daten.position(für: buch) ?? 0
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

    public func umschalten() {
        spielt ? pausieren() : fortsetzen()
    }

    public func zurueckspringen() { spulen(zu: position - Self.zurueck) }
    public func vorspringen() { spulen(zu: position + Self.vor) }

    /// Springt an `ziel`, begrenzt auf das Buch.
    public func spulen(zu ziel: TimeInterval) {
        guard let buch else { return }
        position = min(max(ziel, 0), buch.dauer)
        engine.spulen(zu: position)
        merken()
    }

    // MARK: - Meldungen der Engine

    private func fortschritt(_ neu: TimeInterval) {
        position = neu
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
    }
}
