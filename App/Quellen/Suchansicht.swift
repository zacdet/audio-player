import Kern
import SwiftUI

/// Die Treffer der Suche, nur aus dem aktiven Modus. Das Suchfeld selbst gehört der Hauptansicht
/// (`.searchable`, erscheint beim Herunterziehen der Liste). Bei Musik Künstler, Alben und Titel; ein
/// Tipp auf einen Titel spielt die gefundenen Titel ab diesem.
struct Suchansicht: View {
    let suchbegriff: String
    let modus: Modus
    let buecher: [Buch]
    let musik: Musikbibliothek
    let steuerung: Abspielsteuerung
    let abspielenBuch: (Buch) -> Void
    let abspielenTitel: (_ titel: [Titel], _ ab: Int?) -> Void
    let zufaellig: (_ titel: [Titel]) -> Void

    var body: some View {
        ergebnisse
    }

    @ViewBuilder
    private var ergebnisse: some View {
        let ergebnis = Suche.treffer(für: suchbegriff, im: modus, buecher: buecher, musik: musik)
        if suchbegriff.trimmingCharacters(in: .whitespaces).isEmpty {
            hinweis(modus == .musik
                    ? "Die Suche findet nur Musik. Hörbücher erscheinen hier nie."
                    : "Die Suche findet nur Hörbücher. Musik erscheint hier nie.")
        } else if ergebnis.istLeer {
            ContentUnavailableView.search(text: suchbegriff)
        } else {
            List {
                switch ergebnis {
                case let .hoerbuecher(gefunden):
                    ForEach(gefunden) { buch in
                        Buchzeile(buch: buch, steuerung: steuerung, abspielen: abspielenBuch)
                    }
                case let .musik(kuenstler, alben, titel):
                    if !kuenstler.isEmpty {
                        Section("Künstler") {
                            ForEach(kuenstler) { eintrag in
                                NavigationLink(value: eintrag) {
                                    Text(eintrag.name)
                                        .font(.body)
                                        .frame(minHeight: 44)
                                }
                            }
                        }
                    }
                    if !alben.isEmpty {
                        Section("Alben") {
                            ForEach(alben) { album in
                                NavigationLink(value: album) {
                                    Albumzeile(album: album, unterzeile: album.kuenstler)
                                }
                                .contextMenu { Loeschknopf(auftrag: .album(album)) }
                            }
                        }
                    }
                    if !titel.isEmpty {
                        Section("Titel") {
                            ForEach(Array(titel.enumerated()), id: \.element.id) { stelle, eintrag in
                                Titelzeile(titel: eintrag, steuerung: steuerung, unterzeile: .kuenstlerUndAlbum) {
                                    abspielenTitel(titel, stelle)
                                }
                            }
                        }
                    }
                }
            }
            .listStyle(.plain)
            .scrollDismissesKeyboard(.immediately)
        }
    }

    private func hinweis(_ text: String) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.horizontal, 20)
            .padding(.top, 12)
    }
}

private struct Albumzeile: View {
    let album: Album
    let unterzeile: String

    var body: some View {
        HStack(spacing: 14) {
            Cover(album: album)
                .frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(album.name)
                    .font(.body)
                    .lineLimit(1)
                Text(unterzeile)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }
}

extension EnvironmentValues {
    /// Springt zurück an den Anfang und öffnet die Suche; setzt die Hauptansicht.
    @Entry var suchen: (() -> Void)?
    /// Einstellung „Linkshänder“: Knöpfe sitzen links statt rechts.
    @Entry var linkshaender = false
}

/// Wo die Einstellung „Linkshänder“ liegt.
enum Linkshaender {
    static let schluessel = "linkshaender"
}

extension ToolbarItemPlacement {
    /// Oben auf der Seite des Daumens: rechts, für Linkshänder links (hinter dem Zurück-Pfeil).
    static func daumen(_ linkshaender: Bool) -> ToolbarItemPlacement {
        linkshaender ? .topBarLeading : .topBarTrailing
    }
}

extension View {
    /// Die Lupe oben rechts: von jeder Ansicht aus mit einem Tipp zur Suche.
    func mitLupe() -> some View {
        modifier(Lupe())
    }
}

private struct Lupe: ViewModifier {
    @Environment(\.suchen) private var suchen
    @Environment(\.linkshaender) private var linkshaender

    func body(content: Content) -> some View {
        content.toolbar {
            if let suchen {
                ToolbarItem(placement: .daumen(linkshaender)) {
                    Button(action: suchen) {
                        Image(systemName: "magnifyingglass")
                    }
                    .accessibilityLabel("Suchen")
                }
            }
        }
    }
}
