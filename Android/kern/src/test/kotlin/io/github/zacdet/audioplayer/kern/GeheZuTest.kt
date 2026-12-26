package io.github.zacdet.audioplayer.kern

import kotlin.test.Test
import org.junit.jupiter.api.DisplayName

// „Gehe zu Künstler“ und „Gehe zu Album“: Welcher Künstler und welches Album gehören zu einem Titel?

@DisplayName("Gehe zu Künstler und Album")
class GeheZuTest {
    private fun titel(name: String, kuenstler: String = Titel.UNBEKANNT, albumkuenstler: String? = null, album: String = Titel.UNBEKANNT): Titel {
        return Titel(
            url = "/Musik/${album}/${name}.mp3", pfad = "${album}/${name}.mp3", name = name,
            kuenstler = kuenstler, albumkuenstler = albumkuenstler, album = album, dauer = 60.0)
    }

    @Test
    @DisplayName("Der Künstler des Titels, auch bei anderer Schreibweise")
    fun kuenstlerDesTitels() {
        val eins = titel("Eins", kuenstler = "Testband", album = "Testalbum")
        val musik = Musikbibliothek(titel = listOf(eins, titel("Zwei", kuenstler = "Andere", album = "B")))

        val gefunden = (musik.kuenstlerVon(titel("Eins", kuenstler = "testband ", album = "Testalbum")))!!
        gleich(gefunden.name, "Testband")
        gleich(musik.kuenstlerVon(eins)?.name, "Testband")
    }

    @Test
    @DisplayName("Gastkünstler eines Albums: der Künstler, wenn er eigene Alben hat")
    fun gastMitEigenemAlbum() {
        val gast = titel("Gast", kuenstler = "Gastsängerin", albumkuenstler = "Testband", album = "Testalbum")
        val eigenes = titel("Solo", kuenstler = "Gastsängerin", album = "Solo")
        val musik = Musikbibliothek(titel = listOf(gast, eigenes))

        gleich(musik.kuenstlerVon(gast)?.name, "Gastsängerin")
    }

    @Test
    @DisplayName("Künstler ohne eigenes Album: der Albumkünstler")
    fun gastOhneEigenesAlbum() {
        val gast = titel("Gast", kuenstler = "Gastsängerin", albumkuenstler = "Verschiedene", album = "Kompilation")
        val musik = Musikbibliothek(titel = listOf(gast))

        gleich(musik.kuenstlerVon(gast)?.name, "Verschiedene")
    }

    @Test
    @DisplayName("Künstler „Unbekannt“: kein Ziel, auch wenn es einen Albumkünstler gibt")
    fun unbekannt() {
        val ohne = titel("Ohne")
        val mitAlbumkuenstler = titel("Mit", albumkuenstler = "Verschiedene", album = "Kompilation")
        val musik = Musikbibliothek(titel = listOf(ohne, mitAlbumkuenstler))

        gleich(musik.kuenstlerVon(ohne), null)
        gleich(musik.kuenstlerVon(mitAlbumkuenstler), null)
    }

    @Test
    @DisplayName("Albumkünstler „Unbekannt“ ist kein Ersatzziel")
    fun albumkuenstlerUnbekannt() {
        val gast = titel("Gast", kuenstler = "Gastsängerin", albumkuenstler = Titel.UNBEKANNT, album = "Lose")
        val musik = Musikbibliothek(titel = listOf(gast))

        gleich(musik.kuenstlerVon(gast), null)
    }

    @Test
    @DisplayName("Titel nicht mehr in der Bibliothek: kein Ziel")
    fun geloescht() {
        val musik = Musikbibliothek(titel = listOf(titel("Eins", kuenstler = "Testband", album = "Testalbum")))

        gleich(musik.kuenstlerVon(titel("Weg", kuenstler = "Weg", album = "Weg")), null)
        gleich(musik.albumVon(titel("Weg", kuenstler = "Weg", album = "Weg")), null)
    }

    @Test
    @DisplayName("Das Album des Titels, unter dem Albumkünstler")
    fun album() {
        val gast = titel("Gast", kuenstler = "Gastsängerin", albumkuenstler = "Testband", album = "Testalbum")
        val eins = titel("Eins", kuenstler = "Testband", album = "Testalbum")
        val gleichnamig = titel("Fremd", kuenstler = "Andere", album = "Testalbum")
        val musik = Musikbibliothek(titel = listOf(gast, eins, gleichnamig))

        val gefunden = (musik.albumVon(gast))!!
        gleich(gefunden.kuenstler, "Testband")
        gleich(gefunden.titel.map { it.name }.sorted(), listOf("Eins", "Gast"))
        gleich(musik.albumVon(gleichnamig)?.kuenstler, "Andere")
    }

    @Test
    @DisplayName("Album ohne Tag („Unbekannt“) ist trotzdem ein Ziel")
    fun albumUnbekannt() {
        val lose = titel("Lose")
        val musik = Musikbibliothek(titel = listOf(lose))

        gleich(musik.albumVon(lose)?.name, Titel.UNBEKANNT)
    }

    @Test
    @DisplayName("Vom Album zum Künstler, auch bei mehreren; bei „Unbekannt“ nirgendwohin")
    fun vomAlbumZumKuenstler() {
        val musik = Musikbibliothek(titel = listOf(
            titel("Eins", kuenstler = "Testband", album = "Testalbum"),
            titel("Zwei", kuenstler = Titel.UNBEKANNT, album = "Ohne"),
        ))
        val testalbum = (musik.alben.firstOrNull { it.name == "Testalbum" })!!
        val ohne = (musik.alben.firstOrNull { it.name == "Ohne" })!!
        gleich(musik.kuenstlerVon(testalbum)?.name, "Testband")
        gleich(musik.kuenstlerVon(ohne), null)
        gleich(musik.kuenstlerVon(Album(name = "Neu", kuenstler = "Testband, Gast", titel = listOf()))?.name, "Testband")
    }
}
