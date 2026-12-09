import Foundation
import Observation

/// Nimmt Befehle (abspielen, Pause, springen, spulen, Tempo) und liefert den Zustand der Wiedergabe.
/// Merkt Position, Tempo und den Zeitpunkt der letzten Wiedergabe je Buch in den Bibliotheksdaten.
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
    static let kapitelZurueckSchwelle: TimeInterval = 3
    /// Lief ein Buch länger nicht, setzt es beim Fortsetzen um `wiedereinstieg` früher ein.
    static let langePause: TimeInterval = 60 * 60
    static let wiedereinstieg: TimeInterval = 10
    /// Tempo in Schritten von `tempoSchritt` innerhalb von `tempoBereich`.
    public static let tempoBereich: ClosedRange<Double> = 0.5...3.0
    public static let tempoSchritt: Double = 0.25

    public private(set) var buch: Buch?
    public private(set) var position: TimeInterval = 0
    public private(set) var spielt = false
    /// Tempo des aktuellen Buchs, 1 = normal.
    public private(set) var tempo: Double = 1

    @ObservationIgnored private let engine: AudioEngine
    /// Fortschritt, Status und Lesezeichen aller Bücher; selbst beobachtbar.
    @ObservationIgnored public let daten: Bibliotheksdaten
    @ObservationIgnored private let uhr: any Uhr
    @ObservationIgnored private var gemerkt: TimeInterval?

    public init(engine: AudioEngine, daten: Bibliotheksdaten, uhr: any Uhr = Systemuhr()) {
        self.engine = engine
        self.daten = daten
        self.uhr = uhr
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
        buch?.kapitelnummer(bei: position)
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
            merken(gehoert: spielt)
            // `laden` hält die Engine an; das neue Buch läuft noch nicht.
            spielt = false
            self.buch = buch
            position = daten.position(für: buch) ?? 0
            gemerkt = position
            tempo = daten.tempo(für: buch) ?? 1
            engine.setzeTempo(tempo)
            engine.laden(buch.url, ab: position)
        } else if self.buch?.url != buch.url {
            // Dasselbe Buch, inzwischen umbenannt oder verschoben.
            self.buch = buch
            engine.laden(buch.url, ab: position)
        }
        fortsetzen()
    }

    /// Spielt weiter. Lief das Buch länger als `langePause` nicht, setzt es `wiedereinstieg` früher ein.
    public func fortsetzen() {
        guard let buch else { return }
        if position >= buch.dauer {
            spulen(zu: 0)
        } else if !spielt, let zuletzt = daten.zuletztGehoert(buch),
                  uhr.jetzt.timeIntervalSince(zuletzt) > Self.langePause {
            spulen(zu: position - Self.wiedereinstieg)
        }
        engine.abspielen()
        spielt = true
        merken(gehoert: true)
    }

    public func pausieren() {
        let lief = spielt
        engine.pausieren()
        spielt = false
        merken(gehoert: lief)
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
        if positionImKapitel > Self.kapitelZurueckSchwelle || nummer == 1 {
            spulen(zu: kapitel.beginn)
        } else {
            spulen(zu: buch.kapitel[nummer - 2].beginn)
        }
    }

    /// Springt an den Anfang von `kapitel`.
    public func springen(zu kapitel: Kapitel) {
        spulen(zu: kapitel.beginn)
    }

    /// Springt an `ziel`, begrenzt auf das Buch. Eine in der Pause gewählte Stelle gilt als frisch
    /// gehört: Beim Fortsetzen geht es dort weiter, ohne Wiedereinstieg.
    public func spulen(zu ziel: TimeInterval) {
        guard let buch else { return }
        position = ziel.begrenzt(auf: 0...buch.dauer)
        engine.spulen(zu: position)
        merken(gehoert: true)
    }

    // MARK: - Lesezeichen

    /// Setzt ein Lesezeichen bei `stelle`, ohne Angabe an der aktuellen Stelle. Wer erst nach einer
    /// Notiz fragt, merkt sich die Stelle vorher: Die Wiedergabe läuft beim Tippen weiter.
    public func lesezeichenSetzen(bei stelle: TimeInterval? = nil, notiz: String? = nil) {
        guard let buch else { return }
        daten.setzeLesezeichen(bei: stelle ?? position, notiz: notiz, erstellt: uhr.jetzt, für: buch)
    }

    /// Springt an die Stelle des Lesezeichens.
    public func springen(zu lesezeichen: Lesezeichen) {
        spulen(zu: lesezeichen.position)
    }

    // MARK: - Status

    /// Setzt den Status eines Buchs von Hand. Ist es das geladene Buch, hält die Wiedergabe an und
    /// steht danach dort, wo der Status es verlangt (neu: vorn, gehört: am Ende).
    public func setzeStatus(_ status: Buchstatus, für buch: Buch) {
        guard buch.kennung == self.buch?.kennung else {
            daten.setzeStatus(status, für: buch)
            return
        }
        if spielt { pausieren() }
        daten.setzeStatus(status, für: buch)
        position = daten.position(für: buch) ?? 0
        gemerkt = position
        engine.spulen(zu: position)
    }

    // MARK: - Tempo

    /// Wie lange das Buch ab der Position beim aktuellen Tempo noch dauert.
    public var restzeitBeiTempo: TimeInterval {
        guard let buch else { return 0 }
        return max(buch.dauer - position, 0) / tempo
    }

    public func schneller() { setzeTempo(tempo + Self.tempoSchritt) }
    public func langsamer() { setzeTempo(tempo - Self.tempoSchritt) }

    /// Setzt das Tempo des aktuellen Buchs, gerundet auf den nächsten Schritt und begrenzt.
    public func setzeTempo(_ neu: Double) {
        guard let buch else { return }
        let gerastert = (neu / Self.tempoSchritt).rounded() * Self.tempoSchritt
        tempo = gerastert.begrenzt(auf: Self.tempoBereich)
        engine.setzeTempo(tempo)
        daten.merke(tempo: tempo, für: buch)
    }

    // MARK: - Meldungen der Engine

    private func fortschritt(_ neu: TimeInterval) {
        position = neu
        if abs(position - (gemerkt ?? -.infinity)) >= Self.speicherabstand {
            merken(gehoert: true)
        }
    }

    private func angehalten() {
        spielt = false
        merken(gehoert: true)
    }

    private func zuEnde() {
        position = buch?.dauer ?? position
        spielt = false
        merken(gehoert: true)
    }

    /// Speichert die Position; `gehoert`: Das Buch lief bis eben, der Zeitpunkt wird mit gemerkt.
    private func merken(gehoert: Bool) {
        guard let buch else { return }
        daten.merke(position: position, zuletztGehoert: gehoert ? uhr.jetzt : nil, für: buch)
        gemerkt = position
    }
}

extension Comparable {
    func begrenzt(auf bereich: ClosedRange<Self>) -> Self {
        min(max(self, bereich.lowerBound), bereich.upperBound)
    }
}
