import Foundation

/// Spielt eine Datei ab. In der App AVFoundation, im Test ein Fake.
@MainActor
public protocol AudioEngine: AnyObject {
    /// Lädt `url` und steht danach pausiert bei `position`.
    func laden(_ url: URL, ab position: TimeInterval)
    func abspielen()
    func pausieren()
    func spulen(zu position: TimeInterval)
    /// Wiedergabetempo, 1 = normal; die Tonhöhe bleibt gleich. Gilt auch für später geladene Dateien.
    func setzeTempo(_ tempo: Double)
    /// Meldet während der Wiedergabe regelmäßig die Position.
    var beiFortschritt: ((TimeInterval) -> Void)? { get set }
    /// Meldet, dass die Datei zu Ende gespielt ist.
    var beiEnde: (() -> Void)? { get set }
    /// Meldet, dass das System die Wiedergabe angehalten hat (Anruf, Kopfhörer abgezogen).
    var beiAnhalten: (() -> Void)? { get set }
}
