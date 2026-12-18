import Kern
import SwiftUI

/// „Als Nächstes“ nach Mockup (Seite „Player“): oben der laufende Titel, darunter die Warteschlange
/// zum Umsortieren (Griff rechts) mit „Leeren“, darunter ausgegraut, was danach aus der Folge kommt.
struct AlsNaechstes: View {
    let steuerung: Abspielsteuerung

    var body: some View {
        List {
            if let titel = steuerung.titel {
                HStack(spacing: 12) {
                    Cover(titel: titel)
                        .frame(width: 48, height: 48)
                        .clipShape(.rect(cornerRadius: 6))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(titel.name)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                        Text("\(titel.kuenstler) · \(steuerung.spielt ? "läuft" : "pausiert")")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .padding(.bottom, 8)
                .accessibilityElement(children: .combine)
            }

            // Überschriften als Zeilen statt Abschnittsköpfen: ohne graues Band, wie im Mockup.
            HStack(alignment: .firstTextBaseline) {
                Text("Als Nächstes")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if !steuerung.warteschlange.isEmpty {
                    Button {
                        withAnimation { steuerung.leereWarteschlange() }
                    } label: {
                        Text("Leeren")
                            .font(.subheadline)
                            .foregroundStyle(Color.secondary)
                            .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.top, 12)
            .listRowSeparator(.hidden)

            if steuerung.warteschlange.isEmpty {
                Text("Wische einen Titel in einer Liste nach rechts, um ihn hier anzuhängen.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .listRowSeparator(.hidden)
            } else {
                ForEach(steuerung.warteschlange) { eintrag in
                    Zeile(titel: eintrag.titel)
                }
                .onMove(perform: steuerung.verschiebeInWarteschlange)
            }

            if !steuerung.danach.isEmpty {
                Text(danachUeberschrift)
                    .font(.caption.weight(.semibold))
                    .textCase(.uppercase)
                    .tracking(0.6)
                    .foregroundStyle(.secondary)
                    .padding(.top, 18)
                    .listRowSeparator(.hidden)
                    .accessibilityAddTraits(.isHeader)
                ForEach(Array(steuerung.danach.enumerated()), id: \.offset) { _, titel in
                    Zeile(titel: titel)
                        .opacity(0.6)
                }
            }
        }
        .listStyle(.plain)
        // Griffe zum Ziehen sind immer da, wie im Mockup; Löschen gibt es nur gesammelt über „Leeren“.
        .environment(\.editMode, .constant(.active))
        .padding(.top, 16)
    }

    /// „Danach aus dem Album“, wenn die ganze Folge ein Album ist, sonst „Danach“.
    private var danachUeberschrift: String {
        Set(steuerung.folge.map(\.album)).count == 1 ? "Danach aus dem Album" : "Danach"
    }
}

private struct Zeile: View {
    let titel: Titel

    var body: some View {
        HStack(spacing: 12) {
            Cover(titel: titel)
                .frame(width: 40, height: 40)
                .clipShape(.rect(cornerRadius: 5))
            VStack(alignment: .leading, spacing: 2) {
                Text(titel.name)
                    .font(.body)
                    .zeilen()
                Text(titel.kuenstler)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
