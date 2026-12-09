import Kern
import SwiftUI

/// Die Musik im Quellordner `Musik/`, wahlweise als Alben, Künstler oder Titel (Filter-Chips nach
/// Mockup „Navigation“). Ein Tipp auf ein Album oder einen Künstler öffnet dessen Ansicht, ein Tipp
/// auf einen Titel spielt ihn.
struct Musikansicht: View {
    let musik: Musikbibliothek
    let steuerung: Abspielsteuerung
    /// Spielt die Titel ab dem an der Stelle und öffnet den Player.
    let abspielen: (_ titel: [Titel], _ ab: Int) -> Void
    let zufaellig: (_ titel: [Titel]) -> Void

    @State private var auswahl: Auswahl = .alben

    enum Auswahl: String, CaseIterable, Identifiable {
        case alben = "Alben", kuenstler = "Künstler", titel = "Titel"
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
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Chips(auswahl: $auswahl)
                    switch auswahl {
                    case .alben:
                        Albenraster(alben: musik.alben)
                    case .kuenstler:
                        Kuenstlerliste(kuenstler: musik.kuenstler)
                    case .titel:
                        LazyVStack(spacing: 0) {
                            ForEach(Array(musik.titel.enumerated()), id: \.element.id) { stelle, titel in
                                Titelzeile(titel: titel, steuerung: steuerung, unterzeile: .kuenstlerUndAlbum) {
                                    abspielen(musik.titel, stelle)
                                }
                                Divider()
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
            }
            .navigationDestination(for: Album.self) { album in
                Albumansicht(album: album, steuerung: steuerung, abspielen: abspielen, zufaellig: zufaellig)
            }
            .navigationDestination(for: Kuenstler.self) { kuenstler in
                Kuenstleransicht(kuenstler: kuenstler)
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

/// Die Alben eines Künstlers im Raster.
struct Kuenstleransicht: View {
    let kuenstler: Kuenstler

    var body: some View {
        ScrollView {
            Albenraster(alben: kuenstler.alben)
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
        }
        .navigationTitle(kuenstler.name)
        .navigationBarTitleDisplayMode(.inline)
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
/// darunter die Titel in Albumreihenfolge.
struct Albumansicht: View {
    let album: Album
    let steuerung: Abspielsteuerung
    let abspielen: (_ titel: [Titel], _ ab: Int) -> Void
    let zufaellig: (_ titel: [Titel]) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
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
                        Text(umfang)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.top, 8)
                .padding(.bottom, 20)

                HStack(spacing: 10) {
                    Button {
                        abspielen(album.titel, 0)
                    } label: {
                        Label("Abspielen", systemImage: "play.fill")
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .foregroundStyle(Color(.systemBackground))
                            .background(Color.primary, in: .rect(cornerRadius: 12))
                    }
                    Button {
                        zufaellig(album.titel)
                    } label: {
                        Label("Zufällig", systemImage: "shuffle")
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .foregroundStyle(.primary)
                            .background(Color(.secondarySystemFill), in: .rect(cornerRadius: 12))
                    }
                }
                .font(.body.weight(.semibold))
                .buttonStyle(.plain)
                .disabled(!album.titel.contains(where: \.abspielbar))
                .padding(.bottom, 12)

                ForEach(Array(album.titel.enumerated()), id: \.element.id) { stelle, titel in
                    Titelzeile(
                        titel: titel, steuerung: steuerung,
                        unterzeile: titel.kuenstler == album.kuenstler ? .keine : .kuenstler,
                        nummer: titel.titelnummer ?? stelle + 1
                    ) {
                        abspielen(album.titel, stelle)
                    }
                    Divider()
                }
            }
            .padding(.horizontal, 20)
        }
        .navigationTitle(album.name)
        .navigationBarTitleDisplayMode(.inline)
    }

    /// „6 Titel · 22 min“
    private var umfang: String {
        let anzahl = album.titel.count == 1 ? "1 Titel" : "\(album.titel.count) Titel"
        return "\(anzahl) · \(Zeitangabe.dauer(album.dauer))"
    }
}

/// Ein Titel in einer Liste: in Albumansicht mit Nummer, sonst mit kleinem Cover. Der laufende Titel
/// steht in der Akzentfarbe; nicht abspielbare sind grau und lassen sich nicht wählen.
struct Titelzeile: View {
    enum Unterzeile { case keine, kuenstler, kuenstlerUndAlbum }

    let titel: Titel
    let steuerung: Abspielsteuerung
    let unterzeile: Unterzeile
    var nummer: Int?
    let abspielen: () -> Void

    var body: some View {
        let laeuft = steuerung.titel?.id == titel.id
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
                        .foregroundStyle(laeuft ? AnyShapeStyle(.tint) : titel.abspielbar ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                        .lineLimit(1)
                    if let text = unterzeileText {
                        Text(text)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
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
    }

    private var unterzeileText: String? {
        switch unterzeile {
        case .keine: nil
        case .kuenstler: titel.kuenstler
        case .kuenstlerUndAlbum: "\(titel.kuenstler) · \(titel.album)"
        }
    }
}
