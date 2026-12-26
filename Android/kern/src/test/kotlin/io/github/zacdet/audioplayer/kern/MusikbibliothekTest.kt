package io.github.zacdet.audioplayer.kern

import java.io.File
import kotlin.math.abs
import kotlin.test.Test
import org.junit.jupiter.api.DisplayName

// Testpunkt 1: Quellordner `Musik/` rein, Alben, Künstler und Titel raus.

@DisplayName("Bibliothek: Musik einlesen")
class MusikbibliothekTest {
    private val musik: File get() = musikfixtures

    private fun temporaererOrdner(): File {
        val ordner = neuerOrdner()
        ordner.mkdirs()
        return ordner
    }

    private fun album(name: String, bibliothek: Musikbibliothek): Album {
        return (bibliothek.alben.firstOrNull { it.name == name })!!
    }

    @Test
    @DisplayName("Alben nach Name, mit Albumkünstler")
    fun alben() {
        val bibliothek = musik(musik)

        gleich(bibliothek.alben.map { it.name }, listOf("Doppelalbum", "Kompilation", "Lose Dateien", "Testalbum"))
        gleich(bibliothek.alben.map { it.kuenstler }, listOf("Verschiedene", "Verschiedene", "Unbekannt", "Testband"))
    }

    @Test
    @DisplayName("Titelreihenfolge im Album: CD-Nummer, dann Titelnummer, nicht der Dateiname")
    fun titelreihenfolge() {
        val bibliothek = musik(musik)

        val doppel = album("Doppelalbum", bibliothek)
        gleich(doppel.titel.map { it.name }, listOf("Eins", "Zwei", "Drei", "Vier"))
        gleich(doppel.titel.map { it.cdNummer }, listOf(1, 1, 2, 2))
        gleich(doppel.titel.map { it.titelnummer }, listOf(1, 2, 1, 2))

        val test = album("Testalbum", bibliothek)
        gleich(test.titel.map { it.name }, listOf("Erster Titel", "Zweiter Titel"))
    }

    @Test
    @DisplayName("Erscheinungsjahr aus ID3, iTunes und Vorbis; das Album hat das früheste seiner Titel")
    fun erscheinungsjahr() {
        val bibliothek = musik(musik)

        val jahre = bibliothek.titel.associate { it.name to it.jahr }
        gleich(jahre["Erster Titel"], 2024, "ID3")
        gleich(jahre["Zweiter Titel"], null, "ohne Tag")
        gleich(jahre["Drei"], 2003, "iTunes, volles Datum")
        gleich(jahre["Eins"], 2001, "iTunes")
        gleich(jahre["Vier"], 2002, "Vorbis")

        gleich(album("Testalbum", bibliothek).jahr, 2024)
        gleich(album("Doppelalbum", bibliothek).jahr, 2001)
        gleich(album("Kompilation", bibliothek).jahr, null)
    }

    @Test
    @DisplayName("Ein Titel kennt Künstler und Albumkünstler getrennt")
    fun kuenstlerJeTitel() {
        val bibliothek = musik(musik)

        val zweiter = (bibliothek.titel.firstOrNull { it.name == "Zweiter Titel" })!!
        gleich(zweiter.kuenstler, "Gastsängerin")
        gleich(zweiter.album, "Testalbum")
        wahr(abs(zweiter.dauer - 2) < 0.2)
    }

    @Test
    @DisplayName("Cover: eingebettet, sonst cover.jpg oder folder.jpg im Ordner, sonst keines")
    fun cover() {
        val bibliothek = musik(musik)

        wahr(album("Testalbum", bibliothek).hatCover)
        wahr(album("Doppelalbum", bibliothek).hatCover)
        wahr(album("Lose Dateien", bibliothek).hatCover)
        val titel = bibliothek.titel.associate { it.name to it.hatCover }
        gleich(titel["Erster Titel"], true)
        gleich(titel["Zweiter Titel"], false)
        gleich(titel["Eins"], true)

        val doppel = album("Doppelalbum", bibliothek)
        val daten = (cover(doppel))!!
        wahr(daten.beginntMit(0xFF, 0xD8), "cover.jpg ist ein JPEG")
    }

    @Test
    @DisplayName("Album-Cover: Ordnercover vor dem eingebetteten Cover der Titel; der Titel behält seins")
    fun albumcoverAusOrdner() {
        val bibliothek = musik(musik)

        val kompilation = album("Kompilation", bibliothek)
        val albumcover = (cover(kompilation))!!
        wahr(albumcover.beginntMit(0xFF, 0xD8), "cover.jpg (JPEG) ist das Album-Cover")

        val hit = (bibliothek.titel.firstOrNull { it.name == "Hit" })!!
        val titelcover = (cover(hit))!!
        wahr(titelcover.beginntMit(0x89, 0x50, 0x4E, 0x47), "der Titel zeigt sein eingebettetes PNG")
    }

    @Test
    @DisplayName("Künstler nach Albumkünstler, mit ihren Alben")
    fun kuenstler() {
        val bibliothek = musik(musik)

        gleich(bibliothek.kuenstler.map { it.name }, listOf("Testband", "Unbekannt", "Verschiedene"))
        gleich(bibliothek.kuenstler.firstOrNull()?.alben?.map { it.name }, listOf("Testalbum"))
    }

    @Test
    @DisplayName("Alle Titel nach Name")
    fun titel() {
        val bibliothek = musik(musik)

        gleich(bibliothek.titel.map { it.name }, listOf(
            "Drei", "Eins", "Erster Titel", "Hit", "ohne tags", "stueck", "Vier", "Zwei", "Zweiter Titel",
        ))
    }

    @Test
    @DisplayName("Ohne Tags: Dateiname als Titel, „Unbekannt“ als Künstler, Ordnername als Album")
    fun ohneTags() {
        val bibliothek = musik(musik)

        val ohne = (bibliothek.titel.firstOrNull { it.pfad == "Lose Dateien/ohne tags.mp3" })!!
        gleich(ohne.name, "ohne tags")
        gleich(ohne.kuenstler, "Unbekannt")
        gleich(ohne.album, "Lose Dateien")
        gleich(ohne.titelnummer, null)
        wahr(ohne.abspielbar)
    }

    @Test
    @DisplayName("OGG (Opus) ist anders als auf dem iPhone abspielbar; ohne Tags gilt der Dateiname")
    fun oggAbspielbar() {
        val bibliothek = musik(musik)

        val ogg = (bibliothek.titel.firstOrNull { it.pfad == "Lose Dateien/stueck.ogg" })!!
        wahr(ogg.abspielbar)
        wahr(abs(ogg.dauer - 2) < 0.2)
        gleich(album("Lose Dateien", bibliothek).titel.map { it.name }, listOf("ohne tags", "stueck"))
    }

    @Test
    @DisplayName("Ohne Tags direkt im Quellordner: Album „Unbekannt“")
    fun ohneTagsImQuellordner() {
        val ordner = temporaererOrdner()
        kopiere(musik.resolve("Lose Dateien/ohne tags.mp3"),
            ordner.resolve("lied.mp3"))

        val bibliothek = musik(ordner)

        gleich(bibliothek.titel.map { it.album }, listOf("Unbekannt"))
        gleich(bibliothek.alben.map { it.name }, listOf("Unbekannt"))
    }

    @Test
    @DisplayName("Ein Titel wird nach Umbenennen und Verschieben wiedererkannt, ein anderer nicht")
    fun erkennung() {
        val ordner = temporaererOrdner()
        val vorher = (musik(musik).titel.firstOrNull { it.name == "Zweiter Titel" })!!
        ordner.resolve("Woanders").mkdirs()
        kopiere(musik.resolve("Testalbum/02 Zweiter Titel.mp3"),
            ordner.resolve("Woanders/umbenannt.mp3"))

        val nachher = (musik(ordner).titel.firstOrNull())!!

        gleich(nachher.pfad, "Woanders/umbenannt.mp3")
        wahr(nachher.kennung.passt(vorher.kennung))
        val erster = (musik(musik).titel.firstOrNull { it.name == "Erster Titel" })!!
        wahr(!nachher.kennung.passt(erster.kennung))
    }
}
