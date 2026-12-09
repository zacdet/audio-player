import Kern
import SwiftUI

/// Der Hörbuch-Player nach Mockup (Seite „Player“): Cover, Name, „Kapitel n von m“ öffnet die
/// Kapitelliste, Buchbalken, Balken zum Spulen im aktuellen Kapitel, Kapitel vor/zurück, ±15/30 s
/// und Play/Pause. Tempo, Lesezeichen und Ausgabe kommen mit späteren Tickets.
struct HoerbuchPlayer: View {
    let steuerung: Abspielsteuerung
    @Environment(\.dismiss) private var schliessen
    @State private var kapitellisteOffen = false

    var body: some View {
        if let buch = steuerung.buch {
            VStack(spacing: 0) {
                kopf(buch)
                Cover(buch: buch, radius: 10, mitName: true)
                    .frame(width: 250, height: 250)
                    .shadow(color: .black.opacity(0.2), radius: 18, y: 14)
                    .padding(.top, 18)
                    .padding(.bottom, 26)
                Text(buch.name)
                    .font(.title2.weight(.bold))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                if buch.hatKapitelmarken, let nummer = steuerung.kapitelnummer {
                    Button {
                        kapitellisteOffen = true
                    } label: {
                        HStack(spacing: 4) {
                            Text("Kapitel \(nummer) von \(buch.kapitel.count)")
                            Image(systemName: "chevron.down")
                                .font(.caption.weight(.semibold))
                        }
                        .font(.subheadline)
                        .foregroundStyle(Color.secondary)
                        .frame(minHeight: 32)
                    }
                    .accessibilityLabel("Kapitel \(nummer) von \(buch.kapitel.count)")
                    .accessibilityHint("Öffnet die Kapitelliste")
                    .padding(.top, 2)
                }
                Buchbalken(buch: buch, position: steuerung.position, kapitelnummer: steuerung.kapitelnummer)
                    .padding(.top, 18)
                Kapitelbalken(steuerung: steuerung)
                    .padding(.top, 2)
                Text(buchrest(buch))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.top, 4)
                knoepfe
                    .padding(.top, 18)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 28)
            .padding(.top, 8)
            .sheet(isPresented: $kapitellisteOffen) {
                Kapitelliste(steuerung: steuerung)
                    .presentationDetents([.medium, .large])
                    // Fest statt Glas: sonst scheinen Play-Knopf und Balken bunt durch die Liste.
                    .presentationBackground(.background)
            }
        }
    }

    private func kopf(_ buch: Buch) -> some View {
        ZStack {
            Text(buch.autor ?? "")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .padding(.horizontal, 52)
            HStack {
                Button {
                    schliessen()
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.title3.weight(.semibold))
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Player schließen")
                Spacer()
            }
        }
        .foregroundStyle(.primary)
    }

    private func buchrest(_ buch: Buch) -> String {
        let prozent = Int((steuerung.anteilGehoert * 100).rounded(.down))
        return "Buch: noch \(Zeitangabe.dauer(buch.dauer - steuerung.position)) · \(prozent) %"
    }

    private var knoepfe: some View {
        HStack {
            Button {
                steuerung.kapitelZurueck()
            } label: {
                Image(systemName: "backward.end.fill").font(.system(size: 22))
                    .foregroundStyle(.secondary)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Vorheriges Kapitel")

            Spacer(minLength: 0)
            Button {
                steuerung.zurueckspringen()
            } label: {
                Image(systemName: "gobackward.15").font(.system(size: 30))
                    .frame(width: 56, height: 56)
            }
            .accessibilityLabel("15 Sekunden zurück")
            Spacer(minLength: 0)

            Button {
                steuerung.abspielenOderPausieren()
            } label: {
                Image(systemName: steuerung.spielt ? "pause.fill" : "play.fill")
                    .font(.system(size: 28))
                    .foregroundStyle(.white)
                    .frame(width: 72, height: 72)
                    .background(Circle().fill(.tint))
            }
            .accessibilityLabel(steuerung.spielt ? "Pause" : "Abspielen")
            Spacer(minLength: 0)

            Button {
                steuerung.vorspringen()
            } label: {
                Image(systemName: "goforward.30").font(.system(size: 30))
                    .frame(width: 56, height: 56)
            }
            .accessibilityLabel("30 Sekunden vor")
            Spacer(minLength: 0)

            Button {
                steuerung.kapitelVor()
            } label: {
                Image(systemName: "forward.end.fill").font(.system(size: 22))
                    .foregroundStyle(.secondary)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Nächstes Kapitel")
            .disabled(!steuerung.hatNaechstesKapitel)
        }
        .foregroundStyle(.primary)
    }
}

/// Balken zum Spulen im aktuellen Kapitel, mit verstrichener und verbleibender Zeit des Kapitels.
private struct Kapitelbalken: View {
    let steuerung: Abspielsteuerung
    /// Position im Kapitel, solange der Finger zieht.
    @State private var gezogen: TimeInterval?

    var body: some View {
        if let kapitel = steuerung.kapitel, kapitel.dauer > 0 {
            let imKapitel = gezogen ?? steuerung.positionImKapitel
            VStack(spacing: 8) {
                GeometryReader { geometrie in
                    let breite = geometrie.size.width
                    let x = breite * imKapitel / kapitel.dauer
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.secondary.opacity(0.25)).frame(height: 4)
                        Capsule().fill(.tint).frame(width: x, height: 4)
                        Circle().fill(.tint)
                            .frame(width: gezogen == nil ? 14 : 20)
                            .offset(x: x - (gezogen == nil ? 7 : 10))
                    }
                    .frame(maxHeight: .infinity)
                    .contentShape(.rect)
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { wert in
                                guard breite > 0 else { return }
                                gezogen = min(max(wert.location.x / breite, 0), 1) * kapitel.dauer
                            }
                            .onEnded { _ in
                                if let gezogen { steuerung.spulen(zu: kapitel.beginn + gezogen) }
                                gezogen = nil
                            }
                    )
                }
                .frame(height: 24)
                HStack {
                    Text(Zeitangabe.uhr(imKapitel))
                    Spacer()
                    Text("−" + Zeitangabe.uhr(kapitel.dauer - imKapitel))
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
            }
            .accessibilityElement()
            .accessibilityLabel("Position im Kapitel")
            .accessibilityValue("\(Zeitangabe.uhr(imKapitel)) von \(Zeitangabe.uhr(kapitel.dauer))")
            .accessibilityAdjustableAction { richtung in
                switch richtung {
                case .increment: steuerung.vorspringen()
                case .decrement: steuerung.zurueckspringen()
                @unknown default: break
                }
            }
        }
    }
}
