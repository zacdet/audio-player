import Kern
import SwiftUI

/// Fünf Sterne zum Bewerten in halben Schritten: Tipp auf die linke Hälfte eines Sterns gibt einen
/// halben, auf die rechte einen ganzen; derselbe Wert noch einmal löscht die Wertung. Für VoiceOver
/// ein einstellbarer Wert (Wischen nach oben oder unten, je ein halber Stern).
struct Sterneleiste: View {
    let sterne: Sterne?
    let setzen: (Sterne?) -> Void
    /// Größe eines Sterns; die Tippfläche ist immer mindestens 44 pt hoch.
    var groesse: CGFloat = 22

    private var breite: CGFloat { max(groesse + 10, 32) }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(1...5, id: \.self) { stern in
                Image(systemName: symbol(stern))
                    .font(.system(size: groesse, weight: .medium))
                    .foregroundStyle(halbe(bis: stern) > 0 ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    .frame(width: breite, height: 44)
                    .contentShape(.rect)
                    .gesture(SpatialTapGesture().onEnded { tipp in
                        setzen(Sterne.nachTipp(stern: stern, rechteHaelfte: tipp.location.x > breite / 2, bisher: sterne))
                    })
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Sterne")
        .accessibilityValue(sterne.map { "\($0.text) von 5" } ?? "keine")
        .accessibilityAdjustableAction { richtung in
            let jetzt = sterne?.halbe ?? 0
            switch richtung {
            case .increment: setzen(Sterne(halbe: min(jetzt + 1, 10)))
            case .decrement: setzen(Sterne(halbe: jetzt - 1))
            @unknown default: break
            }
        }
    }

    /// 0 leer, 1 halb, 2 voll.
    private func halbe(bis stern: Int) -> Int {
        min(max((sterne?.halbe ?? 0) - (stern - 1) * 2, 0), 2)
    }

    private func symbol(_ stern: Int) -> String {
        switch halbe(bis: stern) {
        case 2: "star.fill"
        case 1: "star.leadinghalf.filled"
        default: "star"
        }
    }
}

/// „★ 4,5“ auf dem Cover im Albenraster, auf Material, damit es auf hellen und dunklen Covern lesbar ist.
struct Sterneabzeichen: View {
    let sterne: Sterne

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "star.fill")
                .foregroundStyle(.tint)
            Text(sterne.text)
                .monospacedDigit()
        }
        .font(.caption.weight(.semibold))
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(.regularMaterial, in: .capsule)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(sterne.text) Sterne")
    }
}

extension Sterne {
    /// „★ 4,5“ für Unterzeilen.
    var kurz: String { "★ \(text)" }
}
