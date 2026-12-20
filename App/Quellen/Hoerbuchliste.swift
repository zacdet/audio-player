import Kern
import SwiftUI

/// Die Bücher im Quellordner `Hörbücher/`: oben „Weiterhören“, darunter Serien und Bücher ohne
/// Serie, nach Name. Ein Tipp auf ein Buch öffnet den Hörbuch-Player, ein Tipp auf eine Serie die
/// Serienansicht; langes Drücken auf ein Buch öffnet sein „…“-Menü. `buecher` kommen mit Korrekturen.
struct Hoerbuchliste: View {
    let buecher: [Buch]
    let steuerung: Abspielsteuerung
    let abspielen: (Buch) -> Void
    @AppStorage("hoerbuchsortierung") private var sortierung: Hoerbuchsortierung = .titel
    @State private var auswahl: Auswahl = .buecher
    @Environment(\.linkshaender) private var linkshaender

    enum Auswahl: String, CaseIterable, Identifiable {
        case buecher = "Bücher", autoren = "Autoren"
        var id: Self { self }
    }

    var body: some View {
        if buecher.isEmpty {
            ContentUnavailableView(
                "Noch keine Hörbücher",
                systemImage: "books.vertical",
                description: Text("Lege Dateien in der Dateien-App in den Ordner „Hörbücher“.")
            )
        } else {
            List {
                Chips(auswahl: $auswahl)
                    .listRowSeparator(.hidden)
                    // Die Chips sind 44 hoch (Tippfläche), sichtbar 34: entsprechend weniger Rand.
                    .listRowInsets(EdgeInsets(top: 3, leading: 20, bottom: 0, trailing: 20))
                if let weiter = steuerung.daten.weiterhoeren(aus: buecher) {
                    Section {
                        Weiterhoeren(buch: weiter, daten: steuerung.daten) { abspielen(weiter) }
                            .listRowSeparator(.hidden)
                            .contextMenu { Buchmenue(buch: weiter, steuerung: steuerung) }
                    } header: {
                        Listenkopf(text: "Weiterhören")
                    }
                }
                switch auswahl {
                case .buecher:
                    Section {
                        ForEach(Bibliothek.eintraege(aus: buecher, sortiert: sortierung) { steuerung.daten.sterne(von: $0) }) { eintrag in
                            Hoerbucheintragszeile(eintrag: eintrag, steuerung: steuerung, abspielen: abspielen)
                        }
                    } header: {
                        HStack {
                            if linkshaender { Sortierknopf(sortierung: $sortierung) }
                            Listenkopf(text: "Bibliothek")
                            Spacer()
                            if !linkshaender { Sortierknopf(sortierung: $sortierung) }
                        }
                    }
                case .autoren:
                    Section {
                        ForEach(Bibliothek.autoren(aus: buecher)) { autor in
                            NavigationLink(value: autor) {
                                Autorzeile(autor: autor)
                            }
                        }
                    } header: {
                        Listenkopf(text: "Autoren")
                    }
                }
            }
            .listStyle(.plain)
            .navigationDestination(for: Autor.self) { autor in
                Autorenansicht(autor: autor, buecher: buecher, steuerung: steuerung, abspielen: abspielen)
                    .platzFuerMiniPlayer()
                    .mitLupe()
            }
            .navigationDestination(for: Serie.self) { serie in
                Serienansicht(name: serie.name, buecher: buecher, steuerung: steuerung, abspielen: abspielen)
                    .platzFuerMiniPlayer()
                    .mitLupe()
            }
        }
    }
}

/// Die Bände einer Serie in Lesereihenfolge. „Bearbeiten“ ändert die Reihenfolge per Ziehen; sie
/// gilt als deine Korrektur. Die Serie wird bei jeder Änderung aus den Büchern neu gebildet, damit
/// Umbenennen, Umsortieren und Entfernen sofort sichtbar sind.
struct Serienansicht: View {
    @Environment(\.linkshaender) private var linkshaender
    let name: String
    /// Alle Bücher der Bibliothek.
    let buecher: [Buch]
    let steuerung: Abspielsteuerung
    let abspielen: (Buch) -> Void

    @State private var bearbeiten: EditMode = .inactive

    var body: some View {
        let serie = Bibliothek.serien(aus: steuerung.daten.korrigiert(buecher)).first { $0.name == name }
        if let serie {
            inhalt(serie)
        } else {
            // Das letzte Buch wurde aus der Serie genommen.
            ContentUnavailableView("Keine Bände mehr", systemImage: "books.vertical")
                .navigationTitle(name)
                .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func inhalt(_ serie: Serie) -> some View {
        List {
            Section {
                VStack(spacing: 12) {
                    Coverstapel(buecher: serie.buecher)
                        .frame(width: 150, height: 150)
                    VStack(spacing: 4) {
                        Text(serie.name)
                            .font(.title2.weight(.bold))
                            .multilineTextAlignment(.center)
                        Text(serienangabe(serie))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .listRowSeparator(.hidden)
                .moveDisabled(true)
            }
            Section {
                ForEach(serie.buecher) { buch in
                    Buchzeile(buch: buch, steuerung: steuerung, abspielen: abspielen)
                }
                .onMove { quelle, ziel in
                    var neu = serie.buecher
                    neu.move(fromOffsets: quelle, toOffset: ziel)
                    steuerung.daten.ordne(baende: neu)
                }
            } header: {
                Listenkopf(text: "Bände")
            }
        }
        .listStyle(.plain)
        .navigationTitle(serie.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if serie.buecher.count > 1 || bearbeiten.isEditing {
                ToolbarItem(placement: .daumen(linkshaender)) {
                    // Eigener Knopf statt `EditButton`, damit er deutsch beschriftet ist.
                    Button(bearbeiten.isEditing ? "Fertig" : "Bearbeiten") {
                        withAnimation { bearbeiten = bearbeiten.isEditing ? .inactive : .active }
                    }
                }
            }
        }
        .environment(\.editMode, $bearbeiten)
    }
}

/// „3 Bände · Erika Muster“; der Autor nur, wenn alle Bände denselben haben.
private func serienangabe(_ serie: Serie) -> String {
    let anzahl = serie.buecher.count
    let baende = anzahl == 1 ? "1 Band" : "\(anzahl) Bände"
    let autoren = Set(serie.buecher.map(\.autor))
    let autor = autoren.count == 1 ? autoren.first ?? nil : nil
    return [baende, autor].compactMap(\.self).joined(separator: " · ")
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

/// Eine Zeile der Hörbuchliste: eine Serie öffnet die Serienansicht, ein Buch spielt.
private struct Hoerbucheintragszeile: View {
    let eintrag: Hoerbucheintrag
    let steuerung: Abspielsteuerung
    let abspielen: (Buch) -> Void

    var body: some View {
        switch eintrag {
        case let .serie(serie):
            NavigationLink(value: serie) {
                Serienzeile(serie: serie)
            }
        case let .buch(buch):
            Buchzeile(buch: buch, steuerung: steuerung, abspielen: abspielen)
        }
    }
}

/// Ein Autor in der Liste „Autoren“: Coverstapel seiner Bücher, Name, Anzahl der Bücher.
private struct Autorzeile: View {
    let autor: Autor

    var body: some View {
        HStack(spacing: 14) {
            Coverstapel(buecher: autor.buecher)
                .frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text(autor.name)
                    .font(.body.weight(.semibold))
                    .lineLimit(2)
                Text(autor.buecher.count == 1 ? "1 Buch" : "\(autor.buecher.count) Bücher")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
        .contentShape(.rect)
    }
}

/// Die Werke eines Autors nach Titel: Bücher spielen, Serien öffnen die Serienansicht. Der Autor wird
/// aus den heutigen Büchern neu gebildet; ist keins mehr von ihm da, geht es zurück.
private struct Autorenansicht: View {
    let autor: Autor
    /// Alle Bücher der Bibliothek, mit Korrekturen.
    let buecher: [Buch]
    let steuerung: Abspielsteuerung
    let abspielen: (Buch) -> Void
    @Environment(\.dismiss) private var schliessen

    var body: some View {
        if let aktuell = Bibliothek.autoren(aus: buecher).first(where: { $0.id == autor.id }) {
            List {
                ForEach(aktuell.eintraege) { eintrag in
                    Hoerbucheintragszeile(eintrag: eintrag, steuerung: steuerung, abspielen: abspielen)
                }
            }
            .listStyle(.plain)
            .navigationTitle(aktuell.name)
            .navigationBarTitleDisplayMode(.inline)
        } else {
            ContentUnavailableView("Keine Bücher mehr", systemImage: "person")
                .navigationTitle(autor.name)
                .navigationBarTitleDisplayMode(.inline)
                .onAppear { schliessen() }
        }
    }
}

/// Sortiert die Hörbuchliste nach Titel, Autor oder Sternen; zeigt die aktuelle Wahl, die Wahl im
/// Menü hat ein Häkchen.
private struct Sortierknopf: View {
    @Binding var sortierung: Hoerbuchsortierung

    var body: some View {
        Menu {
            Picker("Sortieren", selection: $sortierung) {
                ForEach(Hoerbuchsortierung.allCases, id: \.self) { wahl in
                    Text(wahl.bezeichnung).tag(wahl)
                }
            }
        } label: {
            Label(sortierung.bezeichnung, systemImage: "arrow.up.arrow.down")
                .font(.caption.weight(.semibold))
                .textCase(nil)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(.rect)
        }
        // Im Kopf einer Liste nimmt ein Menü sonst keine Tipps an.
        .menuStyle(.button)
        .buttonStyle(.borderless)
        .accessibilityLabel("Sortieren")
        .accessibilityValue(sortierung.bezeichnung)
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
                Text(serienangabe(serie))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .zeilen()
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
        .contentShape(.rect)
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
            let radius: CGFloat = seite > 80 ? 10 : 5
            ZStack(alignment: .topLeading) {
                ForEach(Array(stapel.enumerated().reversed()), id: \.element.id) { stelle, buch in
                    Cover(buch: buch, radius: radius)
                        .frame(width: seite, height: seite)
                        .overlay {
                            RoundedRectangle(cornerRadius: radius)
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

/// Oben in der Hörbuchliste: das zuletzt gehörte, nicht fertige Buch mit Kapitel, Fortschritt und
/// Restzeit (Mockup „Navigation“, Hörbücher).
private struct Weiterhoeren: View {
    let buch: Buch
    let daten: Bibliotheksdaten
    let abspielen: () -> Void

    var body: some View {
        let position = daten.position(für: buch) ?? 0
        let anteil = daten.anteilGehoert(buch)
        Button(action: abspielen) {
            HStack(alignment: .top, spacing: 14) {
                Cover(buch: buch)
                    .frame(width: 72, height: 72)
                VStack(alignment: .leading, spacing: 2) {
                    Text(buch.name)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                    Text(unterzeile(bei: position))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .zeilen()
                    GeometryReader { platz in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color(.systemFill))
                            Capsule().fill(.tint).frame(width: platz.size.width * anteil)
                        }
                    }
                    .frame(height: 4)
                    .padding(.top, 10)
                    Text("noch \(Zeitangabe.dauer(daten.restzeit(von: buch, ab: position)))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.top, 4)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .background(Color(.secondarySystemBackground), in: .rect(cornerRadius: 12))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Weiterhören: \(buch.name)")
        .accessibilityValue("\(unterzeile(bei: position)), \(Zeitangabe.prozent(anteil)) Prozent, noch \(Zeitangabe.dauer(daten.restzeit(von: buch, ab: position)))")
        .accessibilityAddTraits(.isButton)
    }

    /// „Theodor Fontane · Kapitel 14 von 36“; ohne Autor oder Kapitelmarken entfällt der Teil.
    private func unterzeile(bei position: TimeInterval) -> String {
        [buch.autor, Zeitangabe.kapitelangabe(position, in: buch)].compactMap(\.self).joined(separator: " · ")
    }
}

struct Buchzeile: View {
    let buch: Buch
    let steuerung: Abspielsteuerung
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
                        .zeilen(2, gross: 3)
                    Text(unterzeile)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .zeilen()
                }
                Spacer(minLength: 0)
                if buch.abspielbar {
                    Text(steuerung.daten.statusangabe(buch))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 4)
            .contentShape(.rect)
        }
        .disabled(!buch.abspielbar)
        .contextMenu {
            if buch.abspielbar {
                Buchmenue(buch: buch, steuerung: steuerung)
            } else {
                // Nicht abspielbare Dateien lassen sich nur löschen.
                Loeschknopf(auftrag: .buch(buch))
            }
        }
    }

    private var unterzeile: String {
        guard buch.abspielbar else { return "Nicht abspielbar" }
        return [buch.autor, Zeitangabe.dauer(buch.dauer), steuerung.daten.sterne(von: buch)?.kurz]
            .compactMap(\.self).joined(separator: " · ")
    }
}
