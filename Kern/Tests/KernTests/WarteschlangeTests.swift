import Foundation
import Testing
import Kern

/// Testpunkt 2: „Als Nächstes“, Shuffle und Wiederholen; die Audio-Engine ist ein Fake.
@MainActor
@Suite("Abspielsteuerung: Warteschlange, Shuffle, Wiederholen")
struct WarteschlangeTests {
    let engine = FakeEngine()
    let daten = Bibliotheksdaten(speicher: SpeicherImArbeitsspeicher())

    private func titel(_ name: String, album: String = "Album") -> Titel {
        Titel(
            url: URL(fileURLWithPath: "/tmp/\(album)/\(name).mp3"), pfad: "\(album)/\(name).mp3", name: name,
            kuenstler: "Band", album: album, dauer: 200
        )
    }

    private var album: [Titel] { ["Eins", "Zwei", "Drei"].map { titel($0) } }
    private var x: Titel { titel("X", album: "Anderes") }
    private var y: Titel { titel("Y", album: "Anderes") }
    private var w: Titel { titel("W", album: "Anderes") }

    private func namen(_ titel: [Titel]) -> [String] { titel.map(\.name) }
    private func wartend(_ steuerung: Abspielsteuerung) -> [String] { steuerung.warteschlange.map(\.titel.name) }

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

    // MARK: - Warteschlange

    @Test("Angehängte Titel laufen vor dem Rest des Albums, in der Reihenfolge des Anhängens")
    func vorDemRestDesAlbums() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(album)

        steuerung.anhaengen(x)
        steuerung.anhaengen(y)

        #expect(wartend(steuerung) == ["X", "Y"])
        #expect(namen(steuerung.danach) == ["Zwei", "Drei"])
        #expect(engine.vorgemerkt == x.url, "lückenlos: der erste der Warteschlange ist vorgemerkt")

        #expect(spieleBisZumEnde(steuerung) == ["Eins", "X", "Y", "Zwei", "Drei"])
        #expect(steuerung.warteschlange.isEmpty)
    }

    @Test("Weiter nimmt den ersten der Warteschlange; danach geht das Album weiter")
    func weiterMitWarteschlange() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(album)
        steuerung.anhaengen(x)

        steuerung.naechsterTitel()

        #expect(steuerung.titel == x)
        #expect(steuerung.spielt)
        #expect(engine.geladen == x.url)
        #expect(steuerung.warteschlange.isEmpty)
        #expect(engine.vorgemerkt == album[1].url)
        steuerung.naechsterTitel()
        #expect(steuerung.titel == album[1])
    }

    @Test("Umsortieren ändert, was als Nächstes läuft, ohne den laufenden Titel neu zu laden")
    func umsortieren() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(album)
        steuerung.anhaengen(x)
        steuerung.anhaengen(y)
        steuerung.anhaengen(w)
        let vorher = engine.ladevorgaenge

        steuerung.verschiebeInWarteschlange(von: [2], nach: 0)
        #expect(wartend(steuerung) == ["W", "X", "Y"])
        #expect(engine.vorgemerkt == w.url)

        steuerung.verschiebeInWarteschlange(von: [0], nach: 2)
        #expect(wartend(steuerung) == ["X", "W", "Y"])
        #expect(engine.vorgemerkt == x.url)

        steuerung.verschiebeInWarteschlange(von: [0, 1], nach: 3)
        #expect(wartend(steuerung) == ["Y", "X", "W"])

        #expect(engine.ladevorgaenge == vorher)
        #expect(steuerung.titel == album[0])
    }

    @Test("Leeren: danach ist wieder das Album vorgemerkt")
    func leeren() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(album)
        steuerung.anhaengen(x)
        steuerung.anhaengen(y)
        #expect(engine.vorgemerkt == x.url)

        steuerung.leereWarteschlange()
        #expect(steuerung.warteschlange.isEmpty)
        #expect(engine.vorgemerkt == album[1].url)
        #expect(namen(steuerung.danach) == ["Zwei", "Drei"])
    }

    @Test("Derselbe Titel kann zweimal anstehen; jeder Eintrag bleibt für sich")
    func doppeltAngehaengt() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(album)

        steuerung.anhaengen(x)
        steuerung.anhaengen(x)

        #expect(steuerung.warteschlange.count == 2)
        #expect(steuerung.warteschlange[0].id != steuerung.warteschlange[1].id)
        #expect(spieleBisZumEnde(steuerung) == ["Eins", "X", "X", "Zwei", "Drei"])
    }

    @Test("Zurück auf einem Titel aus der Warteschlange führt zum Albumtitel davor")
    func zurueckAusWarteschlange() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(album)
        steuerung.anhaengen(x)
        engine.wechselt()
        #expect(steuerung.titel == x)

        steuerung.vorigerTitel()

        #expect(steuerung.titel == album[0])
        #expect(engine.vorgemerkt == album[1].url)
    }

    @Test("Ein neues Album lässt die Warteschlange stehen")
    func neuesAlbumBehaeltWarteschlange() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.anhaengen(x)
        #expect(wartend(steuerung) == ["X"], "auch ohne geladene Musik wird gesammelt")

        steuerung.abspielen(album)

        #expect(steuerung.titel == album[0])
        #expect(engine.vorgemerkt == x.url)
    }

    @Test("Nach einem Hörbuch: die Musik setzt fort, die Warteschlange ist wieder vorgemerkt")
    func warteschlangeUeberstehtBuch() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        let buch = Buch(url: URL(fileURLWithPath: "/tmp/Effi.m4b"), pfad: "Effi.m4b", originalname: "Effi", dauer: 600)
        steuerung.abspielen(album)
        steuerung.anhaengen(x)
        engine.wechselt()
        engine.laeuftBis(20)

        steuerung.abspielen(buch)
        #expect(engine.vorgemerkt == nil)
        steuerung.anhaengen(y)
        steuerung.laden(.titel(x))

        #expect(steuerung.titel == x)
        #expect(steuerung.position == 20)
        #expect(engine.vorgemerkt == y.url)
        #expect(namen(steuerung.danach) == ["Zwei", "Drei"])
    }

    @Test("Nicht abspielbare Titel werden nicht angehängt")
    func nichtAbspielbar() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        let kaputt = Titel(url: URL(fileURLWithPath: "/tmp/k.ogg"), pfad: "k.ogg", name: "Kaputt", dauer: 0, abspielbar: false)

        steuerung.anhaengen(kaputt)

        #expect(steuerung.warteschlange.isEmpty)
    }

    // MARK: - Shuffle

    @Test("Shuffle von Anfang an spielt jeden Titel genau einmal, dann hält die Wiedergabe an")
    func shuffleJederTitelEinmal() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten, zufall: FesterZufall())
        let gross = (1...8).map { titel("T\($0)") }

        steuerung.zufaelligAbspielen(gross)

        #expect(steuerung.shuffle)
        let gespielt = spieleBisZumEnde(steuerung)
        #expect(gespielt.count == 8)
        #expect(Set(gespielt) == Set(gross.map(\.name)))
        #expect(gespielt != gross.map(\.name), "dieser Zufall mischt die Folge")
        #expect(steuerung.spielt == false)
    }

    @Test("Shuffle während der Wiedergabe: der Titel läuft weiter, die übrigen kommen gemischt, jeder einmal")
    func shuffleEinschalten() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten, zufall: FesterZufall())
        let gross = (1...8).map { titel("T\($0)") }
        steuerung.abspielen(gross)
        engine.laeuftBis(40)
        let vorher = engine.ladevorgaenge

        steuerung.setzeShuffle(true)

        #expect(engine.ladevorgaenge == vorher)
        #expect(steuerung.titel == gross[0])
        #expect(steuerung.position == 40)
        #expect(Set(namen(steuerung.danach)) == Set(gross.dropFirst().map(\.name)))
        #expect(namen(steuerung.danach) != gross.dropFirst().map(\.name))
        #expect(engine.vorgemerkt == steuerung.danach.first?.url)
        let gespielt = spieleBisZumEnde(steuerung)
        #expect(gespielt.count == 8)
        #expect(Set(gespielt).count == 8)
    }

    @Test("Shuffle aus: es geht in Albumreihenfolge nach dem laufenden Titel weiter")
    func shuffleAusschalten() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten, zufall: FesterZufall())
        let gross = (1...5).map { titel("T\($0)") }
        steuerung.zufaelligAbspielen(gross)
        let laufend = steuerung.titel

        steuerung.setzeShuffle(false)

        #expect(steuerung.shuffle == false)
        #expect(steuerung.titel == laufend)
        #expect(steuerung.folge == gross)
        let stelle = gross.firstIndex(of: laufend!)!
        #expect(steuerung.danach == Array(gross[(stelle + 1)...]))
    }

    @Test("Shuffle lässt die Warteschlange, wie sie ist")
    func shuffleUndWarteschlange() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten, zufall: FesterZufall())
        steuerung.abspielen(album)
        steuerung.anhaengen(x)
        steuerung.anhaengen(y)

        steuerung.setzeShuffle(true)

        #expect(wartend(steuerung) == ["X", "Y"])
        #expect(engine.vorgemerkt == x.url)
    }

    @Test("Ein Album abspielen bei eingeschaltetem Shuffle: der gewählte Titel zuerst, der Rest gemischt")
    func abspielenMitShuffle() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten, zufall: FesterZufall())
        let gross = (1...6).map { titel("T\($0)") }
        steuerung.setzeShuffle(true)

        steuerung.abspielen(gross, ab: 3)

        #expect(steuerung.titel == gross[3])
        #expect(Set(namen(steuerung.danach)) == Set(gross.filter { $0 != gross[3] }.map(\.name)))
    }

    // MARK: - Wiederholen

    @Test("Wiederholen schaltet aus → alle → einer → aus")
    func wiederholenUmschalten() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        #expect(steuerung.wiederholen == .aus)
        steuerung.wiederholenUmschalten()
        #expect(steuerung.wiederholen == .alle)
        steuerung.wiederholenUmschalten()
        #expect(steuerung.wiederholen == .einer)
        steuerung.wiederholenUmschalten()
        #expect(steuerung.wiederholen == .aus)
    }

    @Test("Wiederholen alle: nach dem letzten Titel geht es ohne Pause beim ersten weiter")
    func wiederholenAlle() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(album, ab: 2)
        #expect(engine.vorgemerkt == nil)

        steuerung.setzeWiederholen(.alle)
        #expect(engine.vorgemerkt == album[0].url)

        engine.wechselt()
        #expect(steuerung.titel == album[0])
        #expect(steuerung.spielt)
        engine.wechselt()
        engine.wechselt()
        engine.wechselt()
        #expect(steuerung.titel == album[0], "zweite Runde")
        #expect(steuerung.spielt)
    }

    @Test("Wiederholen alle: Weiter beim letzten Titel springt zum ersten und spielt")
    func wiederholenAlleWeiter() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.setzeWiederholen(.alle)
        steuerung.abspielen(album, ab: 2)

        steuerung.naechsterTitel()

        #expect(steuerung.titel == album[0])
        #expect(steuerung.spielt)
    }

    @Test("Wiederholen einer: der Titel läuft wieder von vorn, die Warteschlange wartet")
    func wiederholenEiner() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(album)
        steuerung.anhaengen(x)
        engine.laeuftBis(150)

        steuerung.setzeWiederholen(.einer)
        #expect(engine.vorgemerkt == album[0].url)

        engine.wechselt()
        #expect(steuerung.titel == album[0])
        #expect(steuerung.position == 0)
        #expect(steuerung.spielt)
        #expect(wartend(steuerung) == ["X"])
        #expect(engine.vorgemerkt == album[0].url)
    }

    @Test("Wiederholen einer: Weiter geht trotzdem zum nächsten Titel")
    func wiederholenEinerWeiter() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.abspielen(album)
        steuerung.setzeWiederholen(.einer)

        steuerung.naechsterTitel()

        #expect(steuerung.titel == album[1])
        #expect(steuerung.wiederholen == .einer)
        #expect(engine.vorgemerkt == album[1].url)
    }

    @Test("Wiederholen aus: nach dem letzten Titel ist nichts vorgemerkt")
    func wiederholenAus() {
        let steuerung = Abspielsteuerung(engine: engine, daten: daten)
        steuerung.setzeWiederholen(.alle)
        steuerung.abspielen(album, ab: 2)

        steuerung.setzeWiederholen(.aus)

        #expect(engine.vorgemerkt == nil)
    }
}
