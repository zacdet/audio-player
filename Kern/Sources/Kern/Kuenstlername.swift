import Foundation

/// Zerlegt Künstlernamen mehrerer Beteiligter („A & B“, „A, B“, „A feat. B“, „A; B“) in ihre Teile.
enum Kuenstlername {
    /// Die Teile eines Albumkünstlers, unter denen sein Album steht. `;` trennt immer (Mehrfachwert-Tag);
    /// die übrigen Trenner nur, wenn ein Teil in `bekannt` (normalisiert) liegt, also selbst Albumkünstler
    /// ist. Sonst bleibt der Name ganz, damit Bandnamen wie „Angus & Julia Stone“ nicht zerfallen.
    static func teile(von name: String, bekannt: Set<String>) -> [String] {
        harteTeile(von: name).flatMap { teil -> [String] in
            let weich = weicheTeile(von: teil)
            return weich.contains(where: { bekannt.contains(Buchkennung.normalisiert($0)) }) ? weich : [teil]
        }
    }

    /// Alle Teile ohne Rücksicht auf bekannte Namen, für die Suche nach einem passenden Künstler.
    static func alleTeile(von name: String) -> [String] {
        harteTeile(von: name).flatMap(weicheTeile)
    }

    /// Die Teile nach `;`, dem Trenner von Mehrfachwert-Tags; er trennt immer.
    static func harteTeile(von name: String) -> [String] {
        bereinigt(name.split(separator: ";").map(String.init), sonst: name)
    }

    /// Die Teile nach `, `, ` & `, ` feat. `, ` ft. `, ` featuring `, ` x `, ` / ` (Groß- und
    /// Kleinschreibung egal, nur mit Leerzeichen, damit „AC/DC“ ganz bleibt). Ob sie gelten, entscheidet
    /// `teile(von:bekannt:)`.
    private static func weicheTeile(von name: String) -> [String] {
        let teile = name.split(separator: /(?i)\s*,\s+|\s+(?:&|feat\.|ft\.|featuring|x|\/)\s+/).map(String.init)
        return bereinigt(teile, sonst: name)
    }

    /// Ohne Leerzeichen am Rand, ohne leere Teile und ohne doppelte (normalisiert).
    private static func bereinigt(_ teile: [String], sonst name: String) -> [String] {
        var gesehen: Set<String> = []
        let ergebnis = teile
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && gesehen.insert(Buchkennung.normalisiert($0)).inserted }
        return ergebnis.isEmpty ? [name] : ergebnis
    }
}
