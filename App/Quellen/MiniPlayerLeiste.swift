import Kern
import SwiftUI

/// Der Mini-Player unten (Mockup „Navigation“): Fortschritt als dünne Linie, Cover, Name und
/// Unterzeile; bei einem Buch 15 s zurück, bei Musik Weiter. Die Knöpfe folgen dem gezeigten
/// Inhalt, nicht dem aktiven Modus. Ein Tipp auf Cover oder Namen öffnet den Player.
struct MiniPlayerLeiste: View {
    let mini: MiniPlayer
    let steuerung: Abspielsteuerung
    let oeffnen: () -> Void
    @Environment(\.linkshaender) private var linkshaender

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { platz in
                ZStack(alignment: .leading) {
                    Rectangle().fill(Color(.systemFill))
                    Rectangle().fill(.tint).frame(width: platz.size.width * anteil)
                }
            }
            .frame(height: 2)
            .accessibilityHidden(true)

            // Für Linkshänder stehen die Knöpfe links.
            HStack(spacing: 4) {
                if linkshaender { knoepfe }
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

                if !linkshaender { knoepfe }
            }
            .padding(.leading, linkshaender ? 4 : 10)
            .padding(.trailing, linkshaender ? 10 : 4)
            .padding(.vertical, 8)
        }
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 12))
        .clipShape(.rect(cornerRadius: 12))
        .shadow(color: .black.opacity(0.08), radius: 8, y: 2)
        .padding(.horizontal, 8)
        .padding(.bottom, 4)
    }

    /// 15 s zurück (Buch), Abspielen/Pause, Weiter (Musik).
    @ViewBuilder private var knoepfe: some View {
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

    /// Ein Knopf wirkt auf den gezeigten Inhalt: Ist er nicht geladen (zuletzt Gespieltes aus dem
    /// aktiven Modus), wird er erst an seiner Stelle geladen. Lässt er sich nicht laden, tut der Knopf
    /// nichts, statt auf etwas anderes zu wirken. Das Symbol wächst mit der Schrift nur, soweit es in
    /// die 44 breite Tippfläche passt; darüber zeigt langes Drücken es groß.
    private func knopf(_ symbol: String, _ beschriftung: String, aktion: @escaping () -> Void) -> some View {
        Button {
            steuerung.laden(mini.inhalt)
            guard steuerung.geladen?.modus == mini.inhalt.modus else { return }
            aktion()
        } label: {
            Image(systemName: symbol)
                .font(.title3)
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                .foregroundStyle(.primary)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(beschriftung)
        .grossanzeige(beschriftung, symbol: symbol)
    }

    @ViewBuilder
    private var cover: some View {
        switch mini.inhalt {
        case let .buch(buch): Cover(buch: buch)
        case let .titel(titel): Cover(titel: titel)
        }
    }

    private var name: String { mini.inhalt.name }

    /// Buch: „Kapitel 14 von 36 · noch 4 h 12 min“ (beim Tempo des Buchs); Titel: „Künstler · Album“.
    private var unterzeile: String {
        switch mini.inhalt {
        case let .buch(buch):
            [Zeitangabe.kapitelangabe(mini.position, in: buch), "noch \(Zeitangabe.dauer(steuerung.daten.restzeit(von: buch, ab: mini.position)))"]
                .compactMap(\.self).joined(separator: " · ")
        case let .titel(titel):
            "\(titel.kuenstler) · \(titel.album)"
        }
    }

    private var anteil: Double { mini.inhalt.anteil(bei: mini.position) }
}

extension EnvironmentValues {
    /// Höhe des Mini-Players samt Abstand; 0, solange keiner angezeigt wird.
    @Entry var miniPlayerHoehe: CGFloat = 0
}

extension View {
    /// Hält unten Platz für den Mini-Player frei, damit er die letzte Zeile nicht verdeckt. Gehört an
    /// jede Ansicht im `NavigationStack`, auch an die Ziele von `navigationDestination`: Ein
    /// `safeAreaInset` außen am Stack erreicht die Listen darin nicht.
    func platzFuerMiniPlayer() -> some View {
        modifier(PlatzFuerMiniPlayer())
    }
}

private struct PlatzFuerMiniPlayer: ViewModifier {
    @Environment(\.miniPlayerHoehe) private var hoehe

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom, spacing: 0) {
            Color.clear.frame(height: hoehe)
        }
    }
}
