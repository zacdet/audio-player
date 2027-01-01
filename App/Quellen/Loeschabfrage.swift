import Kern
import SwiftUI

/// Was gelöscht werden soll: ein Buch, ein Titel oder ein ganzes Album. Gelöscht wird die Audiodatei
/// im Quellordner, mit ihr alles, was die App dazu merkt.
enum Loeschauftrag: Identifiable {
    case buch(Buch)
    case titel(Titel)
    case album(Album)

    var id: String {
        switch self {
        case let .buch(buch): "buch:" + buch.id
        case let .titel(titel): "titel:" + titel.id
        case let .album(album): "album:" + album.id
        }
    }

    var name: String {
        switch self {
        case let .buch(buch): buch.name
        case let .titel(titel): titel.name
        case let .album(album): album.name
        }
    }

    var knopf: String {
        switch self {
        case .buch: "Buch löschen"
        case .titel: "Titel löschen"
        case .album: "Album löschen"
        }
    }

    var hinweis: String {
        switch self {
        case .buch, .titel: "Die Datei wird vom iPhone entfernt."
        case let .album(album):
            album.titel.count == 1
                ? "Die Datei wird vom iPhone entfernt."
                : "Die \(album.titel.count) Dateien werden vom iPhone entfernt."
        }
    }
}

/// Löst die Rückfrage zum Löschen bei der umgebenden Ansicht aus; steht über `loeschaktionen` in der
/// Umgebung. Fehlt sie, fehlen die Einträge zum Löschen.
struct LoeschenAusloesen {
    let ausloesen: @MainActor (Loeschauftrag) -> Void

    @MainActor func callAsFunction(_ auftrag: Loeschauftrag) { ausloesen(auftrag) }
}

extension EnvironmentValues {
    @Entry var loeschen: LoeschenAusloesen?
}

/// „Löschen“ für ein Kontextmenü: fragt über `loeschaktionen` nach.
struct Loeschknopf: View {
    let auftrag: Loeschauftrag
    /// Eigene Beschriftung, wo „Löschen“ allein missverständlich wäre.
    var beschriftung: String?
    @Environment(\.loeschen) private var loeschen

    var body: some View {
        if let loeschen {
            Button(beschriftung ?? standard, systemImage: "trash", role: .destructive) { loeschen(auftrag) }
        }
    }

    private var standard: String {
        if case .album = auftrag { return "Album löschen" }
        return "Löschen"
    }
}

extension View {
    /// Zeigt die Rückfrage zum Löschen, die ein `Loeschknopf` darin auslöst, und löscht nach der
    /// Bestätigung. `buecher` bzw. `musik`: die ganze Bibliothek; bleibt darin eine andere Datei mit
    /// derselben Kennung, behält sie ihre Daten. `geloescht` kommt nach jedem Löschen, auch einem
    /// teilweise gescheiterten, damit die Bibliothek Verschwundenes sofort nicht mehr zeigt.
    func loeschaktionen(
        steuerung: Abspielsteuerung, buecher: [Buch], musik: Musikbibliothek,
        geloescht: @escaping () -> Void
    ) -> some View {
        modifier(Loeschaktionen(steuerung: steuerung, buecher: buecher, musik: musik, geloescht: geloescht))
    }
}

private struct Loeschaktionen: ViewModifier {
    let steuerung: Abspielsteuerung
    let buecher: [Buch]
    let musik: Musikbibliothek
    let geloescht: () -> Void
    @State private var auftrag: Loeschauftrag?
    @State private var fehler: String?

    func body(content: Content) -> some View {
        content
            .environment(\.loeschen, LoeschenAusloesen { auftrag = $0 })
            .confirmationDialog(
                "„\(auftrag?.name ?? "")“ löschen?",
                isPresented: Binding(get: { auftrag != nil }, set: { if !$0 { auftrag = nil } }),
                titleVisibility: .visible,
                presenting: auftrag
            ) { auftrag in
                Button(auftrag.knopf, role: .destructive) { loesche(auftrag) }
            } message: { auftrag in
                Text(auftrag.hinweis)
            }
            .alert(
                "Nicht gelöscht",
                isPresented: Binding(get: { fehler != nil }, set: { if !$0 { fehler = nil } })
            ) {
                Button("OK") { fehler = nil }
            } message: {
                Text(fehler ?? "")
            }
    }

    private func loesche(_ auftrag: Loeschauftrag) {
        do {
            switch auftrag {
            case let .buch(buch): try steuerung.loesche(buch, aus: buecher)
            case let .titel(titel): try steuerung.loesche([titel], aus: musik.titel)
            case let .album(album): try steuerung.loesche(album.titel, aus: musik.titel)
            }
        } catch {
            fehler = error.localizedDescription
        }
        geloescht()
    }
}
