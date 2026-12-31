import Kern
import SwiftUI

/// „Speicherort“ in den Einstellungen (#114): zeigt, wo die Dateien liegen, lässt einen eigenen Ordner
/// wählen und führt zurück zum Standardordner. Liegen an einem früheren Ort noch Dateien, lassen sie sich
/// hierher verschieben (#115).
struct Speicherortabschnitt: View {
    let speicherort: Speicherort
    let umzug: Umzug
    @State private var ordnerwahlOffen = false
    @State private var fehler: String?

    var body: some View {
        Section {
            LabeledContent("Ordner") {
                Text(ordner)
            }
            .accessibilityElement(children: .combine)
            Button(speicherort.zustand == .standard ? "Eigenen Ordner wählen…" : "Anderen Ordner wählen…") {
                ordnerwahlOffen = true
            }
            .ordnerwahl(offen: $ordnerwahlOffen, speicherort: speicherort, umzug: umzug)
            if speicherort.zustand != .standard {
                Button("Zurück zum Standardordner", action: zurueck)
            }
            if let angebot = umzug.angebot {
                Button("\(angebot.anzahl == 0 ? "Dateien" : Umzugsansicht.dateien(angebot.anzahl)) hierher verschieben…", action: umzug.fragen)
            }
        } header: {
            Text("Speicherort")
        } footer: {
            Text(erklaerung)
        }
        .disabled(umzug.laeuft)
        .task(id: speicherort.wechsel) { await umzug.suchen() }
        .alert("Nicht geändert", isPresented: Binding(get: { fehler != nil }, set: { if !$0 { fehler = nil } })) {
            Button("OK") { fehler = nil }
        } message: {
            Text(fehler ?? "")
        }
    }

    private var ordner: String {
        switch speicherort.zustand {
        case .standard: "Standardordner"
        case let .eigener(name): name
        case let .nichtErreichbar(name): "\(name) (nicht erreichbar)"
        }
    }

    private var erklaerung: String {
        switch speicherort.zustand {
        case .standard:
            "Deine Dateien liegen im Ordner von Lauscher und verschwinden, wenn du die App löschst. In einem eigenen Ordner bleiben sie. Beim Wechsel kannst du vorhandene Dateien mitnehmen."
        case .eigener:
            "Deine Dateien liegen in deinem Ordner und bleiben, auch wenn du Lauscher löschst. Nach einer Neuinstallation wählst du ihn hier wieder. Beim Wechsel kannst du vorhandene Dateien mitnehmen."
        case .nichtErreichbar:
            "Lauscher findet deinen Ordner gerade nicht. Fortschritt, Lesezeichen und Playlists sind noch da."
        }
    }

    private func zurueck() {
        do {
            try speicherort.zurueckZumStandardordner()
            Task { await umzug.anbieten() }
        } catch {
            fehler = error.localizedDescription
        }
    }
}

/// Statt der Bibliothek, solange der eigene Ordner nicht erreichbar ist: Eine leere Liste sähe aus, als
/// wäre alles weg.
struct OrdnerFehltHinweis: View {
    let name: String
    let speicherort: Speicherort
    let umzug: Umzug
    @State private var ordnerwahlOffen = false

    var body: some View {
        ContentUnavailableView {
            Label("Ordner nicht erreichbar", systemImage: "folder.badge.questionmark")
        } description: {
            Text("Lauscher findet den Ordner „\(name)“ nicht. Vielleicht wurde er verschoben oder gelöscht. Fortschritt, Lesezeichen und Playlists sind noch da.")
        } actions: {
            Button("Ordner neu wählen") { ordnerwahlOffen = true }
                .buttonStyle(.borderedProminent)
                .ordnerwahl(offen: $ordnerwahlOffen, speicherort: speicherort, umzug: umzug)
        }
    }
}

extension View {
    /// Die Ordnerauswahl des Systems; ein gewählter Ordner wird Speicherort, und Dateien von früheren
    /// Orten werden zum Verschieben angeboten. Eignet er sich nicht, sagt
    /// ein Hinweis, warum, und bietet die Auswahl gleich wieder an.
    func ordnerwahl(offen: Binding<Bool>, speicherort: Speicherort, umzug: Umzug) -> some View {
        modifier(Ordnerwahl(offen: offen, speicherort: speicherort, umzug: umzug))
    }
}

private struct Ordnerwahl: ViewModifier {
    @Binding var offen: Bool
    let speicherort: Speicherort
    let umzug: Umzug
    @State private var fehler: String?

    func body(content: Content) -> some View {
        content
            .fileImporter(isPresented: $offen, allowedContentTypes: [.folder]) { auswahl in
                do {
                    try speicherort.waehle(Self.gewaehlt(auswahl.get()))
                    Task {
                        // Wie unten: erst, wenn die Auswahl zu ist.
                        try? await Task.sleep(for: Hauptansicht.schliessdauer)
                        await umzug.anbieten()
                    }
                } catch {
                    Task {
                        // Solange die Auswahl zugeht, erschiene der Hinweis nicht.
                        try? await Task.sleep(for: Hauptansicht.schliessdauer)
                        fehler = error.localizedDescription
                    }
                }
            }
            .alert(
                "Ordner nicht geeignet",
                isPresented: Binding(get: { fehler != nil }, set: { if !$0 { fehler = nil } })
            ) {
                Button("Anderen Ordner wählen") { offen = true }
                Button("Abbrechen", role: .cancel) {}
            } message: {
                Text(fehler ?? "")
            }
    }

    /// Nur für die Bildschirmprüfung im Simulator, in dessen Ordnerauswahl sich „Öffnen“ fernsteuern
    /// lässt, das Antippen eines Ordners aber nicht: Das Startargument `-speicherortOrdner <Pfad>` gilt
    /// dann statt des geöffneten Ordners.
    private static func gewaehlt(_ ordner: URL) -> URL {
        #if DEBUG
        if let pfad = UserDefaults.standard.string(forKey: "speicherortOrdner") { return URL(filePath: pfad) }
        #endif
        return ordner
    }
}
