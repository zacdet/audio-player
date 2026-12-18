import Kern
import SwiftUI

/// Das Cover eines Buchs, Titels oder Albums, sonst eine ruhige Farbfläche mit dem Namen.
struct Cover: View {
    /// Wechselt sie, lädt das Bild neu.
    private let kennung: String
    private let name: String
    private let hatCover: Bool
    private let laden: @Sendable () async -> Data?
    var radius: CGFloat = 5
    /// Ob der Name auf der Farbfläche steht (im Player; in Listen ist sie zu klein dafür).
    var mitName = false

    @State private var bild: UIImage?

    /// Das eingebettete Cover eines Buchs.
    init(buch: Buch, radius: CGFloat = 5, mitName: Bool = false) {
        kennung = "buch:" + buch.id
        name = buch.name
        hatCover = buch.hatCover
        laden = { await Bibliothek.cover(von: buch) }
        self.radius = radius
        self.mitName = mitName
    }

    /// Eingebettetes Cover eines Titels, sonst `cover.jpg`/`folder.jpg` im Ordner.
    init(titel: Titel, radius: CGFloat = 5, mitName: Bool = false) {
        kennung = "titel:" + titel.id
        name = titel.album
        hatCover = titel.hatCover
        laden = { await Bibliothek.cover(von: titel) }
        self.radius = radius
        self.mitName = mitName
    }

    /// `cover.jpg`/`folder.jpg` im Albumordner, sonst das Cover des ersten Titels, der eines hat.
    init(album: Album, radius: CGFloat = 5, mitName: Bool = false) {
        kennung = "album:" + album.id
        name = album.name
        hatCover = album.hatCover
        laden = { await Bibliothek.cover(von: album) }
        self.radius = radius
        self.mitName = mitName
    }

    var body: some View {
        Rectangle()
            .fill(Self.farbe(für: name))
            .overlay {
                if let bild {
                    Image(uiImage: bild).resizable().scaledToFill()
                } else if mitName {
                    Text(name)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.9))
                        .multilineTextAlignment(.center)
                        // Kleine Kacheln und große Schrift: lieber kleiner als abgeschnitten.
                        .minimumScaleFactor(0.5)
                        .padding(20)
                }
            }
            .aspectRatio(1, contentMode: .fit)
            .clipShape(.rect(cornerRadius: radius))
            .accessibilityHidden(true)
            .task(id: kennung) {
                bild = nil
                guard hatCover, let daten = await laden() else { return }
                bild = UIImage(data: daten)
            }
    }

    /// Gedämpfte Farben aus dem Mockup; derselbe Name ergibt immer dieselbe Farbe.
    private static let farben: [Color] = [
        0x5B6B5A, 0x7A4E3B, 0x46607A, 0x8A8064, 0x4B3B5C, 0x3F362B, 0x2B3A55, 0x8C7A6B,
    ].map { Color(red: Double($0 >> 16 & 0xFF) / 255, green: Double($0 >> 8 & 0xFF) / 255, blue: Double($0 & 0xFF) / 255) }

    static func farbe(für name: String) -> Color {
        let summe = name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
        return farben[summe % farben.count]
    }
}
