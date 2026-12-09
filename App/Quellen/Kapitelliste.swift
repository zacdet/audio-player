import Kern
import SwiftUI

/// Kapitel und Lesezeichen des laufenden Buchs nach Mockup (Seite „Player“, „Kapitel und
/// Lesezeichen“), umgeschaltet über ein Segment oben. Kapitel: gehörte grau, das aktuelle in der
/// Akzentfarbe. Lesezeichen: Stelle, Datum und Notiz; Wischen löscht. Ein Tipp springt hin.
struct Kapitelliste: View {
    let steuerung: Abspielsteuerung
    @State var tab: Tab = .kapitel
    @Environment(\.dismiss) private var schliessen

    enum Tab: Hashable {
        case kapitel, lesezeichen
    }

    var body: some View {
        if let buch = steuerung.buch {
            VStack(spacing: 0) {
                    Picker("Ansicht", selection: $tab) {
                        Text("Kapitel").tag(Tab.kapitel)
                        Text("Lesezeichen").tag(Tab.lesezeichen)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 20)
                    .padding(.top, 24)
                    .padding(.bottom, 4)
                    switch tab {
                    case .kapitel: kapitel(buch)
                    case .lesezeichen: LesezeichenListe(steuerung: steuerung, buch: buch) { schliessen() }
                    }
            }
        }
    }

    private func kapitel(_ buch: Buch) -> some View {
        let staende = buch.kapitelstaende(bei: steuerung.position)
        return ScrollViewReader { leser in
            List {
                ForEach(Array(buch.kapitel.enumerated()), id: \.offset) { index, kapitel in
                    let nummer = index + 1
                    Button {
                        steuerung.springen(zu: kapitel)
                        schliessen()
                    } label: {
                        Kapitelzeile(nummer: nummer, kapitel: kapitel, stand: staende[index])
                    }
                    .id(nummer)
                }
            }
            .listStyle(.plain)
            .onAppear {
                if let aktuell = steuerung.kapitelnummer { leser.scrollTo(aktuell, anchor: .center) }
            }
        }
    }

    private struct Kapitelzeile: View {
        let nummer: Int
        let kapitel: Kapitel
        let stand: Kapitelstand

        var body: some View {
            HStack(spacing: 12) {
                Text("\(nummer)")
                    .font(.footnote.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 26, alignment: .leading)
                Text(kapitel.name)
                    .font(.body.weight(gewicht))
                    .foregroundStyle(farbe)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(Zeitangabe.uhr(kapitel.dauer))
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .contentShape(.rect)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(stand == .aktuell ? .isSelected : [])
            .accessibilityHint(stand == .gehoert ? "Gehört" : "")
        }

        private var gewicht: Font.Weight {
            switch stand {
            case .gehoert: .regular
            case .aktuell: .bold
            case .spaeter: .medium
            }
        }

        private var farbe: AnyShapeStyle {
            switch stand {
            case .gehoert: AnyShapeStyle(.secondary)
            case .aktuell: AnyShapeStyle(.tint)
            case .spaeter: AnyShapeStyle(.primary)
            }
        }
    }
}

/// Die Lesezeichen eines Buchs nach Position, darunter „Lesezeichen an aktueller Stelle“.
private struct LesezeichenListe: View {
    let steuerung: Abspielsteuerung
    let buch: Buch
    let gesprungen: () -> Void
    @State private var neuesOffen = false

    var body: some View {
        let lesezeichen = steuerung.daten.lesezeichen(für: buch)
        List {
            if lesezeichen.isEmpty {
                Text("Noch keine Lesezeichen. Setze eines im Player oder hier an der aktuellen Stelle.")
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
                    Button("Löschen", role: .destructive) {
                        steuerung.daten.loesche(zeichen, für: buch)
                    }
                }
            }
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
            .listRowSeparator(.hidden)
            .padding(.top, 10)
        }
        .listStyle(.plain)
        .lesezeichenSetzen(isPresented: $neuesOffen, steuerung: steuerung)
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

private struct LesezeichenDialog: ViewModifier {
    @Binding var offen: Bool
    let steuerung: Abspielsteuerung
    @State private var notiz = ""

    func body(content: Content) -> some View {
        content.alert("Lesezeichen setzen", isPresented: $offen) {
            TextField("Notiz (optional)", text: $notiz)
            Button("Abbrechen", role: .cancel) { notiz = "" }
            Button("Setzen") {
                steuerung.lesezeichenSetzen(notiz: notiz)
                notiz = ""
            }
        } message: {
            if let buch = steuerung.buch {
                Text("an der Stelle \(Zeitangabe.stelle(steuerung.position, in: buch))")
            }
        }
    }
}
