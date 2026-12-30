import AVFoundation
import Kern
import os

/// Die Audio-Engine der App: ein `AVQueuePlayer` hinter der Schnittstelle des Kerns. Die Warteschlange
/// hält höchstens die aktuelle und die vorgemerkte Datei; so geht Musik lückenlos weiter.
///
/// Überblenden (#49) braucht einen zweiten Player: Beim Überblenden wird der laufende Player zum
/// ausklingenden und leiser, ein neuer übernimmt mit der nächsten Datei und wird lauter. Danach ist der
/// neue der einzige; ohne Überblenden bleibt es beim einen Player wie bisher.
@MainActor
final class AVEngine: AudioEngine {
    var beiFortschritt: ((TimeInterval) -> Void)?
    var beiEnde: (() -> Void)?
    var beiAnhalten: (() -> Void)?
    var beiWechsel: (() -> Void)?

    /// Der Player, der die aktuelle Datei spielt und alles meldet.
    private var player: AVQueuePlayer
    /// Lückenlos vorgemerkt: steht schon in der Warteschlange von `player`.
    private var vorgemerkt: AVPlayerItem?
    /// Mit Überblenden vorgemerkt: steht nicht in der Warteschlange, sondern startet kurz vor dem Ende
    /// in einem eigenen Player.
    private var ueberblendVormerkung: (url: URL, dauer: TimeInterval)?
    /// Der Player, der während einer Überblendung ausklingt.
    private var ausklingend: AVQueuePlayer?
    /// Nach `laden` mit Überblenden: so lange wird die neue Datei beim Start lauter.
    private var einblendenBeimStart: TimeInterval?
    private var rampen: [Rampe] = []
    private var rampenTakt: Timer?
    /// Wiedergabetempo für jeden Player, auch neue.
    private var tempo: Float = 1
    private var zeitBeobachter: Any?
    /// Prüft öfter als `zeitBeobachter`, ob die Überblendung beginnen muss.
    private var blendBeobachter: Any?
    private var endeBeobachter: NSObjectProtocol?
    /// Solange ein Sprung läuft, meldet der Player noch die alte Zeit; die wird nicht weitergegeben,
    /// sonst überschreibt sie die gemerkte Position.
    private var offeneSpruenge = 0
    private var sitzungsBeobachter: [NSObjectProtocol] = []

    private static let protokoll = Logger(subsystem: "Lauscher", category: "Ueberblenden")

    init() {
        player = AVQueuePlayer()
        beobachten(player)
        systemPausenBeobachten()
    }

    /// Hängt die Zeitbeobachter an `neu`; ein früherer Player meldet danach nichts mehr.
    private func beobachten(_ neu: AVQueuePlayer) {
        if let zeitBeobachter { player.removeTimeObserver(zeitBeobachter) }
        if let blendBeobachter { player.removeTimeObserver(blendBeobachter) }
        player = neu
        // Eine schon eingereihte Meldung des vorigen Players darf nach dem Wechsel nichts mehr melden.
        zeitBeobachter = neu.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 1, preferredTimescale: 600), queue: .main
        ) { [weak self, weak neu] zeit in
            MainActor.assumeIsolated {
                guard let self, self.player === neu, self.offeneSpruenge == 0,
                      // Eine Datei, die sich nicht öffnen lässt, meldet 0 und überschriebe die gemerkte Stelle.
                      self.player.currentItem?.status == .readyToPlay else { return }
                self.beiFortschritt?(zeit.seconds)
            }
        }
        blendBeobachter = neu.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.2, preferredTimescale: 600), queue: .main
        ) { [weak self, weak neu] zeit in
            MainActor.assumeIsolated {
                guard let self, self.player === neu else { return }
                self.ueberblendenWennFaellig(bei: zeit.seconds)
            }
        }
    }

    /// Anruf, Siri oder abgezogene Kopfhörer: Das System hält den Player an, die Steuerung soll es
    /// erfahren, sonst zeigt sie weiter „spielt“.
    private func systemPausenBeobachten() {
        let zentrale = NotificationCenter.default
        sitzungsBeobachter = [
            zentrale.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] meldung in
                let art = (meldung.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt)
                    .flatMap(AVAudioSession.InterruptionType.init(rawValue:))
                guard art == .began else { return }
                MainActor.assumeIsolated { self?.vomSystemAngehalten() }
            },
            zentrale.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] meldung in
                let grund = (meldung.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt)
                    .flatMap(AVAudioSession.RouteChangeReason.init(rawValue:))
                guard grund == .oldDeviceUnavailable else { return }
                MainActor.assumeIsolated { self?.vomSystemAngehalten() }
            },
        ]
    }

    private func vomSystemAngehalten() {
        blendenBeenden()
        player.pause()
        beiAnhalten?()
    }

    func laden(_ url: URL, als modus: Modus, ab position: TimeInterval, ueberblenden: TimeInterval) {
        let eintrag = Self.eintrag(url, als: modus)
        blendenBeenden()
        if ueberblenden > 0, player.rate != 0, player.currentItem != nil {
            // Der laufende Player klingt aus; ein neuer übernimmt und startet mit `abspielen` leise.
            if let endeBeobachter { NotificationCenter.default.removeObserver(endeBeobachter) }
            endeBeobachter = nil
            ausklingenLassen(player, ueber: ueberblenden)
            beobachten(neuerPlayer())
            einblendenBeimStart = ueberblenden
            Self.protokoll.debug("Weiter von Hand: Überblenden \(ueberblenden, privacy: .public) s")
        } else {
            player.pause()
            player.removeAllItems()
        }
        vorgemerkt = nil
        ueberblendVormerkung = nil
        player.actionAtItemEnd = .pause
        player.insert(eintrag, after: nil)
        endeBeobachten(eintrag)
        spulen(zu: position)
    }

    func vormerken(_ url: URL?, ueberblenden: TimeInterval) {
        // Läuft die Vormerkung schon, ist ihr Ende aber noch nicht gemeldet (die Meldung kommt
        // verzögert), darf sie nicht aus der Warteschlange fallen. Nach `beiWechsel` merkt die
        // Steuerung ohnehin neu vor.
        if let vorgemerkt, vorgemerkt === player.currentItem { return }
        if let vorgemerkt { player.remove(vorgemerkt) }
        vorgemerkt = nil
        ueberblendVormerkung = nil
        if let url, ueberblenden > 0 {
            // Nicht in die Warteschlange: Die Datei startet vor dem Ende in einem eigenen Player.
            ueberblendVormerkung = (url, ueberblenden)
            player.actionAtItemEnd = .pause
            return
        }
        // Vorgemerkt wird nur Musik.
        vorgemerkt = url.map { Self.eintrag($0, als: .musik) }
        // Ans Ende der Warteschlange: Beim Wechsel kann der ausgespielte Eintrag noch darin stehen.
        if let vorgemerkt { player.insert(vorgemerkt, after: player.items().last) }
        // Ohne Vormerkung bleibt die Datei am Ende stehen, statt aus der Warteschlange zu fallen.
        player.actionAtItemEnd = vorgemerkt == nil ? .pause : .advance
    }

    func entladen() {
        blendenBeenden()
        player.pause()
        player.removeAllItems()
        vorgemerkt = nil
        ueberblendVormerkung = nil
        if let endeBeobachter { NotificationCenter.default.removeObserver(endeBeobachter) }
        endeBeobachter = nil
    }

    private static func eintrag(_ url: URL, als modus: Modus) -> AVPlayerItem {
        let eintrag = AVPlayerItem(url: url)
        // Tonhöhe bleibt bei jedem Tempo gleich; beide Verfahren decken 1/32× bis 32× ab. `.spectral`
        // klingt bei Sprache ab etwa 2× blechern, `.timeDomain` ist für Sprache gedacht (#36).
        eintrag.audioTimePitchAlgorithm = switch modus {
        case .hoerbuecher: .timeDomain
        case .musik: .spectral
        }
        return eintrag
    }

    /// Meldet das Ende von `eintrag`: Lag etwas vorgemerkt, läuft es schon (der Player rückt selbst
    /// weiter), sonst ist die Wiedergabe zu Ende.
    private func endeBeobachten(_ eintrag: AVPlayerItem) {
        if let endeBeobachter { NotificationCenter.default.removeObserver(endeBeobachter) }
        endeBeobachter = NotificationCenter.default.addObserver(
            forName: AVPlayerItem.didPlayToEndTimeNotification, object: eintrag, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.eintragZuEnde() }
        }
    }

    private func eintragZuEnde() {
        if ueberblendVormerkung != nil {
            // Die Überblendung hat nicht rechtzeitig begonnen (etwa ein Sprung bis ans Ende): Die
            // vorgemerkte Datei startet jetzt.
            return ueberblendungStarten(rest: 0)
        }
        guard let naechster = vorgemerkt else {
            beiEnde?()
            return
        }
        // `actionAtItemEnd` setzt erst die nächste Vormerkung; hier könnte es das Weiterrücken stören.
        vorgemerkt = nil
        endeBeobachten(naechster)
        Self.protokoll.debug("Lückenlos weiter")
        beiWechsel?()
    }

    // MARK: - Überblenden

    /// Beginnt die Überblendung, sobald die aktuelle Datei nur noch so lange läuft, wie übergeblendet
    /// wird. Springt die Wiedergabe mitten hinein, beginnt sie dort mit der verbliebenen Zeit.
    private func ueberblendenWennFaellig(bei zeit: TimeInterval) {
        guard let vormerkung = ueberblendVormerkung, offeneSpruenge == 0, player.rate != 0,
              let dauer = player.currentItem?.duration, dauer.isNumeric else { return }
        let rest = dauer.seconds - zeit
        guard rest <= vormerkung.dauer else { return }
        ueberblendungStarten(rest: max(rest, 0))
    }

    /// Die vorgemerkte Datei startet leise in einem neuen Player, der bisherige klingt in `rest`
    /// Sekunden aus. Die Steuerung erfährt den Wechsel sofort: Ab jetzt ist die neue Datei die aktuelle.
    private func ueberblendungStarten(rest: TimeInterval) {
        guard let vormerkung = ueberblendVormerkung else { return }
        ueberblendVormerkung = nil
        blendenBeenden()
        if let endeBeobachter { NotificationCenter.default.removeObserver(endeBeobachter) }
        endeBeobachter = nil
        if rest > 0 {
            ausklingenLassen(player, ueber: rest)
        } else {
            player.pause()
            player.removeAllItems()
        }
        let eintrag = Self.eintrag(vormerkung.url, als: .musik)
        let neu = neuerPlayer()
        neu.insert(eintrag, after: nil)
        beobachten(neu)
        endeBeobachten(eintrag)
        if rest > 0 {
            // Beide über dieselbe Zeit, sonst sackt die Lautstärke ab, wenn die Überblendung erst
            // innerhalb der letzten Sekunden beginnt (Sprung oder spät geänderte Einstellung).
            neu.volume = 0
            rampe(neu, nach: 1, ueber: rest)
        }
        neu.play()
        Self.protokoll.debug(
            "Automatisch: Überblenden \(rest, privacy: .public) s (eingestellt \(vormerkung.dauer, privacy: .public) s)"
        )
        beiWechsel?()
    }

    private func neuerPlayer() -> AVQueuePlayer {
        let neu = AVQueuePlayer()
        neu.defaultRate = tempo
        neu.actionAtItemEnd = .pause
        return neu
    }

    /// `alt` wird über `dauer` leiser und hält dann an; er rückt nicht mehr zu einer Vormerkung vor.
    private func ausklingenLassen(_ alt: AVQueuePlayer, ueber dauer: TimeInterval) {
        alt.actionAtItemEnd = .pause
        for eintrag in alt.items().dropFirst() { alt.remove(eintrag) }
        ausklingend = alt
        rampe(alt, nach: 0, ueber: dauer)
    }

    /// Beendet jede laufende Blende sofort: Der ausklingende Player verstummt, der aktuelle spielt in
    /// voller Lautstärke. Pause, Sprung, Laden und Anhalten durch das System gehen hier durch.
    private func blendenBeenden() {
        if !rampen.isEmpty || ausklingend != nil { Self.protokoll.debug("Blende sofort beendet") }
        rampen.removeAll()
        rampenTakt?.invalidate()
        rampenTakt = nil
        einblendenBeimStart = nil
        if let ausklingend {
            ausklingend.pause()
            ausklingend.removeAllItems()
        }
        ausklingend = nil
        player.volume = 1
    }

    /// Eine Lautstärkekurve von der aktuellen Lautstärke von `ziel` nach `nach` (0 oder 1) über
    /// `dauer` Sekunden; gleiche Leistung, damit die Mitte nicht einsackt.
    private func rampe(_ ziel: AVPlayer, nach: Float, ueber dauer: TimeInterval) {
        rampen.removeAll { $0.player === ziel }
        rampen.append(Rampe(player: ziel, von: ziel.volume, nach: nach, beginn: .now, dauer: max(dauer, 0.05)))
        guard rampenTakt == nil else { return }
        let takt = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.rampenFortschreiben() }
        }
        RunLoop.main.add(takt, forMode: .common)
        rampenTakt = takt
    }

    private func rampenFortschreiben() {
        let jetzt = Date.now
        for rampe in rampen {
            let anteil = Float(min(jetzt.timeIntervalSince(rampe.beginn) / rampe.dauer, 1))
            let kurve = rampe.nach == 1 ? sin(anteil * .pi / 2) : 1 - cos(anteil * .pi / 2)
            rampe.player.volume = rampe.von + (rampe.nach - rampe.von) * kurve
        }
        let fertig = rampen.filter { jetzt.timeIntervalSince($0.beginn) >= $0.dauer }
        rampen.removeAll { jetzt.timeIntervalSince($0.beginn) >= $0.dauer }
        for rampe in fertig where rampe.player === ausklingend {
            ausklingend?.pause()
            ausklingend?.removeAllItems()
            ausklingend = nil
            Self.protokoll.debug("Ausgeklungen")
        }
        if rampen.isEmpty {
            rampenTakt?.invalidate()
            rampenTakt = nil
        }
    }

    // MARK: - Befehle

    func abspielen() {
        do {
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            print("Audio-Sitzung konnte nicht aktiviert werden: \(error)")
        }
        if let dauer = einblendenBeimStart {
            einblendenBeimStart = nil
            player.volume = 0
            rampe(player, nach: 1, ueber: dauer)
        }
        player.play()
    }

    func pausieren() {
        blendenBeenden()
        player.pause()
    }

    /// `play()` startet mit `defaultRate`; `rate` nur setzen, wenn der Player läuft, denn eine Rate
    /// über 0 startet ihn.
    func setzeTempo(_ tempo: Double) {
        self.tempo = Float(tempo)
        player.defaultRate = Float(tempo)
        if player.rate != 0 { player.rate = Float(tempo) }
    }

    func spulen(zu position: TimeInterval) {
        // Ein Sprung während einer Überblendung beendet sie; beim Laden ist die Blende gerade erst
        // angelegt und läuft weiter.
        if einblendenBeimStart == nil, player.rate != 0 { blendenBeenden() }
        offeneSpruenge += 1
        player.seek(
            to: CMTime(seconds: position, preferredTimescale: 600),
            toleranceBefore: .zero, toleranceAfter: .zero
        ) { [weak self] _ in
            Task { @MainActor in self?.offeneSpruenge -= 1 }
        }
    }
}

/// Eine laufende Lautstärkekurve eines Players.
private struct Rampe {
    let player: AVPlayer
    let von: Float
    let nach: Float
    let beginn: Date
    let dauer: TimeInterval
}
