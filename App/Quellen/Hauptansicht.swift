import Kern
import SwiftUI

/// Oben steht der aktive Modus als Titel („Musik ⌄“); ein Tipp darauf wechselt zum anderen Modus.
struct Hauptansicht: View {
    @State private var modus: Modus = .musik

    var body: some View {
        NavigationStack {
            ContentUnavailableView(
                "Noch nichts da",
                systemImage: symbol,
                description: Text("Lege Dateien in der Dateien-App in den Ordner „\(modus.bezeichnung)“.")
            )
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    ModusUmschalter(modus: $modus)
                }
            }
        }
    }

    private var symbol: String {
        switch modus {
        case .musik: "music.note"
        case .hoerbuecher: "books.vertical"
        }
    }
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
                Image(systemName: "chevron.down")
                    .font(.caption.weight(.semibold))
            }
            .foregroundStyle(.primary)
        }
        .accessibilityLabel("Modus: \(modus.bezeichnung)")
        .accessibilityHint("Wechselt zwischen Musik und Hörbüchern")
    }
}

#Preview("Hell") {
    Hauptansicht()
}

#Preview("Dunkel") {
    Hauptansicht().preferredColorScheme(.dark)
}
