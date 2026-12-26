package io.github.zacdet.audioplayer.kern

import java.io.File
import kotlin.test.Test
import org.junit.jupiter.api.DisplayName

// Titel und Autor eines Hörbuchs aus Tags und Dateiname (#56).

@DisplayName("Bibliothek: Titel und Autor erkennen")
class TitelUndAutorTest {
    private val tags: File get() = fixtures.resolve("Tags")

    private fun buch(datei: String): Buch {
        val buecher = buecher(tags)
        return (buecher.firstOrNull { it.pfad == datei })!!
    }

    @Test
    @DisplayName("MP3: Der Buchtitel steht im Album, im Titel-Tag nur ein Kapitel")
    fun albumVorTitel() {
        val buch = buch("Track 01.mp3")
        gleich(buch.name, "Das Buch im Album")
        gleich(buch.autor, "Bernd Buchmann")
    }

    @Test
    @DisplayName("M4B: Titel und Album gleich, es bleibt beim Titel")
    fun m4bTitelGleichAlbum() {
        val buch = buch("Weg.m4b")
        gleich(buch.name, "Der lange Weg")
        gleich(buch.autor, "Anna Autorin")
    }

    @Test
    @DisplayName("Steht im Titel-Tag der Interpret, gilt es nicht als Titel")
    fun titelGleichInterpret() {
        val buch = buch("Der stille See.mp3")
        gleich(buch.name, "Der stille See")
        gleich(buch.autor, "Clara Clausen")
    }

    @Test
    @DisplayName("Ohne Interpret ist der Albuminterpret der Autor")
    fun albuminterpret() {
        val buch = buch("Albuminterpret.mp3")
        gleich(buch.name, "Fremde Ufer")
        gleich(buch.autor, "Fritz Fährmann")
    }

    @Test
    @DisplayName("Ohne Interpret, Albuminterpret und Autor ist der Komponist der Autor")
    fun komponist() {
        val buch = buch("Komponist.m4b")
        gleich(buch.name, "Gesang der Steine")
        gleich(buch.autor, "Greta Gräber")
    }

    @Test
    @DisplayName("Ohne Tags: „Autor - Titel“ im Dateinamen wird getrennt")
    fun dateinameAutorTitel() {
        val buch = buch("Dora Dichter - Die Nachtreise.mp3")
        gleich(buch.name, "Die Nachtreise")
        gleich(buch.autor, "Dora Dichter")
    }

    @Test
    @DisplayName("Ohne Tags: „Titel Hörbuch Autor“ wird erkannt, Zusätze wie „(128 kbps)“ fallen weg")
    fun dateinameTitelHoerbuchAutor() {
        val buch = buch("Gespräche im Wald   Hörbuch Emil Erzähler (128 kbps).mp3")
        gleich(buch.name, "Gespräche im Wald")
        gleich(buch.autor, "Emil Erzähler")
    }

    @Test
    @DisplayName("Dateinamen in zerlegter Unicode-Form (ö als o + ¨) und mit „(Hörbuch)“")
    fun dateinamen() {
        val faelle = listOf(
            Triple("Gespra\u0308che im Wald Ho\u0308rbuch Emil Erza\u0308hler", "Gespräche im Wald", "Emil Erzähler"),
            Triple("Emil Erzähler - Gespräche im Wald (Hörbuch)", "Gespräche im Wald", "Emil Erzähler"),
            Triple("Gespräche im Wald [Hörbuch]", "Gespräche im Wald", null),
            Triple("Bindestrich-Titel ohne Autor", "Bindestrich-Titel ohne Autor", null),
            Triple("01 - Band eins", "01 - Band eins", null),
            Triple("Emil Erzähler - Gespräche im Wald Hörbuch", "Gespräche im Wald", "Emil Erzähler"),
        )
        for ((dateiname, titel, autor) in faelle) {
            val ordner = neuerOrdner()
            kopiere(tags.resolve("Dora Dichter - Die Nachtreise.mp3"), ordner.resolve("$dateiname.mp3"))

            val buch = buecher(ordner).single()

            gleich(buch.name.nfc(), titel, dateiname)
            gleich(buch.autor?.nfc(), autor, dateiname)
        }
    }
}
