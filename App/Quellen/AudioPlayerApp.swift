import AVFoundation
import Kern
import SwiftUI

@main
struct AudioPlayerApp: App {
    @State private var steuerung: Abspielsteuerung
    @State private var speicherort: Speicherort
    @State private var umzug: Umzug
    private let sperrbildschirm: Sperrbildschirm
    private let speicher: BuchdatenSpeicher
    @Environment(\.scenePhase) private var phase

    init() {
        // Legt `Musik/` und `Hörbücher/` an, sichtbar in der Dateien-App und im Finder.
        let speicherort = Speicherort(dokumente: .documentsDirectory, speicher: .applicationSupportDirectory)
        _speicherort = State(initialValue: speicherort)
        _umzug = State(initialValue: Umzug(speicherort: speicherort))
        Self.audioSitzungEinrichten()
        #if DEBUG
        Schemaanlage.startenWennGewuenscht()
        #endif
        speicher = Self.speicher()
        let steuerung = Abspielsteuerung(engine: AVEngine(), daten: Bibliotheksdaten(speicher: speicher, coverordner: Self.coverordner))
        _steuerung = State(initialValue: steuerung)
        sperrbildschirm = Sperrbildschirm(steuerung: steuerung)
    }

    var body: some Scene {
        WindowGroup {
            Hauptansicht(steuerung: steuerung, speicherort: speicherort, umzug: umzug)
                .darstellung(aus: steuerung.daten)
        }
        .onChange(of: phase) { _, neu in
            // Danach kann der Mensch sich von iCloud abmelden; dann zählt die Kopie.
            if neu == .background { (speicher as? SwiftDataSpeicher)?.sichereKopie() }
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

    /// Der CloudKit-Container aus der Info.plist; nil in Builds ohne iCloud-Berechtigung (Schalter
    /// `ICLOUD_SICHERUNG` in `project.yml`). Debug-Builds sichern nie: Sonst landeten Testdaten in der
    /// Sicherung und Daten vom iPhone in der Entwicklungsumgebung.
    private static var icloud: String? {
        #if DEBUG
        nil
        #else
        (Bundle.main.object(forInfoDictionaryKey: "LauscherIcloudContainer") as? String).flatMap { $0.isEmpty ? nil : $0 }
        #endif
    }

    /// Bibliotheksdaten in SwiftData (Standardort der App, nicht im Dokumente-Ordner), gesichert in der
    /// privaten iCloud-Datenbank, wenn der Build das darf. Scheitert das
    /// Öffnen, läuft die App mit Daten nur im Arbeitsspeicher weiter, statt abzustürzen.
    private static func speicher() -> BuchdatenSpeicher {
        do {
            return try SwiftDataSpeicher(icloud: icloud)
        } catch {
            print("Bibliotheksdaten konnten nicht geöffnet werden: \(error)")
            return SpeicherImArbeitsspeicher()
        }
    }
}
