import Kern
import SwiftUI

/// Die Suche (Lupe oben) nach Mockup „Navigation“: Suchfeld mit „Abbrechen“, darunter die Treffer
/// nur aus dem aktiven Modus. Bei Musik Künstler, Alben und Titel; ein Tipp auf einen Titel spielt die
/// gefundenen Titel ab diesem.
struct Suchansicht: View {
    let modus: Modus
    let buecher: [Buch]
    let musik: Musikbibliothek
    let steuerung: Abspielsteuerung
    let abspielenBuch: (Buch) -> Void
    let abspielenTitel: (_ titel: [Titel], _ ab: Int) -> Void
    let zufaellig: (_ titel: [Titel]) -> Void
    let schliessen: () -> Void

    @State private var suchbegriff = ""
    @FocusState private var fokus: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    TextField(modus == .musik ? "In Musik suchen" : "In Hörbüchern suchen", text: $suchbegriff)
                        .focused($fokus)
                        .submitLabel(.search)
                        .autocorrectionDisabled()
                }
                .padding(.horizontal, 12)
                .frame(height: 40)
                .background(Color(.secondarySystemFill), in: .rect(cornerRadius: 10))
                Button("Abbrechen", action: schliessen)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 8)

            ergebnisse
        }
        .onAppear { fokus = true }
        .navigationDestination(for: Album.self) { album in
            Albumansicht(album: album, steuerung: steuerung, abspielen: abspielenTitel, zufaellig: zufaellig)
        }
        .navigationDestination(for: Kuenstler.self) { kuenstler in
            List(kuenstler.alben) { album in
                NavigationLink(value: album) {
                    Albumzeile(album: album, unterzeile: album.kuenstler)
                }
            }
            .listStyle(.plain)
            .navigationTitle(kuenstler.name)
            .navigationBarTitleDisplayMode(.inline)
        }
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
