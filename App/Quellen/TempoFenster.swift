import Kern
import SwiftUI

/// Tempo-Wahl nach Mockup (Seite „Player“, „Tempo wählen“): − / + in Schritten von 0,25,
/// Vorschläge 1×, 2×, 3× und die Restzeit des Buchs bei diesem Tempo. Gilt nur für das laufende Buch.
/// Das Fenster ist so hoch wie sein Inhalt, wächst also mit der Schriftgröße; reicht der Bildschirm
/// nicht, lässt es sich scrollen.
struct TempoFenster: View {
    let steuerung: Abspielsteuerung
    /// Höhe des Inhalts; der Startwert passt zur Standardschrift.
    @State private var hoehe: CGFloat = 310
    /// Die große Tempo-Zahl wächst mit der Schrift.
    @ScaledMetric(relativeTo: .largeTitle) private var zahlgroesse: CGFloat = 48
    private static let vorschlaege: [Double] = [1, 2, 3]
    /// „in Schritten von 0,25 · 0,5× bis 3,0×“
    private static let hinweis: String = {
        let zahl = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(1...2))
            .locale(Locale(identifier: "de_DE"))
        let bereich = Abspielsteuerung.tempoBereich
        return "in Schritten von \(Abspielsteuerung.tempoSchritt.formatted(zahl)) · "
            + "\(bereich.lowerBound.formatted(zahl))× bis \(bereich.upperBound.formatted(zahl))×"
    }()

    var body: some View {
        ScrollView {
            inhalt
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { hoehe = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents([.height(hoehe)])
    }

    private var inhalt: some View {
        VStack(spacing: 0) {
            Text("Tempo")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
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
                Text(Zeitangabe.tempo(steuerung.tempo))
                    .font(.system(size: zahlgroesse, weight: .bold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .contentTransition(.numericText())
                    .accessibilityLabel("Tempo \(Zeitangabe.tempo(steuerung.tempo))")
                Spacer()
                rundknopf("plus", "Schneller", aktiv: steuerung.tempo < Abspielsteuerung.tempoBereich.upperBound) {
                    steuerung.schneller()
                }
            }
            .padding(.top, 26)
            .padding(.bottom, 6)

            Text(Self.hinweis)
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                ForEach(Self.vorschlaege, id: \.self) { vorschlag in
                    let gewaehlt = steuerung.tempo == vorschlag
                    Button {
                        withAnimation { steuerung.setzeTempo(vorschlag) }
                    } label: {
                        Text(Zeitangabe.tempo(vorschlag))
                            .font(.body.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .foregroundStyle(gewaehlt ? Color(uiColor: .systemBackground) : .primary)
                            .background(
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(gewaehlt ? Color.primary : Color(.tertiarySystemFill))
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
                .padding(.bottom, 16)
        }
        .multilineTextAlignment(.center)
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
                .background(Circle().fill(Color(.tertiarySystemFill)))
        }
        .buttonStyle(.plain)
        .opacity(aktiv ? 1 : 0.35)
        .accessibilityLabel(bezeichnung)
        .disabled(!aktiv)
    }
}
