import Kern
import SwiftUI

/// Das eingebettete Cover eines Buchs, sonst eine ruhige Farbfläche mit dem Namen.
struct Cover: View {
    let buch: Buch
    var radius: CGFloat = 5
    /// Ob der Name auf der Farbfläche steht (im Player; in Listen ist sie zu klein dafür).
    var mitName = false

    @State private var bild: UIImage?

    var body: some View {
        Rectangle()
            .fill(Self.farbe(für: buch.name))
            .overlay {
                if let bild {
                    Image(uiImage: bild).resizable().scaledToFill()
                } else if mitName {
                    Text(buch.name)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.9))
                        .multilineTextAlignment(.center)
                        .padding(20)
                }
            }
            .aspectRatio(1, contentMode: .fit)
            .clipShape(.rect(cornerRadius: radius))
            .accessibilityHidden(true)
            .task(id: buch.id) {
                bild = nil
                guard buch.hatCover, let daten = await Bibliothek.cover(von: buch) else { return }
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
