import Foundation

/// Die Eingriffe ins Dateisystem, an denen ein Umzug scheitern kann; in Tests störbar.
protocol Umzugsdateien: Sendable {
    func kopiere(_ datei: URL, nach ziel: URL) throws
    /// Löscht eine einzelne Datei, nie einen Ordner.
    func loesche(_ datei: URL) throws
    /// Kehrt erst zurück, wenn die Datei auch einen Stromausfall überstünde.
    func schreibeFest(_ datei: URL) throws
    /// Nil, wenn das System es nicht sagt.
    func freierPlatz(in ordner: URL) -> Int64?
}

struct Systemdateien: Umzugsdateien {
    /// Samt Änderungsdatum. Auf demselben Datenträger teilt sich die Kopie den Platz mit dem Original.
    func kopiere(_ datei: URL, nach ziel: URL) throws {
        try FileManager.default.copyItem(at: datei, to: ziel)
    }

    func loesche(_ datei: URL) throws {
        // `unlink` statt `removeItem`: Das löschte auch einen Ordner samt Inhalt.
        guard unlink(datei.path) == 0 || errno == ENOENT else { throw POSIXError(.init(rawValue: errno) ?? .EIO) }
    }

    func schreibeFest(_ datei: URL) throws {
        let griff = try FileHandle(forReadingFrom: datei)
        defer { try? griff.close() }
        guard fcntl(griff.fileDescriptor, F_FULLFSYNC) == 0 || fsync(griff.fileDescriptor) == 0 else {
            throw POSIXError(.init(rawValue: errno) ?? .EIO)
        }
    }

    func freierPlatz(in ordner: URL) -> Int64? {
        let werte = try? ordner.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey])
        // „Important usage“ zählt mit, was iOS bei Bedarf freiräumt; manche Datenträger melden dafür 0.
        let angaben = [werte?.volumeAvailableCapacityForImportantUsage, werte?.volumeAvailableCapacity.map(Int64.init)]
        return angaben.compactMap { $0 }.max()
    }
}

/// Ein Durchgang des Umzugs, abseits des Main Actors.
struct Umzugslauf: Sendable {
    /// Eine Datei, die zu verschieben ist.
    struct Gut: Sendable {
        /// Stelle des früheren Orts in `Plan.quellen`.
        let quelle: Int
        let modus: Modus
        /// Relativ zum Quellordner; am Ziel derselbe, denn Ordner sind Alben und Serien.
        let pfad: String
        let groesse: Int64

        var name: String { (pfad as NSString).lastPathComponent }
    }

    struct Plan: Sendable {
        let quellen: [(name: String, ordner: URL)]
        var gut: [Gut] = []
        /// Unterordner und Dateien, die sich nicht ansehen ließen.
        var unlesbar: [(quelle: Int, name: String)] = []
        /// Größe der größten Datei, die am Ziel noch fehlt. So viel Platz braucht der Umzug auf einmal:
        /// Bevor die nächste Kopie beginnt, ist das Original der letzten gelöscht.
        var groessteKopie: Int64 = 0

        var bytes: Int64 { gut.reduce(0) { $0 + $1.groesse } }
        var istLeer: Bool { gut.isEmpty && unlesbar.isEmpty }
        var orte: [String] {
            let stellen = Set(gut.map(\.quelle) + unlesbar.map(\.quelle))
            return quellen.indices.filter(stellen.contains).map { quellen[$0].name }
        }

        /// Ob an diesem Ort nichts mehr zu verschieben ist.
        func istLeer(_ quelle: Int) -> Bool {
            !gut.contains { $0.quelle == quelle } && !unlesbar.contains { $0.quelle == quelle }
        }
    }

    let plan: Plan
    let ziel: URL
    let dateien: any Umzugsdateien
    let melde: @MainActor @Sendable (Umzug.Fortschritt) -> Void

    // MARK: - Planen

    /// Listet alle Dateien in den Quellordnern von `quellen`, auch Cover und anderes, aber nichts
    /// Verstecktes und keine Verweise; beides zeigt die Bibliothek nicht. Was schon in einem Quellordner von `ziel` liegt (ineinander liegende Orte), zählt nicht.
    @concurrent
    static func plane(quellen: [(String, URL)], ziel: URL) async -> Plan {
        var plan = Plan(quellen: quellen.map { (name: $0.0, ordner: $0.1) })
        let zielordner = Set(Modus.allCases.compactMap { Eintrag(Quellordner.url(für: $0, in: ziel), folgen: true)?.stelle })

        for (stelle, quelle) in plan.quellen.enumerated() {
            guard (try? Quellordner.pruefen(quelle.ordner)) != nil else {
                plan.unlesbar.append((stelle, quelle.name))
                continue
            }
            for modus in Modus.allCases {
                let wurzel = Quellordner.url(für: modus, in: quelle.ordner)
                // Fehlt nur dieser Quellordner, ist hier nichts.
                if Eintrag.fehlt(wurzel) { continue }

                func sammle(_ unterordner: String) {
                    let ordner = unterordner.isEmpty ? wurzel : wurzel.appendingPathComponent(unterordner)
                    if let ort = Eintrag(ordner, folgen: true)?.stelle, zielordner.contains(ort) { return }
                    guard let namen = try? FileManager.default.contentsOfDirectory(atPath: ordner.path) else {
                        plan.unlesbar.append((stelle, unterordner.isEmpty ? Quellordner.ordnername(für: modus) : ordner.lastPathComponent))
                        return
                    }
                    for name in namen.sorted() where !name.hasPrefix(".") {
                        let pfad = unterordner.isEmpty ? name : unterordner + "/" + name
                        guard let eintrag = Eintrag(wurzel.appendingPathComponent(pfad)) else {
                            if !Eintrag.fehlt(wurzel.appendingPathComponent(pfad)) { plan.unlesbar.append((stelle, name)) }
                            continue
                        }
                        switch eintrag.art {
                        case .ordner: sammle(pfad)
                        case .datei:
                            plan.gut.append(Gut(quelle: stelle, modus: modus, pfad: pfad, groesse: eintrag.groesse))
                            let dort = Eintrag(Quellordner.url(für: modus, in: ziel).appendingPathComponent(pfad))
                            if dort?.groesse != eintrag.groesse { plan.groessteKopie = max(plan.groessteKopie, eintrag.groesse) }
                        case .anderes: continue
                        }
                    }
                }
                sammle("")
            }
        }
        return plan
    }

    // MARK: - Ausführen

    @concurrent
    func ausfuehren() async -> Umzug.Ergebnis {
        var ergebnis = Umzug.Ergebnis()
        var fortschritt = Umzug.Fortschritt(gesamt: plan.gut.count, gesamtBytes: plan.bytes)
        ergebnis.offen = plan.unlesbar.map { .init(name: $0.name, ordner: plan.quellen[$0.quelle].name, grund: .nichtLesbar) }

        for (stelle, gut) in plan.gut.enumerated() {
            do {
                try Task.checkCancellation()
                if try await verschiebe(gut) { ergebnis.verschoben += 1 }
                entferneLeereOrdner(ueber: gut)
            } catch let grund as Hindernis {
                ergebnis.offen.append(.init(name: gut.name, ordner: plan.quellen[gut.quelle].name, grund: grund.grund))
            } catch {
                if let abbruch = abbruch(nach: error, bei: gut) {
                    ergebnis.abbruch = abbruch
                    ergebnis.uebrig = plan.gut.count - stelle
                    break
                }
                print("Datei nicht verschoben: \(error)")
                ergebnis.offen.append(.init(name: gut.name, ordner: plan.quellen[gut.quelle].name, grund: .nichtKopiert))
            }
            fortschritt.erledigt += 1
            fortschritt.bytes += gut.groesse
            await melde(fortschritt)
        }

        Self.raeumeAuf(in: ziel)
        return ergebnis
    }

    private struct Hindernis: Error { let grund: Umzug.Grund }

    /// Ob nach diesem Fehler auch keine weitere Datei mehr ginge.
    private func abbruch(nach fehler: any Error, bei gut: Gut) -> Umzug.Abbruch? {
        if fehler is CancellationError { return .angehalten }
        if !istErreichbar(quellordner(gut)) || !istErreichbar(zielordner(gut)) { return .ordnerNichtErreichbar }
        var naechster: (any Error)? = fehler
        while let dieser = naechster as NSError? {
            if dieser.domain == NSCocoaErrorDomain, dieser.code == CocoaError.fileWriteOutOfSpace.rawValue { return .platzVoll }
            if dieser.domain == NSPOSIXErrorDomain, [Int(ENOSPC), Int(EDQUOT)].contains(dieser.code) { return .platzVoll }
            naechster = dieser.userInfo[NSUnderlyingErrorKey] as? any Error
        }
        return nil
    }

    private func quellordner(_ gut: Gut) -> URL { Quellordner.url(für: gut.modus, in: plan.quellen[gut.quelle].ordner) }
    private func zielordner(_ gut: Gut) -> URL { Quellordner.url(für: gut.modus, in: ziel) }

    private func istErreichbar(_ ordner: URL) -> Bool {
        Eintrag(ordner, folgen: true)?.art == .ordner && access(ordner.path, R_OK | W_OK | X_OK) == 0
    }

    /// Verschiebt eine Datei. Das Original wird erst gelöscht, wenn am Ziel unter dem endgültigen Namen
    /// eine Datei liegt, die Byte für Byte gleich und auf den Datenträger geschrieben ist. Falsch, wenn es
    /// die Datei inzwischen nicht mehr gibt.
    private func verschiebe(_ gut: Gut) async throws -> Bool {
        // Vor `createDirectory`: Das legte einen verschwundenen Zielordner leer neu an.
        guard istErreichbar(quellordner(gut)), istErreichbar(zielordner(gut)) else { throw OrdnerNichtErreichbar() }
        let original = quellordner(gut).appendingPathComponent(gut.pfad)
        // Inzwischen gelöscht oder von Hand verschoben: nichts zu tun.
        if Eintrag.fehlt(original) { return false }
        guard let vorher = Eintrag(original), vorher.art == .datei else { throw CocoaError(.fileReadUnknown) }
        let ordner = zielordner(gut).appendingPathComponent(gut.pfad).deletingLastPathComponent()
        try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)

        var nummer = 1
        while true {
            let name = Quellordner.dateiname(gut.name, nummer: nummer)
            let endgueltig = ordner.appendingPathComponent(name)
            if let dort = Eintrag(endgueltig) {
                // Dieselbe Datei über einen anderen Weg: Mit dem Original verschwände sie ganz.
                if dort.stelle == vorher.stelle { throw CocoaError(.fileWriteFileExists) }
                if dort.art == .datei, dort.groesse == vorher.groesse, try Self.inhaltsgleich(original, endgueltig) {
                    if nummer > 1 { try await pruefeKennung(gut, original: original, umbenannt: endgueltig) }
                    try dateien.schreibeFest(endgueltig)
                    try loesche(original, wenn: vorher)
                    return true
                }
                nummer += 1
                continue
            }

            let kopie = try Self.ablage(in: ziel).appendingPathComponent(name)
            defer { try? FileManager.default.removeItem(at: kopie.deletingLastPathComponent()) }
            try dateien.kopiere(original, nach: kopie)
            try dateien.schreibeFest(kopie)
            guard try Self.inhaltsgleich(original, kopie) else { throw Hindernis(grund: .nichtKopiert) }
            if nummer > 1 { try await pruefeKennung(gut, original: original, umbenannt: kopie) }
            guard Eintrag(original) == vorher else { throw Hindernis(grund: .nichtKopiert) }
            // Scheitert, statt zu überschreiben, wenn der Name inzwischen vergeben ist; dann von vorn.
            guard renamex_np(kopie.path, endgueltig.path, UInt32(RENAME_EXCL)) == 0 else {
                if errno == EEXIST { continue }
                throw POSIXError(.init(rawValue: errno) ?? .EIO)
            }
            try loesche(original, wenn: vorher)
            return true
        }
    }

    /// Löscht das Original nur, wenn es noch dieselbe Datei ist, die verglichen wurde. Hat sie jemand
    /// inzwischen ersetzt oder geändert, gibt es die neue Fassung am Ziel noch nicht.
    private func loesche(_ original: URL, wenn vorher: Eintrag) throws {
        guard Eintrag(original) == vorher else { throw Hindernis(grund: .nichtKopiert) }
        do {
            try dateien.loesche(original)
        } catch {
            print("Original nicht gelöscht: \(error)")
            throw Hindernis(grund: .nichtGeloescht)
        }
    }

    /// Ohne Tags steckt der Dateiname in der Kennung. Unter einem anderen Namen fände Lauscher dann
    /// Fortschritt, Lesezeichen und Bewertung nicht wieder; so eine Datei bleibt lieber liegen.
    private func pruefeKennung(_ gut: Gut, original: URL, umbenannt: URL) async throws {
        guard Bibliothek.istAudio(original) else { return }
        let neuerPfad = ((gut.pfad as NSString).deletingLastPathComponent as NSString).appendingPathComponent(umbenannt.lastPathComponent)
        let bleibt: Bool
        switch gut.modus {
        case .hoerbuecher:
            let vorher = await Bibliothek.buch(aus: original, pfad: gut.pfad).buch
            let nachher = await Bibliothek.buch(aus: umbenannt, pfad: neuerPfad).buch
            bleibt = vorher.kennung == nachher.kennung && vorher.fruehereKennung == nachher.fruehereKennung
        case .musik:
            let vorher = await Bibliothek.titel(aus: original, pfad: gut.pfad).titel
            let nachher = await Bibliothek.titel(aus: umbenannt, pfad: neuerPfad).titel
            bleibt = vorher.kennung == nachher.kennung
        }
        try Task.checkCancellation()
        guard bleibt else { throw Hindernis(grund: .nameVergeben) }
    }

    /// Der Ordner einer verschobenen Datei und die darüber, soweit sie jetzt leer sind; der Quellordner
    /// bleibt. Gleich nach jeder Datei, damit auch nach einem Absturz keine leeren Alben zurückbleiben.
    private func entferneLeereOrdner(ueber gut: Gut) {
        var teile = gut.pfad.split(separator: "/").dropLast()
        // `rmdir` entfernt nur, was wirklich leer ist.
        while !teile.isEmpty, rmdir(quellordner(gut).appendingPathComponent(teile.joined(separator: "/")).path) == 0 {
            teile = teile.dropLast()
        }
    }

    // MARK: - Ablage für halbe Kopien

    /// Ein neuer, versteckter Ordner am Ziel. Die Kopie entsteht darin und kommt erst fertig und geprüft
    /// an ihren Platz; so liest die Bibliothek nie eine halbe.
    private static func ablage(in ziel: URL) throws -> URL {
        let ordner = alleAblagen(in: ziel).appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        return ordner
    }

    /// Entfernt halbe Kopien. Nur, solange kein Lauf nach `ziel` kopiert.
    static func raeumeAuf(in ziel: URL) {
        try? FileManager.default.removeItem(at: alleAblagen(in: ziel))
    }

    private static func alleAblagen(in ziel: URL) -> URL {
        ziel.appendingPathComponent(".lauscher-umzug", isDirectory: true)
    }

    // MARK: - Dateien vergleichen

    /// Was `stat` über einen Eintrag sagt. Gleich heißt: dieselbe Datei, seither nicht geändert.
    private struct Eintrag: Hashable {
        enum Art { case datei, ordner, anderes }
        struct Stelle: Hashable { let geraet: dev_t, nummer: ino_t }

        let art: Art
        let stelle: Stelle
        let groesse: Int64
        let sekunden: Int, nanosekunden: Int

        /// Ob es dort sicher nichts gibt. Lässt es sich nicht feststellen, ist das etwas anderes.
        static func fehlt(_ url: URL) -> Bool {
            var werte = stat()
            return lstat(url.path, &werte) != 0 && errno == ENOENT
        }

        /// Nil, wenn es ihn nicht gibt oder er sich nicht ansehen lässt (`fehlt`). `folgen`: Verweisen folgen; sonst sind sie `anderes`.
        init?(_ url: URL, folgen: Bool = false) {
            var werte = stat()
            guard (folgen ? stat(url.path, &werte) : lstat(url.path, &werte)) == 0 else { return nil }
            art = switch werte.st_mode & S_IFMT {
            case S_IFREG: .datei
            case S_IFDIR: .ordner
            default: .anderes
            }
            stelle = Stelle(geraet: werte.st_dev, nummer: werte.st_ino)
            groesse = Int64(werte.st_size)
            sekunden = werte.st_mtimespec.tv_sec
            nanosekunden = werte.st_mtimespec.tv_nsec
        }
    }

    /// Vergleicht stückweise: Ein Hörbuch kann größer sein als der Arbeitsspeicher.
    private static func inhaltsgleich(_ eine: URL, _ andere: URL) throws -> Bool {
        let links = try FileHandle(forReadingFrom: eine), rechts = try FileHandle(forReadingFrom: andere)
        defer {
            try? links.close()
            try? rechts.close()
        }
        // Die Kopie vom Datenträger lesen, nicht aus dem Zwischenspeicher.
        _ = fcntl(rechts.fileDescriptor, F_NOCACHE, 1)
        while true {
            try Task.checkCancellation()
            let weiter: Bool? = try autoreleasepool {
                let a = try links.read(upToCount: 1 << 20) ?? Data(), b = try rechts.read(upToCount: 1 << 20) ?? Data()
                return a != b ? nil : !a.isEmpty
            }
            guard let weiter else { return false }
            if !weiter { return true }
        }
    }
}
