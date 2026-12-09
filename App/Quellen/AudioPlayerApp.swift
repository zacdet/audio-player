import AVFoundation
import Kern
import SwiftUI

@main
struct AudioPlayerApp: App {
    init() {
        Self.quellordnerAnlegen()
        Self.audioSitzungEinrichten()
    }

    var body: some Scene {
        WindowGroup {
            Hauptansicht()
        }
    }

    /// `Musik/` und `Hörbücher/` im Dokumente-Ordner, sichtbar in der Dateien-App und im Finder.
    private static func quellordnerAnlegen() {
        let dokumente = URL.documentsDirectory
        do {
            try Quellordner.anlegen(in: dokumente)
        } catch {
            print("Quellordner konnten nicht angelegt werden: \(error)")
        }
    }

    /// Wiedergabe-Sitzung, damit Audio im Hintergrund und bei stummgeschaltetem iPhone weiterläuft.
    private static func audioSitzungEinrichten() {
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback)
        } catch {
            print("Audio-Sitzung konnte nicht eingerichtet werden: \(error)")
        }
    }
}
