import Kern
import SwiftUI

/// Oben steht der aktive Modus als Titel („Musik ⌄“); ein Tipp darauf wechselt den Modus.
struct Hauptansicht: View {
    @State private var modus: Modus = .musik

    var body: some View {
        NavigationStack {
            ContentUnavailableView(
                "Noch nichts da",
                systemImage: modus == .musik ? "music.note" : "books.vertical",
                description: Text("Lege Dateien in der Dateien-App in den Ordner „\(modus.name)“.")
            )
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    ModusUmschalter(modus: $modus)
                }
            }
        }
    }
}

struct ModusUmschalter: View {
    @Binding var modus: Modus

    var body: some View {
        Menu {
            Picker("Modus", selection: $modus) {
                ForEach(Modus.allCases, id: \.self) { modus in
                    Text(modus.name).tag(modus)
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text(modus.name)
                    .font(.headline)
                Image(systemName: "chevron.down")
                    .font(.caption.weight(.semibold))
            }
            .foregroundStyle(.primary)
        }
        .accessibilityLabel("Modus: \(modus.name)")
        .accessibilityHint("Wechselt zwischen Musik und Hörbüchern")
    }
}

#Preview("Hell") {
    Hauptansicht()
}

#Preview("Dunkel") {
    Hauptansicht().preferredColorScheme(.dark)
}
