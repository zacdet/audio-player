import Kern
import SwiftUI

/// Dateien, die in einen Quellordner sollen: an die App geteilt („Öffnen in“) oder über „+“ gewählt.
struct Importauftrag: Identifiable {
    let id = UUID()
    var dateien: [URL]
}

/// Die Abfrage „Musik oder Hörbuch?“ vor dem Import, einmal für alle gemeinsam gewählten Dateien.
/// Vorausgewählt ist Hörbuch, wenn alle Dateien `.m4b` sind, sonst Musik.
struct Importabfrage: View {
    let auftrag: Importauftrag
    let importieren: (Modus) -> Void
    @State private var modus: Modus
    @Environment(\.dismiss) private var schliessen

    init(auftrag: Importauftrag, importieren: @escaping (Modus) -> Void) {
        self.auftrag = auftrag
        self.importieren = importieren
        _modus = State(initialValue: Import.vorauswahl(für: auftrag.dateien))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Importieren als", selection: $modus) {
                        Text("Musik").tag(Modus.musik)
                        Text("Hörbuch").tag(Modus.hoerbuecher)
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                } header: {
                    // Die Frage steht hier statt als Titel oben, wo sie neben den Knöpfen abgeschnitten würde.
                    Text("Musik oder Hörbuch?")
                        .font(.title2.bold())
                        .foregroundStyle(.primary)
                        .textCase(nil)
                        .padding(.bottom, 8)
                } footer: {
                    Text(modus == .hoerbuecher
                         ? "Kommt nach „Hörbücher“. Jede Datei ist ein Buch."
                         : "Kommt nach „Musik“ und wird nach Tags geordnet.")
                }
                Section(auftrag.dateien.count == 1 ? "Datei" : "\(auftrag.dateien.count) Dateien") {
                    ForEach(auftrag.dateien, id: \.self) { datei in
                        Label(datei.lastPathComponent, systemImage: "waveform")
                            .lineLimit(2)
                            .truncationMode(.middle)
                    }
                }
            }
            .navigationTitle("Import")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { schliessen() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Importieren") {
                        importieren(modus)
                        schliessen()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

extension Importauftrag {
    /// Kopiert die Dateien abseits der Oberfläche in den Quellordner von `modus` unter `basis` (dem
    /// Speicherort) und gibt die Namen
    /// der Dateien zurück, die nicht übernommen werden konnten. Der Zugriff auf Dateien außerhalb der
    /// App (Dateiauswahl, „Öffnen in“) gilt nur während des Kopierens.
    func ausfuehren(nach modus: Modus, in basis: URL, dokumente: URL) async -> [String] {
        let dateien = dateien
        return await Task.detached(priority: .userInitiated) {
            var fehlgeschlagen: [String] = []
            for datei in dateien {
                let freigegeben = datei.startAccessingSecurityScopedResource()
                defer { if freigegeben { datei.stopAccessingSecurityScopedResource() } }
                do {
                    try Import.uebernehmen(datei, nach: modus, in: basis, dokumente: dokumente)
                } catch {
                    print("Import von \(datei.lastPathComponent) gescheitert: \(error)")
                    fehlgeschlagen.append(datei.lastPathComponent)
                }
            }
            return fehlgeschlagen
        }.value
    }
}
