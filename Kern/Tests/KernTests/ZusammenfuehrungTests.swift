import Foundation
import Testing
@testable import Kern

/// Doppelte Einträge aus iCloud (#116): Jedes Gerät muss aus denselben Einträgen dasselbe Ergebnis
/// bilden, gleich in welcher Reihenfolge sie ankommen.
@Suite("Zusammenführen doppelter Einträge")
struct ZusammenfuehrungTests {
    private let weg = Buchkennung(originalname: "Der lange Weg", dauer: 3600)

    private func tag(_ zahl: Double) -> Date { Date(timeIntervalSince1970: zahl * 86400) }

    /// Alle Reihenfolgen von `liste`.
    private func reihenfolgen<Element>(_ liste: [Element]) -> [[Element]] {
        guard liste.count > 1 else { return [liste] }
        return liste.indices.flatMap { index in
            var rest = liste
            let erstes = rest.remove(at: index)
            return reihenfolgen(rest).map { [erstes] + $0 }
        }
    }

    // MARK: - Bücher

    @Test("Der zuletzt gehörte Stand gilt; was dort fehlt, kommt aus dem gesicherten")
    func frischInstalliert() {
        let zeichen = Lesezeichen(position: 100, notiz: "Anfang", erstellt: tag(1))
        let gesichert = Fassung(
            Buchdaten(
                kennung: weg, position: 3000, tempo: 1.5, zuletztGehoert: tag(10), lesezeichen: [zeichen], status: .angefangen,
                korrektur: Buchkorrektur(name: "Weg", autor: "A", serie: .serie("Reihe"), teil: 2), halbeSterne: 9
            ),
            geaendert: tag(10)
        )
        // Nach der Neuinstallation kurz gehört, bevor die Sicherung ankam.
        let frisch = Fassung(
            Buchdaten(kennung: weg, position: 30, zuletztGehoert: tag(20), status: .angefangen), geaendert: tag(20)
        )

        let ergebnis = Buchdaten.zusammengefuehrt([gesichert, frisch])

        #expect(ergebnis.position == 30)
        #expect(ergebnis.zuletztGehoert == tag(20))
        #expect(ergebnis.tempo == 1.5)
        #expect(ergebnis.lesezeichen == [zeichen])
        #expect(ergebnis.korrektur == gesichert.inhalt.korrektur)
        #expect(ergebnis.halbeSterne == 9)
    }

    @Test("Ein nie gehörter Eintrag verdrängt keinen gehörten, auch wenn er neuer ist")
    func nieGehoert() {
        let gehoert = Fassung(Buchdaten(kennung: weg, position: 3000, zuletztGehoert: tag(1), status: .angefangen), geaendert: nil)
        let nurSterne = Fassung(Buchdaten(kennung: weg, halbeSterne: 6), geaendert: tag(9))
        let vonHand = Fassung(Buchdaten(kennung: weg, position: 3600, status: .gehoert), geaendert: nil)

        let ergebnis = Buchdaten.zusammengefuehrt([nurSterne, gehoert])
        #expect(ergebnis.position == 3000)
        #expect(ergebnis.halbeSterne == 6)
        #expect(Buchdaten.zusammengefuehrt([nurSterne, vonHand]).status == .gehoert)
    }

    @Test("Haben beide eine Korrektur, gilt die zuletzt geänderte; Serie und Stelle bleiben zusammen")
    func korrekturen() {
        let alt = Fassung(
            Buchdaten(kennung: weg, zuletztGehoert: tag(9), korrektur: Buchkorrektur(name: "Alt", serie: .serie("A"), teil: 4)),
            geaendert: tag(1)
        )
        let neu = Fassung(
            Buchdaten(kennung: weg, zuletztGehoert: tag(2), korrektur: Buchkorrektur(name: "Neu", serie: .serie("B"))),
            geaendert: tag(5)
        )

        let ergebnis = Buchdaten.zusammengefuehrt([alt, neu])

        #expect(ergebnis.korrektur == Buchkorrektur(name: "Neu", serie: .serie("B")))
        #expect(ergebnis.zuletztGehoert == tag(9))
    }

    @Test("Lesezeichen werden vereinigt, dasselbe steht nur einmal da")
    func lesezeichen() {
        let gemeinsam = Lesezeichen(position: 50, erstellt: tag(1))
        let links = Lesezeichen(position: 10, erstellt: tag(2))
        let rechts = Lesezeichen(position: 90, erstellt: tag(3))

        let ergebnis = Buchdaten.zusammengefuehrt([
            Fassung(Buchdaten(kennung: weg, lesezeichen: [gemeinsam, links]), geaendert: nil),
            Fassung(Buchdaten(kennung: weg, lesezeichen: [rechts, gemeinsam]), geaendert: nil),
        ])

        #expect(ergebnis.lesezeichen == [links, gemeinsam, rechts])
    }

    @Test("Dasselbe Lesezeichen mit verschiedener Notiz: Es gilt die zuletzt geänderte, auch eine gelöschte")
    func geaenderteNotiz() {
        let id = UUID()
        func fassung(_ notiz: String?, am zeit: Date?) -> Fassung<Buchdaten> {
            let zeichen = Lesezeichen(id: id, position: 50, notiz: notiz, erstellt: tag(1))
            return Fassung(Buchdaten(kennung: weg, lesezeichen: [zeichen]), geaendert: zeit)
        }
        func notizen(_ fassungen: [Fassung<Buchdaten>]) -> Set<[String?]> {
            Set(reihenfolgen(fassungen).map { Buchdaten.zusammengefuehrt($0).lesezeichen.map(\.notiz) })
        }

        #expect(notizen([fassung("A", am: tag(1)), fassung("Z", am: tag(5))]) == [["Z"]])
        #expect(notizen([fassung("Z", am: tag(1)), fassung("A", am: tag(5))]) == [["A"]])
        #expect(notizen([fassung("Z", am: nil), fassung(nil, am: tag(5))]) == [[nil]])
        // Gleiche Zeiten: Welche gilt, ist egal, aber überall dieselbe.
        #expect(notizen([fassung("A", am: tag(5)), fassung("Z", am: tag(5))]).count == 1)
    }

    @Test("Das Ergebnis hängt nicht von der Reihenfolge ab, auch bei gleichen Zeiten")
    func reihenfolgeEgalBuecher() {
        let fassungen = [
            Fassung(Buchdaten(kennung: weg, position: 10, tempo: 2, zuletztGehoert: tag(3), korrektur: Buchkorrektur(name: "X")), geaendert: tag(3)),
            Fassung(Buchdaten(kennung: Buchkennung(originalname: "Der lange Weg", dauer: 3601), position: 10, tempo: 1.25, zuletztGehoert: tag(3), korrektur: Buchkorrektur(name: "Y")), geaendert: tag(3)),
            Fassung(Buchdaten(kennung: weg, position: 20, zuletztGehoert: tag(3), status: .gehoert, halbeSterne: 3), geaendert: nil),
            Fassung(Buchdaten(kennung: weg, position: 20, zuletztGehoert: tag(3), status: .angefangen, halbeSterne: 4), geaendert: nil),
        ]

        #expect(Set(reihenfolgen(fassungen).map(Buchdaten.zusammengefuehrt)).count == 1)
    }

    // MARK: - Gruppen

    @Test("Gruppen sind bei jeder Reihenfolge gleich, auch wenn sich Längen überlappen wie Kettenglieder")
    func kette() {
        let dauern: [Double] = [3600, 3650, 3700, 3760, 9000]

        let gruppen = Set(reihenfolgen(dauern).map { liste in
            Set(gruppiert(liste, toleranz: 60) { ("weg", $0) }.map { $0.sorted() })
        })

        #expect(gruppen == [[[3600, 3650], [3700, 3760], [9000]]])
    }

    @Test("Verschiedene Namen kommen nie in eine Gruppe")
    func verschiedeneNamen() {
        let gruppen = gruppiert(["a", "b", "a"], toleranz: 60) { ($0, 100) }

        #expect(Set(gruppen) == [["a", "a"], ["b"]])
    }

    // MARK: - Titel

    @Test("Bei Titeln gilt die letzte Bewertung; ohne Zeit geht eine Bewertung vor neutral")
    func titel() {
        let kennung = Titelkennung(kuenstler: "Band", album: "Platte", titelnummer: 1, name: "Lied", dauer: 180)
        let mag = Titeldaten(kennung: kennung, bewertung: .gefaelltMir)
        let magNicht = Titeldaten(kennung: kennung, bewertung: .gefaelltMirNicht)
        let neutral = Titeldaten(kennung: kennung)

        #expect(Titeldaten.zusammengefuehrt([Fassung(mag, geaendert: tag(2)), Fassung(magNicht, geaendert: tag(1))]) == mag)
        #expect(Titeldaten.zusammengefuehrt([Fassung(mag, geaendert: nil), Fassung(neutral, geaendert: tag(1))]) == neutral)
        #expect(Titeldaten.zusammengefuehrt([Fassung(neutral, geaendert: nil), Fassung(mag, geaendert: nil)]) == mag)
        let alle = [Fassung(mag, geaendert: nil), Fassung(magNicht, geaendert: nil), Fassung(neutral, geaendert: nil)]
        #expect(Set(reihenfolgen(alle).map(Titeldaten.zusammengefuehrt)).count == 1)
    }

    // MARK: - Playlists

    @Test("Zwei Fassungen derselben Playlist: letzter Name, alle Titel, jeder einmal")
    func playlists() {
        let id = UUID()
        func eintrag(_ name: String) -> Playlisteintrag {
            Playlisteintrag(kennung: Titelkennung(kuenstler: "Band", album: "Platte", titelnummer: nil, name: name, dauer: 180))
        }
        let eins = eintrag("Eins"), zwei = eintrag("Zwei"), drei = eintrag("Drei"), nochmalZwei = eintrag("Zwei")
        let links = Fassung(Playlist(id: id, name: "Alt", eintraege: [eins, zwei], erstellt: tag(1)), geaendert: tag(1))
        let rechts = Fassung(Playlist(id: id, name: "Neu", eintraege: [eins, nochmalZwei, drei], erstellt: tag(1)), geaendert: tag(2))

        let ergebnis = Playlist.zusammengefuehrt([links, rechts])

        #expect(ergebnis == Playlist.zusammengefuehrt([rechts, links]))
        #expect(ergebnis.name == "Neu")
        #expect(ergebnis.eintraege.map(\.kennung.name) == ["eins", "zwei", "drei"])
    }

    // MARK: - Einstellungen

    @Test("Je Einstellung gilt der zuletzt gesetzte Wert; Leeres verdeckt nichts")
    func einstellungen() {
        let alt = tag(1), neu = tag(5)
        let gesichert = Einstellungswerte(
            letzterModus: Fassung("hoerbuecher", geaendert: alt), erscheinungsbild: Fassung("dunkel", geaendert: nil),
            akzentfarbe: Fassung("blau", geaendert: neu), ueberblenden: Fassung(4, geaendert: alt)
        )
        let frisch = Einstellungswerte(letzterModus: Fassung("musik", geaendert: neu), akzentfarbe: Fassung("rot", geaendert: alt))
        let leer = Einstellungswerte()

        for liste in reihenfolgen([gesichert, frisch, leer]) {
            #expect(
                Einstellungswerte.zusammengefuehrt(liste)
                    == Einstellungswerte(
                        letzterModus: Fassung("musik", geaendert: neu), erscheinungsbild: Fassung("dunkel", geaendert: nil),
                        akzentfarbe: Fassung("blau", geaendert: neu), ueberblenden: Fassung(4, geaendert: alt)
                    )
            )
        }
    }
}
