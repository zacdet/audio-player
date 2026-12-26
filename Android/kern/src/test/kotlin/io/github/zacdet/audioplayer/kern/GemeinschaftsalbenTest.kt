package io.github.zacdet.audioplayer.kern

import kotlin.test.Test
import org.junit.jupiter.api.DisplayName

// Alben mehrerer Albumkünstler („A & B“, „A; B“) stehen bei jedem beteiligten Künstler.

@DisplayName("Gemeinschaftsalben")
class GemeinschaftsalbenTest {
    private fun titel(name: String, kuenstler: String, albumkuenstler: String? = null, album: String): Titel {
        return Titel(
            url = "/Musik/${album}/${name}.mp3", pfad = "${album}/${name}.mp3", name = name,
            kuenstler = kuenstler, albumkuenstler = albumkuenstler, album = album, dauer = 60.0)
    }

    private fun alben(musik: Musikbibliothek, name: String): List<String>? {
        return musik.kuenstler.firstOrNull { it.name == name }?.alben?.map { it.name }?.sorted()
    }

    @Test
    @DisplayName("„A & B“ steht unter A und B, wenn A ein eigenes Album hat; „A & B“ ist kein eigener Künstler")
    fun zerlegtWennTeilBekannt() {
        val musik = Musikbibliothek(titel = listOf(
            titel("Solo", kuenstler = "Tom Mac", album = "Allein"),
            titel("Duett", kuenstler = "Tom Mac & Adam Cal", album = "Zusammen"),
            titel("Trio", kuenstler = "Tom Mac, Nova Rock & Brand Hart", album = "Zu dritt"),
        ))

        gleich(musik.kuenstler.map { it.name }, listOf("Adam Cal", "Brand Hart", "Nova Rock", "Tom Mac"))
        gleich(alben(musik, "Tom Mac"), listOf("Allein", "Zu dritt", "Zusammen"))
        gleich(alben(musik, "Adam Cal"), listOf("Zusammen"))
        gleich(alben(musik, "Nova Rock"), listOf("Zu dritt"))
        // Das Album selbst behält den vollen Namen.
        gleich(musik.alben.firstOrNull { it.name == "Zusammen" }?.kuenstler, "Tom Mac & Adam Cal")
    }

    @Test
    @DisplayName("Bandnamen mit „&“ bleiben ganz, wenn kein Teil ein eigenes Album hat")
    fun bandBleibtGanz() {
        val musik = Musikbibliothek(titel = listOf(
            titel("Lied", kuenstler = "Angus & Julia Stone", album = "Platte"),
            titel("Lied", kuenstler = "Swiss & Die Andern", album = "Anders"),
        ))

        gleich(musik.kuenstler.map { it.name }, listOf("Angus & Julia Stone", "Swiss & Die Andern"))
    }

    @Test
    @DisplayName("„;“ trennt immer, auch ohne eigenes Album eines Teils")
    fun semikolonTrenntImmer() {
        val musik = Musikbibliothek(titel = listOf(
            titel("Lied", kuenstler = "Serj T", albumkuenstler = "Serj T; Serart", album = "Projekt"),
        ))

        gleich(musik.kuenstler.map { it.name }, listOf("Serart", "Serj T"))
        gleich(alben(musik, "Serart"), listOf("Projekt"))
    }

    @Test
    @DisplayName("Ein Teil nach „;“ zählt als bekannt: „Serj T & Gast“ zerfällt, auch ohne Album nur von „Serj T“")
    fun semikolonTeilIstBekannt() {
        val musik = Musikbibliothek(titel = listOf(
            titel("Lied", kuenstler = "Serj T", albumkuenstler = "Serj T; Serart", album = "Projekt"),
            titel("Duett", kuenstler = "Serj T & Gast", album = "Zu zweit"),
        ))

        gleich(alben(musik, "Serj T"), listOf("Projekt", "Zu zweit"))
        gleich(alben(musik, "Gast"), listOf("Zu zweit"))
    }

    @Test
    @DisplayName("Gehe zu Künstler bei „A feat. B“ findet B, wenn nur B Alben hat")
    fun geheZuBeiFeat() {
        val gast = titel("Gast", kuenstler = "Neue Stimme feat. Eminem", albumkuenstler = "Verschiedene", album = "Charts")
        val musik = Musikbibliothek(titel = listOf(gast, titel("Solo", kuenstler = "Eminem", album = "Allein")))

        gleich(musik.kuenstlerVon(gast)?.name, "Eminem")
    }

    @Test
    @DisplayName("Gehe zu Künstler bei „A, B“: der erste Teil, der ein Künstler der Bibliothek ist")
    fun geheZuBeiMehrerenKuenstlern() {
        val gast = titel("Gast", kuenstler = "Gastsängerin, Eminem", albumkuenstler = "Verschiedene", album = "Charts")
        val musik = Musikbibliothek(titel = listOf(gast, titel("Solo", kuenstler = "Eminem", album = "Allein")))

        gleich(musik.kuenstlerVon(gast)?.name, "Eminem")
    }
}
