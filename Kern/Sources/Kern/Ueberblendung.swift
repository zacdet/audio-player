import Foundation

/// Wann und wie lange zwischen zwei Musiktiteln übergeblendet wird (#49). Hörbücher blenden nie über;
/// die Steuerung fragt hier nur bei Musik.
enum Ueberblendung {
    /// Höchstens so lange blendet „Weiter“ von Hand über, damit der Wechsel nicht hart abbricht und
    /// trotzdem sofort folgt.
    static let vonHand: TimeInterval = 2

    /// Sekunden, die von `von` zu `zu` übergeblendet wird; 0 heißt lückenlos. `eingestellt` ist die
    /// Dauer aus den Einstellungen, `vonHand` ein Wechsel per „Weiter“ oder „Zurück“ während der
    /// Wiedergabe.
    static func dauer(von: Titel, zu: Titel, eingestellt: TimeInterval, vonHand: Bool) -> TimeInterval {
        // Derselbe Titel noch einmal (Wiederholen einer) beginnt lückenlos von vorn.
        guard eingestellt > 0, zu.id != von.id, !zu.folgtDirekt(auf: von) else { return 0 }
        let gewuenscht = vonHand ? min(eingestellt, Self.vonHand) : eingestellt
        // Die Überblendung darf keinen der beiden Titel zur Hälfte überdecken.
        return min(gewuenscht, min(von.dauer, zu.dauer) / 2)
    }
}

extension Titel {
    /// Ob der Titel im selben Album direkt nach `vorher` steht: nächste Titelnummer auf derselben CD
    /// oder Titel 1 der nächsten CD. Fehlt eine Titelnummer, lässt sich die Folge nicht prüfen; dann
    /// gilt der Titel als direkt folgend, damit ein Album im Zweifel lückenlos bleibt.
    func folgtDirekt(auf vorher: Titel) -> Bool {
        guard album == vorher.album, kuenstlerDesAlbums == vorher.kuenstlerDesAlbums else { return false }
        guard let nummer = titelnummer, let vorige = vorher.titelnummer else { return true }
        let cd = cdNummer ?? 1
        let vorigeCD = vorher.cdNummer ?? 1
        return (cd == vorigeCD && nummer == vorige + 1) || (cd == vorigeCD + 1 && nummer == 1)
    }
}
