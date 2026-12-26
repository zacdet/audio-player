package io.github.zacdet.audioplayer.kern

import kotlin.test.Test
import org.junit.jupiter.api.DisplayName

// Die Suche über die eingelesene Bibliothek: Sie findet nur Inhalte des aktiven Modus.

@DisplayName("Suche je Modus")
class SucheTest {
    private val buecher = listOf(
        Buch(url = "/tmp/Nacht.m4b", pfad = "Die lange Nacht.m4b", originalname = "Die lange Nacht", autor = "Erika Muster", dauer = 600.0),
        Buch(url = "/tmp/Effi.m4b", pfad = "Effi Briest.m4b", originalname = "Effi Briest", autor = "Theodor Fontane", sprecher = "Gert Westphal", dauer = 600.0),
    )

    private val musik = Musikbibliothek(titel = listOf(
        Titel(url = "/tmp/a.mp3", pfad = "Tag/01 Nachtlied.mp3", name = "Nachtlied", kuenstler = "Die Band", album = "Tag und Traum", titelnummer = 1, dauer = 200.0),
        Titel(url = "/tmp/b.mp3", pfad = "Tag/02 Morgen.mp3", name = "Morgen", kuenstler = "Die Band", album = "Tag und Traum", titelnummer = 2, dauer = 200.0),
        Titel(url = "/tmp/c.mp3", pfad = "Nacht/01 Stille.mp3", name = "Stille", kuenstler = "Chor Süd", album = "Nachtmusik", titelnummer = 1, dauer = 200.0),
    ))

    @Test
    @DisplayName("Derselbe Suchbegriff findet im Modus Hörbücher nur Bücher, im Modus Musik nur Musik")
    fun nurAktiverModus() {
        val imHoerbuch = Suche.treffer("nacht", Modus.HOERBUECHER, buecher = buecher, musik = musik)
        val inMusik = Suche.treffer("nacht", Modus.MUSIK, buecher = buecher, musik = musik)

        gleich(imHoerbuch, Suchergebnis.Hoerbuecher(buecher = listOf(buecher[0])))
        gleich(inMusik, Suchergebnis.Musik(
            kuenstler = listOf(), alben = listOf(musik.alben.firstOrNull { it.name == "Nachtmusik" }!!),
            titel = listOf(musik.titel.firstOrNull { it.name == "Nachtlied" }!!, musik.titel.firstOrNull { it.name == "Stille" }!!)
        ))
    }

    @Test
    @DisplayName("Bücher werden auch über den Sprecher gefunden")
    fun sprecher() {
        gleich(Suche.treffer("westphal", Modus.HOERBUECHER, buecher = buecher, musik = musik), Suchergebnis.Hoerbuecher(buecher = listOf(buecher[1])))
    }

    @Test
    @DisplayName("Mehrere Wörter müssen alle vorkommen, gleich in welchem Feld; Groß- und Kleinschreibung und Akzente zählen nicht")
    fun mehrereWoerter() {
        gleich(Suche.treffer("fontane EFFI", Modus.HOERBUECHER, buecher = buecher, musik = musik), Suchergebnis.Hoerbuecher(buecher = listOf(buecher[1])))
        val chor = Suche.treffer("chor sud", Modus.MUSIK, buecher = buecher, musik = musik)
        gleich(chor, Suchergebnis.Musik(
            kuenstler = listOf(musik.kuenstler.firstOrNull { it.name == "Chor Süd" }!!),
            alben = listOf(musik.alben.firstOrNull { it.name == "Nachtmusik" }!!),
            titel = listOf(musik.titel.firstOrNull { it.name == "Stille" }!!)
        ))
    }

    @Test
    @DisplayName("Ein leerer Suchbegriff findet nichts")
    fun leer() {
        val ergebnis = Suche.treffer("  ", Modus.MUSIK, buecher = buecher, musik = musik)

        wahr(ergebnis.istLeer)
        gleich(ergebnis, Suchergebnis.Musik(kuenstler = listOf(), alben = listOf(), titel = listOf()))
    }
}
