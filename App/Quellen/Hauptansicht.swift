import Kern
import SwiftUI

/// Oben steht der aktive Modus als Titel („Musik ⇄“); ein Tipp darauf wechselt zum anderen Modus,
/// ohne die Wiedergabe anzuhalten. Links das Zahnrad für die Einstellungen, rechts die Lupe für die
/// Suche im aktiven Modus, unten der Mini-Player.
struct Hauptansicht: View {
    let steuerung: Abspielsteuerung

    @State private var buecher: [Buch] = []
    @State private var musik: Musikbibliothek = .leer
    @State private var playerOffen = false
    @State private var sucht = false
    @State private var einstellungenOffen = false
    @Environment(\.scenePhase) private var phase

    private var modus: Modus { steuerung.aktiverModus }

    var body: some View {
        NavigationStack {
            inhalt
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .principal) {
                        ModusUmschalter(modus: Binding(get: { modus }, set: steuerung.wechsleModus(zu:)))
                    }
                    ToolbarItem(placement: .topBarLeading) {
                        Button {
                            einstellungenOffen = true
                        } label: {
                            Image(systemName: "gearshape")
                        }
                        .accessibilityLabel("Einstellungen")
                    }
                    if !sucht {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button {
                                sucht = true
                            } label: {
                                Image(systemName: "magnifyingglass")
                            }
                            .accessibilityLabel("Suchen")
                        }
                    }
                }
        }
        .safeAreaInset(edge: .bottom) {
            if let mini = steuerung.miniPlayer {
                MiniPlayerLeiste(mini: mini, steuerung: steuerung) {
                    steuerung.laden(mini.inhalt)
                    playerOffen = true
                }
            }
        }
        .sheet(isPresented: $einstellungenOffen) {
            Einstellungen(daten: steuerung.daten)
        }
        .fullScreenCover(isPresented: $playerOffen) {
            switch steuerung.modus {
            case .musik: MusikPlayer(steuerung: steuerung)
            case .hoerbuecher, nil: HoerbuchPlayer(steuerung: steuerung)
            }
        }
        // Beim Öffnen, bei jeder Rückkehr in die App und beim Wechsel in den Modus: neue und
        // gelöschte Dateien erkennen.
        .task(id: Einlesegrund(phase: phase, modus: modus)) {
            guard phase == .active else { return }
            await einlesen(modus)
        }
    }

    @ViewBuilder
    private var inhalt: some View {
        if sucht {
            Suchansicht(
                modus: modus, buecher: buecher, musik: musik, steuerung: steuerung,
                abspielenBuch: buchAbspielen, abspielenTitel: titelAbspielen, zufaellig: zufaelligAbspielen
            ) {
                sucht = false
            }
        } else {
            switch modus {
            case .hoerbuecher:
                Hoerbuchliste(buecher: buecher, steuerung: steuerung, abspielen: buchAbspielen)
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

    private func einlesen(_ modus: Modus) async {
        let ordner = Quellordner.url(für: modus, in: .documentsDirectory)
        do {
            switch modus {
            case .hoerbuecher:
                buecher = try await Bibliothek.buecher(in: ordner)
                // Nach einem Neustart zeigt der Mini-Player das zuletzt gehörte Buch.
                if let weiter = steuerung.daten.weiterhoeren(aus: buecher) { steuerung.zuletztGespielt(weiter) }
            case .musik: musik = try await Bibliothek.musik(in: ordner)
            }
        } catch {
            print("\(modus.bezeichnung) konnten nicht eingelesen werden: \(error)")
        }
    }
}

private struct Einlesegrund: Equatable {
    let phase: ScenePhase
    let modus: Modus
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
        }
        .accessibilityLabel("Modus: \(modus.bezeichnung)")
        .accessibilityHint("Wechselt zwischen Musik und Hörbüchern")
    }
}

#Preview("Hell") {
    Hauptansicht(steuerung: .vorschau())
}

#Preview("Dunkel") {
    Hauptansicht(steuerung: .vorschau())
        .preferredColorScheme(.dark)
}

extension Abspielsteuerung {
    /// Spielt nichts und merkt nichts; nur für Vorschauen.
    static func vorschau() -> Abspielsteuerung {
        Abspielsteuerung(engine: VorschauEngine(), daten: Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher()))
    }
}

private final class VorschauEngine: AudioEngine {
    var beiFortschritt: ((TimeInterval) -> Void)?
    var beiEnde: (() -> Void)?
    var beiAnhalten: (() -> Void)?
    var beiWechsel: (() -> Void)?
    func laden(_ url: URL, ab position: TimeInterval) {}
    func vormerken(_ url: URL?) {}
    func abspielen() {}
    func pausieren() {}
    func spulen(zu position: TimeInterval) {}
    func setzeTempo(_ tempo: Double) {}
}
