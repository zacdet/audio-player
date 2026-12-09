import Foundation
import Testing
import Kern

/// Testpunkt 2: „Gefällt mir nicht“ überspringen; die Audio-Engine ist ein Fake.
@MainActor
@Suite("Abspielsteuerung: abgelehnte Titel")
struct BewertungAbspielenTests {
    let engine = FakeEngine()
    let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())

    private func titel(_ name: String, album: String = "Album") -> Titel {
        Titel(
            url: URL(fileURLWithPath: "/tmp/\(album)/\(name).mp3"), pfad: "\(album)/\(name).mp3", name: name,
            kuenstler: "Band", album: album, dauer: 200
        )
    }

    private var album: [Titel] { ["Eins", "Zwei", "Drei", "Vier"].map { titel($0) } }

    private func ablehnen(_ namen: String...) {
        for eintrag in album where namen.contains(eintrag.name) {
            daten.setzeBewertung(.gefaelltMirNicht, für: eintrag)
        }
    }

    /// Lässt die Titel bis zum Ende laufen und liefert, was nacheinander lief, ab dem aktuellen.
    private func spieleBisZumEnde(_ steuerung: Abspielsteuerung, hoechstens: Int = 20) -> [String] {
        var gespielt = [steuerung.titel?.name ?? "-"]
        for _ in 0..<hoechstens {
            engine.wechselt()
            guard steuerung.spielt else { break }
            gespielt.append(steuerung.titel?.name ?? "-")
        }
        return gespielt
    }

    @Test("Automatisches Weiterspielen überspringt abgelehnte Titel, auch in der Vormerkung")
    func weiterspielenUeberspringt() {
        ablehnen("Zwei", "Drei")
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(album, ab: 0)

        #expect(engine.vorgemerkt == album[3].url)
        #expect(spieleBisZumEnde(steuerung) == ["Eins", "Vier"])
    }

    @Test("Gezielt gewählt spielt ein abgelehnter Titel; danach geht es ohne abgelehnte weiter")
    func gezieltGewaehlt() {
        ablehnen("Zwei", "Drei")
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(album, ab: 1)

        #expect(steuerung.titel == album[1])
        #expect(steuerung.spielt)
        #expect(spieleBisZumEnde(steuerung) == ["Zwei", "Vier"])
    }

    @Test("Zufällig beginnt nie mit einem abgelehnten Titel und spielt jeden anderen genau einmal")
    func shuffleUeberspringt() {
        ablehnen("Eins", "Drei")
        for _ in 0..<30 {
            let steuerung = Abspielsteuerung(engine: engine, daten: daten)
            steuerung.zufaelligAbspielen(album)

            let gespielt = spieleBisZumEnde(steuerung)
            #expect(gespielt.sorted() == ["Vier", "Zwei"])
        }
    }

    @Test("Shuffle eingeschaltet, Album ab dem gewählten abgelehnten Titel: er spielt, die übrigen abgelehnten nicht")
    func shuffleGezielt() {
        ablehnen("Eins", "Drei")
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.setzeShuffle(true)
        steuerung.abspielen(album, ab: 2)

        let gespielt = spieleBisZumEnde(steuerung)
        #expect(gespielt.first == "Drei")
        #expect(gespielt.dropFirst().sorted() == ["Vier", "Zwei"])
    }

    @Test("„Abspielen“ ohne gewählten Titel beginnt beim ersten nicht abgelehnten")
    func abspielenVonVorn() {
        ablehnen("Eins")
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(album)

        #expect(steuerung.titel == album[1])
        #expect(spieleBisZumEnde(steuerung) == ["Zwei", "Drei", "Vier"])
    }

    @Test("Weiter überspringt abgelehnte Titel wie das automatische Weiterspielen")
    func weiterUeberspringt() {
        ablehnen("Zwei")
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(album, ab: 0)

        steuerung.naechsterTitel()
        #expect(steuerung.titel == album[2])
    }

    @Test("Ein abgelehnter Titel unter „Als Nächstes“ spielt: Er wurde gezielt angehängt")
    func warteschlangeSpielt() {
        ablehnen("Drei")
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(album, ab: 0)
        steuerung.anhaengen(album[2])

        #expect(spieleBisZumEnde(steuerung) == ["Eins", "Drei", "Zwei", "Vier"])
    }

    @Test("Besteht die Folge nur aus abgelehnten Titeln (Playlist „Gefällt mir nicht“), spielt sie ganz")
    func nurAbgelehnte() {
        ablehnen("Eins", "Zwei", "Drei", "Vier")
        let abgelehnt = daten.titel(mit: .gefaelltMirNicht, aus: album)
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(abgelehnt)

        #expect(spieleBisZumEnde(steuerung) == ["Eins", "Zwei", "Drei", "Vier"])
    }

    @Test("Wiederholen alle: nach dem letzten nicht abgelehnten geht es beim ersten nicht abgelehnten weiter")
    func wiederholenAlle() {
        ablehnen("Eins", "Drei", "Vier")
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.setzeWiederholen(.alle)
        steuerung.abspielen(album, ab: 1)

        #expect(engine.vorgemerkt == album[1].url, "Zwei ist der einzige nicht abgelehnte, er läuft wieder")
        #expect(spieleBisZumEnde(steuerung, hoechstens: 3) == ["Zwei", "Zwei", "Zwei", "Zwei"])
    }

    @Test("Zurück überspringt abgelehnte Titel; davor keiner mehr: an den Anfang des Titels")
    func zurueckUeberspringt() {
        ablehnen("Eins", "Zwei")
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(album, ab: 3)

        steuerung.vorigerTitel()
        #expect(steuerung.titel == album[2])

        engine.laeuftBis(1)
        steuerung.vorigerTitel()
        #expect(steuerung.titel == album[2])
        #expect(steuerung.position == 0)
    }

    @Test("„Danach“ zeigt nur, was wirklich läuft: ohne abgelehnte Titel")
    func danachOhneAbgelehnte() {
        ablehnen("Zwei")
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(album, ab: 0)

        #expect(steuerung.danach.map(\.name) == ["Drei", "Vier"])
    }

    @Test("Am Ende der Folge steht die Wiedergabe beim ersten nicht abgelehnten Titel")
    func endeDerFolge() {
        ablehnen("Eins")
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(album, ab: 3)

        engine.wechselt()
        #expect(!steuerung.spielt)
        #expect(steuerung.titel == album[1])
    }

    @Test("Bewerten im Player: der zweite Tipp hebt auf; abgelehnt fällt der vorgemerkte Titel heraus")
    func bewertenWaehrendDerWiedergabe() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(album, ab: 0)
        #expect(engine.vorgemerkt == album[1].url)

        steuerung.bewertungUmschalten(.gefaelltMir, für: album[0])
        #expect(daten.bewertung(für: album[0]) == .gefaelltMir)
        steuerung.bewertungUmschalten(.gefaelltMir, für: album[0])
        #expect(daten.bewertung(für: album[0]) == nil)

        steuerung.bewertungUmschalten(.gefaelltMirNicht, für: album[1])
        #expect(daten.bewertung(für: album[1]) == .gefaelltMirNicht)
        #expect(engine.vorgemerkt == album[2].url)

        steuerung.bewertungUmschalten(.gefaelltMir, für: album[1])
        #expect(daten.bewertung(für: album[1]) == .gefaelltMir, "die andere Bewertung ersetzt die alte")
        #expect(engine.vorgemerkt == album[1].url)
    }

    @Test("Ob alle abgelehnt sind, gilt ab dem Start der Folge: Aufheben einer Ablehnung kürzt die Playlist nicht")
    func nurAbgelehnteBleibt() {
        ablehnen("Eins", "Zwei", "Drei", "Vier")
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(daten.titel(mit: .gefaelltMirNicht, aus: album))

        steuerung.bewertungUmschalten(.gefaelltMirNicht, für: album[0])
        #expect(daten.bewertung(für: album[0]) == nil)
        #expect(spieleBisZumEnde(steuerung) == ["Eins", "Zwei", "Drei", "Vier"])
    }

    @Test("Wird im Album auch der letzte neutrale Titel abgelehnt, bleiben die abgelehnten übersprungen")
    func letzterNeutralerAbgelehnt() {
        ablehnen("Zwei", "Drei", "Vier")
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(album, ab: 0)

        steuerung.bewertungUmschalten(.gefaelltMirNicht, für: album[0])
        #expect(engine.vorgemerkt == nil)
        #expect(spieleBisZumEnde(steuerung) == ["Eins"])
    }
}
