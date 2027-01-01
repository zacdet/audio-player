import Kern
import SwiftUI

/// Die Musik im Quellordner `Musik/`, wahlweise als Alben, Künstler, Titel oder Playlists (Filter-Chips
/// nach Mockup „Navigation“ und „Playlists“). Ein Tipp auf ein Album, einen Künstler oder eine Playlist
/// öffnet deren Ansicht, ein Tipp auf einen Titel spielt ihn.
struct Musikansicht: View {
    let musik: Musikbibliothek
    let steuerung: Abspielsteuerung
    /// Spielt die Titel ab dem an der Stelle und öffnet den Player.
    let abspielen: (_ titel: [Titel], _ ab: Int?) -> Void
    let zufaellig: (_ titel: [Titel]) -> Void

    @State private var auswahl: Auswahl = .alben
    @AppStorage(Albendarstellung.schluessel) private var darstellung: Albendarstellung = .raster
    @AppStorage("albensortierung") private var sortierung: Albensortierung = .name
    @Environment(\.linkshaender) private var linkshaender

    enum Auswahl: String, CaseIterable, Identifiable {
        case alben = "Alben", singles = "Singles", kuenstler = "Künstler", titel = "Titel", playlists = "Playlists"
        var id: Self { self }
    }

    var body: some View {
        if musik.titel.isEmpty {
            ContentUnavailableView(
                "Noch nichts da",
                systemImage: "music.note",
                description: Text("Lege Dateien in der Dateien-App in den Ordner „Musik“.")
            )
        } else {
            Group {
                if auswahl == .titel {
                    // Eine `List`, damit Titel sich wischen lassen (`swipeActions` wirkt nur dort).
                    List {
                        Chips(auswahl: $auswahl)
                            .listRowSeparator(.hidden)
                            // Die Chips sind 44 hoch (Tippfläche), sichtbar 34: je 5 weniger Rand.
                            .listRowInsets(EdgeInsets(top: 3, leading: 20, bottom: 5, trailing: 20))
                        ForEach(Array(musik.titel.enumerated()), id: \.element.id) { stelle, titel in
                            Titelzeile(titel: titel, steuerung: steuerung, unterzeile: .kuenstlerUndAlbum) {
                                abspielen(musik.titel, stelle)
                            }
                            .listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20))
                        }
                    }
                    .listStyle(.plain)
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 13) {
                            // Für Linkshänder stehen die Knöpfe vor den Chips.
                            HStack(spacing: 8) {
                                if !linkshaender { Chips(auswahl: $auswahl) }
                                if auswahl == .alben || auswahl == .singles {
                                    Albensortierknopf(sortierung: $sortierung)
                                    Darstellungsknopf(darstellung: $darstellung)
                                }
                                if linkshaender { Chips(auswahl: $auswahl) }
                            }
                            switch auswahl {
                            case .alben, .singles:
                                let teile = steuerung.daten.getrennt(musik.alben, nachJahr: false)
                                let alben = sortierung.sortiert(auswahl == .alben ? teile.alben : teile.singles) {
                                    steuerung.daten.sterne(von: $0)
                                }
                                if alben.isEmpty {
                                    Text(auswahl == .alben ? "Keine Alben." : "Keine Singles.")
                                        .foregroundStyle(.secondary)
                                        .frame(maxWidth: .infinity)
                                        .padding(.top, 40)
                                } else {
                                    Albenuebersicht(
                                        alben: alben, darstellung: darstellung, unterzeile: .kuenstler, daten: steuerung.daten
                                    )
                                }
                            case .kuenstler: Kuenstlerliste(kuenstler: musik.kuenstler, daten: steuerung.daten)
                            case .playlists: Playlistliste(musik: musik, daten: steuerung.daten)
                            // Der Titel-Tab ist oben eine `List`.
                            case .titel: EmptyView()
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 3)
                        .padding(.bottom, 8)
                    }
                }
            }
            // Album und Künstler registriert die Hauptansicht an der Wurzel (für „Gehe zu“ aus dem Player).
            .navigationDestination(for: Bewertung.self) { bewertung in
                AutomatischePlaylistansicht(
                    bewertung: bewertung, musik: musik, steuerung: steuerung, abspielen: abspielen, zufaellig: zufaellig
                )
                    .platzFuerMiniPlayer()
                    .mitLupe()
            }
            .navigationDestination(for: PlaylistZiel.self) { ziel in
                EigenePlaylistansicht(
                    id: ziel.id, musik: musik, steuerung: steuerung, abspielen: abspielen, zufaellig: zufaellig
                )
                    .platzFuerMiniPlayer()
                    .mitLupe()
            }
        }
    }
}

/// Die Ansichten eines Modus als Chips, etwa Alben, Künstler, Titel; der gewählte ist dunkel
/// hinterlegt. Die Chips bleiben einzeilig; passen sie nicht (große Schrift), lässt sich die Zeile
/// seitlich wischen. Sichtbar ist eine 34 hohe Kapsel, getippt wird auf 44 Höhe.
struct Chips<Auswahl>: View
where Auswahl: CaseIterable & Identifiable & Hashable & RawRepresentable<String>,
      Auswahl.AllCases: RandomAccessCollection {
    @Binding var auswahl: Auswahl

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            leiste
        }
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
    }

    private var leiste: some View {
        HStack(spacing: 8) {
            ForEach(Auswahl.allCases) { chip in
                let gewaehlt = chip == auswahl
                Button {
                    auswahl = chip
                } label: {
                    Text(chip.rawValue)
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, 14)
                        .frame(minHeight: 34)
                        .foregroundStyle(gewaehlt ? Color(.systemBackground) : .primary)
                        .background(Capsule().fill(gewaehlt ? Color.primary : Color(.secondarySystemFill)))
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(gewaehlt ? .isSelected : [])
            }
        }
    }
}

/// Die Alben eines Künstlers im Raster, aus der heutigen Bibliothek: Gelöschte Alben verschwinden
/// sofort; ist keins mehr da, geht es zurück.
struct Kuenstleransicht: View {
    @Environment(\.linkshaender) private var linkshaender
    let kuenstler: Kuenstler
    let musik: Musikbibliothek
    let daten: Bibliotheksdaten
    @AppStorage(Albendarstellung.schluessel) private var darstellung: Albendarstellung = .raster
    @Environment(\.dismiss) private var schliessen

    var body: some View {
        if let aktuell = musik.kuenstler.first(where: { $0.id == kuenstler.id }) {
            ScrollView {
                // Der Künstler steht schon im Titel; unter dem Album steht das Jahr. Erst Alben, dann
                // Singles, je nach Jahr.
                let teile = daten.getrennt(aktuell.alben, nachJahr: true)
                VStack(alignment: .leading, spacing: 14) {
                    ForEach([("Alben", teile.alben), ("Singles", teile.singles)], id: \.0) { titel, alben in
                        if !alben.isEmpty {
                            Text(titel)
                                .font(.title3.weight(.bold))
                                .accessibilityAddTraits(.isHeader)
                                .padding(.top, titel == "Singles" && !teile.alben.isEmpty ? 14 : 0)
                            Albenuebersicht(alben: alben, darstellung: darstellung, unterzeile: .jahr, daten: daten)
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
            }
            .navigationTitle(aktuell.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .daumen(linkshaender)) { Darstellungsknopf(darstellung: $darstellung) }
            }
        } else {
            ContentUnavailableView("Keine Alben mehr", systemImage: "music.mic")
                .navigationTitle(kuenstler.name)
                .navigationBarTitleDisplayMode(.inline)
                .onAppear { schliessen() }
        }
    }
}

/// Wie Alben erscheinen: große Cover im Raster oder kleine Cover in einer Liste. Gilt im Tab „Alben“
/// und beim Künstler gleich und bleibt erhalten.
enum Albendarstellung: String {
    case raster, liste
    static let schluessel = "albendarstellung"
}

/// Was unter dem Albumnamen steht.
enum Albumunterzeile {
    /// „Künstler · 2003“, im Tab „Alben“.
    case kuenstler
    /// „2003“, beim Künstler.
    case jahr

    func text(_ album: Album) -> String {
        switch self {
        case .kuenstler: [album.kuenstler, album.jahr.map(String.init)].compactMap { $0 }.joined(separator: " · ")
        case .jahr: album.jahr.map(String.init) ?? ""
        }
    }
}

/// Sortiert Alben und Singles: A–Z, Interpret, Jahr oder Sterne; die Wahl hat ein Häkchen.
private struct Albensortierknopf: View {
    @Binding var sortierung: Albensortierung

    var body: some View {
        Menu {
            Picker("Sortieren", selection: $sortierung) {
                ForEach(Albensortierung.allCases, id: \.self) { wahl in
                    Text(wahl.bezeichnung).tag(wahl)
                }
            }
        } label: {
            Image(systemName: "arrow.up.arrow.down")
                .font(.body.weight(.medium))
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(.rect)
        }
        .accessibilityLabel("Sortieren")
        .accessibilityValue(sortierung.bezeichnung)
    }
}

/// Schaltet zwischen Raster und Liste um; das Symbol zeigt, wohin es geht.
private struct Darstellungsknopf: View {
    @Binding var darstellung: Albendarstellung

    var body: some View {
        Button {
            darstellung = darstellung == .raster ? .liste : .raster
        } label: {
            Image(systemName: darstellung == .raster ? "list.bullet" : "square.grid.2x2")
                .font(.body.weight(.medium))
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(.rect)
        }
        .accessibilityLabel(darstellung == .raster ? "Als Liste zeigen" : "Als Raster zeigen")
    }
}

private struct Albenuebersicht: View {
    let alben: [Album]
    let darstellung: Albendarstellung
    let unterzeile: Albumunterzeile
    let daten: Bibliotheksdaten

    var body: some View {
        switch darstellung {
        case .raster: Albenraster(alben: alben, unterzeile: unterzeile, daten: daten)
        case .liste: Albenliste(alben: alben, unterzeile: unterzeile, daten: daten)
        }
    }
}

/// „Als Single einordnen“ bzw. „Als Album einordnen“; gilt vor der Regel.
struct Einordnenknopf: View {
    let album: Album
    let daten: Bibliotheksdaten

    var body: some View {
        if daten.art(von: album) == .album {
            Button("Als Single einordnen", systemImage: "music.note") { daten.setze(art: .single, von: album) }
        } else {
            Button("Als Album einordnen", systemImage: "square.stack") { daten.setze(art: .album, von: album) }
        }
    }
}

/// Alben untereinander: kleines Cover, Name, darunter Künstler und Jahr bzw. nur das Jahr.
private struct Albenliste: View {
    let alben: [Album]
    let unterzeile: Albumunterzeile
    let daten: Bibliotheksdaten

    var body: some View {
        LazyVStack(spacing: 0) {
            ForEach(alben) { album in
                NavigationLink(value: album) {
                    HStack(spacing: 14) {
                        Cover(album: album, radius: 6)
                            .frame(width: 56, height: 56)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(album.name)
                                .font(.body.weight(.semibold))
                                .foregroundStyle(.primary)
                                .zeilen()
                            let zeile = [unterzeile.text(album), daten.sterne(von: album)?.kurz]
                                .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
                            if !zeile.isEmpty {
                                Text(zeile)
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                                    .zeilen()
                            }
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                            .accessibilityHidden(true)
                    }
                    .padding(.vertical, 6)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .contextMenu {
                    Einordnenknopf(album: album, daten: daten)
                    Loeschknopf(auftrag: .album(album))
                }
                Divider()
            }
        }
    }
}

/// Alben in zwei Spalten: Cover, Name, darunter Künstler und Jahr bzw. nur das Jahr.
private struct Albenraster: View {
    let alben: [Album]
    let unterzeile: Albumunterzeile
    let daten: Bibliotheksdaten

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 18) {
            ForEach(alben) { album in
                NavigationLink(value: album) {
                    VStack(alignment: .leading, spacing: 2) {
                        Cover(album: album, radius: 8, mitName: true)
                            .overlay(alignment: .bottomLeading) {
                                if let sterne = daten.sterne(von: album) {
                                    Sterneabzeichen(sterne: sterne).padding(6)
                                }
                            }
                            .padding(.bottom, 6)
                        Text(album.name)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .zeilen()
                        // Die Sterne stehen hier auf dem Cover, nicht hinter dem Jahr: Die Zeile ist
                        // einzeilig und schnitte sie bei langen Künstlernamen ab. Leerzeichen statt
                        // leerer Zeile, damit alle Kacheln gleich hoch sind.
                        Text(unterzeile.text(album).isEmpty ? " " : unterzeile.text(album))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .contextMenu {
                    Einordnenknopf(album: album, daten: daten)
                    Loeschknopf(auftrag: .album(album))
                }
            }
        }
    }
}

private struct Kuenstlerliste: View {
    let kuenstler: [Kuenstler]
    let daten: Bibliotheksdaten

    var body: some View {
        LazyVStack(spacing: 0) {
            ForEach(kuenstler) { eintrag in
                NavigationLink(value: eintrag) {
                    HStack(spacing: 14) {
                        if let erstes = eintrag.alben.first {
                            Cover(album: erstes)
                                .frame(width: 48, height: 48)
                                .clipShape(.circle)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(eintrag.name)
                                .font(.body.weight(.semibold))
                                .foregroundStyle(.primary)
                            Text(umfang(eintrag))
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                            .accessibilityHidden(true)
                    }
                    .padding(.vertical, 8)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                Divider()
            }
        }
    }
}

extension Kuenstlerliste {
    /// „2 Alben · 3 Singles“; was fehlt, entfällt.
    fileprivate func umfang(_ eintrag: Kuenstler) -> String {
        let teile = daten.getrennt(eintrag.alben, nachJahr: false)
        let alben = teile.alben.count, singles = teile.singles.count
        return [
            alben == 0 ? nil : alben == 1 ? "1 Album" : "\(alben) Alben",
            singles == 0 ? nil : singles == 1 ? "1 Single" : "\(singles) Singles",
        ].compactMap { $0 }.joined(separator: " · ")
    }
}

/// Ein Album nach Mockup „Albumansicht“: Cover, Name, Künstler, Umfang, „Abspielen“ und „Zufällig“,
/// darunter die Titel in Albumreihenfolge. Oben rechts „…“ mit „Album löschen“. Das Album kommt aus
/// der heutigen Bibliothek: Gelöschte Titel verschwinden sofort; ist das Album weg, geht es zurück.
struct Albumansicht: View {
    @Environment(\.linkshaender) private var linkshaender
    let album: Album
    let musik: Musikbibliothek
    let steuerung: Abspielsteuerung
    let abspielen: (_ titel: [Titel], _ ab: Int?) -> Void
    let zufaellig: (_ titel: [Titel]) -> Void
    @Environment(\.dismiss) private var schliessen
    @Environment(\.geheZu) private var geheZu

    /// Abstand der Zeilen vom Rand, wie zuvor in der `ScrollView`.
    private static let rand = EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20)

    var body: some View {
        if let aktuell = musik.alben.first(where: { $0.id == album.id }) {
            inhalt(aktuell)
        } else {
            ContentUnavailableView("Album gelöscht", systemImage: "square.stack")
                .navigationTitle(album.name)
                .navigationBarTitleDisplayMode(.inline)
                .onAppear { schliessen() }
        }
    }

    private func inhalt(_ album: Album) -> some View {
        // Eine `List`, damit Titel sich wischen lassen (`swipeActions` wirkt nur dort).
        List {
            Group {
                NebenOderUntereinander(ausrichtung: .bottom, abstand: 16) {
                    Cover(album: album, radius: 8)
                        .frame(width: 132, height: 132)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(album.name)
                            .font(.title3.weight(.bold))
                            .lineLimit(3)
                        kuenstlername(album)
                        Text(umfang(album))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Sterneleiste(sterne: steuerung.daten.sterne(von: album)) {
                            steuerung.daten.setze(sterne: $0, von: album)
                        }
                        // Die Sterne stehen bündig unter dem Text, nicht um ihre Tippfläche eingerückt.
                        .padding(.leading, -5)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 8)
                .padding(.bottom, 20)

                AbspielenUndZufaellig(titel: album.titel, steuerung: steuerung, abspielen: abspielen, zufaellig: zufaellig)
                    .padding(.bottom, 12)
            }
            .listRowSeparator(.hidden)
            .listRowInsets(Self.rand)

            ForEach(Array(album.titel.enumerated()), id: \.element.id) { stelle, titel in
                Titelzeile(
                    titel: titel, steuerung: steuerung,
                    unterzeile: titel.kuenstler == album.kuenstler ? .keine : .kuenstler,
                    nummer: titel.titelnummer ?? stelle + 1,
                    mitAlbumziel: false
                ) {
                    abspielen(album.titel, stelle)
                }
                .listRowInsets(Self.rand)
            }
        }
        .listStyle(.plain)
        .navigationTitle(album.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .daumen(linkshaender)) {
                Menu {
                    Einordnenknopf(album: album, daten: steuerung.daten)
                    // Abgesetzt, damit „Löschen“ nicht versehentlich getroffen wird.
                    Section { Loeschknopf(auftrag: .album(album)) }
                } label: {
                    Label("Album-Menü", systemImage: "ellipsis")
                }
            }
        }
    }

    /// Tippbar, wenn es den Künstler in der Bibliothek gibt; „Unbekannt“ bleibt reiner Text.
    @ViewBuilder
    private func kuenstlername(_ album: Album) -> some View {
        let name = Text(album.kuenstler)
            .font(.subheadline)
            .foregroundStyle(Color.secondary)
        if let geheZu, let kuenstler = musik.kuenstler(von: album) {
            Button {
                geheZu.kuenstler(kuenstler)
            } label: {
                HStack(spacing: 4) {
                    name.multilineTextAlignment(.leading)
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color.secondary)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            // In einer Listenzeile nimmt sonst die ganze Zeile den Tipp an.
            .buttonStyle(.borderless)
            // 44 hoch zum Treffen, ohne die Zeilen auseinanderzuziehen.
            .padding(.vertical, -11)
            .accessibilityHint("Öffnet den Künstler")
        } else {
            name
        }
    }

    /// „2003 · 6 Titel · 22 min“, ohne Jahr nur „6 Titel · 22 min“.
    private func umfang(_ album: Album) -> String {
        let anzahl = album.titel.count == 1 ? "1 Titel" : "\(album.titel.count) Titel"
        return [album.jahr.map(String.init), anzahl, Zeitangabe.dauer(album.dauer)]
            .compactMap { $0 }.joined(separator: " · ")
    }
}

/// „Abspielen“ und „Zufällig“ über einer Titelliste (Album, Playlist). „Abspielen“ spielt in der
/// Reihenfolge der Liste ab dem ersten nicht abgelehnten Titel und schaltet Shuffle aus; „Zufällig“
/// schaltet Shuffle ein. Bei den Bedienungshilfen-Schriftgrößen stehen die Knöpfe untereinander.
struct AbspielenUndZufaellig: View {
    let titel: [Titel]
    let steuerung: Abspielsteuerung
    let abspielen: (_ titel: [Titel], _ ab: Int?) -> Void
    let zufaellig: (_ titel: [Titel]) -> Void

    var body: some View {
        NebenOderUntereinander {
            Button {
                steuerung.setzeShuffle(false)
                abspielen(titel, nil)
            } label: {
                Label("Abspielen", systemImage: "play.fill")
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .foregroundStyle(Color(.systemBackground))
                    .background(Color.primary, in: .rect(cornerRadius: 12))
            }
            Button {
                zufaellig(titel)
            } label: {
                Label("Zufällig", systemImage: "shuffle")
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .foregroundStyle(.primary)
                    .background(Color(.secondarySystemFill), in: .rect(cornerRadius: 12))
            }
        }
        .font(.body.weight(.semibold))
        .buttonStyle(.plain)
        .disabled(!titel.contains(where: \.abspielbar))
    }
}

/// Ein Titel in einer Liste: in Albumansicht mit Nummer, sonst mit kleinem Cover. Der laufende Titel
/// steht in der Akzentfarbe; nicht abspielbare und abgelehnte sind grau, nicht abspielbare lassen sich
/// nicht wählen. Rechts steht ein kleines Symbol für die Bewertung. Nach rechts gewischt, hängt er sich
/// an „Als Nächstes“ an, nach links gewischt öffnet er „Zu Playlist“; beides wirkt nur in einer `List`.
/// Wird eine eigene Playlist bearbeitet, tritt „Entfernen“ an die Stelle von „Zu Playlist“.
/// Langes Drücken bietet „Gehe zu Künstler“, „Gehe zu Album“ (nicht in dessen Albumansicht) und
/// „Löschen“ an, in einer eigenen Playlist auch „Aus Playlist entfernen“.
struct Titelzeile: View {
    enum Unterzeile { case keine, kuenstler, kuenstlerUndAlbum }

    let titel: Titel
    let steuerung: Abspielsteuerung
    let unterzeile: Unterzeile
    var nummer: Int?
    /// Ob das Kontextmenü „Gehe zu Album“ anbietet; nicht in der Albumansicht desselben Albums.
    var mitAlbumziel = true
    /// Nimmt den Titel aus der eigenen Playlist, in der die Zeile steht; nil außerhalb davon.
    var ausPlaylistEntfernen: (() -> Void)?
    let abspielen: () -> Void
    @Environment(\.editMode) private var bearbeiten
    @State private var playlistWahlOffen = false

    var body: some View {
        let laeuft = steuerung.titel?.id == titel.id
        let bewertung = steuerung.daten.bewertung(für: titel)
        let grau = !titel.abspielbar || bewertung == .gefaelltMirNicht
        Button(action: abspielen) {
            HStack(spacing: 14) {
                if let nummer {
                    Text("\(nummer)")
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(minWidth: 20, alignment: .trailing)
                } else {
                    Cover(titel: titel)
                        .frame(width: 44, height: 44)
                        .opacity(titel.abspielbar ? 1 : 0.4)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Laufschrift(titel.name)
                        .font(.body)
                        .foregroundStyle(laeuft ? AnyShapeStyle(.tint) : grau ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
                    if let text = unterzeileText {
                        Text(text)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .zeilen()
                    }
                }
                Spacer(minLength: 0)
                if let bewertung {
                    Bewertungssymbol(bewertung: bewertung)
                }
                Text(titel.abspielbar ? Zeitangabe.uhr(titel.dauer) : "nicht abspielbar")
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .frame(minHeight: 50)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(!titel.abspielbar)
        .accessibilityAddTraits(laeuft ? .isSelected : [])
        // Auch nicht abspielbare Titel lassen sich löschen.
        .contextMenu {
            GeheZuKnoepfe(titel: titel, mitAlbum: mitAlbumziel)
            if let ausPlaylistEntfernen {
                Button("Aus Playlist entfernen", systemImage: "text.badge.minus", action: ausPlaylistEntfernen)
                // Abgesetzt und mit „Datei“, damit niemand die Datei löscht, der nur die Playlist meint.
                Section { Loeschknopf(auftrag: .titel(titel), beschriftung: "Datei löschen") }
            } else {
                Loeschknopf(auftrag: .titel(titel))
            }
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            if titel.abspielbar {
                Button {
                    steuerung.anhaengen(titel)
                } label: {
                    Label("Als Nächstes", systemImage: "text.line.first.and.arrowtriangle.forward")
                }
                // Die gewählte Akzentfarbe; `.accentColor` wäre die aus dem Asset-Katalog.
                .tint(steuerung.daten.akzentfarbe.farbe)
            }
        }
        // Das rote Minus unter „Bearbeiten“ zeigt diese Knöpfe, nicht das „Löschen“ von `onDelete`.
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            if let ausPlaylistEntfernen, bearbeiten?.wrappedValue.isEditing == true {
                Button("Entfernen", role: .destructive, action: ausPlaylistEntfernen)
            } else {
                Button {
                    playlistWahlOffen = true
                } label: {
                    Label("Zu Playlist", systemImage: "text.badge.plus")
                }
                .tint(.indigo)
            }
        }
        .accessibilityAction(named: "An „Als Nächstes“ anhängen") {
            steuerung.anhaengen(titel)
        }
        .accessibilityAction(named: "Zu Playlist hinzufügen") {
            playlistWahlOffen = true
        }
        .accessibilityActions {
            if let ausPlaylistEntfernen {
                Button("Aus Playlist entfernen", action: ausPlaylistEntfernen)
            }
        }
        .sheet(isPresented: $playlistWahlOffen) {
            PlaylistWahl(titel: titel, daten: steuerung.daten)
        }
    }

    private var unterzeileText: String? {
        switch unterzeile {
        case .keine: nil
        case .kuenstler: titel.kuenstler
        case .kuenstlerUndAlbum: "\(titel.kuenstler) · \(titel.album)"
        }
    }
}
