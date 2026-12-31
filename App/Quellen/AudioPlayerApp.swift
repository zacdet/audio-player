import AVFoundation
import Kern
import SwiftUI

@main
struct AudioPlayerApp: App {
    @State private var steuerung: Abspielsteuerung
    @State private var speicherort: Speicherort
    @State private var umzug: Umzug
    private let sperrbildschirm: Sperrbildschirm

    init() {
        // Legt `Musik/` und `Hörbücher/` an, sichtbar in der Dateien-App und im Finder.
        let speicherort = Speicherort(dokumente: .documentsDirectory, speicher: .applicationSupportDirectory)
        _speicherort = State(initialValue: speicherort)
        _umzug = State(initialValue: Umzug(speicherort: speicherort))
        Self.audioSitzungEinrichten()
        let steuerung = Abspielsteuerung(engine: AVEngine(), daten: Bibliotheksdaten(speicher: Self.speicher(), coverordner: Self.coverordner))
        _steuerung = State(initialValue: steuerung)
        sperrbildschirm = Sperrbildschirm(steuerung: steuerung)
    }

    var body: some Scene {
        WindowGroup {
            Hauptansicht(steuerung: steuerung, speicherort: speicherort, umzug: umzug)
                .darstellung(aus: steuerung.daten)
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
