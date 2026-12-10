import Kern
import SwiftUI

/// „Gehe zu Künstler“ und „Gehe zu Album“: Die Hauptansicht legt das Ziel auf ihren Navigationspfad.
/// `musik` ist die heutige Bibliothek, in der Künstler und Album eines Titels gesucht werden.
struct GeheZu {
    let musik: Musikbibliothek
    let kuenstler: (Kuenstler) -> Void
    let album: (Album) -> Void
}

extension EnvironmentValues {
    @Entry var geheZu: GeheZu?
}

/// „Gehe zu Künstler“ und „Gehe zu Album“ für das Kontextmenü eines Titels. Fehlt ein Ziel (Künstler
/// „Unbekannt“), fehlt sein Knopf. `mitAlbum` false in der Albumansicht des Titels selbst.
struct GeheZuKnoepfe: View {
    let titel: Titel
    var mitAlbum = true
    @Environment(\.geheZu) private var geheZu

    var body: some View {
        if let geheZu {
            if let kuenstler = geheZu.musik.kuenstler(von: titel) {
                Button("Gehe zu Künstler", systemImage: "music.mic") { geheZu.kuenstler(kuenstler) }
            }
            if mitAlbum, let album = geheZu.musik.album(von: titel) {
                Button("Gehe zu Album", systemImage: "square.stack") { geheZu.album(album) }
            }
        }
    }
}
