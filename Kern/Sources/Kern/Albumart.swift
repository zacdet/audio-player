import Foundation

/// Ob ein Album in der Musik unter „Alben“ oder „Singles“ steht.
public enum Albumart: String, Sendable, CaseIterable {
    case album, single
}

extension Album {
    /// Was die Regel sagt, ohne deine Wahl:
    /// 1. Ein Tag sagt es: der MusicBrainz-Typ (`single`, sonst Album) oder der Albumname
    ///    („… - Single“, „… (Single)“; „… - EP“ ist ein Album).
    /// 2. Sonst eine Single, wenn alle Titel denselben Kern haben (ohne Zusätze in Klammern, nach
    ///    „ - “ oder „feat.“): Versionen desselben Songs, oder nur ein Titel.
    public var artNachRegel: Albumart {
        if let typ = titel.lazy.compactMap(\.veroeffentlichungstyp).first {
            return typ.lowercased().hasPrefix("single") ? .single : .album
        }
        if name.contains(/(?i)(\s[-–]\s*single|[(\[]single[)\]])\s*$/) { return .single }
        if name.contains(/(?i)(\s[-–]\s*ep|[(\[]ep[)\]])\s*$/) { return .album }
        return Set(titel.map { Self.kern(von: $0.name) }).count <= 1 ? .single : .album
    }

    /// „Song (Remix) - Radio Edit“, „Song feat. Gast“, „Song [Live]“ → „song“.
    static func kern(von name: String) -> String {
        var kern = name
        for trenner in ["(", "[", " - ", " – ", " feat.", " feat ", " ft.", " featuring "] {
            if let stelle = kern.range(of: trenner, options: .caseInsensitive) {
                kern = String(kern[..<stelle.lowerBound])
            }
        }
        return Buchkennung.normalisiert(kern)
    }
}

extension Bibliotheksdaten {
    /// Deine Wahl, sonst die Regel.
    public func art(von album: Album) -> Albumart {
        gemerkteAlbumart(album.id) ?? album.artNachRegel
    }

    /// Merkt deine Wahl; gleicht sie der Regel, wird nichts gemerkt (dann gilt wieder die Regel).
    public func setze(art: Albumart, von album: Album) {
        merke(albumart: art == album.artNachRegel ? nil : art, fuer: album.id)
    }

    /// Teilt in Alben und Singles. `nachJahr`: je Teil nach Erscheinungsjahr, ohne Jahr am Ende;
    /// sonst bleibt die Reihenfolge.
    public func getrennt(_ alle: [Album], nachJahr: Bool) -> (alben: [Album], singles: [Album]) {
        func ordnen(_ teil: [Album]) -> [Album] {
            guard nachJahr else { return teil }
            return teil.enumerated().sorted { links, rechts in
                switch (links.element.jahr, rechts.element.jahr) {
                case let (l?, r?) where l != r: l < r
                case (.some, nil): true
                case (nil, .some): false
                default: links.offset < rechts.offset
                }
            }.map(\.element)
        }
        let arten = alle.map { art(von: $0) }
        return (
            ordnen(zip(alle, arten).filter { $0.1 == .album }.map(\.0)),
            ordnen(zip(alle, arten).filter { $0.1 == .single }.map(\.0))
        )
    }
}
