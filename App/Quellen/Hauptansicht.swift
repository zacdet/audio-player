import Kern
import SwiftUI

/// Oben steht der aktive Modus als Titel („Musik ⇄“); ein Tipp darauf wechselt zum anderen Modus.
struct Hauptansicht: View {
    let steuerung: Abspielsteuerung

    @State private var modus: Modus = .musik
    @State private var buecher: [Buch] = []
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
            HoerbuchPlayer(steuerung: steuerung)
        }
        // Beim Öffnen, bei jeder Rückkehr in die App und beim Wechsel in den Modus: neue und
        // gelöschte Dateien erkennen.
        .task(id: Einlesegrund(phase: phase, modus: modus)) {
            guard phase == .active, modus == .hoerbuecher else { return }
            await einlesen()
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
            ContentUnavailableView(
                "Noch nichts da",
                systemImage: "music.note",
                description: Text("Lege Dateien in der Dateien-App in den Ordner „Musik“.")
            )
        }
    }

    private func einlesen() async {
        let ordner = Quellordner.url(für: .hoerbuecher, in: .documentsDirectory)
        do {
            buecher = try await Bibliothek.buecher(in: ordner)
        } catch {
            print("Hörbücher konnten nicht eingelesen werden: \(error)")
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
    func laden(_ url: URL, ab position: TimeInterval) {}
    func abspielen() {}
    func pausieren() {}
    func spulen(zu position: TimeInterval) {}
    func setzeTempo(_ tempo: Double) {}
}
