import Foundation
import SwiftData

/// Buchdaten in SwiftData. Das Modell ist CloudKit-tauglich (alle Felder mit Standardwert, keine
/// Eindeutigkeits-Regel), damit der spätere iCloud-Sync ohne Umbau kommt.
@MainActor
public final class SwiftDataSpeicher: BuchdatenSpeicher {
    private let kontext: ModelContext

    /// `ablage`: Datei der Datenbank; ohne Angabe der Standardort der App.
    public init(ablage: URL? = nil) throws {
        let konfiguration = ablage.map { ModelConfiguration(url: $0) } ?? ModelConfiguration()
        let container = try ModelContainer(for: GespeicherteBuchdaten.self, configurations: konfiguration)
        kontext = ModelContext(container)
    }

    public func alleBuchdaten() -> [Buchdaten] {
        eintraege().map(\.buchdaten)
    }

    public func speichere(_ daten: Buchdaten, statt alt: Buchkennung?) {
        let eintrag = alt.flatMap { alt in eintraege().first { $0.buchdaten.kennung == alt } }
            ?? {
                let neu = GespeicherteBuchdaten()
                kontext.insert(neu)
                return neu
            }()
        eintrag.uebernehmen(daten)
        do {
            try kontext.save()
        } catch {
            print("Buchdaten konnten nicht gespeichert werden: \(error)")
        }
    }

    private func eintraege() -> [GespeicherteBuchdaten] {
        (try? kontext.fetch(FetchDescriptor<GespeicherteBuchdaten>())) ?? []
    }
}

@Model
final class GespeicherteBuchdaten {
    /// Normalisierter Originalname (`Buchkennung.name`).
    var name: String = ""
    var dauer: Double = 0
    var position: Double = 0
    var tempo: Double = 1
    var zuletztGehoert: Date?

    init() {}

    var buchdaten: Buchdaten {
        Buchdaten(
            kennung: Buchkennung(normalisiertemNamen: name, dauer: dauer), position: position, tempo: tempo,
            zuletztGehoert: zuletztGehoert
        )
    }

    func uebernehmen(_ daten: Buchdaten) {
        name = daten.kennung.name
        dauer = daten.kennung.dauer
        position = daten.position
        tempo = daten.tempo
        zuletztGehoert = daten.zuletztGehoert
    }
}
