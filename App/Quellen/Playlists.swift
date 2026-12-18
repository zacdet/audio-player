import Kern
import SwiftUI

/// Der Chip „Playlists“ nach Mockup: oben die automatischen Playlists „Gefällt mir“ und „Gefällt mir
/// nicht“, darunter unter „Eigene“ die eigenen Playlists nach Name und „Neue Playlist“.
struct Playlistliste: View {
    let musik: Musikbibliothek
    let daten: Bibliotheksdaten
    @State private var neuAnlegen = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            automatische
            Text("Eigene")
                .font(.caption2.weight(.semibold))
                .textCase(.uppercase)
                .tracking(0.6)
                .foregroundStyle(.secondary)
                .padding(.top, 22)
                .padding(.bottom, 4)
                .accessibilityAddTraits(.isHeader)
            LazyVStack(spacing: 0) {
                ForEach(daten.playlists) { playlist in
                    EigenePlaylistzeile(playlist: playlist, musik: musik, daten: daten)
                    Divider()
                }
            }
            Button {
                neuAnlegen = true
            } label: {
                HStack(spacing: 14) {
                    RoundedRectangle(cornerRadius: 6)
                        .strokeBorder(Color(.separator), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                        .frame(width: 52, height: 52)
                        .overlay { Image(systemName: "plus").font(.title3.weight(.semibold)) }
                    Text("Neue Playlist")
                        .font(.body.weight(.semibold))
                }
                .foregroundStyle(.tint)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .namensabfrage("Neue Playlist", isPresented: $neuAnlegen, vorschlag: "") { name in
            daten.legePlaylistAn(name: name)
        }
    }

    private var automatische: some View {
        LazyVStack(spacing: 0) {
            ForEach(Bewertung.allCases, id: \.self) { bewertung in
                let anzahl = daten.titel(mit: bewertung, aus: musik.titel).count
                NavigationLink(value: bewertung) {
                    HStack(spacing: 14) {
                        Playlistbild(bewertung: bewertung, groesse: 52, akzentfarbe: daten.akzentfarbe)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(bewertung.playlistname)
                                .font(.body.weight(.semibold))
                                .foregroundStyle(.primary)
                            Text("automatisch · \(anzahl == 1 ? "1 Titel" : "\(anzahl) Titel")")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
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
                Divider()
            }
        }
    }
}

/// Eine automatische Playlist: die bewerteten Titel der Bibliothek, nach Name, mit „Abspielen“ und
/// „Zufällig“ wie ein Album.
struct AutomatischePlaylistansicht: View {
    let bewertung: Bewertung
    let musik: Musikbibliothek
    let steuerung: Abspielsteuerung
    let abspielen: (_ titel: [Titel], _ ab: Int?) -> Void
    let zufaellig: (_ titel: [Titel]) -> Void

    private static let rand = EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20)

    var body: some View {
        let titel = steuerung.daten.titel(mit: bewertung, aus: musik.titel)
        List {
            Group {
                NebenOderUntereinander(ausrichtung: .bottom, abstand: 16) {
                    Playlistbild(bewertung: bewertung, groesse: 132, akzentfarbe: steuerung.daten.akzentfarbe)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(bewertung.playlistname)
                            .font(.title3.weight(.bold))
                        Text("automatisch")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text(umfang(titel))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 8)
                .padding(.bottom, 20)
                AbspielenUndZufaellig(titel: titel, steuerung: steuerung, abspielen: abspielen, zufaellig: zufaellig)
                    .padding(.bottom, 12)
            }
            .listRowSeparator(.hidden)
            .listRowInsets(Self.rand)

            if titel.isEmpty {
                Text(leerText)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .listRowSeparator(.hidden)
                    .listRowInsets(Self.rand)
            }
            ForEach(Array(titel.enumerated()), id: \.element.id) { stelle, eintrag in
                Titelzeile(titel: eintrag, steuerung: steuerung, unterzeile: .kuenstlerUndAlbum) {
                    abspielen(titel, stelle)
                }
                .listRowInsets(Self.rand)
            }
        }
        .listStyle(.plain)
        .navigationTitle(bewertung.playlistname)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var leerText: String {
        switch bewertung {
        case .gefaelltMir: "Noch keine Titel. Tippe im Player neben dem Titel auf „Gefällt mir“."
        case .gefaelltMirNicht: "Keine Titel. Abgelehnte Titel werden bei Shuffle und beim Weiterspielen übersprungen."
        }
    }

    /// „12 Titel · 48 min“
    private func umfang(_ titel: [Titel]) -> String {
        let anzahl = titel.count == 1 ? "1 Titel" : "\(titel.count) Titel"
        return "\(anzahl) · \(Zeitangabe.dauer(titel.reduce(0) { $0 + $1.dauer }))"
    }
}

/// Das Bild einer automatischen Playlist nach Mockup: Daumen auf Akzentfarbe bzw. Grau.
private struct Playlistbild: View {
    let bewertung: Bewertung
    let groesse: CGFloat
    /// Für die Farbe des Daumens auf der Akzentfarbe.
    let akzentfarbe: Akzentfarbe

    var body: some View {
        RoundedRectangle(cornerRadius: groesse > 80 ? 8 : 6)
            .fill(bewertung == .gefaelltMir ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.gray))
            .frame(width: groesse, height: groesse)
            .overlay {
                Image(systemName: bewertung.symbol(gefuellt: true))
                    .font(.system(size: groesse * 0.45))
                    .foregroundStyle(bewertung == .gefaelltMir ? akzentfarbe.schrift : .white)
            }
            .accessibilityHidden(true)
    }
}

/// Das kleine Symbol rechts in Titellisten.
struct Bewertungssymbol: View {
    let bewertung: Bewertung

    var body: some View {
        Image(systemName: bewertung.symbol(gefuellt: true))
            .font(.footnote)
            .foregroundStyle(bewertung == .gefaelltMir ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
            .accessibilityLabel(bewertung.playlistname)
    }
}

extension Bewertung {
    /// „Gefällt mir“ bzw. „Gefällt mir nicht“: Name der automatischen Playlist und des Knopfs.
    var playlistname: String {
        switch self {
        case .gefaelltMir: "Gefällt mir"
        case .gefaelltMirNicht: "Gefällt mir nicht"
        }
    }

    func symbol(gefuellt: Bool) -> String {
        let name = self == .gefaelltMir ? "hand.thumbsup" : "hand.thumbsdown"
        return gefuellt ? name + ".fill" : name
    }
}
