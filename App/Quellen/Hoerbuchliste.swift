import Kern
import SwiftUI

/// Die Bücher im Quellordner `Hörbücher/`. Ein Tipp öffnet den Hörbuch-Player.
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
                    ForEach(buecher) { buch in
                        Button {
                            abspielen(buch)
                        } label: {
                            Zeile(buch: buch)
                        }
                        .disabled(!buch.abspielbar)
                    }
                } header: {
                    Text("Bibliothek")
                        .font(.caption.weight(.semibold))
                        .textCase(.uppercase)
                        .tracking(0.6)
                }
            }
            .listStyle(.plain)
        }
    }

    private struct Zeile: View {
        let buch: Buch

        var body: some View {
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

        private var unterzeile: String {
            guard buch.abspielbar else { return "Nicht abspielbar" }
            return [buch.autor, Zeitangabe.dauer(buch.dauer)].compactMap(\.self).joined(separator: " · ")
        }
    }
}
