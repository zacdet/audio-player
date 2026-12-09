import Foundation
import Kern

/// Zeiten und Tempo so, wie der Player sie zeigt.
enum Zeitangabe {
    /// `7:21` bzw. `1:07:21`.
    static func uhr(_ sekunden: TimeInterval) -> String {
        let s = Int(max(sekunden, 0).rounded(.down))
        let (h, m, r) = (s / 3600, s / 60 % 60, s % 60)
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, r) : String(format: "%d:%02d", m, r)
    }

    /// `8 h 40 min`, `12 min` oder `45 s`.
    static func dauer(_ sekunden: TimeInterval) -> String {
        let s = Int(max(sekunden, 0).rounded())
        let (h, m) = (s / 3600, s / 60 % 60)
        if h > 0 { return "\(h) h \(String(format: "%02d", m)) min" }
        if m > 0 { return "\(m) min" }
        return "\(s) s"
    }

    /// Tempo wie `1×`, `1,25×`, `0,5×`.
    static func tempo(_ tempo: Double) -> String {
        tempo.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: "de_DE"))) + "×"
    }

    /// Eine Stelle im Buch: `Kapitel 9 · 12:40` (Zeit im Kapitel), ohne Kapitelmarken `1:12:40`.
    static func stelle(_ position: TimeInterval, in buch: Buch) -> String {
        guard buch.hatKapitelmarken, let kapitel = buch.kapitel(bei: position),
              let nummer = buch.kapitelnummer(bei: position) else { return uhr(position) }
        return "Kapitel \(nummer) · \(uhr(position - kapitel.beginn))"
    }

    /// `heute`, `gestern`, `3. Dez.`; aus einem anderen Jahr mit Jahr.
    static func tag(_ datum: Date, jetzt: Date = .now) -> String {
        let kalender = Calendar.current
        if kalender.isDate(datum, inSameDayAs: jetzt) { return "heute" }
        if let gestern = kalender.date(byAdding: .day, value: -1, to: jetzt),
           kalender.isDate(datum, inSameDayAs: gestern) { return "gestern" }
        var format = Date.FormatStyle(locale: Locale(identifier: "de_DE")).day().month(.abbreviated)
        if !kalender.isDate(datum, equalTo: jetzt, toGranularity: .year) { format = format.year() }
        return datum.formatted(format)
    }

    /// „Kapitel 12 von 38“; ohne Kapitelmarken nichts.
    static func kapitelangabe(_ position: TimeInterval, in buch: Buch) -> String? {
        guard buch.hatKapitelmarken, let nummer = buch.kapitelnummer(bei: position) else { return nil }
        return "Kapitel \(nummer) von \(buch.kapitel.count)"
    }

    /// Anteil 0…1 in ganzen Prozent, abgerundet.
    static func prozent(_ anteil: Double) -> Int {
        Int((anteil * 100).rounded(.down))
    }
}
