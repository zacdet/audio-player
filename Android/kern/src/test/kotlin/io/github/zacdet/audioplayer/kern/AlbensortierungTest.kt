package io.github.zacdet.audioplayer.kern

import kotlin.test.Test
import org.junit.jupiter.api.DisplayName

@DisplayName("Alben sortieren: A–Z, Interpret, Jahr")
class AlbensortierungTest {
    private fun album(name: String, kuenstler: String, jahr: Int?): Album {
        val titel = Titel(
            url = "/Musik/${name}/1.mp3", pfad = "${name}/1.mp3", name = "Eins",
            kuenstler = kuenstler, album = name, jahr = jahr, dauer = 60.0)
        return Album(name = name, kuenstler = kuenstler, titel = listOf(titel))
    }

    private val alben: List<Album> get() = listOf(
            album("Meddle", "Pink Floyd", 1971),
            album("Animals", "Pink Floyd", 1977),
            album("Ohne", "Abba", null),
            album("Arrival", "Abba", 1976),
            album("Zebra", "Zappa", 1971),
        )

    @Test
    @DisplayName("A–Z nach Name")
    fun name() {
        gleich(Albensortierung.NAME.sortiert(alben).map { it.name }, listOf("Animals", "Arrival", "Meddle", "Ohne", "Zebra"))
    }

    @Test
    @DisplayName("Interpret, darin älteste zuerst, ohne Jahr am Ende")
    fun interpret() {
        gleich(Albensortierung.INTERPRET.sortiert(alben).map { it.name }, listOf("Arrival", "Ohne", "Meddle", "Animals", "Zebra"))
    }

    @Test
    @DisplayName("Jahr in beide Richtungen, gleiches Jahr nach Name, ohne Jahr am Ende")
    fun jahr() {
        gleich(Albensortierung.JAHR_AUFSTEIGEND.sortiert(alben).map { it.name }, listOf("Meddle", "Zebra", "Arrival", "Animals", "Ohne"))
        gleich(Albensortierung.JAHR_ABSTEIGEND.sortiert(alben).map { it.name }, listOf("Animals", "Arrival", "Meddle", "Zebra", "Ohne"))
    }
}
