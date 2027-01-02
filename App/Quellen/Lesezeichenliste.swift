import Kern
import SwiftUI

/// Die Lesezeichen eines Buchs nach Position, darunter fest „Lesezeichen an aktueller Stelle“.
struct LesezeichenListe: View {
    let steuerung: Abspielsteuerung
    let buch: Buch
    let gesprungen: () -> Void
    @State private var neuesOffen = false
    @State private var bearbeitet: Lesezeichen?
    @State private var notiz = ""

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
                    // „…“: Es folgt eine Abfrage, wie bei „Umbenennen…“.
                    Button("Notiz bearbeiten…", systemImage: "pencil") { bearbeite(zeichen) }
                    Section {
                        Button("Löschen", systemImage: "trash", role: .destructive) { loesche(zeichen) }
                    }
                }
                .accessibilityAction(named: "Notiz bearbeiten") { bearbeite(zeichen) }
            }
        }
        .listStyle(.plain)
        .safeAreaInset(edge: .bottom) {
            Button {
                neuesOffen = true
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
        .lesezeichenSetzen(isPresented: $neuesOffen, steuerung: steuerung)
        .alert(
            "Notiz bearbeiten", isPresented: Binding(get: { bearbeitet != nil }, set: { if !$0 { bearbeitet = nil } }),
            presenting: bearbeitet
        ) { zeichen in
            TextField("Notiz (optional)", text: $notiz)
            Button("Abbrechen", role: .cancel) {}
            Button("Sichern") { steuerung.daten.setze(notiz: notiz, von: zeichen, für: buch) }
                .keyboardShortcut(.defaultAction)
        } message: { zeichen in
            Text("an der Stelle \(Zeitangabe.stelle(zeichen.position, in: buch))")
        }
    }

    private func bearbeite(_ zeichen: Lesezeichen) {
        notiz = zeichen.notiz ?? ""
        bearbeitet = zeichen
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
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineLimit(3)
        }
        .padding(.vertical, 2)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Springt an diese Stelle")
    }
}

extension View {
    /// Fragt nach einer optionalen Notiz und setzt dann ein Lesezeichen an der aktuellen Stelle.
    func lesezeichenSetzen(isPresented: Binding<Bool>, steuerung: Abspielsteuerung) -> some View {
        modifier(LesezeichenDialog(offen: isPresented, steuerung: steuerung))
    }
}

/// Hält die Stelle beim Öffnen fest: Die Wiedergabe läuft weiter, während man die Notiz tippt.
private struct LesezeichenDialog: ViewModifier {
    @Binding var offen: Bool
    let steuerung: Abspielsteuerung
    @State private var notiz = ""
    @State private var stelle: TimeInterval = 0

    func body(content: Content) -> some View {
        content
            .onChange(of: offen) { _, jetztOffen in
                if jetztOffen { stelle = steuerung.position }
            }
            .alert("Lesezeichen setzen", isPresented: $offen) {
                TextField("Notiz (optional)", text: $notiz)
                Button("Abbrechen", role: .cancel) { notiz = "" }
                Button("Setzen") {
                    steuerung.lesezeichenSetzen(bei: stelle, notiz: notiz)
                    notiz = ""
                }
                .keyboardShortcut(.defaultAction)
            } message: {
                if let buch = steuerung.buch {
                    Text("an der Stelle \(Zeitangabe.stelle(stelle, in: buch))")
                }
            }
    }
}
