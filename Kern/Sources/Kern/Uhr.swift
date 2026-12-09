import Foundation

/// Liefert die aktuelle Zeit. In der App die Systemuhr, im Test ein Fake.
@MainActor
public protocol Uhr {
    var jetzt: Date { get }
}

public struct Systemuhr: Uhr {
    public init() {}
    public var jetzt: Date { Date() }
}
