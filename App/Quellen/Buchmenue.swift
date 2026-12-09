import Kern
import SwiftUI

/// Inhalt des „…“-Menüs eines Buchs: in der Hörbuchliste über langes Drücken, im Player über „…“.
/// Hier wird der Status von Hand gesetzt; weitere Einträge (Umbenennen) folgen mit späteren Tickets.
struct Buchmenue: View {
    let buch: Buch
    let steuerung: Abspielsteuerung

    var body: some View {
        Picker(
            "Status",
            selection: Binding(
                get: { steuerung.daten.status(für: buch) },
                set: { steuerung.setzeStatus($0, für: buch) }
            )
        ) {
            ForEach(Buchstatus.allCases, id: \.self) { status in
                Text(status.bezeichnung).tag(status)
            }
        }
        .pickerStyle(.inline)
    }
}

extension Buchstatus {
    var bezeichnung: String {
        switch self {
        case .neu: "Neu"
        case .angefangen: "Angefangen"
        case .gehoert: "Gehört"
        }
    }
}

extension Bibliotheksdaten {
    /// Gehörter Anteil eines Buchs, 0…1.
    func anteilGehoert(_ buch: Buch) -> Double {
        guard buch.dauer > 0 else { return 0 }
        return min(max((position(für: buch) ?? 0) / buch.dauer, 0), 1)
    }

    /// Wie der Status in Listen steht: „Neu“, „12 %“ oder „Gehört“.
    func statusangabe(_ buch: Buch) -> String {
        switch status(für: buch) {
        case .angefangen: "\(Int((anteilGehoert(buch) * 100).rounded(.down))) %"
        case let status: status.bezeichnung
        }
    }
}
