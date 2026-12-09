import Kern
import SwiftUI

/// Schmaler grauer Balken über dem Kapitelbalken: das ganze Buch, je Kapitel ein Stück an seiner
/// Stelle im Buch, mit Lücke dazwischen, gehörte Teile dunkler. Nur Anzeige, nicht antippbar
/// (README, „Hörbuch-Player“).
struct Buchbalken: View {
    let steuerung: Abspielsteuerung

    /// Lücke zwischen zwei Kapiteln, höchstens; bei sehr vielen Kapiteln schmaler, damit die
    /// Stücke sichtbar bleiben.
    private static let groessteLuecke: CGFloat = 2

    var body: some View {
        if let buch = steuerung.buch, buch.dauer > 0 {
            let position = steuerung.position
            Canvas { kontext, groesse in
                let anzahl = CGFloat(buch.kapitel.count)
                let luecke = min(Self.groessteLuecke, groesse.width / anzahl * 0.3)
                let jeSekunde = (groesse.width - luecke * (anzahl - 1)) / buch.dauer
                for (index, kapitel) in buch.kapitel.enumerated() {
                    let x = kapitel.beginn * jeSekunde + CGFloat(index) * luecke
                    let breite = max(kapitel.dauer * jeSekunde, 0)
                    let stueck = CGRect(x: x, y: 0, width: breite, height: groesse.height)
                    kontext.fill(Path(roundedRect: stueck, cornerRadius: 1), with: .color(.secondary.opacity(0.2)))
                    let gehoert = breite * kapitel.anteilGehoert(bei: position)
                    if gehoert > 0 {
                        let teil = CGRect(x: x, y: 0, width: gehoert, height: groesse.height)
                        kontext.fill(Path(roundedRect: teil, cornerRadius: 1), with: .color(.secondary))
                    }
                }
            }
            .frame(height: 4)
            .allowsHitTesting(false)
            .accessibilityElement()
            .accessibilityLabel("Buchfortschritt")
            .accessibilityValue(beschreibung)
        }
    }

    private var beschreibung: String {
        let prozent = "\(steuerung.prozentGehoert) Prozent"
        guard let kapitelangabe = steuerung.kapitelangabe else { return prozent }
        return "\(prozent), \(kapitelangabe)"
    }
}
