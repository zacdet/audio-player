package io.github.zacdet.audioplayer.kern

import kotlin.test.Test
import org.junit.jupiter.api.DisplayName

// Testpunkt 2: „Gefällt mir nicht“ überspringen; die Audio-Engine ist ein Fake.

@DisplayName("Abspielsteuerung: abgelehnte Titel")
class BewertungAbspielenTest {
    val engine = FakeEngine()
    val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())

    private fun titel(name: String, album: String = "Album"): Titel {
        return Titel(
            url = "/tmp/${album}/${name}.mp3", pfad = "${album}/${name}.mp3", name = name,
            kuenstler = "Band", album = album, dauer = 200.0)
    }

    private val album: List<Titel> get() = listOf("Eins", "Zwei", "Drei", "Vier").map { titel(it) }

    private fun ablehnen(vararg namen: String) {
        for (eintrag in album) if (namen.contains(eintrag.name)) {
            daten.setzeBewertung(Bewertung.GEFAELLT_MIR_NICHT, eintrag)
        }
    }

    // Lässt die Titel bis zum Ende laufen und liefert, was nacheinander lief, ab dem aktuellen.
    private fun spieleBisZumEnde(steuerung: Abspielsteuerung, hoechstens: Int = 20): List<String> {
        val gespielt = mutableListOf(steuerung.titel?.name ?: "-")
        for (i in 0 until hoechstens) {
            engine.wechselt()
            if (!steuerung.spielt) break
            gespielt.add(steuerung.titel?.name ?: "-")
        }
        return gespielt
    }

    @Test
    @DisplayName("Automatisches Weiterspielen überspringt abgelehnte Titel, auch in der Vormerkung")
    fun weiterspielenUeberspringt() {
        ablehnen("Zwei", "Drei")
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(album, 0)

        gleich(engine.vorgemerkt, album[3].url)
        gleich(spieleBisZumEnde(steuerung), listOf("Eins", "Vier"))
    }

    @Test
    @DisplayName("Gezielt gewählt spielt ein abgelehnter Titel; danach geht es ohne abgelehnte weiter")
    fun gezieltGewaehlt() {
        ablehnen("Zwei", "Drei")
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(album, 1)

        gleich(steuerung.titel, album[1])
        wahr(steuerung.spielt)
        gleich(spieleBisZumEnde(steuerung), listOf("Zwei", "Vier"))
    }

    @Test
    @DisplayName("Zufällig beginnt nie mit einem abgelehnten Titel und spielt jeden anderen genau einmal")
    fun shuffleUeberspringt() {
        ablehnen("Eins", "Drei")
        for (i in 0 until 30) {
            val steuerung = Abspielsteuerung(engine = engine, daten = daten)
            steuerung.zufaelligAbspielen(album)

            val gespielt = spieleBisZumEnde(steuerung)
            gleich(gespielt.sorted(), listOf("Vier", "Zwei"))
        }
    }

    @Test
    @DisplayName("Shuffle eingeschaltet, Album ab dem gewählten abgelehnten Titel: er spielt, die übrigen abgelehnten nicht")
    fun shuffleGezielt() {
        ablehnen("Eins", "Drei")
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.setzeShuffle(true)
        steuerung.abspielen(album, 2)

        val gespielt = spieleBisZumEnde(steuerung)
        gleich(gespielt.firstOrNull(), "Drei")
        gleich(gespielt.drop(1).sorted(), listOf("Vier", "Zwei"))
    }

    @Test
    @DisplayName("„Abspielen“ ohne gewählten Titel beginnt beim ersten nicht abgelehnten")
    fun abspielenVonVorn() {
        ablehnen("Eins")
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(album)

        gleich(steuerung.titel, album[1])
        gleich(spieleBisZumEnde(steuerung), listOf("Zwei", "Drei", "Vier"))
    }

    @Test
    @DisplayName("Weiter überspringt abgelehnte Titel wie das automatische Weiterspielen")
    fun weiterUeberspringt() {
        ablehnen("Zwei")
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(album, 0)

        steuerung.naechsterTitel()
        gleich(steuerung.titel, album[2])
    }

    @Test
    @DisplayName("Ein abgelehnter Titel unter „Als Nächstes“ spielt: Er wurde gezielt angehängt")
    fun warteschlangeSpielt() {
        ablehnen("Drei")
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(album, 0)
        steuerung.anhaengen(album[2])

        gleich(spieleBisZumEnde(steuerung), listOf("Eins", "Drei", "Zwei", "Vier"))
    }

    @Test
    @DisplayName("Besteht die Folge nur aus abgelehnten Titeln (Playlist „Gefällt mir nicht“), spielt sie ganz")
    fun nurAbgelehnte() {
        ablehnen("Eins", "Zwei", "Drei", "Vier")
        val abgelehnt = daten.titelMit(Bewertung.GEFAELLT_MIR_NICHT, album)
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(abgelehnt)

        gleich(spieleBisZumEnde(steuerung), listOf("Eins", "Zwei", "Drei", "Vier"))
    }

    @Test
    @DisplayName("Wiederholen alle: nach dem letzten nicht abgelehnten geht es beim ersten nicht abgelehnten weiter")
    fun wiederholenAlle() {
        ablehnen("Eins", "Drei", "Vier")
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.setzeWiederholen(Wiederholen.ALLE)
        steuerung.abspielen(album, 1)

        gleich(engine.vorgemerkt, album[1].url, "Zwei ist der einzige nicht abgelehnte, er läuft wieder")
        gleich(spieleBisZumEnde(steuerung, hoechstens = 3), listOf("Zwei", "Zwei", "Zwei", "Zwei"))
    }

    @Test
    @DisplayName("Zurück überspringt abgelehnte Titel; davor keiner mehr: an den Anfang des Titels")
    fun zurueckUeberspringt() {
        ablehnen("Eins", "Zwei")
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(album, 3)

        steuerung.vorigerTitel()
        gleich(steuerung.titel, album[2])

        engine.laeuftBis(1)
        steuerung.vorigerTitel()
        gleich(steuerung.titel, album[2])
        gleich(steuerung.position, 0)
    }

    @Test
    @DisplayName("„Danach“ zeigt nur, was wirklich läuft: ohne abgelehnte Titel")
    fun danachOhneAbgelehnte() {
        ablehnen("Zwei")
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(album, 0)

        gleich(steuerung.danach.map { it.name }, listOf("Drei", "Vier"))
    }

    @Test
    @DisplayName("Am Ende der Folge steht die Wiedergabe beim ersten nicht abgelehnten Titel")
    fun endeDerFolge() {
        ablehnen("Eins")
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(album, 3)

        engine.wechselt()
        wahr(!steuerung.spielt)
        gleich(steuerung.titel, album[1])
    }

    @Test
    @DisplayName("Bewerten im Player: der zweite Tipp hebt auf; abgelehnt fällt der vorgemerkte Titel heraus")
    fun bewertenWaehrendDerWiedergabe() {
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(album, 0)
        gleich(engine.vorgemerkt, album[1].url)

        steuerung.bewertungUmschalten(Bewertung.GEFAELLT_MIR, album[0])
        gleich(daten.bewertung(album[0]), Bewertung.GEFAELLT_MIR)
        steuerung.bewertungUmschalten(Bewertung.GEFAELLT_MIR, album[0])
        gleich(daten.bewertung(album[0]), null)

        steuerung.bewertungUmschalten(Bewertung.GEFAELLT_MIR_NICHT, album[1])
        gleich(daten.bewertung(album[1]), Bewertung.GEFAELLT_MIR_NICHT)
        gleich(engine.vorgemerkt, album[2].url)

        steuerung.bewertungUmschalten(Bewertung.GEFAELLT_MIR, album[1])
        gleich(daten.bewertung(album[1]), Bewertung.GEFAELLT_MIR, "die andere Bewertung ersetzt die alte")
        gleich(engine.vorgemerkt, album[1].url)
    }

    @Test
    @DisplayName("Ob alle abgelehnt sind, gilt ab dem Start der Folge: Aufheben einer Ablehnung kürzt die Playlist nicht")
    fun nurAbgelehnteBleibt() {
        ablehnen("Eins", "Zwei", "Drei", "Vier")
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(daten.titelMit(Bewertung.GEFAELLT_MIR_NICHT, album))

        steuerung.bewertungUmschalten(Bewertung.GEFAELLT_MIR_NICHT, album[0])
        gleich(daten.bewertung(album[0]), null)
        gleich(spieleBisZumEnde(steuerung), listOf("Eins", "Zwei", "Drei", "Vier"))
    }

    @Test
    @DisplayName("Wird im Album auch der letzte neutrale Titel abgelehnt, bleiben die abgelehnten übersprungen")
    fun letzterNeutralerAbgelehnt() {
        ablehnen("Zwei", "Drei", "Vier")
        val steuerung = Abspielsteuerung(engine = engine, daten = daten)
        steuerung.abspielen(album, 0)

        steuerung.bewertungUmschalten(Bewertung.GEFAELLT_MIR_NICHT, album[0])
        gleich(engine.vorgemerkt, null)
        gleich(spieleBisZumEnde(steuerung), listOf("Eins"))
    }
}
