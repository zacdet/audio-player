import Kern
import SwiftUI

/// Die Lesezeichen eines Buchs nach Position, darunter fest „Lesezeichen an aktueller Stelle“.
struct LesezeichenListe: View {
    let steuerung: Abspielsteuerung
    let buch: Buch
    let gesprungen: () -> Void
    @State private var notizauftrag: Notizauftrag?

    var body: some View {
        let lesezeichen = steuerung.daten.lesezeichen(für: buch)
        List {
            if lesezeichen.isEmpty {
                Text("Noch keine Lesezeichen. Setze hier eines an der aktuellen Stelle.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .listRowSeparator(.hidden)
                    .padding(.vertical, 8)
            }
            ForEach(lesezeichen) { zeichen in
                Button {
                    steuerung.springen(zu: zeichen)
                    gesprungen()
                } label: {
                    LesezeichenZeile(buch: buch, lesezeichen: zeichen)
                }
                .swipeActions {
                    Button("Löschen", role: .destructive) { loesche(zeichen) }
                }
                .contextMenu {
                    // „…“: Es folgt das Notizfenster.
                    Button("Notiz bearbeiten…", systemImage: "pencil") { notizauftrag = .bearbeiten(zeichen) }
                    Section {
                        Button("Löschen", systemImage: "trash", role: .destructive) { loesche(zeichen) }
                    }
                }
                .accessibilityAction(named: "Notiz bearbeiten") { notizauftrag = .bearbeiten(zeichen) }
            }
        }
        .listStyle(.plain)
        .safeAreaInset(edge: .bottom) {
            Button {
                notizauftrag = .setzen(stelle: steuerung.position)
            } label: {
                Text("Lesezeichen an aktueller Stelle")
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .tint(.primary)
            .foregroundStyle(Color(.systemBackground))
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .background(.background)
        }
        .sheet(item: $notizauftrag) { auftrag in
            Notizfenster(auftrag: auftrag, buch: buch) { notiz in
                switch auftrag {
                case let .setzen(stelle): steuerung.lesezeichenSetzen(bei: stelle, notiz: notiz)
                case let .bearbeiten(zeichen): steuerung.daten.setze(notiz: notiz, von: zeichen, für: buch)
                }
            }
        }
    }

    private func loesche(_ zeichen: Lesezeichen) {
        steuerung.daten.loesche(zeichen, für: buch)
    }
}

private struct LesezeichenZeile: View {
    let buch: Buch
    let lesezeichen: Lesezeichen

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(Zeitangabe.stelle(lesezeichen.position, in: buch))
                    .font(.body.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.primary)
                Spacer()
                Text(Zeitangabe.tag(lesezeichen.erstellt))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Text(lesezeichen.notiz ?? "Ohne Notiz")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 2)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Springt an diese Stelle")
    }
}

/// Wofür das Notizfenster offen ist. Die Stelle steht beim Öffnen fest: Die Wiedergabe läuft weiter,
/// während man die Notiz tippt.
private enum Notizauftrag: Identifiable {
    case setzen(stelle: TimeInterval)
    case bearbeiten(Lesezeichen)

    var id: UUID? {
        if case let .bearbeiten(zeichen) = self { zeichen.id } else { nil }
    }

    var stelle: TimeInterval {
        switch self {
        case let .setzen(stelle): stelle
        case let .bearbeiten(zeichen): zeichen.position
        }
    }

    var bisher: String {
        if case let .bearbeiten(zeichen) = self { zeichen.notiz ?? "" } else { "" }
    }
}

/// Die optionale Notiz eines Lesezeichens, mehrzeilig. Ein Fenster statt einer Abfrage, weil deren
/// Felder nur eine Zeile haben.
private struct Notizfenster: View {
    let auftrag: Notizauftrag
    let buch: Buch
    let fertig: (String) -> Void
    @State private var notiz: String
    @FocusState private var tippt: Bool
    @Environment(\.dismiss) private var schliessen

    init(auftrag: Notizauftrag, buch: Buch, fertig: @escaping (String) -> Void) {
        self.auftrag = auftrag
        self.buch = buch
        self.fertig = fertig
        _notiz = State(initialValue: auftrag.bisher)
    }

    private var neu: Bool {
        if case .setzen = auftrag { true } else { false }
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 8) {
                Text("an der Stelle \(Zeitangabe.stelle(auftrag.stelle, in: buch))")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                // Kein `TextField`: Dort schließt die Eingabetaste die Tastatur, statt umzubrechen.
                TextEditor(text: $notiz)
                    .focused($tippt)
                    .accessibilityLabel("Notiz (optional)")
                    .overlay(alignment: .topLeading) {
                        if notiz.isEmpty {
                            // Abstand wie der Text im `TextEditor`.
                            Text("Notiz (optional)")
                                .foregroundStyle(.tertiary)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 8)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                    }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .navigationTitle(neu ? "Lesezeichen" : "Notiz")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { schliessen() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(neu ? "Setzen" : "Sichern") {
                        fertig(notiz)
                        schliessen()
                    }
                }
            }
        }
        // Getipptes geht nicht durch versehentliches Herunterziehen verloren.
        .interactiveDismissDisabled(notiz != auftrag.bisher)
        .onAppear { tippt = true }
    }
}
