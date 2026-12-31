import Kern
import SwiftUI
import UniformTypeIdentifiers

/// Oben steht der aktive Modus als Titel („Musik ⇄“); ein Tipp darauf wechselt zum anderen Modus,
/// ohne die Wiedergabe anzuhalten. Links das Zahnrad für die Einstellungen, rechts „+“ für den Import,
/// unten der Mini-Player. Die Suche im aktiven Modus öffnet die Lupe oben, die es auf jeder Ansicht
/// gibt (`mitLupe`), oder die VoiceOver-Aktion „Suchen“; ein Suchfeld steht nur da, solange gesucht wird. An die
/// App geteilte Dateien („Öffnen in“) landen in derselben Abfrage „Musik oder Hörbuch?“ wie die über
/// „+“ gewählten.
struct Hauptansicht: View {
    let steuerung: Abspielsteuerung
    let speicherort: Speicherort
    let umzug: Umzug

    @State private var buecher: [Buch] = []
    @State private var musik: Musikbibliothek = .leer
    /// Modi, deren Bibliothek schon einmal da war (aus dem Einlesestand oder eingelesen). Bis dahin
    /// dreht sich ein Rad, statt dass „Noch nichts da“ aufblitzt.
    @State private var eingelesen: Set<Modus> = []
    @State private var playerOffen = false
    /// Das Suchfeld ist aktiv; dann zeigt die Startansicht die Treffer statt der Liste.
    @State private var sucht = false
    /// Das Suchfeld steht oben; nur von der Lupe bis „Abbrechen“, sonst gibt es keins (#92).
    @State private var suchfeldDa = false
    @State private var suchbegriff = ""
    @State private var einstellungenOffen = false
    @State private var dateiwahlOffen = false
    /// Wird sofort gesetzt, damit weitere geteilte Dateien angehängt werden; gezeigt wird die
    /// Abfrage über `abfrageOffen`, gegebenenfalls erst nach dem Schließen von Player und Einstellungen.
    @State private var importauftrag: Importauftrag?
    @State private var abfrageOffen = false
    @State private var importfehler: [String] = []
    /// Import gewünscht, aber der eigene Ordner ist nicht erreichbar.
    @State private var importOhneOrdner = false
    /// Ob das Blatt zum Umzug hier erscheinen kann.
    @State private var umzugsblattFrei = false
    /// Zählt abgeschlossene Importe; jede Änderung liest die Bibliothek sofort neu ein.
    @State private var importe = 0
    @State private var miniPlayerHoehe: CGFloat = 0
    /// Was im Stack über der Liste liegt; „Gehe zu Künstler“ aus dem Player ersetzt ihn.
    @State private var pfad = NavigationPath()
    @AppStorage(Linkshaender.schluessel) private var linkshaender = false
    @Environment(\.scenePhase) private var phase

    private var modus: Modus { steuerung.aktiverModus }

    /// Solange gesucht wird, macht der Mini-Player Platz: iOS setzt das Suchfeld auch nach unten, dort
    /// läge er darüber (#96). In einem geöffneten Treffer ist er wieder da.
    private var suchfeldFrei: Bool { suchfeldDa && pfad.isEmpty }

    /// Bei nicht erreichbarem Ordner nur, solange noch etwas läuft; sonst führte er zu fehlenden Dateien.
    private var miniPlayerDa: Bool { !suchfeldFrei && (speicherort.erreichbar || steuerung.spielt) }

    /// Einstellungen, Player oder Importabfrage liegen über dieser Ansicht oder kommen gleich.
    private var verdeckt: Bool { einstellungenOffen || playerOffen || importauftrag != nil || abfrageOffen }

    /// Die eingelesenen Bücher mit deinen heutigen Korrekturen; folgt jeder Korrektur sofort.
    private var korrigierteBuecher: [Buch] { steuerung.daten.korrigiert(buecher) }

    var body: some View {
        NavigationStack(path: $pfad) {
            inhalt
                .platzFuerMiniPlayer()
                .mitLupe()
                // An der Startansicht, nicht am Stack: Album, Serie usw. bekommen keine eigene Suche.
                // Das Feld gibt es nur, solange gesucht wird; geöffnet wird es über die Lupe.
                .modifier(Suchfeld(
                    da: suchfeldDa, text: $suchbegriff, aktiv: $sucht,
                    prompt: modus == .musik ? "Titel, Künstler, Album" : "Titel, Autor, Serie"
                ))
                // „Abbrechen“ im Feld: Feld wieder weg.
                .onChange(of: sucht) { _, jetzt in
                    if !jetzt { suchfeldDa = false }
                }
                // Hier an der Wurzel, nicht in Musik- oder Suchansicht: So gibt es die Ziele auch im
                // Moment, in dem „Gehe zu Künstler“ aus dem Hörbuch-Modus in den Musik-Modus wechselt.
                .navigationDestination(for: Album.self) { album in
                    Albumansicht(
                        album: album, musik: musik, steuerung: steuerung, abspielen: titelAbspielen, zufaellig: zufaelligAbspielen
                    )
                    .platzFuerMiniPlayer()
                    .mitLupe()
                }
                .navigationDestination(for: Kuenstler.self) { kuenstler in
                    Kuenstleransicht(kuenstler: kuenstler, musik: musik, daten: steuerung.daten)
                        .platzFuerMiniPlayer()
                        .mitLupe()
                }
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .principal) {
                        ModusUmschalter(modus: Binding(get: { modus }, set: steuerung.wechsleModus(zu:)))
                            // Die Suche ohne Wischgeste: VoiceOver-Aktion am Element, das oben immer da ist.
                            .accessibilityAction(named: "Suchen") { sucheOeffnen() }
                    }
                    // Für Linkshänder getauscht: „+“ links, Zahnrad rechts.
                    ToolbarItem(placement: .daumen(!linkshaender)) {
                        Button {
                            einstellungenOffen = true
                        } label: {
                            Image(systemName: "gearshape")
                        }
                        .accessibilityLabel("Einstellungen")
                    }
                    ToolbarItem(placement: .daumen(linkshaender)) {
                        Button {
                            if !speicherort.erreichbar { importOhneOrdner = true } else { dateiwahlOffen = true }
                        } label: {
                            Image(systemName: "plus")
                        }
                        .accessibilityLabel("Importieren")
                    }
                }
        }
        .environment(\.suchen, sucheOeffnen)
        .environment(\.linkshaender, linkshaender)
        // „Gehe zu Künstler“ und „Gehe zu Album“ aus dem Kontextmenü eines Titels: darüberlegen.
        .environment(\.geheZu, GeheZu(musik: musik, kuenstler: { pfad.append($0) }, album: { pfad.append($0) }))
        // Umbenennen, „Autor ändern…“ und „Zur Serie hinzufügen…“ aus dem „…“-Menü der Bücher, auch in Serie und Suche.
        .buchaktionen(steuerung: steuerung, buecher: korrigierteBuecher)
        // „Löschen“ aus den Kontextmenüs von Büchern, Titeln und Alben, auch in Serie, Album und Suche.
        .loeschaktionen(steuerung: steuerung, buecher: buecher, musik: musik, geloescht: geloeschteAusblenden)
        .environment(\.miniPlayerHoehe, steuerung.miniPlayer == nil || !miniPlayerDa ? 0 : miniPlayerHoehe)
        // Liegt über dem Stack; den Platz darunter halten die Ansichten selbst frei (`platzFuerMiniPlayer`).
        .overlay(alignment: .bottom) {
            if let mini = steuerung.miniPlayer, miniPlayerDa {
                MiniPlayerLeiste(mini: mini, steuerung: steuerung) {
                    steuerung.laden(mini.inhalt)
                    playerOffen = true
                }
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { miniPlayerHoehe = $0 }
            }
        }
        .sheet(isPresented: $einstellungenOffen) {
            Einstellungen(steuerung: steuerung, speicherort: speicherort, umzug: umzug, neuEinlesen: allesNeuEinlesen)
        }
        .umzugsblatt(umzug, speicherort: speicherort) { umzugsblattFrei && !verdeckt }
        .task(id: verdeckt) {
            // Erst wenn das andere ganz zu ist, ließe sich das Blatt zeigen; vorher verschluckt iOS es.
            umzugsblattFrei = false
            guard !verdeckt, (try? await Task.sleep(for: Self.schliessdauer)) != nil else { return }
            umzugsblattFrei = true
        }
        .umzugswache(umzug)
        .task { await umzug.beimStart() }
        .fileImporter(isPresented: $dateiwahlOffen, allowedContentTypes: [.audio], allowsMultipleSelection: true) { auswahl in
            if case .success(let dateien) = auswahl, !dateien.isEmpty { importAnfragen(dateien) }
        }
        .sheet(isPresented: $abfrageOffen, onDismiss: abfrageGeschlossen) {
            if let auftrag = importauftrag {
                Importabfrage(auftrag: auftrag) { modus in
                    importauftrag = nil
                    Task { await importieren(auftrag, nach: modus) }
                }
                // Kommen Dateien hinzu, neu aufbauen, damit die Vorauswahl alle Dateien berücksichtigt.
                .id(auftrag.dateien)
            }
        }
        .alert(
            importfehler.count == 1 ? "Datei nicht importiert" : "\(importfehler.count) Dateien nicht importiert",
            isPresented: Binding(get: { !importfehler.isEmpty }, set: { if !$0 { importfehler = [] } })
        ) {
            Button("OK") { importfehler = [] }
        } message: {
            Text(importfehler.joined(separator: "\n"))
        }
        .alert("Ordner nicht erreichbar", isPresented: $importOhneOrdner) {
            Button("OK") {}
        } message: {
            Text("Lauscher findet deinen Ordner gerade nicht und kann nichts importieren. Wähle den Ordner neu und versuche es dann noch einmal. Geteilte Dateien findest du in der Dateien-App unter „Lauscher“ im Ordner „Inbox“.")
        }
        // An die App geteilt oder in der Dateien-App mit „Öffnen in“ gewählt.
        .onOpenURL { url in
            guard url.isFileURL else { return }
            importAnfragen([url])
        }
        #if DEBUG
        // Nur für die Bildschirmprüfung im Simulator, dessen Dateiauswahl und Teilen sich nicht
        // fernsteuern lassen: `-importDatei <Pfad im Dokumente-Ordner>` öffnet die Abfrage für diese
        // Datei, mit `-importBestaetigen YES` wird sie gleich mit der Vorauswahl bestätigt.
        .task {
            guard !Self.startimportErledigt, let name = UserDefaults.standard.string(forKey: "importDatei") else { return }
            Self.startimportErledigt = true
            let datei = URL.documentsDirectory.appendingPathComponent(name)
            if UserDefaults.standard.bool(forKey: "importBestaetigen") {
                await importieren(Importauftrag(dateien: [datei]), nach: Import.vorauswahl(für: [datei]))
            } else {
                importAnfragen([datei])
            }
        }
        #endif
        .fullScreenCover(isPresented: $playerOffen) {
            switch steuerung.modus {
            case .musik: MusikPlayer(steuerung: steuerung, musik: musik, zuKuenstler: kuenstlerAusPlayer, zuAlbum: albumAusPlayer)
            case .hoerbuecher, nil: HoerbuchPlayer(steuerung: steuerung, buecher: korrigierteBuecher)
            }
        }
        // Beim Öffnen, bei jeder Rückkehr in die App und beim Wechsel in den Modus: neue, geänderte
        // und gelöschte Dateien erkennen. Ohne Änderung kostet das nur die Liste der Dateien.
        .task(id: Einlesegrund(phase: phase, modus: modus, importe: importe, umzuege: umzug.laeufe, wechsel: speicherort.wechsel, erreichbar: speicherort.erreichbar)) {
            guard phase == .active else { return }
            speicherort.pruefen()
            await einlesen(modus)
        }
        // Die Dateien liegen woanders: nichts stehen lassen, was auf den bisherigen Ort zeigt.
        .onChange(of: speicherort.wechsel) {
            steuerung.allesEntladen()
            playerOffen = false
            pfad = NavigationPath()
            sucheBeenden()
            buecher = []
            musik = .leer
            eingelesen = []
        }
        // Aus iCloud kam ein neuer Stand (#116): etwa das zuletzt gehörte Buch nach einer Neuinstallation.
        .onChange(of: steuerung.daten.abgleiche) { zeige(buecher) }
        // Der Hinweis steht an der Wurzel; Album, Serie oder Suche lägen sonst darüber.
        .onChange(of: speicherort.erreichbar) { _, erreichbar in
            guard !erreichbar else { return }
            pfad = NavigationPath()
            sucheBeenden()
        }
    }

    @ViewBuilder
    private var inhalt: some View {
        if case let .nichtErreichbar(name) = speicherort.zustand {
            OrdnerFehltHinweis(name: name, speicherort: speicherort, umzug: umzug)
        } else if sucht {
            Suchansicht(
                suchbegriff: suchbegriff, modus: modus, buecher: korrigierteBuecher, musik: musik, steuerung: steuerung,
                abspielenBuch: buchAbspielen, abspielenTitel: titelAbspielen, zufaellig: zufaelligAbspielen
            )
        } else if !eingelesen.contains(modus) {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityLabel("\(modus.bezeichnung) werden eingelesen")
        } else {
            switch modus {
            case .hoerbuecher:
                Hoerbuchliste(buecher: korrigierteBuecher, steuerung: steuerung, abspielen: buchAbspielen)
            case .musik:
                Musikansicht(musik: musik, steuerung: steuerung, abspielen: titelAbspielen, zufaellig: zufaelligAbspielen)
            }
        }
    }

    private func buchAbspielen(_ buch: Buch) {
        steuerung.abspielen(buch)
        playerOffen = true
    }

    /// `stelle` nil: von vorn, ohne gewählten Titel („Abspielen“); abgelehnte Titel werden übersprungen.
    private func titelAbspielen(_ titel: [Titel], ab stelle: Int?) {
        steuerung.abspielen(titel, ab: stelle)
        playerOffen = true
    }

    private func zufaelligAbspielen(_ titel: [Titel]) {
        steuerung.zufaelligAbspielen(titel)
        playerOffen = true
    }

    /// Tipp auf den Künstlernamen im Player: Player zu, in den Musik-Modus (die Wiedergabe läuft weiter)
    /// und den Künstler direkt über die Liste legen, statt über das, was im Stack lag.
    private func kuenstlerAusPlayer(_ kuenstler: Kuenstler) {
        playerOffen = false
        sucheBeenden()
        steuerung.wechsleModus(zu: .musik)
        pfad = NavigationPath([kuenstler])
    }

    /// Tipp auf das Album oben im Player: wie beim Künstler, nur mit dem Album.
    private func albumAusPlayer(_ album: Album) {
        playerOffen = false
        sucheBeenden()
        steuerung.wechsleModus(zu: .musik)
        pfad = NavigationPath([album])
    }

    /// Die Lupe: zurück an den Anfang, dann das Suchfeld mit Tastatur. Liegt etwas im Stack, erst
    /// nach dem Zurückgehen, sonst erscheint das Feld nicht.
    private func sucheOeffnen() {
        let zurueck = !pfad.isEmpty
        pfad = NavigationPath()
        Task {
            if zurueck { try? await Task.sleep(for: .milliseconds(450)) }
            // Erst das Feld einsetzen, im nächsten Durchlauf aktivieren; sonst bekommt es keine Tastatur.
            suchfeldDa = true
            try? await Task.sleep(for: .milliseconds(50))
            sucht = true
        }
    }

    /// Wie „Abbrechen“ im Suchfeld: zurück zur Liste, der Suchbegriff ist weg.
    private func sucheBeenden() {
        sucht = false
        suchfeldDa = false
        suchbegriff = ""
    }

    /// Öffnet die Abfrage „Musik oder Hörbuch?“. Kommen weitere Dateien, solange sie offen ist (mehrere
    /// Dateien geteilt), werden sie angehängt. Player und Einstellungen gehen zu, sonst erschiene die
    /// Abfrage nicht.
    ///
    /// Ist der eigene Ordner nicht erreichbar, kommt statt der Abfrage ein Hinweis; Geteiltes bleibt
    /// im Eingang, es könnte die einzige Kopie sein.
    private func importAnfragen(_ dateien: [URL]) {
        if importauftrag != nil {
            importauftrag?.dateien.append(contentsOf: dateien)
            return
        }
        speicherort.pruefen()
        let moeglich = speicherort.erreichbar
        if moeglich { importauftrag = Importauftrag(dateien: dateien) }
        let verdeckt = playerOffen || einstellungenOffen || umzug.fragt
        playerOffen = false
        einstellungenOffen = false
        Task {
            // Erst wenn Player, Einstellungen bzw. das Blatt zum Umzug zu sind, lässt sich die Abfrage zeigen.
            if verdeckt { try? await Task.sleep(for: Self.schliessdauer) }
            if moeglich { abfrageOffen = true } else { importOhneOrdner = true }
        }
    }

    /// Ungefähr die Dauer, in der ein Blatt bzw. der Player zugeht.
    static let schliessdauer = Duration.milliseconds(600)

    /// Abgebrochen (bestätigt wurde vorher schon `importauftrag` geleert): Geteiltes aus dem Eingang
    /// entfernen, damit es nicht in der Dateien-App liegen bleibt.
    private func abfrageGeschlossen() {
        guard let auftrag = importauftrag else { return }
        importauftrag = nil
        Import.verwerfen(auftrag.dateien, dokumente: speicherort.dokumente)
    }

    /// Kopiert in den gewählten Quellordner, wechselt in dessen Modus und liest ihn sofort neu ein.
    private func importieren(_ auftrag: Importauftrag, nach ziel: Modus) async {
        guard let basis = speicherort.basis else {
            // Erst wenn die Abfrage zu ist, lässt sich der Hinweis zeigen.
            try? await Task.sleep(for: Self.schliessdauer)
            importOhneOrdner = true
            return
        }
        let fehlgeschlagen = await auftrag.ausfuehren(nach: ziel, in: basis, dokumente: speicherort.dokumente)
        importfehler = fehlgeschlagen
        // Nur wenn etwas angekommen ist, in dessen Modus wechseln.
        if fehlgeschlagen.count < auftrag.dateien.count {
            steuerung.wechsleModus(zu: ziel)
            sucheBeenden()
        }
        importe += 1
    }

    /// Nimmt Bücher und Titel, deren Datei fehlt, sofort aus der Bibliothek, ohne auf das nächste
    /// Einlesen zu warten.
    private func geloeschteAusblenden() {
        // Fehlt der ganze Ordner, ist nichts gelöscht; dann steht der Hinweis da.
        speicherort.pruefen()
        guard speicherort.erreichbar else { return }
        let gibt = { (url: URL) in FileManager.default.fileExists(atPath: url.path) }
        buecher.removeAll { !gibt($0.url) }
        musik = Musikbibliothek(titel: musik.titel.filter { gibt($0.url) })
    }

    /// „Bibliothek neu einlesen“ in den Einstellungen: beide Quellordner, nicht nur der aktive Modus,
    /// und jede Datei, auch wenn der Einlesestand sie schon kennt.
    private func allesNeuEinlesen() async -> String {
        speicherort.pruefen()
        guard speicherort.erreichbar else { return "Der Ordner ist nicht erreichbar." }
        await einlesen(.hoerbuecher, allesNeu: true)
        await einlesen(.musik, allesNeu: true)
        let buchzahl = buecher.count == 1 ? "1 Buch" : "\(buecher.count) Bücher"
        let titelzahl = musik.titel.count == 1 ? "1 Titel" : "\(musik.titel.count) Titel"
        return "Eingelesen: \(buchzahl), \(titelzahl)"
    }

    /// Zeigt zuerst den Einlesestand vom letzten Mal, falls noch nichts da ist, und gleicht dann mit
    /// dem Quellordner ab: Geöffnet werden nur neue und geänderte Dateien (#83).
    private func einlesen(_ modus: Modus, allesNeu: Bool = false) async {
        guard let ordner = try? speicherort.quellordner(für: modus) else { return }
        let stand = speicherort.einlesestand(für: modus)
        // Wurde inzwischen ein anderer Ordner gewählt, gehört das Gelesene nicht mehr hierher.
        let wechsel = speicherort.wechsel
        var gilt: Bool { speicherort.wechsel == wechsel }
        do {
            switch modus {
            case .hoerbuecher:
                if buecher.isEmpty, let gemerkt = await Bibliothek.gemerkteBuecher(in: ordner, stand: stand), gilt {
                    zeige(gemerkt)
                    eingelesen.insert(modus)
                }
                let abgeglichen = try await Bibliothek.buecher(in: ordner, stand: stand, allesNeu: allesNeu).inhalt
                guard gilt else { return }
                zeige(abgeglichen)
            case .musik:
                if musik.titel.isEmpty, let gemerkt = await Bibliothek.gemerkteMusik(in: ordner, stand: stand), gilt {
                    musik = gemerkt
                    eingelesen.insert(modus)
                }
                let abgeglichen = try await Bibliothek.musik(in: ordner, stand: stand, allesNeu: allesNeu).inhalt
                guard gilt else { return }
                if abgeglichen != musik { musik = abgeglichen }
            }
            eingelesen.insert(modus)
        } catch is CancellationError {
            // Die App wurde verlassen oder der Modus gewechselt; das nächste Einlesen macht weiter.
        } catch is OrdnerNichtErreichbar where gilt {
            // Was gemerkt oder schon zu sehen ist, bleibt; ist der Ordner wirklich weg, kommt der Hinweis.
            speicherort.pruefen()
            eingelesen.insert(modus)
        } catch {
            guard gilt else { return }
            eingelesen.insert(modus)
            print("\(modus.bezeichnung) konnten nicht eingelesen werden: \(error)")
        }
    }

    private func zeige(_ neu: [Buch]) {
        if neu != buecher { buecher = neu }
        steuerung.vereinigeFruehere(aus: buecher)
        // Nach einem Neustart zeigt der Mini-Player das zuletzt gehörte Buch.
        if let weiter = steuerung.daten.weiterhoeren(aus: buecher) {
            steuerung.zuletztGespielt(steuerung.daten.korrigiert(weiter))
        }
    }
}

#if DEBUG
extension Hauptansicht {
    /// Das Startargument `-importDatei` wirkt einmal je App-Start.
    @MainActor static var startimportErledigt = false
}
#endif

private struct Einlesegrund: Equatable {
    let phase: ScenePhase
    let modus: Modus
    let importe: Int
    let umzuege: Int
    let wechsel: Int
    let erreichbar: Bool
}

struct ModusUmschalter: View {
    @Binding var modus: Modus

    var body: some View {
        Button {
            modus = modus == .musik ? .hoerbuecher : .musik
        } label: {
            HStack(spacing: 4) {
                Text(modus.bezeichnung)
                    .font(.headline)
                // Wechsel, kein Menü: Doppelpfeil statt Dropdown-Pfeil.
                Image(systemName: "arrow.left.arrow.right")
                    .font(.caption.weight(.semibold))
            }
            .foregroundStyle(.primary)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(.rect)
        }
        // In der Leiste wächst die Schrift wie bei den Titeln des Systems nicht unbegrenzt mit;
        // langes Drücken zeigt den Modus dann groß.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityShowsLargeContentViewer {
            Label(modus.bezeichnung, systemImage: "arrow.left.arrow.right")
        }
        .accessibilityLabel("Modus: \(modus.bezeichnung)")
        .accessibilityHint("Wechselt zwischen Musik und Hörbüchern")
    }
}

#Preview("Hell") {
    Hauptansicht(steuerung: .vorschau(), speicherort: .vorschau(), umzug: Umzug(speicherort: .vorschau()))
}

#Preview("Dunkel") {
    Hauptansicht(steuerung: .vorschau(), speicherort: .vorschau(), umzug: Umzug(speicherort: .vorschau()))
        .preferredColorScheme(.dark)
}

extension Abspielsteuerung {
    /// Spielt nichts und merkt nichts; nur für Vorschauen.
    static func vorschau() -> Abspielsteuerung {
        Abspielsteuerung(engine: VorschauEngine(), daten: Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher()))
    }
}

extension Speicherort {
    /// Ein leerer Ordner im temporären Verzeichnis; nur für Vorschauen.
    static func vorschau() -> Speicherort {
        let ordner = URL.temporaryDirectory.appendingPathComponent("Vorschau", isDirectory: true)
        return Speicherort(dokumente: ordner, speicher: ordner)
    }
}

private final class VorschauEngine: AudioEngine {
    var beiFortschritt: ((TimeInterval) -> Void)?
    var beiEnde: (() -> Void)?
    var beiAnhalten: (() -> Void)?
    var beiWechsel: (() -> Void)?
    func laden(_ url: URL, als modus: Modus, ab position: TimeInterval, ueberblenden: TimeInterval) {}
    func vormerken(_ url: URL?, ueberblenden: TimeInterval) {}
    func entladen() {}
    func abspielen() {}
    func pausieren() {}
    func spulen(zu position: TimeInterval) {}
    func setzeTempo(_ tempo: Double) {}
}

/// Das Suchfeld oben, nur wenn `da`. Ohne `searchable` gibt es auch kein Feld beim Herunterziehen.
private struct Suchfeld: ViewModifier {
    let da: Bool
    @Binding var text: String
    @Binding var aktiv: Bool
    let prompt: String

    func body(content: Content) -> some View {
        if da {
            content
                .searchable(text: $text, isPresented: $aktiv, placement: .navigationBarDrawer(displayMode: .always), prompt: prompt)
                .autocorrectionDisabled()
        } else {
            content
        }
    }
}
