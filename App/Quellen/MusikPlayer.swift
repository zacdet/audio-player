import AVKit
import Kern
import SwiftUI

/// Der Musik-Player nach Mockup (Seite „Player“): oben das Album, Cover, Titel und Künstler, Balken
/// zum Spulen im Titel, Shuffle, Zurück, Play/Pause, Weiter, Wiederholen; unten links das
/// Ausgabegerät, rechts „Als Nächstes“. Neben dem Titel „Gefällt mir“, „Gefällt mir nicht“ und
/// „Zu Playlist“, das die Auswahl der eigenen Playlists öffnet. Ein Tipp auf den Künstlernamen öffnet
/// den Künstler, außer bei „Unbekannt“.
struct MusikPlayer: View {
    let steuerung: Abspielsteuerung
    /// Die heutige Bibliothek, in der der Künstler des Titels gesucht wird.
    let musik: Musikbibliothek
    /// Schließt den Player und öffnet den Künstler im Musik-Modus.
    let zuKuenstler: (Kuenstler) -> Void
    @Environment(\.dismiss) private var schliessen
    @State private var alsNaechstesOffen = false
    @State private var playlistWahlOffen = false
    /// Wie weit der Player nach unten gezogen ist; ab `schliessweg` schließt er beim Loslassen.
    @State private var zug: CGFloat = 0
    private static let schliessweg: CGFloat = 120

    var body: some View {
        if let titel = steuerung.titel {
            VStack(spacing: 0) {
                kopf(titel)
                Cover(titel: titel, radius: 12, mitName: true)
                    .shadow(color: .black.opacity(0.18), radius: 18, y: 14)
                    .padding(.top, 24)
                    .padding(.bottom, 28)
                HStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(titel.name)
                            .font(.title3.weight(.bold))
                            .lineLimit(1)
                        kuenstlername(titel)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.trailing, 6)
                    bewertungsknoepfe(titel)
                }
                Titelbalken(steuerung: steuerung, titel: titel)
                    .padding(.top, 22)
                knoepfe
                    .padding(.top, 14)
                Spacer(minLength: 0)
                HStack {
                    Ausgabeknopf()
                        .frame(width: 44, height: 44)
                    Spacer()
                    Button {
                        alsNaechstesOffen = true
                    } label: {
                        HStack(spacing: 8) {
                            Text(alsNaechstesText)
                            Image(systemName: "list.bullet")
                        }
                        .font(.subheadline)
                        .foregroundStyle(Color.secondary)
                        .frame(minHeight: 44)
                    }
                    .accessibilityHint("Zeigt, was als Nächstes läuft")
                }
                .padding(.bottom, 8)
                .sheet(isPresented: $alsNaechstesOffen) {
                    AlsNaechstes(steuerung: steuerung)
                        .presentationDragIndicator(.visible)
                }
            }
            .padding(.horizontal, 28)
            .padding(.top, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.background)
            .offset(y: zug)
            .gesture(
                DragGesture(minimumDistance: 20)
                    .onChanged { wert in
                        guard wert.translation.height > abs(wert.translation.width) else { return }
                        zug = max(wert.translation.height, 0)
                    }
                    .onEnded { _ in
                        if zug > Self.schliessweg {
                            schliessen()
                        } else {
                            withAnimation(.spring) { zug = 0 }
                        }
                    }
            )
        }
    }

    private func kopf(_ titel: Titel) -> some View {
        ZStack {
            VStack(spacing: 0) {
                Text("Album")
                    .font(.caption2.weight(.semibold))
                    .textCase(.uppercase)
                    .tracking(0.6)
                    .foregroundStyle(.secondary)
                Text(titel.album)
                    .font(.footnote.weight(.semibold))
                    .lineLimit(1)
            }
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

    /// Tippbar, wenn es den Künstler in der Bibliothek gibt; „Unbekannt“ bleibt reiner Text.
    @ViewBuilder
    private func kuenstlername(_ titel: Titel) -> some View {
        let text = Text(titel.kuenstler)
            .font(.body)
            .foregroundStyle(.secondary)
            .lineLimit(1)
        if let kuenstler = musik.kuenstler(von: titel) {
            Button {
                zuKuenstler(kuenstler)
            } label: {
                text.frame(minHeight: 28, alignment: .leading)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Öffnet den Künstler")
        } else {
            text
        }
    }

    /// „Gefällt mir“, „Gefällt mir nicht“ (ein zweiter Tipp hebt auf) und „Zu Playlist“, eng beieinander.
    private func bewertungsknoepfe(_ titel: Titel) -> some View {
        let aktuell = steuerung.daten.bewertung(für: titel)
        return HStack(spacing: 0) {
            ForEach(Bewertung.allCases, id: \.self) { bewertung in
                let gesetzt = aktuell == bewertung
                Button {
                    steuerung.bewertungUmschalten(bewertung, für: titel)
                } label: {
                    Image(systemName: bewertung.symbol(gefuellt: gesetzt))
                        .font(.system(size: 20))
                        .foregroundStyle(
                            !gesetzt ? AnyShapeStyle(.primary)
                                : bewertung == .gefaelltMir ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary)
                        )
                        .frame(width: 34, height: 44)
                }
                .accessibilityLabel(gesetzt ? "\(bewertung.playlistname) entfernen" : bewertung.playlistname)
                .accessibilityAddTraits(gesetzt ? .isSelected : [])
            }
            Button {
                playlistWahlOffen = true
            } label: {
                Image(systemName: "text.badge.plus")
                    .font(.system(size: 20))
                    .frame(width: 34, height: 44)
            }
            .accessibilityLabel("Zu Playlist hinzufügen")
            .sheet(isPresented: $playlistWahlOffen) {
                PlaylistWahl(titel: titel, daten: steuerung.daten)
            }
        }
        .foregroundStyle(.primary)
    }

    private var knoepfe: some View {
        HStack {
            Button {
                steuerung.shuffleUmschalten()
            } label: {
                Image(systemName: "shuffle")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(steuerung.shuffle ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Zufallswiedergabe")
            .accessibilityValue(steuerung.shuffle ? "an" : "aus")
            Spacer(minLength: 0)
            Button {
                steuerung.vorigerTitel()
            } label: {
                Image(systemName: "backward.end.fill").font(.system(size: 28))
                    .frame(width: 56, height: 56)
            }
            .accessibilityLabel("Vorheriger Titel")
            Spacer(minLength: 0)
            Button {
                steuerung.abspielenOderPausieren()
            } label: {
                Image(systemName: steuerung.spielt ? "pause.fill" : "play.fill")
                    .font(.system(size: 28))
                    .foregroundStyle(Color(.systemBackground))
                    .frame(width: 72, height: 72)
                    .background(Circle().fill(Color.primary))
            }
            .accessibilityLabel(steuerung.spielt ? "Pause" : "Abspielen")
            Spacer(minLength: 0)
            Button {
                steuerung.naechsterTitel()
            } label: {
                Image(systemName: "forward.end.fill").font(.system(size: 28))
                    .frame(width: 56, height: 56)
            }
            .accessibilityLabel("Nächster Titel")
            Spacer(minLength: 0)
            Button {
                steuerung.wiederholenUmschalten()
            } label: {
                Image(systemName: steuerung.wiederholen == .einer ? "repeat.1" : "repeat")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(steuerung.wiederholen == .aus ? AnyShapeStyle(.secondary) : AnyShapeStyle(.tint))
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Wiederholen")
            .accessibilityValue(wiederholenText)
        }
        .foregroundStyle(.primary)
    }

    private var wiederholenText: String {
        switch steuerung.wiederholen {
        case .aus: "aus"
        case .alle: "alle"
        case .einer: "einer"
        }
    }

    /// „Als Nächstes · 4 Titel“ nach Mockup; ohne Warteschlange nur „Als Nächstes“.
    private var alsNaechstesText: String {
        let anzahl = steuerung.warteschlange.count
        return anzahl == 0 ? "Als Nächstes" : "Als Nächstes · \(anzahl) Titel"
    }
}

/// Balken zum Spulen im Titel, mit verstrichener und verbleibender Zeit.
private struct Titelbalken: View {
    let steuerung: Abspielsteuerung
    let titel: Titel
    /// Position, solange der Finger zieht.
    @State private var gezogen: TimeInterval?

    var body: some View {
        let dauer = max(titel.dauer, 0.001)
        let stelle = min(gezogen ?? steuerung.position, dauer)
        VStack(spacing: 8) {
            GeometryReader { geometrie in
                let breite = geometrie.size.width
                let x = breite * stelle / dauer
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.secondary.opacity(0.25)).frame(height: 4)
                    Capsule().fill(Color.primary).frame(width: x, height: 4)
                    Circle().fill(Color.primary)
                        .frame(width: gezogen == nil ? 14 : 20)
                        .offset(x: x - (gezogen == nil ? 7 : 10))
                }
                .frame(maxHeight: .infinity)
                .contentShape(.rect)
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { wert in
                            guard breite > 0 else { return }
                            gezogen = min(max(wert.location.x / breite, 0), 1) * dauer
                        }
                        .onEnded { _ in
                            if let gezogen { steuerung.spulen(zu: gezogen) }
                            gezogen = nil
                        }
                )
            }
            .frame(height: 24)
            HStack {
                Text(Zeitangabe.uhr(stelle))
                Spacer()
                Text("−" + Zeitangabe.uhr(titel.dauer - stelle))
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
        }
        .accessibilityElement()
        .accessibilityLabel("Position im Titel")
        .accessibilityValue("\(Zeitangabe.uhr(stelle)) von \(Zeitangabe.uhr(titel.dauer))")
        .accessibilityAdjustableAction { richtung in
            switch richtung {
            case .increment: steuerung.spulen(zu: steuerung.position + 10)
            case .decrement: steuerung.spulen(zu: steuerung.position - 10)
            @unknown default: break
            }
        }
    }
}

/// Wählt das Ausgabegerät (AirPlay, Bluetooth, iPhone) über den Dialog des Systems.
struct Ausgabeknopf: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let knopf = AVRoutePickerView()
        knopf.prioritizesVideoDevices = false
        knopf.tintColor = .secondaryLabel
        knopf.activeTintColor = .tintColor
        knopf.accessibilityLabel = "Ausgabegerät wählen"
        return knopf
    }

    func updateUIView(_ knopf: AVRoutePickerView, context: Context) {}
}
