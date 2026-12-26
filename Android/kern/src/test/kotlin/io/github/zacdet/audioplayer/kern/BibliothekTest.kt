package io.github.zacdet.audioplayer.kern

import java.io.File
import kotlin.math.abs
import kotlin.test.Test
import org.junit.jupiter.api.DisplayName

// Testpunkt 1: Quellordner rein, Bücher raus.

@DisplayName("Bibliothek: Hörbücher einlesen")
class BibliothekTest {
    private val hoerbuecher: File get() = hoerbuchfixtures

    private fun buch(name: String, buecher: List<Buch>): Buch {
        return (buecher.firstOrNull { it.name == name })!!
    }

    @Test
    @DisplayName("Jede Audiodatei, auch in Unterordnern, ist ein Buch")
    fun jedeDateiIstEinBuch() {
        val buecher = buecher(hoerbuecher)

        gleich((buecher.map { it.name }).toSet(), setOf("Der zweite Band", "Die lose Folge", "Ohne Titel", "Kaputt"))
    }

    @Test
    @DisplayName("Name, Länge und Cover kommen aus der Datei")
    fun angabenAusDerDatei() {
        val buecher = buecher(hoerbuecher)

        val band = buch("Der zweite Band", buecher)
        wahr(abs(band.dauer - 3) < 0.2)
        gleich(band.hatCover, false)
        wahr(band.abspielbar)
        gleich(band.pfad, "Die Testreihe/Band 2 [dQw4w9WgXcQ].m4b")

        val lose = buch("Die lose Folge", buecher)
        wahr(abs(lose.dauer - 2) < 0.2)
        gleich(lose.hatCover, false)

        val ohneTitel = buch("Ohne Titel", buecher)
        wahr(abs(ohneTitel.dauer - 2) < 0.2)
        wahr(ohneTitel.hatCover)
        wahr(ohneTitel.abspielbar)
    }

    @Test
    @DisplayName("Der Sprecher kommt aus dem Tag ©nrt; ohne Tag hat ein Buch keinen")
    fun sprecherAusTag() {
        val buecher = buecher(hoerbuecher)

        gleich(buch("Der zweite Band", buecher).sprecher, "Max Leser")
        gleich(buch("Die lose Folge", buecher).sprecher, null)
    }

    @Test
    @DisplayName("Ohne Titel-Tag gilt der Dateiname ohne [YouTube-ID]")
    fun nameAusDateiname() {
        val buecher = buecher(hoerbuecher)

        val buch = buch("Ohne Titel", buecher)
        gleich(buch.pfad, "Ohne Titel [aBcDeFgHiJ0].mp3")
    }

    @Test
    @DisplayName("OGG (Opus) ist anders als auf dem iPhone abspielbar")
    fun oggAbspielbar() {
        val ogg = buch("Kaputt", buecher(hoerbuecher))

        wahr(ogg.abspielbar)
        wahr(ogg.dauer > 0)
    }

    @Test
    @DisplayName("Was Android nicht abspielt oder keine lesbare Audiodatei ist, erscheint als nicht abspielbar")
    fun nichtAbspielbar() {
        val ordner = neuerOrdner()
        ordner.resolve("Aufnahme.wma").writeText("x")
        ordner.resolve("Kein Ton.mp3").writeText("Das ist nur Text und keine Musik. ".repeat(50))

        val buecher = buecher(ordner)

        gleich(buecher.map { it.name }, listOf("Aufnahme", "Kein Ton"))
        wahr(buecher.none { it.abspielbar })
    }

    @Test
    @DisplayName("Kapitelmarken werden gelesen; ohne Marken ist das Buch ein Kapitel")
    fun kapitel() {
        val buecher = buecher(hoerbuecher)

        val band = buch("Der zweite Band", buecher)
        gleich(band.kapitel.map { it.name }, listOf("Erstes Kapitel", "Zweites Kapitel", "Drittes Kapitel"))
        gleich(band.kapitel.map { it.beginn }, listOf(0, 1, 2))

        val lose = buch("Die lose Folge", buecher)
        gleich(lose.kapitel.size, 1)
        gleich(lose.kapitel.firstOrNull()?.beginn, 0)
    }

    @Test
    @DisplayName("Eine MP3 ohne Kapitelmarken ist ein Kapitel über das ganze Buch")
    fun mp3EinKapitel() {
        val buecher = buecher(hoerbuecher)

        val mp3 = buch("Ohne Titel", buecher)
        gleich(mp3.kapitel.size, 1)
        gleich(mp3.hatKapitelmarken, false)
        gleich(mp3.kapitel.firstOrNull()?.beginn, 0)
        gleich(mp3.kapitel.firstOrNull()?.ende, mp3.dauer)
    }

    @Test
    @DisplayName("Dateien, die keine Audiodateien sind, erscheinen nicht")
    fun keineFremdenDateien() {
        val ordner = neuerOrdner()
        ordner.mkdirs()
        ordner.resolve(".DS_Store").writeText("x")
        ordner.resolve("cover.jpg").writeText("x")
        kopiere(hoerbuecher.resolve("Lose Folge.m4b"),
            ordner.resolve("Lose Folge.m4b"))

        val buecher = buecher(ordner)

        gleich(buecher.map { it.name }, listOf("Die lose Folge"))
    }
}
