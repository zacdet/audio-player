import AVFoundation
import Kern

/// Die Audio-Engine der App: ein `AVQueuePlayer` hinter der Schnittstelle des Kerns. Die Warteschlange
/// hält höchstens die aktuelle und die vorgemerkte Datei; so geht Musik lückenlos weiter.
@MainActor
final class AVEngine: AudioEngine {
    var beiFortschritt: ((TimeInterval) -> Void)?
    var beiEnde: (() -> Void)?
    var beiAnhalten: (() -> Void)?
    var beiWechsel: (() -> Void)?

    private let player = AVQueuePlayer()
    private var vorgemerkt: AVPlayerItem?
    private var zeitBeobachter: Any?
    private var endeBeobachter: NSObjectProtocol?
    /// Solange ein Sprung läuft, meldet der Player noch die alte Zeit; die wird nicht weitergegeben,
    /// sonst überschreibt sie die gemerkte Position.
    private var offeneSpruenge = 0
    private var sitzungsBeobachter: [NSObjectProtocol] = []

    init() {
        zeitBeobachter = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 1, preferredTimescale: 600), queue: .main
        ) { [weak self] zeit in
            MainActor.assumeIsolated {
                guard let self, self.offeneSpruenge == 0, self.player.currentItem != nil else { return }
                self.beiFortschritt?(zeit.seconds)
            }
        }
        systemPausenBeobachten()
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
        player.pause()
        beiAnhalten?()
    }

    func laden(_ url: URL, als modus: Modus, ab position: TimeInterval) {
        let eintrag = Self.eintrag(url, als: modus)
        player.pause()
        player.removeAllItems()
        vorgemerkt = nil
        player.actionAtItemEnd = .pause
        player.insert(eintrag, after: nil)
        endeBeobachten(eintrag)
        spulen(zu: position)
    }

    func vormerken(_ url: URL?) {
        // Läuft die Vormerkung schon, ist ihr Ende aber noch nicht gemeldet (die Meldung kommt
        // verzögert), darf sie nicht aus der Warteschlange fallen. Nach `beiWechsel` merkt die
        // Steuerung ohnehin neu vor.
        if let vorgemerkt, vorgemerkt === player.currentItem { return }
        if let vorgemerkt { player.remove(vorgemerkt) }
        // Vorgemerkt wird nur Musik.
        vorgemerkt = url.map { Self.eintrag($0, als: .musik) }
        // Ans Ende der Warteschlange: Beim Wechsel kann der ausgespielte Eintrag noch darin stehen.
        if let vorgemerkt { player.insert(vorgemerkt, after: player.items().last) }
        // Ohne Vormerkung bleibt die Datei am Ende stehen, statt aus der Warteschlange zu fallen.
        player.actionAtItemEnd = vorgemerkt == nil ? .pause : .advance
    }

    func entladen() {
        player.pause()
        player.removeAllItems()
        vorgemerkt = nil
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
        guard let naechster = vorgemerkt else {
            beiEnde?()
            return
        }
        // `actionAtItemEnd` setzt erst die nächste Vormerkung; hier könnte es das Weiterrücken stören.
        vorgemerkt = nil
        endeBeobachten(naechster)
        beiWechsel?()
    }

    func abspielen() {
        do {
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            print("Audio-Sitzung konnte nicht aktiviert werden: \(error)")
        }
        player.play()
    }

    func pausieren() {
        player.pause()
    }

    /// `play()` startet mit `defaultRate`; `rate` nur setzen, wenn der Player läuft, denn eine Rate
    /// über 0 startet ihn.
    func setzeTempo(_ tempo: Double) {
        player.defaultRate = Float(tempo)
        if player.rate != 0 { player.rate = Float(tempo) }
    }

    func spulen(zu position: TimeInterval) {
        offeneSpruenge += 1
        player.seek(
            to: CMTime(seconds: position, preferredTimescale: 600),
            toleranceBefore: .zero, toleranceAfter: .zero
        ) { [weak self] _ in
            Task { @MainActor in self?.offeneSpruenge -= 1 }
        }
    }
}
