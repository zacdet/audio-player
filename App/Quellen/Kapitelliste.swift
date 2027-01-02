import Kern
import SwiftUI

/// Kapitel und Lesezeichen des laufenden Buchs nach Mockup (Seite „Player“, „Kapitel und
/// Lesezeichen“), umgeschaltet über ein Segment oben. Kapitel: gehörte grau, das aktuelle in der
/// Akzentfarbe. Lesezeichen: Stelle, Datum und Notiz; Wischen löscht,
/// langes Drücken bearbeitet. Ein Tipp springt hin.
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
            .accessibilityValue(stand == .gehoert ? "Gehört" : "")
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
