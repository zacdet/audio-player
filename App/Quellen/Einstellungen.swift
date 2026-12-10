import Kern
import SwiftUI
import UniformTypeIdentifiers

/// Die Einstellungen nach Mockup, bisher nur der Abschnitt „Bibliothek“ mit „Playlist aus .m3u
/// importieren“. Der Import liest die gewählte Datei einmalig, sucht ihre Titel in `Musik/` und legt
/// eine normale Playlist an; Audiodateien werden nicht kopiert. Danach steht das Ergebnis darunter,
/// mit den Einträgen, die nicht gefunden wurden.
struct Einstellungen: View {
    let daten: Bibliotheksdaten
    @Environment(\.dismiss) private var schliessen
    @State private var dateiwahlOffen = false
    @State private var importiert: M3uImport?
    @State private var gefunden = 0
    @State private var fehler: String?

    #if DEBUG
    @MainActor private static var startimportErledigt = false
    #endif

    private static let dateitypen: [UTType] = [.m3uPlaylist] + ["m3u", "m3u8"].compactMap { UTType(filenameExtension: $0) }

    var body: some View {
        NavigationStack {
            Form {
                Section("Bibliothek") {
                    Button {
                        dateiwahlOffen = true
                    } label: {
                        HStack {
                            Text("Playlist aus .m3u importieren")
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .tint(.primary)
                }
                if let importiert {
                    ergebnis(importiert)
                }
                if let fehler {
                    Section {
                        Text(fehler)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Einstellungen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { schliessen() }
                }
            }
            .fileImporter(isPresented: $dateiwahlOffen, allowedContentTypes: Self.dateitypen) { auswahl in
                Task { await importieren(auswahl) }
            }
            #if DEBUG
            // Nur für die Bildschirmprüfung im Simulator, dessen Dateiauswahl sich nicht fernsteuern
            // lässt: Startargument `-m3uImport <Dateiname im Dokumente-Ordner>` importiert ohne Auswahl.
            // Einmal je App-Start, nicht bei jedem Öffnen der Einstellungen.
            .task {
                guard !Self.startimportErledigt, let name = UserDefaults.standard.string(forKey: "m3uImport") else { return }
                Self.startimportErledigt = true
                await importieren(.success(URL.documentsDirectory.appendingPathComponent(name)))
            }
            #endif
        }
    }

    @ViewBuilder
    private func ergebnis(_ importiert: M3uImport) -> some View {
        Section("Import") {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text("„\(importiert.playlist.name)“ angelegt")
                    Text(gefunden == 1 ? "1 Titel gefunden" : "\(gefunden) Titel gefunden")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            } icon: {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.tint)
            }
        }
        if !importiert.nichtGefunden.isEmpty {
            Section {
                ForEach(Array(importiert.nichtGefunden.enumerated()), id: \.offset) { _, zeile in
                    Text(zeile)
                        .font(.footnote.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .truncationMode(.head)
                }
            } header: {
                Text("Nicht gefunden (\(importiert.nichtGefunden.count))")
            } footer: {
                Text("Diese Einträge fehlen in „Musik“. Lege die Dateien dorthin und importiere die .m3u erneut.")
            }
        }
    }

    /// Liest `Musik/` frisch ein, damit der Import auch aus dem Modus Hörbücher die ganze Musik kennt.
    private func importieren(_ auswahl: Result<URL, Error>) async {
        fehler = nil
        importiert = nil
        guard case .success(let datei) = auswahl else {
            if case .failure(let error) = auswahl { fehler = "Die Datei konnte nicht gewählt werden: \(error.localizedDescription)" }
            return
        }
        let musik: Musikbibliothek
        do {
            musik = try await Bibliothek.musik(in: Quellordner.url(für: .musik, in: .documentsDirectory))
        } catch {
            fehler = "Die Musikbibliothek konnte nicht gelesen werden: \(error.localizedDescription)"
            return
        }
        let freigegeben = datei.startAccessingSecurityScopedResource()
        defer { if freigegeben { datei.stopAccessingSecurityScopedResource() } }
        do {
            let ergebnis = try daten.importiere(m3u: datei, aus: musik.titel)
            gefunden = daten.titel(in: ergebnis.playlist, aus: musik.titel).count
            importiert = ergebnis
        } catch {
            fehler = "Die Datei konnte nicht gelesen werden: \(error.localizedDescription)"
        }
    }
}
