import SwiftUI

/// Ein Text, der als Laufschrift durchläuft, wenn er nicht passt; passt er, steht er still. Bis
/// `zeilen` Zeilen darf er umbrechen, bevor er läuft. Mit „Bewegung reduzieren“ endet er wie üblich
/// mit „…“. Schrift und Farbe kommen von außen.
struct Laufschrift: View {
    let text: String
    var zeilen = 1
    /// Wo der stehende Text sitzt, wenn er umbrechen darf (`zeilen` über 1).
    var ausrichtung: Alignment = .center
    @Environment(\.accessibilityReduceMotion) private var wenigBewegung
    @Environment(\.dynamicTypeSize) private var schriftgroesse
    /// Höhe des ganzen Texts und des auf `zeilen` begrenzten bei gleicher Breite.
    @State private var ganzeHoehe: CGFloat = 0
    @State private var begrenzteHoehe: CGFloat = 0

    init(_ text: String, zeilen: Int = 1, ausrichtung: Alignment = .center) {
        self.text = text
        self.zeilen = zeilen
        self.ausrichtung = ausrichtung
    }

    /// Bei den Bedienungshilfen-Schriftgrößen mindestens zwei Zeilen, wie bei `zeilen()`.
    private var grenze: Int { schriftgroesse.isAccessibilitySize ? max(zeilen, 2) : zeilen }

    var body: some View {
        if wenigBewegung {
            Text(text).lineLimit(grenze)
        } else if grenze == 1 {
            ViewThatFits(in: .horizontal) {
                Text(text).lineLimit(1)
                Laufband(text: text).id(text)
            }
        } else {
            Group {
                if ganzeHoehe > begrenzteHoehe + 1 {
                    Laufband(text: text).id(text)
                } else {
                    Text(text).lineLimit(grenze).fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: ausrichtung)
            .background {
                ZStack {
                    Text(text)
                        .fixedSize(horizontal: false, vertical: true)
                        .onGeometryChange(for: CGFloat.self, of: \.size.height) { ganzeHoehe = $0 }
                    Text(text)
                        .lineLimit(grenze)
                        .fixedSize(horizontal: false, vertical: true)
                        .onGeometryChange(for: CGFloat.self, of: \.size.height) { begrenzteHoehe = $0 }
                }
                .hidden()
            }
        }
    }
}

/// Der Text zweimal hintereinander, nach links geschoben, bis der zweite dort steht, wo der erste
/// anfing; dann beginnt die Runde ohne Sprung von vorn, mit einer Pause zum Lesen des Anfangs.
private struct Laufband: View {
    let text: String
    /// Breite des Texts samt Lücke, also der Weg einer Runde.
    @State private var weg: CGFloat = 0
    @State private var laeuft = false

    private static let luecke: CGFloat = 48
    private static let punkteJeSekunde: CGFloat = 35
    private static let pause: TimeInterval = 2

    var body: some View {
        band
            // VoiceOver liest den ganzen Namen einmal. Der Rahmen ist der sichtbare Ausschnitt; sonst
            // wanderte er mit dem Band aus dem Bildschirm und der Name wäre nicht zu finden.
            .accessibilityElement(children: .ignore)
            .contentShape(.accessibility, .rect)
            .accessibilityLabel(text)
            .accessibilityAddTraits(.isStaticText)
            .task(id: weg) {
                guard weg > 0 else { return }
                try? await Task.sleep(for: .milliseconds(100))
                laeuft = true
            }
    }

    private var band: some View {
        HStack(spacing: 0) {
            Text(text)
                .padding(.trailing, Self.luecke)
                .onGeometryChange(for: CGFloat.self, of: \.size.width) { breite in
                    // Neue Breite (etwa andere Schriftgröße): von vorn anfangen.
                    laeuft = false
                    weg = breite
                }
            Text(text)
        }
        .lineLimit(1)
        .fixedSize()
        .offset(x: laeuft ? -weg : 0)
        .animation(laeuft ? runde : nil, value: laeuft)
        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
        .clipped()
        // Rechts weich auslaufen, damit kein halber Buchstabe hart abgeschnitten ist.
        .mask {
            HStack(spacing: 0) {
                Rectangle()
                LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: 16)
            }
        }
    }

    private var runde: Animation {
        .linear(duration: weg / Self.punkteJeSekunde).delay(Self.pause).repeatForever(autoreverses: false)
    }
}

#Preview {
    VStack(alignment: .leading, spacing: 20) {
        Laufschrift("Kurz")
        Laufschrift("Ein sehr langer Titel, der ganz sicher nicht in eine einzige Zeile passt")
        Laufschrift("Ein Titel, der in zwei Zeilen noch gut passt, also stillsteht", zeilen: 2)
    }
    .font(.title3.bold())
    .padding()
}
