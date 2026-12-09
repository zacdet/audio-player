import Kern
import SwiftUI

/// Tempo-Wahl nach Mockup (Seite „Player“, „Tempo wählen“): − / + in Schritten von 0,25,
/// Vorschläge 1×, 2×, 3× und die Restzeit des Buchs bei diesem Tempo. Gilt nur für das laufende Buch.
struct TempoFenster: View {
    let steuerung: Abspielsteuerung
    static let hoehe: CGFloat = 310
    private static let vorschlaege: [Double] = [1, 2, 3]

    var body: some View {
        VStack(spacing: 0) {
            Text("Tempo")
                .font(.headline)
                .padding(.top, 28)
            Text("gilt nur für dieses Buch")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .padding(.top, 2)

            HStack {
                rundknopf("minus", "Langsamer", aktiv: steuerung.tempo > Abspielsteuerung.tempoBereich.lowerBound) {
                    steuerung.langsamer()
                }
                Spacer()
                Text(Self.text(steuerung.tempo))
                    .font(.system(size: 48, weight: .bold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .accessibilityLabel("Tempo \(Self.text(steuerung.tempo))")
                Spacer()
                rundknopf("plus", "Schneller", aktiv: steuerung.tempo < Abspielsteuerung.tempoBereich.upperBound) {
                    steuerung.schneller()
                }
            }
            .padding(.top, 26)
            .padding(.bottom, 6)

            Text("in Schritten von 0,25 · 0,5× bis 3,0×")
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                ForEach(Self.vorschlaege, id: \.self) { vorschlag in
                    let gewaehlt = steuerung.tempo == vorschlag
                    Button {
                        withAnimation { steuerung.setzeTempo(vorschlag) }
                    } label: {
                        Text(Self.text(vorschlag))
                            .font(.body.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .foregroundStyle(gewaehlt ? Color(uiColor: .systemBackground) : .primary)
                            .background(
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(gewaehlt ? Color.primary : Color.secondary.opacity(0.12))
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(gewaehlt ? .isSelected : [])
                }
            }
            .padding(.top, 24)

            Text("Restzeit bei diesem Tempo: \(Zeitangabe.dauer(steuerung.restzeitBeiTempo))")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.top, 18)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 24)
    }

    private func rundknopf(
        _ symbol: String, _ bezeichnung: String, aktiv: Bool, aktion: @escaping () -> Void
    ) -> some View {
        Button {
            withAnimation { aktion() }
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: 56, height: 56)
                .background(Circle().fill(Color.secondary.opacity(0.12)))
        }
        .buttonStyle(.plain)
        .opacity(aktiv ? 1 : 0.35)
        .accessibilityLabel(bezeichnung)
        .disabled(!aktiv)
    }

    /// `1×`, `1,25×`, `0,5×`.
    static func text(_ tempo: Double) -> String {
        tempo.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: "de_DE"))) + "×"
    }
}
