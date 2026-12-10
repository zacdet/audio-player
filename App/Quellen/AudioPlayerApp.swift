import AVFoundation
import Kern
import SwiftUI

@main
struct AudioPlayerApp: App {
    @State private var steuerung: Abspielsteuerung
    private let sperrbildschirm: Sperrbildschirm

    init() {
        Self.quellordnerAnlegen()
        Self.audioSitzungEinrichten()
        let steuerung = Abspielsteuerung(engine: AVEngine(), daten: Bibliotheksdaten(speicher: Self.speicher(), coverordner: Self.coverordner))
        _steuerung = State(initialValue: steuerung)
        sperrbildschirm = Sperrbildschirm(steuerung: steuerung)
    }

    var body: some Scene {
        WindowGroup {
            Hauptansicht(steuerung: steuerung)
                .darstellung(aus: steuerung.daten)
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

    /// Cover eigener Playlists im Speicher der App (Application Support), nicht im Quellordner `Musik/`.
    private static let coverordner = URL.applicationSupportDirectory.appendingPathComponent("Playlistcover")

    /// Bibliotheksdaten in SwiftData (Standardort der App, nicht im Dokumente-Ordner). Scheitert das
    /// Öffnen, läuft die App mit Daten nur im Arbeitsspeicher weiter, statt abzustürzen.
    private static func speicher() -> BuchdatenSpeicher {
        do {
            return try SwiftDataSpeicher()
        } catch {
            print("Bibliotheksdaten konnten nicht geöffnet werden: \(error)")
            return SpeicherImArbeitsspeicher()
        }
    }
}
