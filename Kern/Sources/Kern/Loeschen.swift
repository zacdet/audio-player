import Foundation

extension Abspielsteuerung {
    /// Löscht die Datei des Buchs aus dem Quellordner und vergisst, was die App zu ihm merkt.
    /// `bibliothek`: alle Bücher; bleibt darin eine andere Datei desselben Buchs, behält sie ihre Daten.
    /// Ist der Quellordner nicht erreichbar, wirft der Aufruf und ändert nichts.
    public func loesche(_ buch: Buch, aus bibliothek: [Buch]) throws {
        try Quellordner.pruefen(Quellordner.wurzel(von: buch.url, pfad: buch.pfad))
        entferne(buch)
        try Self.entferneDatei(buch.url)
        daten.vergiss(buch, bleibende: bibliothek.filter { $0.url != buch.url })
    }

    /// Löscht die Dateien der Titel (ein Titel oder ein ganzes Album) aus dem Quellordner und vergisst
    /// Bewertung und Playlist-Einträge. `bibliothek`: alle Titel; bleibt darin eine andere Datei
    /// desselben Titels, behält sie ihre Daten. Scheitert eine Datei, gehen die übrigen trotzdem;
    /// danach kommt der erste Fehler. Ist der Quellordner nicht erreichbar, wirft der Aufruf und ändert nichts.
    public func loesche(_ titel: [Titel], aus bibliothek: [Titel]) throws {
        for wurzel in Set(titel.map { Quellordner.wurzel(von: $0.url, pfad: $0.pfad) }) {
            try Quellordner.pruefen(wurzel)
        }
        entferne(titel)
        var weg: [Titel] = []
        var fehler: (any Error)?
        for eintrag in titel {
            do {
                try Self.entferneDatei(eintrag.url)
                weg.append(eintrag)
            } catch {
                fehler = fehler ?? error
            }
        }
        // Liegt ein Titel direkt im Quellordner, bleibt der Quellordner.
        for ordner in Set(weg.filter { $0.pfad.contains("/") }.map { $0.url.deletingLastPathComponent() }) {
            Self.entferneAlbumordner(ordner)
        }
        let pfade = Set(weg.map(\.url))
        daten.vergiss(weg, bleibende: bibliothek.filter { !pfade.contains($0.url) })
        if let fehler { throw fehler }
    }

    /// Entfernt den Ordner eines gelöschten Titels, wenn darin nur noch Cover-Dateien (`cover.jpg`,
    /// `folder.jpg`) und versteckte Dateien liegen. Andere leere Ordner bleiben stehen; den Quellordner
    /// selbst schließt der Aufrufer aus.
    private static func entferneAlbumordner(_ ordner: URL) {
        guard let inhalt = try? FileManager.default.contentsOfDirectory(at: ordner, includingPropertiesForKeys: nil)
        else { return }
        let nurCover = inhalt.allSatisfy { datei in
            let name = datei.lastPathComponent
            return name.hasPrefix(".") || Bibliothek.ordnercoverNamen.contains(name.lowercased())
        }
        guard nurCover else { return }
        try? FileManager.default.removeItem(at: ordner)
    }

    /// Entfernt die Datei; war sie schon weg, ist das kein Fehler.
    private static func entferneDatei(_ url: URL) throws {
        do {
            try FileManager.default.removeItem(at: url)
        } catch CocoaError.fileNoSuchFile {
            return
        }
    }
}
