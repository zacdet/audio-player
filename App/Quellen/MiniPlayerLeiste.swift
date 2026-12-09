import Kern
import SwiftUI

/// Der Mini-Player unten (Mockup „Navigation“): Fortschritt als dünne Linie, Cover, Name und
/// Unterzeile; bei einem Buch 15 s zurück, bei Musik Weiter. Die Knöpfe folgen dem gezeigten
/// Inhalt, nicht dem aktiven Modus. Ein Tipp auf Cover oder Namen öffnet den Player.
struct MiniPlayerLeiste: View {
    let mini: MiniPlayer
    let steuerung: Abspielsteuerung
    let oeffnen: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { platz in
                ZStack(alignment: .leading) {
                    Rectangle().fill(Color.secondary.opacity(0.2))
                    Rectangle().fill(.tint).frame(width: platz.size.width * anteil)
                }
            }
            .frame(height: 2)
            .accessibilityHidden(true)

            HStack(spacing: 4) {
                Button(action: oeffnen) {
                    HStack(spacing: 12) {
                        cover
                            .frame(width: 40, height: 40)
                            .clipShape(.rect(cornerRadius: 5))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(name)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Text(unterzeile)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(name), \(unterzeile)")
                .accessibilityHint("Öffnet den Player")

                if case .buch = mini.inhalt {
                    knopf("gobackward.15", "15 Sekunden zurück") { steuerung.zurueckspringen() }
                }
                knopf(mini.spielt ? "pause.fill" : "play.fill", mini.spielt ? "Pause" : "Abspielen") {
                    steuerung.abspielenOderPausieren()
                }
                if case .titel = mini.inhalt {
                    knopf("forward.end.fill", "Nächster Titel") { steuerung.naechsterTitel() }
                }
            }
            .padding(.leading, 10)
            .padding(.trailing, 4)
            .padding(.vertical, 8)
        }
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 12))
        .clipShape(.rect(cornerRadius: 12))
        .shadow(color: .black.opacity(0.08), radius: 8, y: 2)
        .padding(.horizontal, 8)
        .padding(.bottom, 4)
    }

    /// Ein Knopf wirkt auf den gezeigten Inhalt: Ist er nicht geladen (zuletzt Gespieltes aus dem
    /// aktiven Modus), wird er erst an seiner Stelle geladen.
    private func knopf(_ symbol: String, _ beschriftung: String, aktion: @escaping () -> Void) -> some View {
        Button {
            steuerung.laden(mini.inhalt)
            aktion()
        } label: {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(.primary)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(beschriftung)
    }

    @ViewBuilder
    private var cover: some View {
        switch mini.inhalt {
        case let .buch(buch): Cover(buch: buch)
        case let .titel(titel): Cover(titel: titel)
        }
    }

    private var name: String {
        switch mini.inhalt {
        case let .buch(buch): buch.name
        case let .titel(titel): titel.name
        }
    }

    /// Buch: „Kapitel 14 von 36 · noch 4 h 12 min“; Titel: „Künstler · Album“.
    private var unterzeile: String {
        switch mini.inhalt {
        case let .buch(buch):
            [Zeitangabe.kapitelangabe(mini.position, in: buch), "noch \(Zeitangabe.dauer(buch.dauer - mini.position))"]
                .compactMap(\.self).joined(separator: " · ")
        case let .titel(titel):
            "\(titel.kuenstler) · \(titel.album)"
        }
    }

    private var anteil: Double {
        let dauer = switch mini.inhalt {
        case let .buch(buch): buch.dauer
        case let .titel(titel): titel.dauer
        }
        guard dauer > 0 else { return 0 }
        return min(max(mini.position / dauer, 0), 1)
    }
}
