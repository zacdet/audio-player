package io.github.zacdet.audioplayer.kern

import kotlin.test.Test
import org.junit.jupiter.api.DisplayName

// „Autor ändern…“: Die Korrektur geht den Tags vor, wie beim Namen (#56).

@DisplayName("Bibliotheksdaten: Autor korrigieren")
class AutorKorrekturTest {
    private val buch = Buch(
        url = "/tmp/Wald.mp3", pfad = "Wald.mp3", originalname = "Gespräche im Wald",
        autor = "Hörbuch", dauer = 600.0
    )

    @Test
    @DisplayName("Die Korrektur geht vor, der Autor aus der Datei bleibt bekannt")
    fun korrekturVorTag() {
        val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())

        daten.setzeAutor("Emil Erzähler", buch)

        val korrigiert = daten.korrigiert(buch)
        gleich(korrigiert.autor, "Emil Erzähler")
        gleich(korrigiert.originalautor, "Hörbuch")
        gleich(korrigiert.name, "Gespräche im Wald")
    }

    @Test
    @DisplayName("Leer oder gleich dem Autor aus der Datei hebt die Korrektur auf")
    fun aufheben() {
        val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())
        daten.setzeAutor("Emil Erzähler", buch)

        daten.setzeAutor("  ", buch)
        gleich(daten.korrigiert(buch).autor, "Hörbuch")
        gleich(daten.korrigiert(buch).korrektur, Buchkorrektur.keine)

        daten.setzeAutor("Emil Erzähler", buch)
        daten.setzeAutor("Hörbuch", buch)
        gleich(daten.korrigiert(buch).korrektur, Buchkorrektur.keine)
    }

    @Test
    @DisplayName("Die Suche findet das Buch über den korrigierten Autor")
    fun suche() {
        val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())
        daten.setzeAutor("Emil Erzähler", buch)
        val buecher = daten.korrigiert(listOf(buch))

        val treffer = (Suche.treffer("erzahler", Modus.HOERBUECHER, buecher, Musikbibliothek.leer) as Suchergebnis.Hoerbuecher).buecher

        gleich(treffer.map { it.pfad }, listOf("Wald.mp3"))
    }

    @Test
    @DisplayName("Der Player zeigt den neuen Autor, auch für das geladene Buch")
    fun geladenesBuch() {
        val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())
        val steuerung = Abspielsteuerung(engine = FakeEngine(), daten = daten)
        steuerung.wechsleModus(Modus.HOERBUECHER)
        steuerung.abspielen(buch)

        steuerung.setzeAutor("Emil Erzähler", buch)

        gleich(steuerung.buch?.autor, "Emil Erzähler")
    }

    @Test
    @DisplayName("Die Korrektur übersteht einen Neustart")
    fun neustart() {
        val ablage = temporaereAblage()
        Bibliotheksdaten(testspeicher(ablage)).setzeAutor("Emil Erzähler", buch)

        val neu = Bibliotheksdaten(testspeicher(ablage))
        gleich(neu.korrigiert(buch).autor, "Emil Erzähler")
    }
}
