import AVFoundation
import Kern

/// Die Audio-Engine der App: ein `AVPlayer` hinter der Schnittstelle des Kerns.
@MainActor
final class AVEngine: AudioEngine {
    var beiFortschritt: ((TimeInterval) -> Void)?
    var beiEnde: (() -> Void)?
    var beiAnhalten: (() -> Void)?

    private let player = AVPlayer()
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

    func laden(_ url: URL, ab position: TimeInterval) {
        let eintrag = AVPlayerItem(url: url)
        if let endeBeobachter { NotificationCenter.default.removeObserver(endeBeobachter) }
        endeBeobachter = NotificationCenter.default.addObserver(
            forName: AVPlayerItem.didPlayToEndTimeNotification, object: eintrag, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.beiEnde?() }
        }
        // Tonhöhe bleibt bei jedem Tempo gleich; `.spectral` deckt 1/32× bis 32× ab.
        eintrag.audioTimePitchAlgorithm = .spectral
        player.pause()
        player.replaceCurrentItem(with: eintrag)
        spulen(zu: position)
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
