import Foundation

/// Spielt eine Datei ab. In der App AVFoundation, im Test ein Fake.
@MainActor
public protocol AudioEngine: AnyObject {
    /// Lädt `url` und steht danach pausiert bei `position`. Eine Vormerkung verfällt. `modus` sagt, ob
    /// Sprache oder Musik kommt; danach richtet sich, wie das Tempo die Tonhöhe hält.
    ///
    /// `ueberblenden` über 0: Die laufende Datei bricht nicht ab, sondern klingt über so viele Sekunden
    /// aus; die neue setzt mit `abspielen` leise ein und wird in derselben Zeit lauter. Lief nichts,
    /// gilt 0.
    func laden(_ url: URL, als modus: Modus, ab position: TimeInterval, ueberblenden: TimeInterval)
    /// Merkt `url` als nächste Datei vor (nil: keine); ersetzt eine frühere Vormerkung. Endet die
    /// aktuelle Datei, läuft die vorgemerkte ohne Lücke weiter, und statt `beiEnde` kommt `beiWechsel`:
    /// Die Steuerung lädt sie dann nicht noch einmal.
    ///
    /// `ueberblenden` über 0: So viele Sekunden vor dem Ende setzt die vorgemerkte Datei ein, während
    /// die aktuelle ausklingt; `beiWechsel` kommt, sobald die Überblendung beginnt. 0: lückenlos.
    func vormerken(_ url: URL?, ueberblenden: TimeInterval)
    /// Hält an und gibt die Datei frei (etwa weil sie gelöscht wird); danach ist nichts geladen und
    /// nichts vorgemerkt.
    func entladen()
    func abspielen()
    func pausieren()
    func spulen(zu position: TimeInterval)
    /// Wiedergabetempo, 1 = normal; die Tonhöhe bleibt gleich. Gilt auch für später geladene Dateien.
    func setzeTempo(_ tempo: Double)
    /// Meldet während der Wiedergabe regelmäßig die Position.
    var beiFortschritt: ((TimeInterval) -> Void)? { get set }
    /// Meldet, dass die Datei zu Ende gespielt ist und nichts vorgemerkt war.
    var beiEnde: (() -> Void)? { get set }
    /// Meldet, dass die Datei zu Ende ist und die vorgemerkte ab 0 läuft.
    var beiWechsel: (() -> Void)? { get set }
    /// Meldet, dass das System die Wiedergabe angehalten hat (Anruf, Kopfhörer abgezogen).
    var beiAnhalten: (() -> Void)? { get set }
}

extension AudioEngine {
    /// Laden ohne Überblendung.
    public func laden(_ url: URL, als modus: Modus, ab position: TimeInterval) {
        laden(url, als: modus, ab: position, ueberblenden: 0)
    }

    /// Vormerken ohne Überblendung: lückenlos.
    public func vormerken(_ url: URL?) {
        vormerken(url, ueberblenden: 0)
    }
}
