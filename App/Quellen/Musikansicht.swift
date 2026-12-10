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

    enum Auswahl: String, CaseIterable, Identifiable {
        case alben = "Alben", kuenstler = "Künstler", titel = "Titel", playlists = "Playlists"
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
                            .listRowInsets(EdgeInsets(top: 8, leading: 20, bottom: 10, trailing: 20))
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
                        VStack(alignment: .leading, spacing: 18) {
                            Chips(auswahl: $auswahl)
                            switch auswahl {
                            case .alben: Albenraster(alben: musik.alben)
                            case .kuenstler: Kuenstlerliste(kuenstler: musik.kuenstler)
                            case .playlists: Playlistliste(musik: musik, daten: steuerung.daten)
                            // Der Titel-Tab ist oben eine `List`.
                            case .titel: EmptyView()
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 8)
                    }
                }
            }
            .navigationDestination(for: Album.self) { album in
                Albumansicht(album: album, musik: musik, steuerung: steuerung, abspielen: abspielen, zufaellig: zufaellig)
                    .platzFuerMiniPlayer()
            }
            .navigationDestination(for: Kuenstler.self) { kuenstler in
                Kuenstleransicht(kuenstler: kuenstler, musik: musik)
                    .platzFuerMiniPlayer()
            }
            .navigationDestination(for: Bewertung.self) { bewertung in
                AutomatischePlaylistansicht(
                    bewertung: bewertung, musik: musik, steuerung: steuerung, abspielen: abspielen, zufaellig: zufaellig
                )
                    .platzFuerMiniPlayer()
            }
            .navigationDestination(for: PlaylistZiel.self) { ziel in
                EigenePlaylistansicht(
                    id: ziel.id, musik: musik, steuerung: steuerung, abspielen: abspielen, zufaellig: zufaellig
                )
                    .platzFuerMiniPlayer()
            }
        }
    }
}

/// Alben, Künstler, Titel als Chips; der gewählte ist dunkel hinterlegt.
private struct Chips: View {
    @Binding var auswahl: Musikansicht.Auswahl

    var body: some View {
        HStack(spacing: 8) {
            ForEach(Musikansicht.Auswahl.allCases) { chip in
                let gewaehlt = chip == auswahl
                Button {
                    auswahl = chip
                } label: {
                    Text(chip.rawValue)
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 14)
                        .frame(minHeight: 34)
                        .foregroundStyle(gewaehlt ? Color(.systemBackground) : .primary)
                        .background(Capsule().fill(gewaehlt ? Color.primary : Color(.secondarySystemFill)))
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
    let kuenstler: Kuenstler
    let musik: Musikbibliothek
    @Environment(\.dismiss) private var schliessen

    var body: some View {
        if let aktuell = musik.kuenstler.first(where: { $0.id == kuenstler.id }) {
            ScrollView {
                Albenraster(alben: aktuell.alben)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 8)
            }
            .navigationTitle(aktuell.name)
            .navigationBarTitleDisplayMode(.inline)
        } else {
            ContentUnavailableView("Keine Alben mehr", systemImage: "music.mic")
                .navigationTitle(kuenstler.name)
                .navigationBarTitleDisplayMode(.inline)
                .onAppear { schliessen() }
        }
    }
}

/// Alben in zwei Spalten: Cover, Name, Künstler.
private struct Albenraster: View {
    let alben: [Album]

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 18) {
            ForEach(alben) { album in
                NavigationLink(value: album) {
                    VStack(alignment: .leading, spacing: 2) {
                        Cover(album: album, radius: 8, mitName: true)
                            .padding(.bottom, 6)
                        Text(album.name)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Text(album.kuenstler)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .contextMenu { Loeschknopf(auftrag: .album(album)) }
            }
        }
    }
}

private struct Kuenstlerliste: View {
    let kuenstler: [Kuenstler]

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
                            Text(eintrag.alben.count == 1 ? "1 Album" : "\(eintrag.alben.count) Alben")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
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

/// Ein Album nach Mockup „Albumansicht“: Cover, Name, Künstler, Umfang, „Abspielen“ und „Zufällig“,
/// darunter die Titel in Albumreihenfolge. Oben rechts „…“ mit „Album löschen“. Das Album kommt aus
/// der heutigen Bibliothek: Gelöschte Titel verschwinden sofort; ist das Album weg, geht es zurück.
struct Albumansicht: View {
    let album: Album
    let musik: Musikbibliothek
    let steuerung: Abspielsteuerung
    let abspielen: (_ titel: [Titel], _ ab: Int?) -> Void
    let zufaellig: (_ titel: [Titel]) -> Void
    @Environment(\.dismiss) private var schliessen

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
                HStack(alignment: .bottom, spacing: 16) {
                    Cover(album: album, radius: 8)
                        .frame(width: 132, height: 132)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(album.name)
                            .font(.title3.weight(.bold))
                            .lineLimit(3)
                        Text(album.kuenstler)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text(umfang(album))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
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
                    nummer: titel.titelnummer ?? stelle + 1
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
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Loeschknopf(auftrag: .album(album))
                } label: {
                    Image(systemName: "ellipsis")
                }
                .accessibilityLabel("Album-Menü")
            }
        }
    }

    /// „6 Titel · 22 min“
    private func umfang(_ album: Album) -> String {
        let anzahl = album.titel.count == 1 ? "1 Titel" : "\(album.titel.count) Titel"
        return "\(anzahl) · \(Zeitangabe.dauer(album.dauer))"
    }
}

/// „Abspielen“ und „Zufällig“ über einer Titelliste (Album, Playlist). „Abspielen“ spielt in der
/// Reihenfolge der Liste ab dem ersten nicht abgelehnten Titel und schaltet Shuffle aus; „Zufällig“
/// schaltet Shuffle ein.
struct AbspielenUndZufaellig: View {
    let titel: [Titel]
    let steuerung: Abspielsteuerung
    let abspielen: (_ titel: [Titel], _ ab: Int?) -> Void
    let zufaellig: (_ titel: [Titel]) -> Void

    var body: some View {
        HStack(spacing: 10) {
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
/// Langes Drücken bietet „Löschen“ an.
struct Titelzeile: View {
    enum Unterzeile { case keine, kuenstler, kuenstlerUndAlbum }

    let titel: Titel
    let steuerung: Abspielsteuerung
    let unterzeile: Unterzeile
    var nummer: Int?
    let abspielen: () -> Void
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
                    Text(titel.name)
                        .font(.body)
                        .foregroundStyle(laeuft ? AnyShapeStyle(.tint) : grau ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
                        .lineLimit(1)
                    if let text = unterzeileText {
                        Text(text)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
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
        .contextMenu { Loeschknopf(auftrag: .titel(titel)) }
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
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button {
                playlistWahlOffen = true
            } label: {
                Label("Zu Playlist", systemImage: "text.badge.plus")
            }
            .tint(.indigo)
        }
        .accessibilityAction(named: "An „Als Nächstes“ anhängen") {
            steuerung.anhaengen(titel)
        }
        .accessibilityAction(named: "Zu Playlist hinzufügen") {
            playlistWahlOffen = true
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
