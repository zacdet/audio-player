import AVFoundation
import Kern

/// Die Audio-Engine der App: ein `AVPlayer` hinter der Schnittstelle des Kerns.
@MainActor
final class AVEngine: AudioEngine {
    var beiFortschritt: ((TimeInterval) -> Void)?
    var beiEnde: (() -> Void)?

    private let player = AVPlayer()
    private var zeitBeobachter: Any?
    private var endeBeobachter: NSObjectProtocol?
    /// Solange ein Sprung läuft, meldet der Player noch die alte Zeit; die wird nicht weitergegeben,
    /// sonst überschreibt sie die gemerkte Position.
    private var offeneSpruenge = 0

    init() {
        zeitBeobachter = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 1, preferredTimescale: 600), queue: .main
        ) { [weak self] zeit in
            MainActor.assumeIsolated {
                guard let self, self.offeneSpruenge == 0, self.player.currentItem != nil else { return }
                self.beiFortschritt?(zeit.seconds)
            }
        }
    }

    func laden(_ url: URL, ab position: TimeInterval) {
        let eintrag = AVPlayerItem(url: url)
        if let endeBeobachter { NotificationCenter.default.removeObserver(endeBeobachter) }
        endeBeobachter = NotificationCenter.default.addObserver(
            forName: AVPlayerItem.didPlayToEndTimeNotification, object: eintrag, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.beiEnde?() }
        }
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
