package io.github.zacdet.audioplayer.kern

import java.io.File
import kotlin.test.Test
import org.junit.jupiter.api.DisplayName

// Testpunkt 3: Bibliotheksdaten und Erkennung. Position hängt am Buch, nicht am Pfad.

@DisplayName("Bibliotheksdaten: Position je Buch")
class BibliotheksdatenTest {
    // Eine Kopie des Hörbücher-Fixtures, die der Test umbauen darf.
    private fun eigenerQuellordner(): File {
        val quelle = hoerbuchfixtures
        val ziel = neuerOrdner()
        kopiere(quelle, ziel)
        return ziel
    }

    private fun buch(name: String, ordner: File): Buch {
        val buecher = buecher(ordner)
        return (buecher.firstOrNull { it.name == name })!!
    }

    // Hört `name` bis `position`, pausiert, und gibt die Position nach einem Neustart zurück,
    // nachdem `umbauen` die Dateien verändert hat.
    private fun positionNachUmbau(name: String, position: Double, speicher: Speicher, umbauen: (File) -> Unit): Double {
        val ordner = eigenerQuellordner()
        val engine = FakeEngine()
        val vorher = Abspielsteuerung(engine = engine, daten = Bibliotheksdaten(speicher))
        vorher.abspielen(buch(name, ordner))
        engine.laeuftBis(position)
        vorher.pausieren()

        umbauen(ordner)

        val nachher = Abspielsteuerung(engine = FakeEngine(), daten = Bibliotheksdaten(speicher))
        nachher.abspielen(buch(name, ordner))
        return nachher.position
    }

    @Test
    @DisplayName("Position bleibt nach Umbenennen der Datei erhalten")
    fun umbenennen() {
        val position = positionNachUmbau("Der zweite Band", 1.5, SpeicherImArbeitsspeicher()) { ordner ->
            verschiebe(ordner.resolve("Die Testreihe/Band 2 [dQw4w9WgXcQ].m4b"),
                ordner.resolve("Die Testreihe/Zweiter Band.m4b")
            )
        }
        gleich(position, 1.5)
    }

    @Test
    @DisplayName("Position bleibt nach Verschieben der Datei erhalten")
    fun verschieben() {
        val position = positionNachUmbau("Ohne Titel", 1.25, SpeicherImArbeitsspeicher()) { ordner ->
            val neu = ordner.resolve("Neuer Ordner")
            neu.mkdirs()
            verschiebe(ordner.resolve("Ohne Titel [aBcDeFgHiJ0].mp3"),
                neu.resolve("Ohne Titel [aBcDeFgHiJ0].mp3")
            )
        }
        gleich(position, 1.25)
    }

    @Test
    @DisplayName("Ein anderes Buch mit anderem Namen bekommt keine fremde Position")
    fun fremdesBuch() {
        val ordner = eigenerQuellordner()
        val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())
        val engine = FakeEngine()
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(buch("Der zweite Band", ordner))
        engine.laeuftBis(1.5)
        steuerung.pausieren()

        gleich(daten.position(buch("Die lose Folge", ordner)), null)
    }

    @Test
    @DisplayName("Gleicher Name, Länge bis 1 Minute anders: dasselbe Buch; mehr: ein anderes")
    fun erkennungUeberLaenge() {
        val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())
        fun buch(name: String, dauer: Int): Buch {
            return Buch(url = "/tmp/x.m4b", pfad = "x.m4b", originalname = name, dauer = dauer.toDouble())
        }
        daten.merkePosition(900.0, buch("Effi Briest", 36_000))

        gleich(daten.position(buch("effi  briest", 36_050)), 900)
        gleich(daten.position(buch("Effi Briest", 36_100)), null)
    }

    @Test
    @DisplayName("Position übersteht einen Neustart")
    fun neustart() {
        val ablage = temporaereAblage()

        val position = positionNachUmbau(
            "Der zweite Band", 2.25, testspeicher(ablage)
        ) { ordner ->
            verschiebe(ordner.resolve("Die Testreihe/Band 2 [dQw4w9WgXcQ].m4b"),
                ordner.resolve("Band 2.m4b")
            )
        }
        gleich(position, 2.25)

        // Frisch geöffnete Ablage, wie nach einem Neustart der App.
        val neu = Bibliotheksdaten(testspeicher(ablage))
        val ordner = eigenerQuellordner()
        gleich(neu.position(buch("Der zweite Band", ordner)), 2.25)
    }

    @Test
    @DisplayName("Tempo und Position überstehen gemeinsam einen Neustart")
    fun tempoNachNeustart() {
        val ablage = temporaereAblage()
        val effi = Buch(url = "/tmp/e.m4b", pfad = "e.m4b", originalname = "Effi Briest", dauer = 36_000.0)

        val vorher = Bibliotheksdaten(testspeicher(ablage))
        vorher.merkeTempo(1.75, effi)
        vorher.merkePosition(900.0, effi)

        val nachher = Bibliotheksdaten(testspeicher(ablage))
        gleich(nachher.tempo(effi), 1.75)
        gleich(nachher.position(effi), 900)
    }
}
