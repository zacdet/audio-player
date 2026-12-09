import Foundation
import Testing
import Kern

/// Testpunkte 2 und 3: Status neu / angefangen / gehört, automatisch über die Abspielsteuerung und
/// von Hand gesetzt.
@MainActor
@Suite("Status je Buch")
struct StatusTests {
    let engine = FakeEngine()
    let uhr = FakeUhr()
    let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())
    let effi = Buch(url: URL(fileURLWithPath: "/tmp/e.m4b"), pfad: "e.m4b", originalname: "Effi Briest", dauer: 600)
    let process = Buch(url: URL(fileURLWithPath: "/tmp/p.m4b"), pfad: "p.m4b", originalname: "Der Process", dauer: 600)

    private func steuerung() -> Abspielsteuerung {
        Abspielsteuerung(engine: engine, daten: daten, uhr: uhr)
    }

    @Test("Automatisch: neu, beim Abspielen angefangen, am Ende gehört")
    func automatisch() {
        let steuerung = steuerung()
        #expect(daten.status(für: effi) == .neu)

        steuerung.abspielen(effi)
        #expect(daten.status(für: effi) == .angefangen)

        engine.laeuftBis(599)
        engine.endet()
        #expect(daten.status(für: effi) == .gehoert)
    }

    @Test("Ein gehörtes Buch, erneut abgespielt, beginnt vorn und ist wieder angefangen")
    func nochmal() {
        let steuerung = steuerung()
        steuerung.abspielen(effi)
        engine.endet()

        steuerung.abspielenOderPausieren()

        #expect(steuerung.position == 0)
        #expect(daten.status(für: effi) == .angefangen)
    }

    @Test("Von Hand gehört: ein Buch, das nicht geladen ist")
    func gehoertVonHand() {
        let steuerung = steuerung()
        steuerung.abspielen(effi)
        engine.laeuftBis(200)

        steuerung.setzeStatus(.gehoert, für: process)

        #expect(daten.status(für: process) == .gehoert)
        #expect(daten.status(für: effi) == .angefangen)
        #expect(steuerung.spielt)
    }

    @Test("Von Hand gehört beim laufenden Buch: hält an, und weiteres Speichern ändert es nicht")
    func gehoertBeimLaufendenBuch() {
        let steuerung = steuerung()
        steuerung.abspielen(effi)
        engine.laeuftBis(200)

        steuerung.setzeStatus(.gehoert, für: effi)
        engine.wirdAngehalten()

        #expect(steuerung.spielt == false)
        #expect(daten.status(für: effi) == .gehoert)
    }

    @Test("Von Hand neu: das Buch beginnt wieder vorn")
    func neuVonHand() {
        let steuerung = steuerung()
        steuerung.abspielen(effi)
        engine.laeuftBis(200)
        steuerung.pausieren()

        steuerung.setzeStatus(.neu, für: effi)

        #expect(daten.status(für: effi) == .neu)
        #expect(daten.position(für: effi) == 0)
        #expect(steuerung.position == 0)
        #expect(engine.position == 0)

        // Auch nach über einer Stunde kein Rücksprung vor den Anfang, und beim Abspielen angefangen.
        uhr.vergeht(2 * 60 * 60)
        steuerung.abspielenOderPausieren()
        #expect(steuerung.position == 0)
        #expect(daten.status(für: effi) == .angefangen)
    }

    @Test("Von Hand angefangen: ein gehörtes Buch beginnt vorn, ein neues bleibt vorn")
    func angefangenVonHand() {
        let steuerung = steuerung()
        steuerung.abspielen(effi)
        engine.endet()

        steuerung.setzeStatus(.angefangen, für: effi)
        steuerung.setzeStatus(.angefangen, für: process)

        #expect(daten.status(für: effi) == .angefangen)
        #expect(daten.position(für: effi) == 0)
        #expect(daten.status(für: process) == .angefangen)
    }

    @Test("Status übersteht einen Neustart mit SwiftData")
    func neustart() throws {
        let ablage = FileManager.default.temporaryDirectory
            .appendingPathComponent("KernTests-\(UUID().uuidString).store")
        defer {
            for endung in ["", "-shm", "-wal"] {
                try? FileManager.default.removeItem(atPath: ablage.path + endung)
            }
        }
        let vorher = Abspielsteuerung(
            engine: engine, daten: Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage)), uhr: uhr
        )
        vorher.abspielen(effi)
        vorher.setzeStatus(.gehoert, für: process)

        let nachher = Bibliotheksdaten(speicher: try SwiftDataSpeicher(ablage: ablage))
        #expect(nachher.status(für: effi) == .angefangen)
        #expect(nachher.status(für: process) == .gehoert)
    }
}
