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
                .padding(.vertical, 4)
                .moveDisabled(true)
            }

            Section {
                if steuerung.warteschlange.isEmpty {
                    Text("Wische einen Titel in einer Liste nach rechts, um ihn hier anzuhängen.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .moveDisabled(true)
                } else {
                    ForEach(steuerung.warteschlange) { eintrag in
                        Zeile(titel: eintrag.titel)
                    }
                    .onMove(perform: steuerung.verschiebeInWarteschlange)
                }
            } header: {
                HStack(alignment: .firstTextBaseline) {
                    Text("Als Nächstes")
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Spacer()
                    if !steuerung.warteschlange.isEmpty {
                        Button("Leeren") {
                            withAnimation { steuerung.leereWarteschlange() }
                        }
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(minHeight: 44)
                    }
                }
                .textCase(nil)
            }

            if !steuerung.danach.isEmpty {
                Section {
                    ForEach(Array(steuerung.danach.enumerated()), id: \.offset) { _, titel in
                        Zeile(titel: titel)
                            .opacity(0.6)
                            .moveDisabled(true)
                    }
                } header: {
                    Text(danachUeberschrift)
                        .font(.caption.weight(.semibold))
                        .tracking(0.6)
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
        let alben = Set(steuerung.folge.map(\.album))
        return alben.count == 1 ? "Danach aus dem Album" : "Danach"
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
                    .lineLimit(1)
                Text(titel.kuenstler)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
