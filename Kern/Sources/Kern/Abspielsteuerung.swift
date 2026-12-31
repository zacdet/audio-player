import Foundation
import Observation

/// Nimmt Befehle (abspielen, Pause, springen, spulen, Tempo, Titel weiter/zurück, Warteschlange, Bewertung,
/// Shuffle, Wiederholen, Moduswechsel) und liefert den Zustand der Wiedergabe samt Mini-Player-Inhalt.
/// Geladen ist ein Buch oder ein Titel, nie beides; das zuletzt Gespielte des anderen Modus bleibt
/// für den Mini-Player gemerkt. Merkt Position,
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
    /// „Als Nächstes“: von Hand angehängte Titel. Sie laufen nach dem aktuellen Titel und vor dem Rest
    /// der Folge; ein gespielter Eintrag fällt heraus. Die Warteschlange bleibt, wenn ein anderes Album
    /// oder ein Buch startet.
    public private(set) var warteschlange: [Warteschlangeneintrag] = []
    /// Ob die Folge gemischt läuft.
    public private(set) var shuffle = false
    /// Wie es am Ende eines Titels bzw. der Folge weitergeht.
    public private(set) var wiederholen: Wiederholen = .aus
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
    @ObservationIgnored private var zufall: Zufallsquelle
    /// Die Titel, aus denen gespielt wird (etwa ein Album), nur abspielbare, in ihrer eigenen
    /// Reihenfolge; leer bei einem Buch.
    private var quelle: [Titel] = []
    /// Spielreihenfolge als Indizes in `quelle`; bei Shuffle gemischt.
    private var reihenfolge: [Int] = []
    /// Stelle in `reihenfolge` des zuletzt gespielten Titels der Folge.
    private var stelle = 0
    /// Ob `titel` aus der Warteschlange kam; dann ist `stelle` der Titel der Folge davor.
    private var ausWarteschlange = false
    /// Ob die Folge abgelehnte Titel spielt, weil beim Start jeder ihrer Titel abgelehnt war (etwa die
    /// Playlist „Gefällt mir nicht“). Gilt bis zur nächsten Folge, auch wenn sich Bewertungen ändern.
    private var ueberspringtNichts = false

    public init(
        engine: AudioEngine, daten: Bibliotheksdaten, uhr: any Uhr = Systemuhr(),
        zufall: some RandomNumberGenerator = SystemRandomNumberGenerator()
    ) {
        self.engine = engine
        self.daten = daten
        self.uhr = uhr
        self.zufall = Zufallsquelle(basis: zufall)
        aktiverModus = daten.letzterModus ?? .musik
        engine.beiFortschritt = { [weak self] position in self?.fortschritt(position) }
        engine.beiEnde = { [weak self] in self?.zuEnde() }
        engine.beiAnhalten = { [weak self] in self?.angehalten() }
        engine.beiWechsel = { [weak self] in self?.gewechselt() }
        daten.beiAbgleich = { [weak self] in self?.uebernehmeGemerktes() }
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
                quelle = musik.quelle
                reihenfolge = musik.reihenfolge
                stelle = musik.stelle
                ausWarteschlange = musik.ausWarteschlange
                ueberspringtNichts = musik.ueberspringtNichts
                titelLaden(musik.titel, ab: musik.position)
            } else {
                quelle = [titel]
                reihenfolge = [0]
                stelle = 0
                ausWarteschlange = false
                ueberspringtNichts = false
                titelLaden(titel)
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
            if let titel {
                geparkteMusik = GeparkteMusik(
                    quelle: quelle, reihenfolge: reihenfolge, stelle: stelle, ausWarteschlange: ausWarteschlange,
                    ueberspringtNichts: ueberspringtNichts, titel: titel, position: position
                )
            }
            geparktesBuch = nil
            // `laden` hält die Engine an; das neue Buch läuft noch nicht.
            spielt = false
            titel = nil
            quelle = []
            reihenfolge = []
            stelle = 0
            ausWarteschlange = false
            self.buch = buch
            position = daten.position(für: buch) ?? 0
            gemerkt = position
            tempo = daten.tempo(für: buch) ?? 1
            engine.setzeTempo(tempo)
            engine.laden(buch.url, als: .hoerbuecher, ab: position)
        } else if self.buch?.url != buch.url {
            // Dasselbe Buch, inzwischen umbenannt oder verschoben.
            self.buch = buch
            engine.laden(buch.url, als: .hoerbuecher, ab: position)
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

    // MARK: - Korrekturen

    /// Benennt ein Buch in der App um (`Bibliotheksdaten.benenne`). Ist es geladen oder steht es im
    /// Mini-Player, zeigen Player, Mini-Player und Sperrbildschirm danach den neuen Namen.
    public func benenne(_ buch: Buch, um name: String) {
        daten.benenne(buch, um: name)
        if let geladen = self.buch, geladen.kennung == buch.kennung { self.buch = daten.korrigiert(geladen) }
        if let geparkt = geparktesBuch, geparkt.kennung == buch.kennung { geparktesBuch = daten.korrigiert(geparkt) }
    }

    /// Ändert den Autor eines Buchs in der App (`Bibliotheksdaten.setzeAutor`); Player, Mini-Player
    /// und Sperrbildschirm zeigen danach den neuen Autor.
    public func setzeAutor(_ autor: String, für buch: Buch) {
        daten.setzeAutor(autor, für: buch)
        if let geladen = self.buch, geladen.kennung == buch.kennung { self.buch = daten.korrigiert(geladen) }
        if let geparkt = geparktesBuch, geparkt.kennung == buch.kennung { geparktesBuch = daten.korrigiert(geparkt) }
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

    /// Die Titel, die nacheinander laufen (etwa ein Album), in Spielreihenfolge; bei Shuffle gemischt.
    public var folge: [Titel] { reihenfolge.map { quelle[$0] } }

    /// Was nach der Warteschlange aus der Folge kommt, ohne Wiederholung und ohne abgelehnte Titel;
    /// leer, solange keine Musik geladen ist.
    public var danach: [Titel] {
        guard titel != nil, stelle + 1 < reihenfolge.count else { return [] }
        let weg = uebersprungen()
        return reihenfolge[(stelle + 1)...].filter { !weg[$0] }.map { quelle[$0] }
    }

    /// Spielt `titel` der Reihe nach ab dem an `start`, lückenlos; nicht abspielbare und abgelehnte
    /// werden übersprungen. Der gewählte Titel an `start` spielt auch, wenn er abgelehnt ist; ohne
    /// `start` beginnt die Folge beim ersten, den sie nicht überspringt. Bei Shuffle kommt der erste
    /// Titel zuerst, die übrigen gemischt. Ein laufendes Buch hält an und merkt seine Position.
    public func abspielen(_ titel: [Titel], ab start: Int? = nil) {
        let abspielbar = titel.filter(\.abspielbar)
        guard !abspielbar.isEmpty else { return }
        let abgelehnt = abgelehnt(abspielbar)
        ueberspringtNichts = abgelehnt.allSatisfy(\.self)
        let erster: Int
        if let start {
            // Stelle über die Zahl der abspielbaren Titel davor, nicht über Gleichheit: Derselbe Titel
            // kann mehrfach in einer Liste stehen.
            let gewaehlt = titel.indices.contains(start) ? titel[start...].firstIndex(where: \.abspielbar) : nil
            erster = gewaehlt.map { titel[..<$0].filter(\.abspielbar).count } ?? 0
        } else {
            erster = ueberspringtNichts ? 0 : abgelehnt.firstIndex(of: false) ?? 0
        }
        quelle = abspielbar
        if shuffle {
            reihenfolge = gemischt(ab: erster)
            stelle = 0
        } else {
            reihenfolge = Array(quelle.indices)
            stelle = erster
        }
        ausWarteschlange = false
        titelLaden(quelle[erster])
        fortsetzen()
    }

    /// Schaltet Shuffle ein und spielt die abspielbaren `titel` in zufälliger Reihenfolge, jeden einmal;
    /// abgelehnte nicht, auch nicht als ersten.
    public func zufaelligAbspielen(_ titel: [Titel]) {
        let weg = uebersprungen(titel)
        let kandidaten = titel.indices.filter { titel[$0].abspielbar && !weg[$0] }
        guard !kandidaten.isEmpty else { return }
        shuffle = true
        // `abspielen` zählt `ab` in der ganzen Liste, auch über nicht abspielbare Titel.
        abspielen(titel, ab: kandidaten[Int.random(in: kandidaten.indices, using: &zufall)])
    }

    /// Shuffle an bzw. aus, siehe `setzeShuffle`.
    public func shuffleUmschalten() { setzeShuffle(!shuffle) }

    /// Shuffle an: Der laufende Titel bleibt, die übrigen Titel der Folge kommen danach gemischt. Shuffle
    /// aus: Es geht in der eigenen Reihenfolge nach dem laufenden Titel weiter. Der laufende Titel wird
    /// nicht neu geladen, die Warteschlange bleibt, wie sie ist.
    public func setzeShuffle(_ an: Bool) {
        guard an != shuffle else { return }
        shuffle = an
        guard reihenfolge.indices.contains(stelle) else { return }
        let aktuell = reihenfolge[stelle]
        if an {
            reihenfolge = gemischt(ab: aktuell)
            stelle = 0
        } else {
            reihenfolge = Array(quelle.indices)
            stelle = aktuell
        }
        vormerkungAktualisieren()
    }

    /// Spielreihenfolge mit `erster` vorn, alle übrigen Titel der Folge gemischt dahinter.
    private func gemischt(ab erster: Int) -> [Int] {
        [erster] + quelle.indices.filter { $0 != erster }.shuffled(using: &zufall)
    }

    /// Aus → alle → einer → aus.
    public func wiederholenUmschalten() { setzeWiederholen(wiederholen.naechste) }

    /// Setzt Wiederholen; der laufende Titel läuft weiter, nur die Vormerkung ändert sich.
    public func setzeWiederholen(_ neu: Wiederholen) {
        wiederholen = neu
        vormerkungAktualisieren()
    }

    // MARK: - Überblenden

    /// Setzt die Dauer des Überblendens zwischen Musiktiteln (`Bibliotheksdaten.setze(ueberblenden:)`);
    /// sie gilt sofort, auch für den schon vorgemerkten Titel.
    public func setzeUeberblenden(_ sekunden: TimeInterval) {
        daten.setze(ueberblenden: sekunden)
        vormerkungAktualisieren()
    }

    // MARK: - Bewertung

    /// Der Knopf im Musik-Player: setzt `bewertung` für `titel`; hat er sie schon, hebt der Tipp sie
    /// auf. Was als Nächstes läuft, folgt sofort der neuen Bewertung.
    public func bewertungUmschalten(_ bewertung: Bewertung, für titel: Titel) {
        let neu: Bewertung? = daten.bewertung(für: titel) == bewertung ? nil : bewertung
        daten.setzeBewertung(neu, für: titel)
        vormerkungAktualisieren()
    }

    // MARK: - Warteschlange

    /// Hängt `titel` an „Als Nächstes“ an; nicht abspielbare nicht. Läuft gerade keine Musik, wartet er
    /// auf die nächste.
    public func anhaengen(_ titel: Titel) {
        guard titel.abspielbar else { return }
        warteschlange.append(Warteschlangeneintrag(titel))
        vormerkungAktualisieren()
    }

    /// Verschiebt Einträge, wie `onMove` in SwiftUI es meldet: `ziel` zählt vor dem Verschieben.
    public func verschiebeInWarteschlange(von stellen: IndexSet, nach ziel: Int) {
        warteschlange.verschiebe(von: stellen, nach: ziel)
        vormerkungAktualisieren()
    }

    /// Entfernt alle Einträge; danach ist wieder der nächste Titel der Folge vorgemerkt.
    public func leereWarteschlange() {
        warteschlange.removeAll()
        vormerkungAktualisieren()
    }

    // MARK: - Weiter und zurück

    /// Was nach dem laufenden Titel kommt.
    private enum Naechster {
        /// Derselbe Titel von vorn (Wiederholen einer).
        case derselbe
        /// Der erste der Warteschlange.
        case ausWarteschlange
        /// Der Titel der Folge an dieser Stelle von `reihenfolge`.
        case inFolge(Int)
    }

    /// Die eine Regel für „was kommt als Nächstes“, für Vormerkung, Wechsel und Weiter: Wiederholen
    /// einer (nur `automatisch`), dann die Warteschlange, dann der nächste nicht abgelehnte Titel der
    /// Folge, an ihrem Ende mit Wiederholen wieder ab ihrem Anfang; sonst nichts.
    private func naechster(automatisch: Bool) -> Naechster? {
        guard titel != nil else { return nil }
        if automatisch, wiederholen == .einer { return .derselbe }
        if !warteschlange.isEmpty { return .ausWarteschlange }
        let weg = uebersprungen()
        let spielbar = { (neueStelle: Int) in !weg[self.reihenfolge[neueStelle]] }
        if let neueStelle = (stelle + 1..<reihenfolge.count).first(where: spielbar) { return .inFolge(neueStelle) }
        if wiederholen != .aus, let neueStelle = reihenfolge.indices.first(where: spielbar) {
            return .inFolge(neueStelle)
        }
        return nil
    }

    /// Je Titel von `quelle`, ob die Folge ihn überspringt: abgelehnte, außer die Folge spielt sie
    /// (`ueberspringtNichts`).
    private func uebersprungen() -> [Bool] {
        ueberspringtNichts ? quelle.map { _ in false } : abgelehnt(quelle)
    }

    /// Je Titel von `titel`, ob eine neue Folge daraus ihn überspringt: „Gefällt mir nicht“. Ist jeder
    /// abspielbare Titel abgelehnt (etwa die Playlist „Gefällt mir nicht“), wird keiner übersprungen.
    private func uebersprungen(_ titel: [Titel]) -> [Bool] {
        let abgelehnt = abgelehnt(titel)
        let alleAbgelehnt = zip(titel, abgelehnt).allSatisfy { !$0.abspielbar || $1 }
        return alleAbgelehnt ? abgelehnt.map { _ in false } : abgelehnt
    }

    /// Je Titel von `titel`, ob er „Gefällt mir nicht“ hat.
    private func abgelehnt(_ titel: [Titel]) -> [Bool] {
        daten.bewertungen(für: titel).map { $0 == .gefaelltMirNicht }
    }

    private func titel(für naechster: Naechster) -> Titel? {
        switch naechster {
        case .derselbe: titel
        case .ausWarteschlange: warteschlange.first?.titel
        case let .inFolge(neueStelle): quelle[reihenfolge[neueStelle]]
        }
    }

    /// Rückt den Zustand auf `naechster` vor; ein Eintrag der Warteschlange fällt dabei heraus.
    private func vorruecken(zu naechster: Naechster) {
        switch naechster {
        case .derselbe:
            break
        case .ausWarteschlange:
            titel = warteschlange.removeFirst().titel
            ausWarteschlange = true
        case let .inFolge(neueStelle):
            stelle = neueStelle
            titel = quelle[reihenfolge[neueStelle]]
            ausWarteschlange = false
        }
    }

    /// Merkt den nächsten Titel für lückenloses Weiterspielen vor, nach jeder Änderung an Titel, Folge,
    /// Warteschlange, Shuffle oder Wiederholen. Ist keine Musik geladen, bleibt die Engine unberührt.
    /// Kommt der nächste aus einem anderen Album, blendet die Engine nach der Einstellung über.
    private func vormerkungAktualisieren() {
        guard let titel else { return }
        guard let naechster = naechster(automatisch: true).flatMap({ self.titel(für: $0) }) else {
            return engine.vormerken(nil)
        }
        let dauer = Ueberblendung.dauer(von: titel, zu: naechster, eingestellt: daten.ueberblenden, vonHand: false)
        engine.vormerken(naechster.url, ueberblenden: dauer)
    }

    /// Nächster Titel: die Warteschlange, dann die Folge, auch bei Wiederholen einer. Kommt nichts mehr,
    /// endet die Folge wie beim Ausspielen.
    public func naechsterTitel() {
        guard titel != nil else { return }
        guard let naechster = naechster(automatisch: false) else { return folgeZuEnde() }
        titelWechseln(zu: naechster)
    }

    /// An den Anfang des Titels; steht die Position noch kurz dahinter, zum vorigen nicht abgelehnten
    /// Titel der Folge. Ein Titel aus der Warteschlange führt zurück zum Titel der Folge, der vor ihm lief.
    public func vorigerTitel() {
        guard titel != nil else { return }
        let ziel = ausWarteschlange ? stelle : vorigeStelle()
        if position > Self.zurueckSchwelle {
            spulen(zu: 0)
        } else if let ziel {
            titelWechseln(zu: .inFolge(ziel))
        } else {
            spulen(zu: 0)
        }
    }

    /// Die letzte Stelle vor `stelle`, die die Folge nicht überspringt.
    private func vorigeStelle() -> Int? {
        let weg = uebersprungen()
        return (0..<stelle).last { !weg[reihenfolge[$0]] }
    }

    /// Lädt einen anderen Titel; lief die Wiedergabe, läuft sie weiter und blendet kurz über (#49).
    private func titelWechseln(zu naechster: Naechster) {
        let lief = spielt
        let vorher = titel
        vorruecken(zu: naechster)
        guard let titel else { return }
        let dauer: TimeInterval = if lief, let vorher {
            Ueberblendung.dauer(von: vorher, zu: titel, eingestellt: daten.ueberblenden, vonHand: true)
        } else {
            0
        }
        titelLaden(titel, ueberblenden: dauer)
        if lief { fortsetzen() }
    }

    /// Lädt `titel` pausiert ab `start` und merkt den nächsten vor. Kommt die Steuerung von einem Buch,
    /// merkt sie dessen Position und spielt Musik mit 1,0×. Folge und Stelle setzt der Aufrufer.
    /// `ueberblenden`: so lange klingt der laufende Titel aus, siehe `AudioEngine.laden`.
    private func titelLaden(_ titel: Titel, ab start: TimeInterval = 0, ueberblenden: TimeInterval = 0) {
        if let buch {
            merken(gehoert: spielt)
            geparktesBuch = buch
            self.buch = nil
        }
        geparkteMusik = nil
        spielt = false
        tempo = 1
        engine.setzeTempo(1)
        self.titel = titel
        position = start
        engine.laden(titel.url, als: .musik, ab: start, ueberblenden: ueberblenden)
        vormerkungAktualisieren()
    }

    /// Nach dem letzten Titel hält die Wiedergabe an und steht wieder am Anfang der Folge, beim ersten
    /// Titel, den sie nicht überspringt.
    private func folgeZuEnde() {
        guard !reihenfolge.isEmpty else { return }
        let weg = uebersprungen()
        vorruecken(zu: .inFolge(reihenfolge.indices.first { !weg[reihenfolge[$0]] } ?? 0))
        if let titel { titelLaden(titel) }
    }

    // MARK: - Abgleich mit iCloud

    /// Zieht nach, wenn sich die Bibliotheksdaten an der Steuerung vorbei geändert haben. Was läuft,
    /// läuft unverändert weiter und merkt sich gleich wieder seine Stelle. Ein pausiertes Buch steht
    /// danach dort, wo es zuletzt gehört wurde; sonst überschriebe seine alte Stelle die neue.
    private func uebernehmeGemerktes() {
        if let geparkt = geparktesBuch { geparktesBuch = daten.korrigiert(geparkt) }
        if titel != nil { vormerkungAktualisieren() }
        guard let buch else { return }
        self.buch = daten.korrigiert(buch)
        guard !spielt, let stelle = daten.position(für: buch) else { return }
        tempo = daten.tempo(für: buch) ?? 1
        engine.setzeTempo(tempo)
        gemerkt = stelle
        guard stelle != position else { return }
        position = stelle
        engine.spulen(zu: stelle)
    }

    /// Vereinigt Einträge unter heutiger und früherer Kennung (`Bibliotheksdaten.vereinigeFruehere`).
    /// Aufrufen, sobald die Bücher eingelesen sind und nach jedem Abgleich.
    public func vereinigeFruehere(aus buecher: [Buch]) {
        if daten.vereinigeFruehere(aus: buecher) { uebernehmeGemerktes() }
    }

    // MARK: - Speicherort

    /// Hält an, merkt die Stelle des Buchs und gibt alle Dateien frei; auch „Als Nächstes“ und der
    /// Mini-Player sind danach leer. Für den Wechsel des Speicherorts: Was geladen, geparkt oder
    /// angehängt ist, zeigt auf Dateien im bisherigen Ordner.
    public func allesEntladen() {
        merken(gehoert: spielt)
        engine.entladen()
        spielt = false
        buch = nil
        titel = nil
        geparktesBuch = nil
        geparkteMusik = nil
        warteschlange = []
        quelle = []
        reihenfolge = []
        stelle = 0
        ausWarteschlange = false
        ueberspringtNichts = false
        position = 0
        gemerkt = nil
        tempo = 1
    }

    // MARK: - Löschen

    /// Nimmt das Buch mit dieser Datei aus der Wiedergabe, ohne seine Stelle zu merken: Ist es geladen,
    /// hält die Engine an und gibt die Datei frei. Im Mini-Player steht es danach nicht mehr.
    func entferne(_ buch: Buch) {
        if self.buch?.url == buch.url {
            engine.entladen()
            self.buch = nil
            spielt = false
            position = 0
            gemerkt = nil
            tempo = 1
        }
        if geparktesBuch?.url == buch.url { geparktesBuch = nil }
    }

    /// Nimmt die Titel mit diesen Dateien aus der Wiedergabe: aus „Als Nächstes“, aus der Folge und
    /// aus dem Mini-Player. Ist einer davon geladen, hält die Engine an und gibt die Datei frei; die
    /// Folge endet dann. Sonst läuft der Titel weiter, und vorgemerkt ist der nächste verbliebene.
    func entferne(_ geloescht: [Titel]) {
        let urls = Set(geloescht.map(\.url))
        let weg = { (titel: Titel) in urls.contains(titel.url) }
        warteschlange.removeAll { weg($0.titel) }
        if let musik = geparkteMusik {
            geparkteMusik = weg(musik.titel) ? nil : musik.ohne(weg)
        }
        guard let titel else { return }
        if weg(titel) {
            engine.entladen()
            self.titel = nil
            spielt = false
            position = 0
            quelle = []
            reihenfolge = []
            stelle = 0
            ausWarteschlange = false
            return
        }
        (quelle, reihenfolge, stelle) = Self.folge(quelle, reihenfolge, stelle, ohne: weg)
        if quelle.isEmpty {
            // Nur der Titel aus „Als Nächstes“ blieb: Er ist jetzt die ganze Folge.
            quelle = [titel]
            reihenfolge = [0]
            stelle = 0
            ausWarteschlange = false
        }
        vormerkungAktualisieren()
    }

    /// Die Folge ohne die Titel, für die `weg` gilt. Die Stelle zeigt danach auf denselben Titel; war
    /// er selbst gelöscht, auf den verbliebenen davor, damit es mit dem danach weitergeht.
    nonisolated fileprivate static func folge(
        _ quelle: [Titel], _ reihenfolge: [Int], _ stelle: Int, ohne weg: (Titel) -> Bool
    ) -> (quelle: [Titel], reihenfolge: [Int], stelle: Int) {
        var neuerIndex: [Int: Int] = [:]
        var neueQuelle: [Titel] = []
        for (index, titel) in quelle.enumerated() where !weg(titel) {
            neuerIndex[index] = neueQuelle.count
            neueQuelle.append(titel)
        }
        let davor = reihenfolge.prefix(stelle).filter { neuerIndex[$0] != nil }.count
        let bleibt = reihenfolge.indices.contains(stelle) && neuerIndex[reihenfolge[stelle]] != nil
        return (neueQuelle, reihenfolge.compactMap { neuerIndex[$0] }, bleibt ? davor : max(davor - 1, 0))
    }

    // MARK: - Meldungen der Engine

    /// Der vorgemerkte Titel läuft schon; nur der Zustand rückt nach. Vorgemerkt ist immer, was
    /// `naechster(automatisch: true)` liefert, daher rückt der Zustand nach derselben Regel.
    private func gewechselt() {
        guard titel != nil, let naechster = naechster(automatisch: true) else { return }
        vorruecken(zu: naechster)
        position = 0
        vormerkungAktualisieren()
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
        // Weder gehört noch bewegt: nichts zu merken. Ein nur geöffnetes Buch überschriebe sonst mit
        // seinem Anfang eine Stelle, die inzwischen aus iCloud kam.
        guard let buch, gehoert || position != gemerkt else { return }
        daten.merke(position: position, zuletztGehoert: gehoert ? uhr.jetzt : nil, für: buch)
        gemerkt = position
    }
}

/// Wo die Musik stand, als ein Buch sie abgelöst hat. Die Warteschlange bleibt ohnehin stehen.
private struct GeparkteMusik: Hashable {
    let quelle: [Titel]
    let reihenfolge: [Int]
    let stelle: Int
    let ausWarteschlange: Bool
    let ueberspringtNichts: Bool
    let titel: Titel
    let position: TimeInterval

    /// Dieselbe Stelle, ohne die Titel, für die `weg` gilt; der geparkte Titel selbst bleibt.
    func ohne(_ weg: (Titel) -> Bool) -> GeparkteMusik {
        let neu = Abspielsteuerung.folge(quelle, reihenfolge, stelle, ohne: weg)
        return GeparkteMusik(
            quelle: neu.quelle, reihenfolge: neu.reihenfolge, stelle: neu.stelle, ausWarteschlange: ausWarteschlange,
            ueberspringtNichts: ueberspringtNichts, titel: titel, position: position
        )
    }
}

extension Comparable {
    func begrenzt(auf bereich: ClosedRange<Self>) -> Self {
        min(max(self, bereich.lowerBound), bereich.upperBound)
    }
}
