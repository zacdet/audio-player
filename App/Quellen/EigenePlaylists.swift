import Kern
import SwiftUI

/// Ziel der Navigation zu einer eigenen Playlist. Nur die Kennung: Die Ansicht liest Name und Titel
/// jedes Mal neu, damit Umbenennen und Umsortieren sofort sichtbar sind.
struct PlaylistZiel: Hashable {
    let id: UUID
}

/// Eine eigene Playlist in der Liste unter „Eigene“: Bild, Name, Umfang; lange drücken zum
/// Umbenennen und Löschen.
struct EigenePlaylistzeile: View {
    let playlist: Playlist
    let musik: Musikbibliothek
    let daten: Bibliotheksdaten
    @State private var umbenennen = false
    @State private var loeschenFragen = false

    var body: some View {
        let anzahl = daten.titel(in: playlist, aus: musik.titel).count
        NavigationLink(value: PlaylistZiel(id: playlist.id)) {
            HStack(spacing: 14) {
                EigenesPlaylistbild(playlist: playlist, groesse: 52)
                VStack(alignment: .leading, spacing: 2) {
                    Text(playlist.name)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(umfangText(anzahl: anzahl, ausM3u: playlist.ausM3u))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.vertical, 6)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .contextMenu {
            Button("Umbenennen", systemImage: "pencil") { umbenennen = true }
            Button("Löschen", systemImage: "trash", role: .destructive) { loeschenFragen = true }
        }
        .accessibilityAction(named: "Umbenennen") { umbenennen = true }
        .accessibilityAction(named: "Löschen") { loeschenFragen = true }
        .namensabfrage("Playlist umbenennen", isPresented: $umbenennen, vorschlag: playlist.name) { name in
            daten.benenne(playlist, um: name)
        }
        .loeschabfrage(playlist, isPresented: $loeschenFragen, daten: daten)
    }
}

/// „24 Titel“, bei importierten „58 Titel · aus .m3u importiert“ (Mockup „Playlists“).
func umfangText(anzahl: Int, ausM3u: Bool) -> String {
    let titel = anzahl == 1 ? "1 Titel" : "\(anzahl) Titel"
    return ausM3u ? "\(titel) · aus .m3u importiert" : titel
}

/// Das Bild einer eigenen Playlist: eine ruhige Farbfläche je Playlist mit Notensymbol.
struct EigenesPlaylistbild: View {
    let playlist: Playlist
    let groesse: CGFloat

    /// Gedeckte Töne wie im Mockup; die Kennung wählt einen, damit er beim Umbenennen bleibt.
    private static let farben: [Color] = [
        Color(red: 0.36, green: 0.42, blue: 0.34), Color(red: 0.29, green: 0.33, blue: 0.38),
        Color(red: 0.55, green: 0.48, blue: 0.42), Color(red: 0.42, green: 0.36, blue: 0.47),
        Color(red: 0.31, green: 0.43, blue: 0.45), Color(red: 0.50, green: 0.38, blue: 0.33),
    ]

    var body: some View {
        let stelle = playlist.id.uuid.0 % UInt8(Self.farben.count)
        RoundedRectangle(cornerRadius: groesse > 80 ? 8 : 6)
            .fill(Self.farben[Int(stelle)])
            .frame(width: groesse, height: groesse)
            .overlay {
                Image(systemName: "music.note.list")
                    .font(.system(size: groesse * 0.38))
                    .foregroundStyle(.white.opacity(0.85))
            }
            .accessibilityHidden(true)
    }
}

/// Eine eigene Playlist wie ein Album: Bild, Name, Umfang, „Abspielen“ und „Zufällig“, darunter die
/// Titel in der Reihenfolge der Playlist. „Bearbeiten“ sortiert und entfernt Titel; das „…“-Menü
/// benennt um und löscht.
struct EigenePlaylistansicht: View {
    let id: UUID
    let musik: Musikbibliothek
    let steuerung: Abspielsteuerung
    let abspielen: (_ titel: [Titel], _ ab: Int?) -> Void
    let zufaellig: (_ titel: [Titel]) -> Void

    @Environment(\.dismiss) private var schliessen
    @State private var umbenennen = false
    @State private var loeschenFragen = false
    @State private var bearbeiten: EditMode = .inactive

    private static let rand = EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20)

    var body: some View {
        if let playlist = steuerung.daten.playlist(id) {
            inhalt(playlist)
        } else {
            // Gelöscht, etwa aus dem Menü dieser Ansicht.
            ContentUnavailableView("Playlist gelöscht", systemImage: "music.note.list")
        }
    }

    private func inhalt(_ playlist: Playlist) -> some View {
        let zeilen = steuerung.daten.zeilen(in: playlist, aus: musik.titel)
        let titel = zeilen.map(\.titel)
        return List {
            Group {
                HStack(alignment: .bottom, spacing: 16) {
                    EigenesPlaylistbild(playlist: playlist, groesse: 132)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(playlist.name)
                            .font(.title3.weight(.bold))
                            .lineLimit(3)
                        Text(playlist.ausM3u ? "aus .m3u importiert" : "eigene Playlist")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text("\(umfangText(anzahl: titel.count, ausM3u: false)) · \(Zeitangabe.dauer(titel.reduce(0) { $0 + $1.dauer }))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.top, 8)
                .padding(.bottom, 20)
                AbspielenUndZufaellig(titel: titel, steuerung: steuerung, abspielen: abspielen, zufaellig: zufaellig)
                    .padding(.bottom, 12)
            }
            .listRowSeparator(.hidden)
            .listRowInsets(Self.rand)
            .moveDisabled(true)
            .deleteDisabled(true)

            if titel.isEmpty {
                Text("Noch keine Titel. Wische einen Titel nach links oder tippe im Player auf „Zu Playlist“.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .listRowSeparator(.hidden)
                    .listRowInsets(Self.rand)
                    .moveDisabled(true)
                    .deleteDisabled(true)
            }
            ForEach(Array(zeilen.enumerated()), id: \.element.id) { stelle, zeile in
                Titelzeile(titel: zeile.titel, steuerung: steuerung, unterzeile: .kuenstlerUndAlbum) {
                    abspielen(titel, stelle)
                }
                .listRowInsets(Self.rand)
            }
            .onMove { quelle, ziel in
                var neu = zeilen.map(\.eintrag)
                neu.move(fromOffsets: quelle, toOffset: ziel)
                steuerung.daten.ordne(playlist, neu: neu)
            }
            .onDelete { stellen in
                for stelle in stellen { steuerung.daten.entferne(zeilen[stelle].eintrag, aus: playlist) }
            }
        }
        .listStyle(.plain)
        .navigationTitle(playlist.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Umbenennen", systemImage: "pencil") { umbenennen = true }
                    Button("Löschen", systemImage: "trash", role: .destructive) { loeschenFragen = true }
                } label: {
                    Image(systemName: "ellipsis")
                }
                .accessibilityLabel("Playlist-Menü")
            }
            if !titel.isEmpty || bearbeiten.isEditing {
                ToolbarItem(placement: .topBarTrailing) {
                    // Eigener Knopf statt `EditButton`, damit er deutsch beschriftet ist.
                    Button(bearbeiten.isEditing ? "Fertig" : "Bearbeiten") {
                        withAnimation { bearbeiten = bearbeiten.isEditing ? .inactive : .active }
                    }
                }
            }
        }
        .environment(\.editMode, $bearbeiten)
        .namensabfrage("Playlist umbenennen", isPresented: $umbenennen, vorschlag: playlist.name) { name in
            steuerung.daten.benenne(playlist, um: name)
        }
        .loeschabfrage(playlist, isPresented: $loeschenFragen, daten: steuerung.daten) {
            schliessen()
        }
    }
}

/// „Zu Playlist“: die eigenen Playlists zur Wahl, darüber „Neue Playlist“. Ein Tipp fügt den Titel
/// hinzu und schließt; Playlists, in denen er schon steht, tragen ein Häkchen und lassen sich nicht
/// wählen.
struct PlaylistWahl: View {
    let titel: Titel
    let daten: Bibliotheksdaten
    @Environment(\.dismiss) private var schliessen
    @State private var neuAnlegen = false

    var body: some View {
        NavigationStack {
            List {
                Button {
                    neuAnlegen = true
                } label: {
                    HStack(spacing: 14) {
                        RoundedRectangle(cornerRadius: 6)
                            .strokeBorder(Color(.separator), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                            .frame(width: 44, height: 44)
                            .overlay { Image(systemName: "plus").font(.title3.weight(.semibold)) }
                        Text("Neue Playlist")
                            .font(.body.weight(.semibold))
                    }
                    .foregroundStyle(.tint)
                }
                ForEach(daten.playlists) { playlist in
                    let schonDrin = daten.enthaelt(playlist, titel)
                    Button {
                        daten.fuegeHinzu(titel, zu: playlist)
                        schliessen()
                    } label: {
                        HStack(spacing: 14) {
                            EigenesPlaylistbild(playlist: playlist, groesse: 44)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(playlist.name)
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                // Ohne Titelzahl: hier ist die Bibliothek nicht zur Hand, und die gespeicherten
                                // Einträge zählten auch fehlende Dateien mit, anders als unter „Playlists“.
                                if schonDrin {
                                    Text("enthält diesen Titel")
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer(minLength: 0)
                            if schonDrin {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(.tint)
                            }
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .disabled(schonDrin)
                }
            }
            .listStyle(.plain)
            .navigationTitle("Zu Playlist")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { schliessen() }
                }
            }
            .safeAreaInset(edge: .top) {
                Text(titel.name)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .padding(.horizontal, 20)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .namensabfrage("Neue Playlist", isPresented: $neuAnlegen, vorschlag: "") { name in
                daten.legePlaylistAn(name: name, titel: [titel])
                schliessen()
            }
        }
        .presentationDetents([.medium, .large])
    }
}

extension View {
    /// Fragt nach einem Namen (Anlegen, Umbenennen); „Abbrechen“ ändert nichts.
    func namensabfrage(
        _ titel: String, isPresented: Binding<Bool>, vorschlag: String, fertig: @escaping (String) -> Void
    ) -> some View {
        modifier(Namensabfrage(titel: titel, offen: isPresented, vorschlag: vorschlag, fertig: fertig))
    }

    /// Fragt vor dem Löschen einer Playlist nach; die Titel selbst bleiben.
    func loeschabfrage(
        _ playlist: Playlist, isPresented: Binding<Bool>, daten: Bibliotheksdaten, danach: @escaping () -> Void = {}
    ) -> some View {
        confirmationDialog("„\(playlist.name)“ löschen?", isPresented: isPresented, titleVisibility: .visible) {
            Button("Playlist löschen", role: .destructive) {
                daten.loesche(playlist)
                danach()
            }
        } message: {
            Text("Die Titel bleiben in der Bibliothek.")
        }
    }
}

private struct Namensabfrage: ViewModifier {
    let titel: String
    @Binding var offen: Bool
    let vorschlag: String
    let fertig: (String) -> Void
    @State private var name = ""

    func body(content: Content) -> some View {
        content
            .alert(titel, isPresented: $offen) {
                TextField("Name", text: $name)
                Button("Abbrechen", role: .cancel) {}
                Button("Sichern") { fertig(name) }
            }
            .onChange(of: offen) { _, jetzt in
                if jetzt { name = vorschlag }
            }
    }
}
