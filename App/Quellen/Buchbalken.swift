import Kern
import SwiftUI

/// Schmaler grauer Balken über dem Kapitelbalken: das ganze Buch, je Kapitel ein Stück mit Lücke
/// dazwischen, gehörte Teile dunkler. Nur Anzeige, nicht antippbar (README, „Hörbuch-Player“).
struct Buchbalken: View {
    let buch: Buch
    let position: TimeInterval
    let kapitelnummer: Int?

    /// Lücke zwischen zwei Kapiteln; bei sehr vielen Kapiteln schmaler, damit die Stücke sichtbar bleiben.
    private static let luecke: CGFloat = 2

    var body: some View {
        Canvas { kontext, groesse in
            guard buch.dauer > 0, !buch.kapitel.isEmpty else { return }
            let anzahl = CGFloat(buch.kapitel.count)
            let luecke = min(Self.luecke, groesse.width / anzahl * 0.3)
            let nutzbar = groesse.width - luecke * (anzahl - 1)
            var x: CGFloat = 0
            for kapitel in buch.kapitel {
                let breite = nutzbar * kapitel.dauer / buch.dauer
                let stueck = CGRect(x: x, y: 0, width: max(breite, 0), height: groesse.height)
                kontext.fill(Path(roundedRect: stueck, cornerRadius: 1), with: .color(.secondary.opacity(0.2)))
                let gehoert = stueck.width * kapitel.anteilGehoert(bei: position)
                if gehoert > 0 {
                    kontext.fill(
                        Path(roundedRect: CGRect(x: x, y: 0, width: gehoert, height: groesse.height), cornerRadius: 1),
                        with: .color(.secondary)
                    )
                }
                x += breite + luecke
            }
        }
        .frame(height: 4)
        .allowsHitTesting(false)
        .accessibilityElement()
        .accessibilityLabel("Buchfortschritt")
        .accessibilityValue(beschreibung)
    }

    private var beschreibung: String {
        let prozent = buch.dauer > 0 ? Int((position / buch.dauer * 100).rounded(.down)) : 0
        guard buch.hatKapitelmarken, let kapitelnummer else { return "\(prozent) Prozent" }
        return "\(prozent) Prozent, Kapitel \(kapitelnummer) von \(buch.kapitel.count)"
    }
}
