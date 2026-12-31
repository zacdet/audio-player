import Kern
import SwiftUI
import UniformTypeIdentifiers

/// Die Einstellungen nach Mockup: „Darstellung“ mit Erscheinungsbild (System / Hell / Dunkel) und
/// Akzentfarbe (sechs Vorschläge oder „+“ mit dem Farbwähler des Systems), eine kleine Vorschau,
/// „Musik“ mit „Überblenden“ (0–12 s, #49), „Speicherort“ (#114) und „Bibliothek“ mit „Playlist aus
/// .m3u importieren“ und „Bibliothek neu einlesen“. Die Darstellung gilt sofort in der ganzen App
/// (`DarstellungAnwenden`); sie und das Überblenden liegen in den Bibliotheksdaten.
///
/// Der m3u-Import liest die gewählte Datei einmalig, sucht ihre Titel in `Musik/` und legt eine normale
/// Playlist an; Audiodateien werden nicht kopiert. Danach steht das Ergebnis darunter, mit den
/// Einträgen, die nicht gefunden wurden.
struct Einstellungen: View {
    let steuerung: Abspielsteuerung
    let speicherort: Speicherort
    let umzug: Umzug
    /// Liest beide Quellordner neu ein und sagt, was gefunden wurde.
    let neuEinlesen: () async -> String
    @Environment(\.dismiss) private var schliessen
    @State private var dateiwahlOffen = false
    @AppStorage(Linkshaender.schluessel) private var linkshaender = false
    @State private var importiert: M3uImport?
    @State private var gefunden = 0
    @State private var fehler: String?
    @State private var liestEin = false
    @State private var eingelesen: String?
    @State private var farbwaehlerOffen = false

    private var daten: Bibliotheksdaten { steuerung.daten }

    #if DEBUG
    @MainActor private static var startimportErledigt = false
    #endif

    private static let dateitypen: [UTType] = [.m3uPlaylist] + ["m3u", "m3u8"].compactMap { UTType(filenameExtension: $0) }

    var body: some View {
        NavigationStack {
            Form {
                Section("Darstellung") {
                    erscheinungsbild
                    akzentfarbe
                }
                Section("Vorschau") {
                    Darstellungsvorschau(akzentfarbe: daten.akzentfarbe)
                }
                Section {
                    Toggle("Linkshänder", isOn: $linkshaender)
                } footer: {
                    Text("Knöpfe oben und im Mini-Player sitzen links, gut mit dem linken Daumen erreichbar.")
                }
                Section {
                    ueberblenden
                } header: {
                    Text("Musik")
                } footer: {
                    Text("Nicht zwischen direkt aufeinanderfolgenden Titeln eines Albums und nie bei Hörbüchern.")
                }
                Speicherortabschnitt(speicherort: speicherort, umzug: umzug)
                Section("Bibliothek") {
                    Button {
                        dateiwahlOffen = true
                    } label: {
                        HStack {
                            Text("Playlist aus .m3u importieren")
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .tint(.primary)
                    Button {
                        Task {
                            liestEin = true
                            eingelesen = await neuEinlesen()
                            liestEin = false
                        }
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Bibliothek neu einlesen")
                                if let eingelesen, !liestEin {
                                    Text(eingelesen)
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            if liestEin {
                                ProgressView()
                            } else {
                                Image(systemName: "chevron.right")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                        }
                    }
                    .tint(.primary)
                    .disabled(liestEin)
                }
                if let importiert {
                    ergebnis(importiert)
                }
                if let fehler {
                    Section {
                        Text(fehler)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Einstellungen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { schliessen() }
                }
            }
            .umzugsblatt(umzug, speicherort: speicherort)
            .sheet(isPresented: $farbwaehlerOffen) {
                Farbwaehler(farbe: daten.akzentfarbe.uiFarbe) { daten.setze(akzentfarbe: .eigene($0)) }
                    .presentationDetents([.medium, .large])
            }
            .fileImporter(isPresented: $dateiwahlOffen, allowedContentTypes: Self.dateitypen) { auswahl in
                Task { await importieren(auswahl) }
            }
            #if DEBUG
            // Nur für die Bildschirmprüfung im Simulator, dessen Dateiauswahl sich nicht fernsteuern
            // lässt: Startargument `-m3uImport <Dateiname im Dokumente-Ordner>` importiert ohne Auswahl.
            // Einmal je App-Start, nicht bei jedem Öffnen der Einstellungen.
            .task {
                guard !Self.startimportErledigt, let name = UserDefaults.standard.string(forKey: "m3uImport") else { return }
                Self.startimportErledigt = true
                await importieren(.success(URL.documentsDirectory.appendingPathComponent(name)))
            }
            #endif
        }
    }

    private var erscheinungsbild: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Erscheinungsbild")
            Picker("Erscheinungsbild", selection: Binding(get: { daten.erscheinungsbild }, set: daten.setze(erscheinungsbild:))) {
                ForEach(Erscheinungsbild.allCases, id: \.self) { wahl in
                    Text(wahl.bezeichnung).tag(wahl)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            Text(daten.erscheinungsbild.hinweis)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 6)
    }

    /// Schieberegler in ganzen Sekunden; 0 heißt aus. Die Wahl gilt sofort, auch für den nächsten Titel.
    private var ueberblenden: some View {
        let bereich = Bibliotheksdaten.ueberblendenBereich
        let sekunden = Int(daten.ueberblenden)
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Überblenden")
                Spacer()
                Text(sekunden == 0 ? "Aus" : "\(sekunden) s")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Slider(
                value: Binding(get: { daten.ueberblenden }, set: steuerung.setzeUeberblenden),
                in: Double(bereich.lowerBound)...Double(bereich.upperBound), step: 1
            ) {
                Text("Überblenden")
            } minimumValueLabel: {
                Text("0")
            } maximumValueLabel: {
                Text("\(bereich.upperBound)")
            }
            .accessibilityValue(sekunden == 0 ? "Aus" : "\(sekunden) Sekunden")
        }
        .padding(.vertical, 6)
    }

    /// Sechs Vorschläge und rechts der Farbwähler des Systems; die gewählte Farbe trägt einen Ring.
    private var akzentfarbe: some View {
        let gewaehlt = daten.akzentfarbe
        return VStack(alignment: .leading, spacing: 12) {
            Text("Akzentfarbe")
            HStack(spacing: 0) {
                ForEach(Akzentvorschlag.allCases, id: \.self) { vorschlag in
                    let farbe = Akzentfarbe.vorschlag(vorschlag)
                    Button {
                        daten.setze(akzentfarbe: farbe)
                    } label: {
                        Circle()
                            .fill(farbe.farbe)
                            .frame(width: 32, height: 32)
                            .padding(3)
                            .overlay {
                                if gewaehlt == farbe { Circle().strokeBorder(farbe.farbe, lineWidth: 2) }
                            }
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(vorschlag.bezeichnung)
                    .accessibilityAddTraits(gewaehlt == farbe ? .isSelected : [])
                }
                // Eigener „+“-Knopf statt `ColorPicker`: Dessen Farbfeld öffnete in der Form-Zeile
                // neben den Vorschlägen im Simulator nichts.
                Button {
                    farbwaehlerOffen = true
                } label: {
                    EigeneFarbeSymbol(gewaehlt: gewaehlt)
                        .frame(width: 32, height: 32)
                        .padding(3)
                        .overlay {
                            if gewaehlt.istEigene { Circle().strokeBorder(gewaehlt.farbe, lineWidth: 2) }
                        }
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Eigene Farbe wählen")
                .accessibilityAddTraits(gewaehlt.istEigene ? .isSelected : [])
            }
            Text(Self.beschreibung(von: gewaehlt))
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 6)
    }

    private static func beschreibung(von farbe: Akzentfarbe) -> String {
        switch farbe {
        case let .vorschlag(vorschlag): "Gewählt: \(vorschlag.bezeichnung) · „+“ für eine eigene Farbe"
        case .eigene: "Eigene Farbe aus dem Farbwähler"
        }
    }

    @ViewBuilder
    private func ergebnis(_ importiert: M3uImport) -> some View {
        Section("Import") {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text("„\(importiert.playlist.name)“ angelegt")
                    Text(gefunden == 1 ? "1 Titel gefunden" : "\(gefunden) Titel gefunden")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            } icon: {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.tint)
            }
        }
        if !importiert.nichtGefunden.isEmpty {
            Section {
                ForEach(Array(importiert.nichtGefunden.enumerated()), id: \.offset) { _, zeile in
                    Text(zeile)
                        .font(.footnote.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .truncationMode(.head)
                }
            } header: {
                Text("Nicht gefunden (\(importiert.nichtGefunden.count))")
            } footer: {
                Text("Diese Einträge fehlen in „Musik“. Lege die Dateien dorthin und importiere die .m3u erneut.")
            }
        }
    }

    /// Gleicht `Musik/` ab, damit der Import auch aus dem Modus Hörbücher die ganze Musik kennt.
    private func importieren(_ auswahl: Result<URL, Error>) async {
        fehler = nil
        importiert = nil
        guard case .success(let datei) = auswahl else {
            if case .failure(let error) = auswahl { fehler = "Die Datei konnte nicht gewählt werden: \(error.localizedDescription)" }
            return
        }
        let musik: Musikbibliothek
        do {
            musik = try await Bibliothek.musik(
                in: speicherort.quellordner(für: .musik), stand: speicherort.einlesestand(für: .musik)
            ).inhalt
        } catch {
            fehler = "Die Musikbibliothek konnte nicht gelesen werden: \(error.localizedDescription)"
            return
        }
        let freigegeben = datei.startAccessingSecurityScopedResource()
        defer { if freigegeben { datei.stopAccessingSecurityScopedResource() } }
        do {
            let ergebnis = try daten.importiere(m3u: datei, aus: musik.titel)
            gefunden = daten.titel(in: ergebnis.playlist, aus: musik.titel).count
            importiert = ergebnis
        } catch {
            fehler = "Die Datei konnte nicht gelesen werden: \(error.localizedDescription)"
        }
    }
}

/// Wie im Mockup: ein Abspielknopf, darunter der graue Buchbalken und der Balken zum Spulen in der
/// Akzentfarbe, damit die Wahl gleich zu sehen ist.
private struct Darstellungsvorschau: View {
    let akzentfarbe: Akzentfarbe

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: "play.fill")
                .font(.title3)
                .foregroundStyle(akzentfarbe.schrift)
                .frame(width: 56, height: 56)
                .background(Circle().fill(.tint))
            VStack(spacing: 10) {
                balken(anteil: 0.31, hoehe: 3, fuellung: AnyShapeStyle(Color.gray))
                balken(anteil: 0.58, hoehe: 4, fuellung: AnyShapeStyle(.tint))
            }
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Vorschau der Akzentfarbe")
    }

    private func balken(anteil: CGFloat, hoehe: CGFloat, fuellung: AnyShapeStyle) -> some View {
        GeometryReader { platz in
            ZStack(alignment: .leading) {
                Capsule().fill(Color(.systemFill))
                Capsule().fill(fuellung).frame(width: platz.size.width * anteil)
            }
        }
        .frame(height: hoehe)
    }
}

/// Der „+“-Knopf wie im Mockup: ein Farbring, innen die eigene Farbe, sonst der Grund der Zeile, mit „+“.
private struct EigeneFarbeSymbol: View {
    let gewaehlt: Akzentfarbe

    var body: some View {
        let eigene: Color? = gewaehlt.istEigene ? gewaehlt.farbe : nil
        ZStack {
            Circle().fill(AngularGradient(
                colors: [.red, .orange, .yellow, .green, .cyan, .blue, .purple, .red], center: .center))
            Circle()
                .fill(eigene ?? Color(uiColor: .secondarySystemGroupedBackground))
                .padding(5)
            Image(systemName: "plus")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(eigene == nil ? AnyShapeStyle(.primary) : AnyShapeStyle(gewaehlt.schrift))
        }
    }
}

/// Der Farbwähler des Systems (`UIColorPickerViewController`) ohne Deckkraft; jede Wahl, auch beim
/// Ziehen, geht sofort an `gewaehlt`.
private struct Farbwaehler: UIViewControllerRepresentable {
    let farbe: UIColor
    let gewaehlt: (Farbwert) -> Void

    func makeUIViewController(context: Context) -> UIColorPickerViewController {
        let waehler = UIColorPickerViewController()
        waehler.supportsAlpha = false
        waehler.selectedColor = farbe
        waehler.delegate = context.coordinator
        return waehler
    }

    func updateUIViewController(_ waehler: UIColorPickerViewController, context: Context) {
        context.coordinator.gewaehlt = gewaehlt
    }

    func makeCoordinator() -> Koordinator { Koordinator(gewaehlt: gewaehlt) }

    final class Koordinator: NSObject, UIColorPickerViewControllerDelegate {
        var gewaehlt: (Farbwert) -> Void

        init(gewaehlt: @escaping (Farbwert) -> Void) {
            self.gewaehlt = gewaehlt
        }

        func colorPickerViewController(_ waehler: UIColorPickerViewController, didSelect farbe: UIColor, continuously: Bool) {
            gewaehlt(Farbwert(farbe))
        }
    }
}
