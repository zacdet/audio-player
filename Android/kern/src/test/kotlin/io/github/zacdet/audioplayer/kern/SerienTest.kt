package io.github.zacdet.audioplayer.kern

import java.io.File
import kotlin.test.Test
import org.junit.jupiter.api.DisplayName

// Testpunkt 1, Serien: aus Ordner und Tags, in fester Reihenfolge.

@DisplayName("Bibliothek: Serien")
class SerienTest {
    private val hoerbuecher: File get() = hoerbuchfixtures

    // Eine MP3 ohne Titel- und Serien-Tags, als Vorlage für Bücher unter beliebigen Pfaden.
    private val ohneTags: File get() = hoerbuecher.resolve("Ohne Titel [aBcDeFgHiJ0].mp3")

    // Ein frischer Quellordner mit Kopien von `ohneTags` unter den angegebenen relativen Pfaden.
    private fun quellordner(pfade: List<String>): File {
        val ordner = neuerOrdner()
        for (pfad in pfade) {
            val ziel = ordner.resolve(pfad)
            ziel.parentFile.mkdirs()
            kopiere(ohneTags, ziel)
        }
        return ordner
    }

    private fun buch(pfad: String, serie: String? = null, teil: String? = null, autor: String? = null): Buch {
        return Buch(
            url = "/Hörbücher/${pfad}", pfad = pfad,
            originalname = pfad.substringAfterLast('/'), autor = autor, dauer = 60.0,
            serieAusTag = serie, teilAusTag = teil)
    }

    @Test
    @DisplayName("Ein Ordner mit Büchern ist eine Serie; nur der direkte Ordner zählt")
    fun ordnerErgibtSerie() {
        val ordner = quellordner(listOf(
            "Erika Muster/Die Ordnerreihe/1 Anfang.mp3",
            "Erika Muster/Die Ordnerreihe/2 Ende.mp3",
            "Erika Muster/Sammelband.mp3",
            "Einzeln.mp3",
        ))

        val serien = Hoerbuchordnung.serien(buecher(ordner))

        // „Erika Muster“ ist nur für das Buch eine Serie, das direkt darin liegt; die Bände in
        // „Die Ordnerreihe“ gehören nicht dazu. „Einzeln“ liegt im Quellordner selbst: keine Serie.
        gleich(serien.map { it.name }, listOf("Die Ordnerreihe", "Erika Muster"))
        gleich(serien.firstOrNull()?.buecher?.map { it.pfad }, listOf(
            "Erika Muster/Die Ordnerreihe/1 Anfang.mp3",
            "Erika Muster/Die Ordnerreihe/2 Ende.mp3",
        ))
        gleich(serien.lastOrNull()?.buecher?.map { it.pfad }, listOf("Erika Muster/Sammelband.mp3"))
    }

    @Test
    @DisplayName("SERIES und PART aus der M4B gehen dem Ordner vor")
    fun tagsVorOrdner() {
        val serien = Hoerbuchordnung.serien(buecher(hoerbuecher))

        // „Band 2“ liegt im Ordner „Die Testreihe“, sein Tag nennt aber „Die Tagreihe“, Teil 2;
        // „Lose Folge“ liegt ohne Ordner und ist laut Tag Teil 1 derselben Serie.
        gleich(serien.map { it.name }, listOf("Die Tagreihe"))
        gleich(serien.firstOrNull()?.buecher?.map { it.name }, listOf("Die lose Folge", "Der zweite Band"))
    }

    @Test
    @DisplayName("Reihenfolge: PART, sonst Nummer am Anfang des Dateinamens")
    fun reihenfolgeTeilVorDateinummer() {
        val serien = Hoerbuchordnung.serien(listOf(
            buch("Reihe/3 Drei.mp3"),
            buch("Reihe/Zwei.mp3", teil = "2"),
            buch("Reihe/1 Eins.mp3"),
            buch("Reihe/Vier.mp3", teil = "4"),
        ))

        gleich(serien.firstOrNull()?.buecher?.map { it.pfad }, listOf(
            "Reihe/1 Eins.mp3", "Reihe/Zwei.mp3", "Reihe/3 Drei.mp3", "Reihe/Vier.mp3",
        ))
    }

    @Test
    @DisplayName("Ohne Nummer gilt die natürliche Sortierung: „2“ vor „10“")
    fun reihenfolgeNatuerlich() {
        val serien = Hoerbuchordnung.serien(listOf(
            buch("Reihe/Band 10.mp3"),
            buch("Reihe/Band 2.mp3"),
            buch("Reihe/Band 1.mp3"),
        ))

        gleich(serien.firstOrNull()?.buecher?.map { it.pfad }, listOf("Reihe/Band 1.mp3", "Reihe/Band 2.mp3", "Reihe/Band 10.mp3"))
    }

    @Test
    @DisplayName("Bücher mit Nummer kommen vor Büchern ohne")
    fun nummerVorOhneNummer() {
        val serien = Hoerbuchordnung.serien(listOf(
            buch("Reihe/Anhang.mp3"),
            buch("Reihe/Zwischenspiel.mp3", teil = "1.5"),
            buch("Reihe/2 Zwei.mp3"),
            buch("Reihe/1 Eins.mp3"),
        ))

        gleich(serien.firstOrNull()?.buecher?.map { it.pfad }, listOf(
            "Reihe/1 Eins.mp3", "Reihe/Zwischenspiel.mp3", "Reihe/2 Zwei.mp3", "Reihe/Anhang.mp3",
        ))
    }

    @Test
    @DisplayName("Die Hörbuchliste zeigt Serien und Bücher ohne Serie, nach Name")
    fun eintraege() {
        val eintraege = Hoerbuchordnung.eintraege(listOf(
            buch("Zebra.mp3"),
            buch("Reihe/1 Eins.mp3"),
            buch("Reihe/2 Zwei.mp3"),
            buch("Anfang.mp3"),
            buch("Ohne Ordner.mp3", serie = "Mittelreihe"),
            buch("Mehr Ohne Ordner.mp3", serie = "Mittelreihe"),
        ))

        gleich(eintraege.map { it.name }, listOf("Anfang.mp3", "Mittelreihe", "Reihe", "Zebra.mp3"))
    }

    @Test
    @DisplayName("Eine Serie mit nur einem Band erscheint in der Hörbuchliste als Buch")
    fun einBandIstKeineSerie() {
        val eintraege = Hoerbuchordnung.eintraege(listOf(
            buch("Dante Alighieri/Die göttliche Komödie.mp3"),
            buch("Allein.mp3", serie = "Tagreihe"),
            buch("Reihe/1 Eins.mp3"),
            buch("Reihe/2 Zwei.mp3"),
        ))

        gleich(eintraege.map { it.id }, listOf(
            "buch:Allein.mp3", "buch:Dante Alighieri/Die göttliche Komödie.mp3", "serie:Reihe",
        ))
    }

    @Test
    @DisplayName("Nach Autor: Autor, dann Name; Serien nach dem Autor des ersten Bands; ohne Autor am Ende")
    fun nachAutor() {
        val eintraege = Hoerbuchordnung.eintraege(listOf(
            buch("Zebra.mp3", autor = "Anna"),
            buch("Ohne Autor.mp3"),
            buch("Reihe/1 Eins.mp3", autor = "Bert"),
            buch("Reihe/2 Zwei.mp3", autor = "Bert"),
            buch("Anfang.mp3", autor = "Carla"),
            buch("Mitte.mp3", autor = "anna"),
        ), Hoerbuchsortierung.AUTOR)

        gleich(eintraege.map { it.name }, listOf("Mitte.mp3", "Zebra.mp3", "Reihe", "Anfang.mp3", "Ohne Autor.mp3"))
        gleich(eintraege.map { it.autor }, listOf("anna", "Anna", "Bert", "Carla", null))
    }

    @Test
    @DisplayName("Autoren: Werke je Autor nach Titel, Serien beim Autor des ersten Bands, ohne Autor am Ende")
    fun autoren() {
        val autoren = Hoerbuchordnung.autoren(listOf(
            buch("Zebra.mp3", autor = "Anna"),
            buch("Ohne Autor.mp3"),
            buch("Reihe/1 Eins.mp3", autor = "Bert"),
            buch("Reihe/2 Zwei.mp3", autor = "Bert"),
            buch("Anfang.mp3", autor = "Anna"),
            buch("Mitte.mp3", autor = "Bert"),
        ))

        gleich(autoren.map { it.name }, listOf("Anna", "Bert", "Unbekannt"))
        gleich(autoren[0].eintraege.map { it.name }, listOf("Anfang.mp3", "Zebra.mp3"))
        gleich(autoren[1].eintraege.map { it.id }, listOf("buch:Mitte.mp3", "serie:Reihe"))
        gleich(autoren[1].buecher.size, 3)
        gleich(autoren[2].eintraege.map { it.name }, listOf("Ohne Autor.mp3"))
    }
}
