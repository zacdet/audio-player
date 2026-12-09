import Kern
import MediaPlayer
import UIKit

/// Sperrbildschirm, Kontrollzentrum und Kopfhörer-Tasten: zeigt, was läuft, und gibt die Tasten an
/// die Abspielsteuerung weiter.
@MainActor
final class Sperrbildschirm {
    private let steuerung: Abspielsteuerung
    private var coverFuer: Buch.ID?
    private var cover: MPMediaItemArtwork?

    init(steuerung: Abspielsteuerung) {
        self.steuerung = steuerung
        tastenVerbinden()
        beobachten()
    }

    private func tastenVerbinden() {
        let tasten = MPRemoteCommandCenter.shared()
        tasten.playCommand.addTarget { [weak self] _ in
            guard let self, let buch = steuerung.buch else { return .noActionableNowPlayingItem }
            steuerung.abspielen(buch)
            return .success
        }
        tasten.pauseCommand.addTarget { [weak self] _ in
            self?.steuerung.pausieren()
            return .success
        }
        tasten.togglePlayPauseCommand.addTarget { [weak self] _ in
            self?.steuerung.umschalten()
            return .success
        }
        tasten.skipBackwardCommand.preferredIntervals = [NSNumber(value: Abspielsteuerung.zurueck)]
        tasten.skipBackwardCommand.addTarget { [weak self] _ in
            self?.steuerung.zurueckspringen()
            return .success
        }
        tasten.skipForwardCommand.preferredIntervals = [NSNumber(value: Abspielsteuerung.vor)]
        tasten.skipForwardCommand.addTarget { [weak self] _ in
            self?.steuerung.vorspringen()
            return .success
        }
        tasten.changePlaybackPositionCommand.addTarget { [weak self] ereignis in
            guard let ereignis = ereignis as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            self?.steuerung.spulen(zu: ereignis.positionTime)
            return .success
        }
        tasten.nextTrackCommand.isEnabled = false
        tasten.previousTrackCommand.isEnabled = false
    }

    /// Schreibt die Anzeige bei jeder Änderung der Steuerung neu.
    private func beobachten() {
        withObservationTracking {
            anzeigen()
        } onChange: {
            Task { @MainActor [weak self] in self?.beobachten() }
        }
    }

    private func anzeigen() {
        guard let buch = steuerung.buch else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: buch.name,
            MPMediaItemPropertyPlaybackDuration: buch.dauer,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: steuerung.position,
            MPNowPlayingInfoPropertyPlaybackRate: steuerung.spielt ? 1.0 : 0.0,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
        ]
        if let autor = buch.autor { info[MPMediaItemPropertyArtist] = autor }
        if let kapitel = steuerung.kapitel, buch.kapitel.count > 1 {
            info[MPMediaItemPropertyAlbumTitle] = kapitel.titel
        }
        if coverFuer == buch.id, let cover { info[MPMediaItemPropertyArtwork] = cover }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        MPNowPlayingInfoCenter.default().playbackState = steuerung.spielt ? .playing : .paused

        if coverFuer != buch.id {
            coverFuer = buch.id
            cover = nil
            Task { await coverLaden(für: buch) }
        }
    }

    private func coverLaden(für buch: Buch) async {
        guard let daten = await Bibliothek.cover(von: buch), let bild = UIImage(data: daten) else { return }
        guard coverFuer == buch.id else { return }
        cover = Self.artwork(bild)
        anzeigen()
    }

    /// Das System fragt das Bild auf einem beliebigen Thread ab, daher außerhalb des MainActors.
    private nonisolated static func artwork(_ bild: UIImage) -> MPMediaItemArtwork {
        MPMediaItemArtwork(boundsSize: bild.size) { _ in bild }
    }
}
