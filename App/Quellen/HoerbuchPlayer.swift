import Kern
import SwiftUI

/// Der Hörbuch-Player nach Mockup (Seite „Player“): Cover, Name, „Kapitel n von m“ öffnet die
/// Kapitelliste, Buchbalken, Balken zum Spulen im aktuellen Kapitel, Kapitel vor/zurück, ±15/30 s
/// und Play/Pause; unten „Tempo“ öffnet das Tempo-Fenster, „Lesezeichen“ setzt eines an der
/// aktuellen Stelle; „…“ oben rechts ist das Menü des Buchs. Ausgabe kommt mit einem späteren Ticket.
struct HoerbuchPlayer: View {
    let steuerung: Abspielsteuerung
    /// Alle Bücher, für „Zur Serie hinzufügen…“ im „…“-Menü.
    let buecher: [Buch]
    @Environment(\.dismiss) private var schliessen
    /// Welches Fenster über dem Player liegt.
    @State private var fenster: Fenster?
    @State private var lesezeichenOffen = false
    private enum Fenster: Identifiable {
        case kapitel, lesezeichen, tempo
        var id: Self { self }
    }
    /// Wie weit der Player nach unten gezogen ist; ab `schliessweg` schließt er beim Loslassen.
    @State private var zug: CGFloat = 0
    private static let schliessweg: CGFloat = 120

    var body: some View {
        if let buch = steuerung.buch {
            VStack(spacing: 0) {
                kopf(buch)
                // Höchstens 250; wird der Platz knapp (große Schrift, kleines iPhone), schrumpft das
                // Cover, nicht der Text darunter.
                Cover(buch: buch, radius: 10, mitName: true)
                    .frame(maxWidth: 250, maxHeight: 250)
                    .shadow(color: .black.opacity(0.2), radius: 18, y: 14)
                    .padding(.top, 18)
                    .padding(.bottom, 26)
                    .layoutPriority(1)
                Text(buch.name)
                    .font(.title2.weight(.bold))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                if let sprecher = buch.sprecher {
                    Text("gelesen von \(sprecher)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Sterneleiste(sterne: steuerung.daten.sterne(von: buch), setzen: {
                    steuerung.daten.setze(sterne: $0, von: buch)
                }, groesse: 18)
                if let kapitelangabe = steuerung.kapitelangabe {
                    Button {
                        fenster = .kapitel
                    } label: {
                        HStack(spacing: 4) {
                            Text(kapitelangabe)
                            Image(systemName: "chevron.down")
                                .font(.caption.weight(.semibold))
                        }
                        .font(.subheadline)
                        .foregroundStyle(Color.secondary)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(.rect)
                    }
                    .accessibilityLabel(kapitelangabe)
                    .accessibilityHint("Öffnet die Kapitelliste")
                } else if case let anzahl = steuerung.daten.lesezeichen(für: buch).count, anzahl > 0 {
                    // Ohne Kapitelmarken gibt es keine Kapitelangabe; die Lesezeichen bleiben erreichbar.
                    Button {
                        fenster = .lesezeichen
                    } label: {
                        HStack(spacing: 4) {
                            Text(anzahl == 1 ? "1 Lesezeichen" : "\(anzahl) Lesezeichen")
                            Image(systemName: "chevron.down")
                                .font(.caption.weight(.semibold))
                                .accessibilityHidden(true)
                        }
                        .font(.subheadline)
                        .foregroundStyle(Color.secondary)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(.rect)
                    }
                    .accessibilityHint("Öffnet die Lesezeichen")
                }
                Buchbalken(steuerung: steuerung)
                    .padding(.top, 12)
                // Die Fläche zum Greifen ist 44 hoch und reicht über den Buchbalken, der nicht antippbar ist.
                Kapitelbalken(steuerung: steuerung)
                    .padding(.top, -8)
                Text(buchrest(buch))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.top, 4)
                knoepfe
                    .padding(.top, 18)
                Spacer(minLength: 0)
                unten
                    .padding(.bottom, 8)
            }
            .padding(.horizontal, 28)
            .padding(.top, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.background)
            .offset(y: zug)
            // Die Geste „Zurück“ von VoiceOver (Z mit zwei Fingern) schließt wie Herunterziehen.
            .accessibilityAction(.escape) { schliessen() }
            // Ganze Seite statt Karte: Herunterziehen schließt wie bei einem Sheet.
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
            // Kapitelliste in voller Höhe von unten, nur oben abgerundet (Mockup „Kapitel und
            // Lesezeichen“); Tempo als niedriges Fenster (Mockup „Tempo wählen“), das seine Höhe selbst
            // nach dem Inhalt setzt.
            .sheet(item: $fenster) { fenster in
                Group {
                    switch fenster {
                    case .kapitel:
                        Kapitelliste(steuerung: steuerung)
                            .presentationDetents([.large])
                    case .lesezeichen:
                        Kapitelliste(steuerung: steuerung, tab: .lesezeichen)
                            .presentationDetents([.large])
                    case .tempo:
                        TempoFenster(steuerung: steuerung)
                    }
                }
                .presentationDragIndicator(.visible)
                .presentationBackground(.background)
            }
            .buchaktionen(steuerung: steuerung, buecher: buecher)
        }
    }

    /// Untere Leiste nach Mockup: drei Spalten, Tempo links, Lesezeichen in der Mitte; Ausgabe folgt
    /// mit einem späteren Ticket, ihre Spalte bleibt bis dahin leer.
    private var unten: some View {
        HStack(spacing: 0) {
            Button {
                fenster = .tempo
            } label: {
                VStack(spacing: 4) {
                    Text(Zeitangabe.tempo(steuerung.tempo))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text("Tempo")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Tempo \(Zeitangabe.tempo(steuerung.tempo))")
            .accessibilityHint("Öffnet die Tempo-Wahl")
            Button {
                lesezeichenOffen = true
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: "bookmark")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(.primary)
                    Text("Lesezeichen")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Lesezeichen setzen")
            .accessibilityHint("Setzt ein Lesezeichen an der aktuellen Stelle, optional mit Notiz")
            Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
        }
        // Bei großer Schrift gibt das Cover nach, nicht diese Leiste.
        .fixedSize(horizontal: false, vertical: true)
        .lesezeichenSetzen(isPresented: $lesezeichenOffen, steuerung: steuerung)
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
                .grossanzeige("Player schließen", symbol: "chevron.down")
                Spacer()
                Menu {
                    Buchmenue(buch: buch, steuerung: steuerung, mitLoeschen: false)
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.title3.weight(.semibold))
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Mehr")
                .grossanzeige("Mehr", symbol: "ellipsis")
            }
        }
        .foregroundStyle(.primary)
    }

    private func buchrest(_ buch: Buch) -> String {
        "Buch: noch \(Zeitangabe.dauer(steuerung.restzeitBeiTempo)) · \(steuerung.prozentGehoert) %"
    }

    /// Kapitel vor/zurück; ohne Kapitelmarken bleibt nur der Platz, damit die Mitte nicht springt.
    @ViewBuilder
    private func kapitelknopf(
        _ symbol: String, _ bezeichnung: String, aktiv: Bool, aktion: @escaping () -> Void
    ) -> some View {
        if steuerung.buch?.hatKapitelmarken == true {
            Button(action: aktion) {
                Image(systemName: symbol).font(.system(size: 22))
                    .foregroundStyle(.secondary)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel(bezeichnung)
            .grossanzeige(bezeichnung, symbol: symbol)
            .disabled(!aktiv)
        } else {
            Color.clear.frame(width: 44, height: 44)
        }
    }

    private var knoepfe: some View {
        HStack {
            kapitelknopf("backward.end.fill", "Vorheriges Kapitel", aktiv: true) {
                steuerung.kapitelZurueck()
            }

            Spacer(minLength: 0)
            Button {
                steuerung.zurueckspringen()
            } label: {
                Image(systemName: "gobackward.15").font(.system(size: 30))
                    .frame(width: 56, height: 56)
            }
            .accessibilityLabel("15 Sekunden zurück")
            .grossanzeige("15 Sekunden zurück", symbol: "gobackward.15")
            Spacer(minLength: 0)

            Button {
                steuerung.abspielenOderPausieren()
            } label: {
                Image(systemName: steuerung.spielt ? "pause.fill" : "play.fill")
                    .font(.system(size: 28))
                    .foregroundStyle(steuerung.daten.akzentfarbe.schrift)
                    .frame(width: 72, height: 72)
                    .background(Circle().fill(.tint))
            }
            .accessibilityLabel(steuerung.spielt ? "Pause" : "Abspielen")
            .grossanzeige(steuerung.spielt ? "Pause" : "Abspielen", symbol: steuerung.spielt ? "pause.fill" : "play.fill")
            Spacer(minLength: 0)

            Button {
                steuerung.vorspringen()
            } label: {
                Image(systemName: "goforward.30").font(.system(size: 30))
                    .frame(width: 56, height: 56)
            }
            .accessibilityLabel("30 Sekunden vor")
            .grossanzeige("30 Sekunden vor", symbol: "goforward.30")
            Spacer(minLength: 0)

            kapitelknopf("forward.end.fill", "Nächstes Kapitel", aktiv: steuerung.hatNaechstesKapitel) {
                steuerung.kapitelVor()
            }
        }
        .foregroundStyle(.primary)
    }
}

/// Balken zum Spulen im aktuellen Kapitel, mit verstrichener und verbleibender Zeit des Kapitels. Der
/// Balken ist 4 hoch, die Fläche zum Greifen 44.
private struct Kapitelbalken: View {
    let steuerung: Abspielsteuerung
    /// Position im Kapitel, solange der Finger zieht.
    @State private var gezogen: TimeInterval?

    var body: some View {
        if let kapitel = steuerung.kapitel, kapitel.dauer > 0 {
            let imKapitel = gezogen ?? steuerung.positionImKapitel
            VStack(spacing: 0) {
                GeometryReader { geometrie in
                    let breite = geometrie.size.width
                    let x = breite * imKapitel / kapitel.dauer
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color(.systemFill)).frame(height: 4)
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
                .frame(height: 44)
                HStack {
                    Text(Zeitangabe.uhr(imKapitel))
                    Spacer()
                    // Restzeit des Kapitels beim gewählten Tempo, wie die des Buchs.
                    Text("−" + Zeitangabe.uhr(max(kapitel.dauer - imKapitel, 0) / steuerung.tempo))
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

extension Abspielsteuerung {
    /// Gehörter Anteil des Buchs in ganzen Prozent, abgerundet.
    var prozentGehoert: Int { Zeitangabe.prozent(anteilGehoert) }

    /// „Kapitel 12 von 38“; ohne Kapitelmarken nichts.
    var kapitelangabe: String? {
        buch.flatMap { Zeitangabe.kapitelangabe(position, in: $0) }
    }
}
