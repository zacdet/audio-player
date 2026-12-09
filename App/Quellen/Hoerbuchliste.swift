import Kern
import SwiftUI

/// Die Bücher im Quellordner `Hörbücher/`: Serien und Bücher ohne Serie, nach Name. Ein Tipp auf
/// ein Buch öffnet den Hörbuch-Player, ein Tipp auf eine Serie die Serienansicht.
struct Hoerbuchliste: View {
    let buecher: [Buch]
    let abspielen: (Buch) -> Void

    var body: some View {
        if buecher.isEmpty {
            ContentUnavailableView(
                "Noch keine Hörbücher",
                systemImage: "books.vertical",
                description: Text("Lege Dateien in der Dateien-App in den Ordner „Hörbücher“.")
            )
        } else {
            List {
                Section {
                    ForEach(Bibliothek.eintraege(aus: buecher)) { eintrag in
                        switch eintrag {
                        case let .serie(serie):
                            NavigationLink(value: serie) {
                                Serienzeile(serie: serie)
                            }
                        case let .buch(buch):
                            Buchzeile(buch: buch, abspielen: abspielen)
                        }
                    }
                } header: {
                    Listenkopf(text: "Bibliothek")
                }
            }
            .listStyle(.plain)
            .navigationDestination(for: Serie.self) { serie in
                Serienansicht(serie: serie, abspielen: abspielen)
            }
        }
    }
}

/// Die Bände einer Serie in Lesereihenfolge.
struct Serienansicht: View {
    let serie: Serie
    let abspielen: (Buch) -> Void

    var body: some View {
        List {
            Section {
                VStack(spacing: 12) {
                    Coverstapel(buecher: serie.buecher)
                        .frame(width: 150, height: 150)
                    VStack(spacing: 4) {
                        Text(serie.name)
                            .font(.title2.weight(.bold))
                            .multilineTextAlignment(.center)
                        Text(Serienzeile.unterzeile(von: serie))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .listRowSeparator(.hidden)
            }
            Section {
                ForEach(serie.buecher) { buch in
                    Buchzeile(buch: buch, abspielen: abspielen)
                }
            } header: {
                Listenkopf(text: "Bände")
            }
        }
        .listStyle(.plain)
        .navigationTitle(serie.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct Listenkopf: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .textCase(.uppercase)
            .tracking(0.6)
    }
}

private struct Serienzeile: View {
    let serie: Serie

    var body: some View {
        HStack(spacing: 14) {
            Coverstapel(buecher: serie.buecher)
                .frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text(serie.name)
                    .font(.body.weight(.semibold))
                    .lineLimit(2)
                Text(Self.unterzeile(von: serie))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
        .contentShape(.rect)
    }

    /// „3 Bände · Erika Muster“; der Autor nur, wenn alle Bände denselben haben.
    static func unterzeile(von serie: Serie) -> String {
        let anzahl = serie.buecher.count
        let baende = anzahl == 1 ? "1 Band" : "\(anzahl) Bände"
        let autoren = Set(serie.buecher.map(\.autor))
        let autor = autoren.count == 1 ? autoren.first ?? nil : nil
        return [baende, autor].compactMap(\.self).joined(separator: " · ")
    }
}

/// Die Cover der ersten Bände, leicht versetzt übereinander; vorn liegt der erste Band.
private struct Coverstapel: View {
    let buecher: [Buch]

    var body: some View {
        let stapel = Array(buecher.prefix(3))
        GeometryReader { platz in
            let versatz = platz.size.width * 0.08
            let seite = platz.size.width - versatz * CGFloat(max(stapel.count - 1, 0))
            ZStack(alignment: .topLeading) {
                ForEach(Array(stapel.enumerated().reversed()), id: \.element.id) { stelle, buch in
                    Cover(buch: buch, radius: seite > 80 ? 10 : 5)
                        .frame(width: seite, height: seite)
                        .overlay {
                            RoundedRectangle(cornerRadius: seite > 80 ? 10 : 5)
                                .stroke(Color(.systemBackground), lineWidth: stelle == 0 ? 0 : 1)
                        }
                        .brightness(stelle == 0 ? 0 : -0.08 * Double(stelle))
                        .offset(x: versatz * CGFloat(stelle), y: versatz * CGFloat(stapel.count - 1 - stelle))
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

private struct Buchzeile: View {
    let buch: Buch
    let abspielen: (Buch) -> Void

    var body: some View {
        Button {
            abspielen(buch)
        } label: {
            HStack(spacing: 14) {
                Cover(buch: buch)
                    .frame(width: 48, height: 48)
                    .opacity(buch.abspielbar ? 1 : 0.4)
                VStack(alignment: .leading, spacing: 2) {
                    Text(buch.name)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(buch.abspielbar ? .primary : .secondary)
                        .lineLimit(2)
                    Text(unterzeile)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 4)
            .contentShape(.rect)
        }
        .disabled(!buch.abspielbar)
    }

    private var unterzeile: String {
        guard buch.abspielbar else { return "Nicht abspielbar" }
        return [buch.autor, Zeitangabe.dauer(buch.dauer)].compactMap(\.self).joined(separator: " · ")
    }
}
