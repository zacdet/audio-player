import Kern
import SwiftUI

/// Die Kapitel des laufenden Buchs nach Mockup (Seite „Player“, „Kapitel und Lesezeichen“):
/// gehörte grau, das aktuelle in der Akzentfarbe hervorgehoben. Ein Tipp springt an den Anfang des
/// Kapitels. Lesezeichen kommen mit einem späteren Ticket.
struct Kapitelliste: View {
    let steuerung: Abspielsteuerung
    @Environment(\.dismiss) private var schliessen

    var body: some View {
        if let buch = steuerung.buch {
            let staende = buch.kapitelstaende(bei: steuerung.position)
            NavigationStack {
                ScrollViewReader { leser in
                    List {
                        ForEach(Array(buch.kapitel.enumerated()), id: \.offset) { index, kapitel in
                            let nummer = index + 1
                            Button {
                                steuerung.springen(zu: kapitel)
                                schliessen()
                            } label: {
                                Zeile(nummer: nummer, kapitel: kapitel, stand: staende[index])
                            }
                            .id(nummer)
                        }
                    }
                    .listStyle(.plain)
                    .onAppear {
                        if let aktuell = steuerung.kapitelnummer { leser.scrollTo(aktuell, anchor: .center) }
                    }
                }
                .navigationTitle("Kapitel")
                .navigationBarTitleDisplayMode(.inline)
            }
        }
    }

    private struct Zeile: View {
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
