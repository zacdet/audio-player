import Foundation
import Testing
import Kern

/// Misst das Einlesen an einem großen Ordner; läuft nur mit `MESSORDNER=<Ordner mit Musik/ und Hörbücher/>`.
@Suite("Messung: Einlesen", .enabled(if: ProcessInfo.processInfo.environment["MESSORDNER"] != nil))
struct EinlesemessungTests {
    private var ordner: URL { URL(fileURLWithPath: ProcessInfo.processInfo.environment["MESSORDNER"]!) }

    private func gemessen<Wert>(_ was: String, _ arbeit: () async throws -> Wert) async rethrows -> Wert {
        let uhr = ContinuousClock()
        let beginn = uhr.now
        let wert = try await arbeit()
        print("MESSUNG \(was): \(beginn.duration(to: uhr.now).formatted(.units(allowed: [.seconds, .milliseconds], width: .narrow)))")
        return wert
    }

    @Test("Einlesen ohne und mit Einlesestand")
    func einlesen() async throws {
        let musikordner = ordner.appendingPathComponent("Musik"), buchordner = ordner.appendingPathComponent("Hörbücher")
        let speicher = FileManager.default.temporaryDirectory.appendingPathComponent("KernTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: speicher) }
        let musikstand = Einlesestand(für: .musik, in: speicher), buchstand = Einlesestand(für: .hoerbuecher, in: speicher)

        let musik = try await gemessen("Musik, alles lesen") { try await Bibliothek.musik(in: musikordner, stand: musikstand) }
        let buecher = try await gemessen("Hörbücher, alles lesen") { try await Bibliothek.buecher(in: buchordner, stand: buchstand) }
        print("MESSUNG Umfang: \(musik.inhalt.titel.count) Titel, \(buecher.inhalt.count) Bücher")

        _ = await gemessen("Musik, gemerkten Stand zeigen") { await Bibliothek.gemerkteMusik(in: musikordner, stand: musikstand) }
        _ = await gemessen("Hörbücher, gemerkten Stand zeigen") { await Bibliothek.gemerkteBuecher(in: buchordner, stand: buchstand) }
        let danach = try await gemessen("Musik, abgleichen ohne Änderung") { try await Bibliothek.musik(in: musikordner, stand: musikstand) }
        let buecherDanach = try await gemessen("Hörbücher, abgleichen ohne Änderung") { try await Bibliothek.buecher(in: buchordner, stand: buchstand) }
        #expect(danach.gelesen.isEmpty && buecherDanach.gelesen.isEmpty)
        let groesse = try FileManager.default.attributesOfItem(atPath: musikstand.datei.path)[.size] as? Int ?? 0
        print("MESSUNG Einlesestand Musik: \(groesse / 1024) KB")
    }
}
