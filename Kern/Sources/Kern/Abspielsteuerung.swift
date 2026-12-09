import Foundation
import Observation

/// Nimmt Befehle (abspielen, Pause, springen, spulen, Tempo, Titel weiter/zurück, Moduswechsel) und
/// liefert den Zustand der Wiedergabe samt Mini-Player-Inhalt. Geladen ist ein Buch oder ein Titel, nie
/// beides; das zuletzt Gespielte des anderen Modus bleibt für den Mini-Player gemerkt. Merkt Position,
/// Tempo und den Zeitpunkt der letzten Wiedergabe je Buch und den letzten Modus in den
/// Bibliotheksdaten; Musik merkt sich ihre Stelle nur, solange die App läuft.
@MainActor
@Observable
public final class Abspielsteuerung {
    /// Sprungweiten im Hörbuch-Player.
    public static let sprungZurueck: TimeInterval = 15
    public static let sprungVor: TimeInterval = 30
    /// Während der Wiedergabe wird die Position höchstens so oft gespeichert; bei Pause, Sprung,
    /// Buchwechsel und Ende immer.
    static let speicherabstand: TimeInterval = 5
    /// So lange nach dem Anfang eines Kapitels bzw. Titels führt „Zurück“ zum vorigen statt an den
    /// Anfang des aktuellen, wie in Musik-Playern üblich.
    static let zurueckSchwelle: TimeInterval = 3
    /// Lief ein Buch länger nicht, setzt es beim Fortsetzen um `wiedereinstieg` früher ein.
    static let langePause: TimeInterval = 60 * 60
    static let wiedereinstieg: TimeInterval = 10
    /// Tempo in Schritten von `tempoSchritt` innerhalb von `tempoBereich`.
    public static let tempoBereich: ClosedRange<Double> = 0.5...3.0
    public static let tempoSchritt: Double = 0.25

    public private(set) var buch: Buch?
    /// Der geladene Musiktitel.
    public private(set) var titel: Titel?
    /// Die Titel, die nacheinander laufen (etwa ein Album), nur abspielbare; leer bei einem Buch.
    public private(set) var folge: [Titel] = []
    public private(set) var position: TimeInterval = 0
    public private(set) var spielt = false
    /// Tempo des aktuellen Buchs, 1 = normal.
    public private(set) var tempo: Double = 1
    /// Der Modus, den die App gerade zeigt; unabhängig davon, was geladen ist.
    public private(set) var aktiverModus: Modus = .musik
    /// Das zuletzt gespielte Buch, solange Musik geladen ist; seine Position steht in `daten`.
    private var geparktesBuch: Buch?
    /// Die zuletzt gespielte Musik, solange ein Buch geladen ist. Musik merkt sich nichts in den
    /// Bibliotheksdaten, daher steht ihre Stelle hier.
    private var geparkteMusik: GeparkteMusik?

    @ObservationIgnored private let engine: AudioEngine
    /// Fortschritt, Status und Lesezeichen aller Bücher; selbst beobachtbar.
    @ObservationIgnored public let daten: Bibliotheksdaten
    @ObservationIgnored private let uhr: any Uhr
    @ObservationIgnored private var gemerkt: TimeInterval?
    /// Index von `titel` in `folge`.
    @ObservationIgnored private var stelle = 0

    public init(engine: AudioEngine, daten: Bibliotheksdaten, uhr: any Uhr = Systemuhr()) {
        self.engine = engine
        self.daten = daten
        self.uhr = uhr
        aktiverModus = daten.letzterModus ?? .musik
        engine.beiFortschritt = { [weak self] position in self?.fortschritt(position) }
        engine.beiEnde = { [weak self] in self?.zuEnde() }
        engine.beiAnhalten = { [weak self] in self?.angehalten() }
        engine.beiWechsel = { [weak self] in self?.gewechselt() }
    }

    /// Das geladene Buch bzw. der geladene Titel.
    public var geladen: Abspielinhalt? {
        if let buch { return .buch(buch) }
        return titel.map(Abspielinhalt.titel)
    }

    /// Zu welchem Modus das Geladene gehört; nil, solange nichts geladen ist.
    public var modus: Modus? { geladen?.modus }

    // MARK: - Modus und Mini-Player

    /// Wechselt den aktiven Modus und merkt ihn für den nächsten Start. Die Wiedergabe bleibt, wie
    /// sie ist.
    public func wechsleModus(zu neu: Modus) {
        aktiverModus = neu
        daten.merke(letzterModus: neu)
    }

    /// Was der Mini-Player zeigt: was läuft, auch aus dem anderen Modus; läuft nichts, das zuletzt
    /// Gespielte des aktiven Modus. Hat der aktive Modus noch nichts gespielt, bleibt das Pausierte
    /// aus dem anderen Modus stehen; nil, solange nie etwas lief.
    public var miniPlayer: MiniPlayer? {
        let jetzt = geladen.map { MiniPlayer(inhalt: $0, position: position, spielt: spielt) }
        if spielt || jetzt?.inhalt.modus == aktiverModus { return jetzt }
        return geparkt(im: aktiverModus) ?? jetzt
    }

    /// Das zuletzt Gespielte von `modus`, wenn es gerade nicht geladen ist.
    private func geparkt(im modus: Modus) -> MiniPlayer? {
        switch modus {
        case .hoerbuecher:
            geparktesBuch.map { MiniPlayer(inhalt: .buch($0), position: daten.position(für: $0) ?? 0, spielt: false) }
        case .musik:
            geparkteMusik.map { MiniPlayer(inhalt: .titel($0.titel), position: $0.position, spielt: false) }
        }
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
        buchLaden(buch)
        fortsetzen()
    }

    /// Lädt den Inhalt pausiert an seiner Stelle, ohne etwas zu starten; das bisher Geladene hält an
    /// und merkt seine Stelle. Musik setzt beim gemerkten Titel und an der gemerkten Stelle fort. Ist
    /// der Inhalt schon geladen (Buch: gleiche Kennung, Titel: gleicher Pfad), bleibt alles, wie es ist.
    public func laden(_ inhalt: Abspielinhalt) {
        switch inhalt {
        case let .buch(buch):
            guard buch.abspielbar else { return }
            buchLaden(buch)
        case let .titel(titel):
            guard titel.abspielbar, self.titel?.id != titel.id else { return }
            if let musik = geparkteMusik, musik.titel.id == titel.id {
                titelLaden(musik.folge, stelle: musik.stelle, ab: musik.position)
            } else {
                titelLaden([titel], stelle: 0)
            }
        }
    }

    /// Nach einem Neustart: Das zuletzt gehörte Buch erscheint im Mini-Player, ohne geladen zu werden.
    /// Kennt die Steuerung schon ein Buch aus dieser Sitzung, bleibt es dabei.
    public func zuletztGespielt(_ buch: Buch) {
        guard self.buch == nil, geparktesBuch == nil else { return }
        geparktesBuch = buch
    }

    /// Lädt `buch` pausiert an seiner gemerkten Position; ist es schon geladen, bleibt es, wie es ist.
    /// Lief Musik, merkt sie sich Titel, Folge und Stelle für den Mini-Player.
    private func buchLaden(_ buch: Buch) {
        if self.buch?.kennung != buch.kennung {
            merken(gehoert: spielt)
            if titel != nil {
                geparkteMusik = GeparkteMusik(folge: folge, stelle: stelle, position: position)
            }
            geparktesBuch = nil
            // `laden` hält die Engine an; das neue Buch läuft noch nicht.
            spielt = false
            titel = nil
            folge = []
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
    }

    /// Spielt weiter. Lief das Buch länger als `langePause` nicht, setzt es `wiedereinstieg` früher ein.
    public func fortsetzen() {
        guard let buch else {
            if titel != nil {
                engine.abspielen()
                spielt = true
            }
            return
        }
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
        if positionImKapitel > Self.zurueckSchwelle || nummer == 1 {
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
        guard let buch else {
            guard let titel else { return }
            position = ziel.begrenzt(auf: 0...titel.dauer)
            engine.spulen(zu: position)
            return
        }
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

    // MARK: - Musik

    /// Spielt `titel` der Reihe nach ab dem an `start`, lückenlos; nicht abspielbare werden
    /// übersprungen. Ein laufendes Buch hält an und merkt seine Position.
    public func abspielen(_ titel: [Titel], ab start: Int = 0) {
        let folge = titel.filter(\.abspielbar)
        guard !folge.isEmpty else { return }
        // Stelle in `folge` über die Zahl der abspielbaren Titel davor, nicht über Gleichheit: Derselbe
        // Titel kann mehrfach in einer Liste stehen.
        let gewaehlt = titel.indices.contains(start) ? titel[start...].firstIndex(where: \.abspielbar) : nil
        let stelle = gewaehlt.map { titel[..<$0].filter(\.abspielbar).count } ?? 0
        titelLaden(folge, stelle: stelle)
        fortsetzen()
    }

    /// Spielt die abspielbaren `titel` in zufälliger Reihenfolge, jeden einmal.
    public func zufaelligAbspielen(_ titel: [Titel]) {
        var zufall = SystemRandomNumberGenerator()
        zufaelligAbspielen(titel, zufall: &zufall)
    }

    public func zufaelligAbspielen(_ titel: [Titel], zufall: inout some RandomNumberGenerator) {
        abspielen(titel.filter(\.abspielbar).shuffled(using: &zufall))
    }

    /// Nächster Titel der Folge; nach dem letzten endet die Folge wie beim Ausspielen.
    public func naechsterTitel() {
        guard titel != nil else { return }
        guard stelle + 1 < folge.count else { return folgeZuEnde() }
        titelWechseln(zu: stelle + 1)
    }

    /// An den Anfang des Titels; steht die Position noch kurz dahinter, zum vorigen Titel.
    public func vorigerTitel() {
        guard titel != nil else { return }
        if position > Self.zurueckSchwelle || stelle == 0 {
            spulen(zu: 0)
        } else {
            titelWechseln(zu: stelle - 1)
        }
    }

    /// Lädt einen anderen Titel der Folge; lief die Wiedergabe, läuft sie weiter.
    private func titelWechseln(zu neueStelle: Int) {
        let lief = spielt
        titelLaden(folge, stelle: neueStelle)
        if lief { fortsetzen() }
    }

    /// Lädt `folge[stelle]` pausiert ab `start` und merkt den nächsten Titel für lückenloses
    /// Weiterspielen vor. Kommt die Steuerung von einem Buch, merkt sie dessen Position und spielt
    /// Musik mit 1,0×.
    private func titelLaden(_ folge: [Titel], stelle: Int, ab start: TimeInterval = 0) {
        if let buch {
            merken(gehoert: spielt)
            geparktesBuch = buch
            self.buch = nil
        }
        geparkteMusik = nil
        spielt = false
        tempo = 1
        engine.setzeTempo(1)
        self.folge = folge
        self.stelle = stelle
        titel = folge[stelle]
        position = start
        engine.laden(folge[stelle].url, ab: start)
        engine.vormerken(naechsterInFolge?.url)
    }

    private var naechsterInFolge: Titel? {
        stelle + 1 < folge.count ? folge[stelle + 1] : nil
    }

    /// Nach dem letzten Titel hält die Wiedergabe an und steht wieder am Anfang der Folge.
    private func folgeZuEnde() {
        titelLaden(folge, stelle: 0)
    }

    // MARK: - Meldungen der Engine

    /// Der vorgemerkte Titel läuft schon; nur der Zustand rückt nach. Vorgemerkt wird nur, wenn ein
    /// nächster Titel da ist, daher passt die Folge immer.
    private func gewechselt() {
        guard titel != nil, let naechster = naechsterInFolge else { return }
        stelle += 1
        titel = naechster
        position = 0
        engine.vormerken(naechsterInFolge?.url)
    }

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
        if titel != nil { return folgeZuEnde() }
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

/// Wo die Musik stand, als ein Buch sie abgelöst hat.
private struct GeparkteMusik: Hashable {
    let folge: [Titel]
    let stelle: Int
    let position: TimeInterval

    var titel: Titel { folge[stelle] }
}

extension Comparable {
    func begrenzt(auf bereich: ClosedRange<Self>) -> Self {
        min(max(self, bereich.lowerBound), bereich.upperBound)
    }
}
