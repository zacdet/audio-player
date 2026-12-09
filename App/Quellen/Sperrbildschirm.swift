import Kern
import MediaPlayer
import UIKit

/// Sperrbildschirm, Kontrollzentrum und Kopfhörer-Tasten: zeigt, was läuft, und gibt die Tasten an
/// die Abspielsteuerung weiter.
@MainActor
final class Sperrbildschirm {
    private let steuerung: Abspielsteuerung
    /// Für welches Buch bzw. welchen Titel `cover` gilt.
    private var coverFuer: String?
    private var cover: MPMediaItemArtwork?

    init(steuerung: Abspielsteuerung) {
        self.steuerung = steuerung
        tastenVerbinden()
        beobachten()
    }

    private func tastenVerbinden() {
        let tasten = MPRemoteCommandCenter.shared()
        tasten.playCommand.addTarget { [weak self] _ in
            guard let self else { return .noActionableNowPlayingItem }
            if let buch = steuerung.buch {
                steuerung.abspielen(buch)
            } else if steuerung.titel != nil {
                steuerung.fortsetzen()
            } else {
                return .noActionableNowPlayingItem
            }
            return .success
        }
        tasten.pauseCommand.addTarget { [weak self] _ in
            self?.steuerung.pausieren()
            return .success
        }
        tasten.togglePlayPauseCommand.addTarget { [weak self] _ in
            self?.steuerung.abspielenOderPausieren()
            return .success
        }
        tasten.skipBackwardCommand.preferredIntervals = [NSNumber(value: Abspielsteuerung.sprungZurueck)]
        tasten.skipBackwardCommand.addTarget { [weak self] _ in
            self?.steuerung.zurueckspringen()
            return .success
        }
        tasten.skipForwardCommand.preferredIntervals = [NSNumber(value: Abspielsteuerung.sprungVor)]
        tasten.skipForwardCommand.addTarget { [weak self] _ in
            self?.steuerung.vorspringen()
            return .success
        }
        tasten.changePlaybackPositionCommand.addTarget { [weak self] ereignis in
            guard let ereignis = ereignis as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            self?.steuerung.spulen(zu: ereignis.positionTime)
            return .success
        }
        tasten.nextTrackCommand.addTarget { [weak self] _ in
            self?.steuerung.naechsterTitel()
            return .success
        }
        tasten.previousTrackCommand.addTarget { [weak self] _ in
            self?.steuerung.vorigerTitel()
            return .success
        }
    }

    /// Hörbücher springen ±15/30 s, Musik wechselt den Titel; das System zeigt nur die freigegebenen
    /// Tasten.
    private func tastenFreigeben(musik: Bool) {
        let tasten = MPRemoteCommandCenter.shared()
        tasten.skipBackwardCommand.isEnabled = !musik
        tasten.skipForwardCommand.isEnabled = !musik
        tasten.nextTrackCommand.isEnabled = musik
        tasten.previousTrackCommand.isEnabled = musik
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
        if let titel = steuerung.titel {
            musikAnzeigen(titel)
            return
        }
        guard let buch = steuerung.buch else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        tastenFreigeben(musik: false)
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: buch.name,
            MPMediaItemPropertyPlaybackDuration: buch.dauer,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: steuerung.position,
            MPNowPlayingInfoPropertyPlaybackRate: steuerung.spielt ? steuerung.tempo : 0.0,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: steuerung.tempo,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
        ]
        if let autor = buch.autor { info[MPMediaItemPropertyArtist] = autor }
        zeigen(info, cover: "buch:" + buch.id) { await Bibliothek.cover(von: buch) }
    }

    private func musikAnzeigen(_ titel: Titel) {
        tastenFreigeben(musik: true)
        let info: [String: Any] = [
            MPMediaItemPropertyTitle: titel.name,
            MPMediaItemPropertyArtist: titel.kuenstler,
            MPMediaItemPropertyAlbumTitle: titel.album,
            MPMediaItemPropertyPlaybackDuration: titel.dauer,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: steuerung.position,
            MPNowPlayingInfoPropertyPlaybackRate: steuerung.spielt ? 1.0 : 0.0,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: 1.0,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
        ]
        zeigen(info, cover: "titel:" + titel.id) { await Bibliothek.cover(von: titel) }
    }

    /// Setzt die Anzeige samt Cover; ein neues Cover lädt im Hintergrund und zeigt sich danach.
    private func zeigen(_ angaben: [String: Any], cover kennung: String, laden: @escaping () async -> Data?) {
        var info = angaben
        if coverFuer == kennung, let cover { info[MPMediaItemPropertyArtwork] = cover }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        MPNowPlayingInfoCenter.default().playbackState = steuerung.spielt ? .playing : .paused

        if coverFuer != kennung {
            coverFuer = kennung
            cover = nil
            Task { await coverLaden(kennung, laden) }
        }
    }

    private func coverLaden(_ kennung: String, _ laden: () async -> Data?) async {
        guard let daten = await laden(), let bild = UIImage(data: daten) else { return }
        guard coverFuer == kennung else { return }
        cover = Self.artwork(bild)
        anzeigen()
    }

    /// Das System fragt das Bild auf einem beliebigen Thread ab, daher außerhalb des MainActors.
    private nonisolated static func artwork(_ bild: UIImage) -> MPMediaItemArtwork {
        MPMediaItemArtwork(boundsSize: bild.size) { _ in bild }
    }
}
