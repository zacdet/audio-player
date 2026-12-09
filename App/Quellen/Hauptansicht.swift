import Kern
import SwiftUI

/// Oben steht der aktive Modus als Titel („Musik ⇄“); ein Tipp darauf wechselt zum anderen Modus.
struct Hauptansicht: View {
    let steuerung: Abspielsteuerung

    @State private var modus: Modus = .musik
    @State private var buecher: [Buch] = []
    @State private var musik: Musikbibliothek = .leer
    @State private var playerOffen = false
    @Environment(\.scenePhase) private var phase

    var body: some View {
        NavigationStack {
            inhalt
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .principal) {
                        ModusUmschalter(modus: $modus)
                    }
                }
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
        switch modus {
        case .hoerbuecher:
            Hoerbuchliste(buecher: buecher, steuerung: steuerung) { buch in
                steuerung.abspielen(buch)
                playerOffen = true
            }
        case .musik:
            Musikansicht(musik: musik, steuerung: steuerung) { titel, stelle in
                steuerung.abspielen(titel, ab: stelle)
                playerOffen = true
            } zufaellig: { titel in
                steuerung.zufaelligAbspielen(titel)
                playerOffen = true
            }
        }
    }

    private func einlesen(_ modus: Modus) async {
        let ordner = Quellordner.url(für: modus, in: .documentsDirectory)
        do {
            switch modus {
            case .hoerbuecher: buecher = try await Bibliothek.buecher(in: ordner)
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
