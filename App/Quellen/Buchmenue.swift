import Kern
import SwiftUI

/// Inhalt des „…“-Menüs eines Buchs: in der Hörbuchliste über langes Drücken, im Player über „…“.
/// Hier wird der Status von Hand gesetzt, das Buch umbenannt, sein Autor geändert und es einer Serie
/// zugeordnet oder aus ihr genommen; außerhalb des Players lässt es sich löschen. Umbenennen, „Autor
/// ändern…“ und „Zur Serie hinzufügen…“ öffnen ihre Abfrage über `buchaktionen` der umgebenden
/// Ansicht; ohne sie fehlen die drei Einträge.
struct Buchmenue: View {
    let buch: Buch
    let steuerung: Abspielsteuerung
    /// „Löschen“ steht in Liste, Serie und Suche, nicht im Player.
    var mitLoeschen = true
    @Environment(\.buchaktion) private var buchaktion

    var body: some View {
        // Mit der heutigen Korrektur: Das Buch des Players kennt nur den neuen Namen.
        let buch = steuerung.daten.korrigiert(buch)
        Picker(
            "Status",
            selection: Binding(
                get: { steuerung.daten.status(für: buch) },
                set: { steuerung.setzeStatus($0, für: buch) }
            )
        ) {
            ForEach(Buchstatus.allCases, id: \.self) { status in
                Text(status.bezeichnung).tag(status)
            }
        }
        .pickerStyle(.inline)
        Section {
            if let buchaktion {
                Button("Umbenennen…", systemImage: "pencil") { buchaktion(.umbenennen(buch)) }
                Button("Autor ändern…", systemImage: "person") { buchaktion(.autorAendern(buch)) }
                Button("Zur Serie hinzufügen…", systemImage: "books.vertical") { buchaktion(.zurSerie(buch)) }
            }
            if buch.serienname != nil {
                Button("Aus Serie entfernen", systemImage: "minus.circle") {
                    steuerung.daten.entferneAusSerie(buch)
                }
            }
        }
        if mitLoeschen {
            Section { Loeschknopf(auftrag: .buch(buch)) }
        }
    }
}

/// Was das „…“-Menü eines Buchs bei der umgebenden Ansicht auslöst.
enum Buchaktion {
    case umbenennen(Buch)
    case autorAendern(Buch)
    case zurSerie(Buch)
}

/// Löst eine `Buchaktion` bei der umgebenden Ansicht aus; steht über `buchaktionen` in der Umgebung.
struct BuchaktionAusloesen {
    let ausloesen: @MainActor (Buchaktion) -> Void

    @MainActor func callAsFunction(_ aktion: Buchaktion) { ausloesen(aktion) }
}

extension EnvironmentValues {
    @Entry var buchaktion: BuchaktionAusloesen?
}

extension View {
    /// Zeigt die Abfragen für Umbenennen, „Autor ändern…“ und „Zur Serie hinzufügen…“, die ein `Buchmenue` darin
    /// auslöst. `buecher`: alle Bücher, für die Liste der Serien.
    func buchaktionen(steuerung: Abspielsteuerung, buecher: [Buch]) -> some View {
        modifier(Buchaktionen(steuerung: steuerung, buecher: buecher))
    }
}

private struct Buchaktionen: ViewModifier {
    let steuerung: Abspielsteuerung
    let buecher: [Buch]
    @State private var umbenennen: Buch?
    @State private var name = ""
    @State private var autorAendern: Buch?
    @State private var autor = ""
    @State private var serienwahl: Buch?

    func body(content: Content) -> some View {
        content
            .environment(\.buchaktion, BuchaktionAusloesen { aktion in
                switch aktion {
                case let .umbenennen(buch):
                    name = buch.name
                    umbenennen = buch
                case let .autorAendern(buch):
                    autor = buch.autor ?? ""
                    autorAendern = buch
                case let .zurSerie(buch):
                    serienwahl = buch
                }
            })
            .alert(
                "Buch umbenennen",
                isPresented: Binding(get: { umbenennen != nil }, set: { if !$0 { umbenennen = nil } }),
                presenting: umbenennen
            ) { buch in
                // Buchnamen sind Eigennamen: keine Autokorrektur.
                TextField("Name", text: $name)
                    .autocorrectionDisabled()
                Button("Abbrechen", role: .cancel) {}
                Button("Sichern") { steuerung.benenne(buch, um: name) }
                    .keyboardShortcut(.defaultAction)
            } message: { buch in
                Text("Die Datei bleibt unverändert. Leer lassen für „\(buch.originalname)“.")
            }
            .alert(
                "Autor ändern",
                isPresented: Binding(get: { autorAendern != nil }, set: { if !$0 { autorAendern = nil } }),
                presenting: autorAendern
            ) { buch in
                // Namen von Menschen: keine Autokorrektur.
                TextField("Autor", text: $autor)
                    .autocorrectionDisabled()
                    .textContentType(.name)
                Button("Abbrechen", role: .cancel) {}
                Button("Sichern") { steuerung.setzeAutor(autor, für: buch) }
                    .keyboardShortcut(.defaultAction)
            } message: { buch in
                if let original = buch.originalautor {
                    Text("Die Datei bleibt unverändert. Leer lassen für „\(original)“.")
                } else {
                    Text("Die Datei bleibt unverändert.")
                }
            }
            .sheet(item: $serienwahl) { buch in
                Serienwahl(buch: buch, buecher: buecher, daten: steuerung.daten)
            }
    }
}

/// „Zur Serie hinzufügen…“: die Serien der Bibliothek zur Wahl, darüber „Neue Serie“. Ein Tipp stellt
/// das Buch ans Ende der Serie und schließt; die Serie, in der es schon steht, trägt ein Häkchen.
private struct Serienwahl: View {
    let buch: Buch
    let buecher: [Buch]
    let daten: Bibliotheksdaten
    @Environment(\.dismiss) private var schliessen
    @State private var neuAnlegen = false

    var body: some View {
        let buch = daten.korrigiert(buch)
        let alle = daten.korrigiert(buecher)
        NavigationStack {
            List {
                Button {
                    neuAnlegen = true
                } label: {
                    Label("Neue Serie", systemImage: "plus")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.tint)
                }
                ForEach(Bibliothek.serien(aus: alle)) { serie in
                    let schonDrin = serie.name == buch.serienname
                    Button {
                        daten.fuegeHinzu(buch, zuSerie: serie.name, in: alle)
                        schliessen()
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(serie.name)
                                    .foregroundStyle(.primary)
                                    .zeilen()
                                Text(serie.buecher.count == 1 ? "1 Band" : "\(serie.buecher.count) Bände")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                            if schonDrin {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(.tint)
                                    .accessibilityHidden(true)
                            }
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .disabled(schonDrin)
                    .accessibilityAddTraits(schonDrin ? .isSelected : [])
                }
            }
            .listStyle(.plain)
            .navigationTitle("Zur Serie hinzufügen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { schliessen() }
                }
            }
            .safeAreaInset(edge: .top) {
                Text(buch.name)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .padding(.horizontal, 20)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .namensabfrage("Neue Serie", isPresented: $neuAnlegen, vorschlag: "") { name in
                daten.fuegeHinzu(buch, zuSerie: name, in: alle)
                schliessen()
            }
        }
        .presentationDetents([.medium, .large])
    }
}

extension Buchstatus {
    var bezeichnung: String {
        switch self {
        case .neu: "Neu"
        case .angefangen: "Angefangen"
        case .gehoert: "Gehört"
        }
    }
}

extension Bibliotheksdaten {
    /// Gehörter Anteil eines Buchs, 0…1.
    func anteilGehoert(_ buch: Buch) -> Double {
        guard buch.dauer > 0 else { return 0 }
        return min(max((position(für: buch) ?? 0) / buch.dauer, 0), 1)
    }

    /// Wie der Status in Listen steht: „Neu“, „12 %“ oder „Gehört“.
    func statusangabe(_ buch: Buch) -> String {
        switch status(für: buch) {
        case .angefangen: "\(Zeitangabe.prozent(anteilGehoert(buch))) %"
        case let status: status.bezeichnung
        }
    }
}
