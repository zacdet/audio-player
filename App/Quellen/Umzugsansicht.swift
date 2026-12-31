import Kern
import SwiftUI

/// Das Blatt zum Umzug (#115): erst die Frage, ob die vorhandenen Dateien mitkommen sollen, dann der
/// Fortschritt, am Ende das Ergebnis mit allem, was nicht verschoben werden konnte.
struct Umzugsansicht: View {
    let umzug: Umzug
    let speicherort: Speicherort
    @State private var prueft = false

    var body: some View {
        Group {
            if let fortschritt = umzug.fortschritt {
                laeuft(fortschritt)
            } else if let ergebnis = umzug.ergebnis {
                fertig(ergebnis)
            } else if let angebot = umzug.angebot {
                frage(angebot)
            } else {
                fertig(Umzug.Ergebnis())
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.hidden)
        // Deckend: Sonst hebt sich der Grund hinter den Knöpfen vom durchscheinenden Blatt ab.
        .presentationBackground(Color(.systemBackground))
        .interactiveDismissDisabled(umzug.laeuft)
    }

    static func dateien(_ anzahl: Int) -> String { anzahl == 1 ? "1 Datei" : "\(anzahl) Dateien" }

    /// Wo die Dateien hinsollen, als Antwort auf „wo?“.
    private var amZiel: String {
        switch speicherort.zustand {
        case .standard: "im Standardordner"
        case let .eigener(name), let .nichtErreichbar(name): "in „\(name)“"
        }
    }

    // MARK: - Frage

    private func frage(_ angebot: Umzug.Angebot) -> some View {
        Blatt(symbol: "folder", titel: angebot.unterbrochen ? "Weiter verschieben?" : "Dateien mitnehmen?") {
            if angebot.unterbrochen {
                Text("Lauscher wurde beendet, bevor alles verschoben war. Es ist nichts verloren gegangen.")
            }
            Text("\(Self.dateien(angebot.anzahl)) (\(angebot.bytes.formatted(.byteCount(style: .file)))) \(angebot.anzahl == 1 ? "liegt" : "liegen") noch am alten Ort: \(angebot.orte.formatted(.list(type: .and))). In der Bibliothek erscheint nur, was \(amZiel) liegt.")
            if angebot.fehlenderPlatz > 0 {
                Text("Zum Verschieben ist zu wenig Speicher frei. Mach auf dem iPhone noch mindestens \(angebot.fehlenderPlatz.formatted(.byteCount(style: .file))) frei.")
                    .foregroundStyle(.primary)
            }
        } knoepfe: {
            if angebot.fehlenderPlatz > 0 {
                Hauptknopf("Erneut prüfen") {
                    Task {
                        prueft = true
                        await umzug.suchen()
                        prueft = false
                    }
                }
                .disabled(prueft)
            } else {
                Hauptknopf("Verschieben", action: starten)
            }
            Nebenknopf("Nicht jetzt") { umzug.fragt = false }
        }
    }

    // MARK: - Fortschritt

    private func laeuft(_ fortschritt: Umzug.Fortschritt) -> some View {
        Blatt(symbol: "folder", titel: "Dateien werden verschoben") {
            VStack(spacing: 8) {
                if fortschritt.gesamt > 0 {
                    ProgressView(value: fortschritt.anteil)
                    Text("\(fortschritt.erledigt) von \(Self.dateien(fortschritt.gesamt))")
                        .monospacedDigit()
                } else {
                    ProgressView()
                }
            }
            .accessibilityElement(children: .combine)
            Text("Lass Lauscher offen, bis alles verschoben ist.")
        } knoepfe: {
            Nebenknopf("Anhalten", action: umzug.anhalten)
        }
    }

    // MARK: - Ergebnis

    @ViewBuilder
    private func fertig(_ ergebnis: Umzug.Ergebnis) -> some View {
        let vollstaendig = ergebnis.offen.isEmpty && ergebnis.abbruch == nil
        Blatt(
            symbol: vollstaendig ? "checkmark.circle" : "exclamationmark.circle",
            titel: vollstaendig ? "Alles verschoben" : "Noch nicht alles verschoben"
        ) {
            if ergebnis.verschoben > 0 {
                Text("\(Self.dateien(ergebnis.verschoben)) \(ergebnis.verschoben == 1 ? "liegt" : "liegen") jetzt \(amZiel).")
            } else if vollstaendig {
                Text("Am alten Ort liegt nichts mehr.")
            }
            if let abbruch = ergebnis.abbruch {
                Text(Self.erklaerung(abbruch))
                if ergebnis.uebrig > 0 {
                    Text("\(Self.dateien(ergebnis.uebrig)) \(ergebnis.uebrig == 1 ? "liegt" : "liegen") noch am alten Ort. Es ist nichts verloren gegangen.")
                }
            }
            if !ergebnis.offen.isEmpty { liegengeblieben(ergebnis.offen) }
            if !vollstaendig {
                Text("Weitermachen kannst du auch später in den Einstellungen unter „Speicherort“.")
            }
        } knoepfe: {
            if vollstaendig {
                Hauptknopf("Fertig") { umzug.fragt = false }
            } else {
                Hauptknopf(ergebnis.abbruch == .angehalten ? "Weiter verschieben" : "Erneut versuchen", action: starten)
                Nebenknopf("Später") { umzug.fragt = false }
            }
        }
    }

    /// Je Grund ein Absatz mit den Namen darunter.
    private func liegengeblieben(_ offen: [Umzug.Offen]) -> some View {
        let gruende: [Umzug.Grund] = [.nameVergeben, .nichtKopiert, .nichtGeloescht, .nichtLesbar]
        return VStack(alignment: .leading, spacing: 16) {
            ForEach(gruende.filter { grund in offen.contains { $0.grund == grund } }, id: \.self) { grund in
                VStack(alignment: .leading, spacing: 6) {
                    Text(Self.erklaerung(grund))
                    LazyVStack(alignment: .leading, spacing: 4) {
                        ForEach(Array(offen.filter { $0.grund == grund }.enumerated()), id: \.offset) { _, datei in
                            Text("\(datei.name) (\(datei.ordner))")
                                .foregroundStyle(.primary)
                        }
                    }
                }
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private static func erklaerung(_ abbruch: Umzug.Abbruch) -> String {
        switch abbruch {
        case .angehalten: "Du hast das Verschieben angehalten."
        case .platzVoll: "Der Speicher des iPhones ist voll. Mach etwas Platz frei und versuche es noch einmal."
        case .ordnerNichtErreichbar: "Einer der Ordner ist gerade nicht erreichbar. Vielleicht wurde er verschoben oder gelöscht."
        }
    }

    private static func erklaerung(_ grund: Umzug.Grund) -> String {
        switch grund {
        case .nameVergeben: "Am neuen Ort gibt es schon eine andere Datei mit diesem Namen. Sieh in der Dateien-App nach, welche du behalten willst:"
        case .nichtKopiert: "Ließ sich nicht kopieren und liegt noch am alten Ort:"
        case .nichtGeloescht: "Ist am neuen Ort angekommen, ließ sich am alten aber nicht löschen:"
        case .nichtLesbar: "Ließ sich nicht öffnen und liegt noch am alten Ort:"
        }
    }

    private func starten() {
        Task { await umzug.starten() }
    }
}

/// Symbol, Titel und Text oben, die Knöpfe fest unten; langer Text lässt sich rollen.
private struct Blatt<Inhalt: View, Knoepfe: View>: View {
    let symbol: String
    let titel: String
    @ViewBuilder let inhalt: Inhalt
    @ViewBuilder let knoepfe: Knoepfe

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Image(systemName: symbol)
                    .font(.largeTitle)
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
                Text(titel)
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                inhalt
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 24)
            .padding(.top, 32)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 8) { knoepfe }
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
                .background(Color(.systemBackground))
        }
    }
}

private struct Hauptknopf: View {
    let titel: String
    let action: () -> Void

    init(_ titel: String, action: @escaping () -> Void) {
        self.titel = titel
        self.action = action
    }

    var body: some View {
        Button(action: action) { Text(titel).frame(maxWidth: .infinity) }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
    }
}

private struct Nebenknopf: View {
    let titel: String
    let action: () -> Void

    init(_ titel: String, action: @escaping () -> Void) {
        self.titel = titel
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(titel)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(.rect)
        }
    }
}

extension View {
    /// Zeigt das Blatt zum Umzug über dieser Ansicht. Es hängt an der Hauptansicht und an den
    /// Einstellungen, denn zeigen kann es nur, was gerade oben liegt; `frei` sagt, ob das hier ist.
    func umzugsblatt(_ umzug: Umzug, speicherort: Speicherort, frei: Bool = true) -> some View {
        sheet(isPresented: Binding(get: { umzug.fragt && frei }, set: { if !$0, frei, !umzug.laeuft { umzug.fragt = false } })) {
            Umzugsansicht(umzug: umzug, speicherort: speicherort)
        }
    }

    /// Hält das iPhone wach, solange ein Umzug läuft, und lässt ihn nach dem Verlassen der App
    /// weiterlaufen, so lange iOS es erlaubt. Danach ruht er bis zur Rückkehr.
    func umzugswache(_ umzug: Umzug) -> some View {
        modifier(Umzugswache(umzug: umzug))
    }
}

private struct Umzugswache: ViewModifier {
    let umzug: Umzug
    @State private var hintergrund = UIBackgroundTaskIdentifier.invalid

    func body(content: Content) -> some View {
        content.onChange(of: umzug.laeuft) { _, laeuft in
            UIApplication.shared.isIdleTimerDisabled = laeuft
            beenden()
            if laeuft { hintergrund = UIApplication.shared.beginBackgroundTask(withName: "Umzug", expirationHandler: beenden) }
        }
    }

    private func beenden() {
        guard hintergrund != .invalid else { return }
        UIApplication.shared.endBackgroundTask(hintergrund)
        hintergrund = .invalid
    }
}
