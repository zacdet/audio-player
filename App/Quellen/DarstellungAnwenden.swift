import Kern
import SwiftUI
import UIKit

extension Akzentfarbe {
    /// Die Farbe in SwiftUI; folgt Hell und Dunkel wie `uiFarbe`.
    var farbe: Color { Color(uiColor: uiFarbe) }

    /// Die Farbe für UIKit, je nach Hell oder Dunkel (`farbwert(dunkel:)`).
    var uiFarbe: UIColor {
        UIColor { merkmale in Self.uiFarbe(farbwert(dunkel: merkmale.userInterfaceStyle == .dark)) }
    }

    /// Schrift und Symbole auf einer Fläche in der Akzentfarbe: weiß, auf hellen Farben schwarz.
    var schrift: Color {
        Color(uiColor: UIColor { merkmale in
            farbwert(dunkel: merkmale.userInterfaceStyle == .dark).istHell ? .black : .white
        })
    }

    private static func uiFarbe(_ farbwert: Farbwert) -> UIColor {
        let anteile = farbwert.anteile
        return UIColor(red: anteile.rot, green: anteile.gruen, blue: anteile.blau, alpha: 1)
    }
}

extension Farbwert {
    /// Die Farbe in sRGB; Farben aus dem Display-P3-Bereich des Farbwählers werden begrenzt.
    init(_ farbe: UIColor) {
        var rot: CGFloat = 0, gruen: CGFloat = 0, blau: CGFloat = 0, deckung: CGFloat = 0
        farbe.getRed(&rot, green: &gruen, blue: &blau, alpha: &deckung)
        self.init(anteilRot: rot, gruen: gruen, blau: blau)
    }
}

extension Erscheinungsbild {
    var uiStil: UIUserInterfaceStyle {
        switch self {
        case .system: .unspecified
        case .hell: .light
        case .dunkel: .dark
        }
    }
}

extension View {
    /// Erscheinungsbild und Akzentfarbe aus den Einstellungen, sofort für die ganze App.
    func darstellung(aus daten: Bibliotheksdaten) -> some View {
        modifier(DarstellungAnwenden(daten: daten))
    }
}

/// Setzt Erscheinungsbild und Akzentfarbe am Fenster: So gelten sie auch in Blättern, im Vollbild-Player
/// und in UIKit-Teilen (Ausgabeknopf). `preferredColorScheme(nil)` setzt ein schon offenes Blatt nicht
/// zuverlässig auf „System“ zurück, darum `overrideUserInterfaceStyle`. SwiftUI nimmt `.tint` vom
/// `tintColor` des Fensters; ein `.tint` an der Wurzel färbte dagegen auch die Symbole der Kopfleiste,
/// die bisher schwarz sind.
private struct DarstellungAnwenden: ViewModifier {
    let daten: Bibliotheksdaten
    /// Beim Aktivwerden noch einmal, falls das Fenster beim ersten Erscheinen noch fehlte.
    @Environment(\.scenePhase) private var phase

    func body(content: Content) -> some View {
        let erscheinungsbild = daten.erscheinungsbild
        let akzentfarbe = daten.akzentfarbe
        content
            .onAppear { anwenden(erscheinungsbild, akzentfarbe) }
            .onChange(of: erscheinungsbild) { anwenden(erscheinungsbild, akzentfarbe) }
            .onChange(of: akzentfarbe) { anwenden(erscheinungsbild, akzentfarbe) }
            .onChange(of: phase) { anwenden(erscheinungsbild, akzentfarbe) }
    }

    private func anwenden(_ erscheinungsbild: Erscheinungsbild, _ akzentfarbe: Akzentfarbe) {
        let alleFenster = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
        for fenster in alleFenster {
            fenster.overrideUserInterfaceStyle = erscheinungsbild.uiStil
            fenster.tintColor = akzentfarbe.uiFarbe
        }
    }
}

extension View {
    /// Begrenzt einen Namen auf `normal` Zeilen; bei den Bedienungshilfen-Schriftgrößen auf `gross`,
    /// damit er neben Cover und Zeitangabe nicht auf wenige Buchstaben schrumpft.
    func zeilen(_ normal: Int = 1, gross: Int = 2) -> some View {
        modifier(Zeilen(normal: normal, gross: gross))
    }

    /// Für Symbolknöpfe fester Größe (Player, Mini-Player): Bei den Bedienungshilfen-Schriftgrößen
    /// zeigt langes Drücken Symbol und Namen groß in der Bildschirmmitte, wie bei den Leisten des Systems.
    func grossanzeige(_ name: String, symbol: String) -> some View {
        accessibilityShowsLargeContentViewer { Label(name, systemImage: symbol) }
    }
}

private struct Zeilen: ViewModifier {
    let normal: Int
    let gross: Int
    @Environment(\.dynamicTypeSize) private var schriftgroesse

    func body(content: Content) -> some View {
        content.lineLimit(schriftgroesse.isAccessibilitySize ? gross : normal)
    }
}

/// Nebeneinander; bei den Bedienungshilfen-Schriftgrößen untereinander, damit Beschriftungen nicht
/// umbrechen oder abgeschnitten werden.
struct NebenOderUntereinander<Inhalt: View>: View {
    var ausrichtung: VerticalAlignment = .center
    var abstand: CGFloat = 10
    @ViewBuilder let inhalt: Inhalt
    @Environment(\.dynamicTypeSize) private var schriftgroesse

    var body: some View {
        let anordnung = schriftgroesse.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: abstand))
            : AnyLayout(HStackLayout(alignment: ausrichtung, spacing: abstand))
        anordnung { inhalt }
    }
}
