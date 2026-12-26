package io.github.zacdet.audioplayer.kern

import java.io.ByteArrayInputStream
import kotlin.test.Test
import org.junit.jupiter.api.DisplayName

@DisplayName("Quellordner und Import")
class QuellordnerTest {
    private val basis = neuerOrdner()

    private fun uebernehmen(name: String, inhalt: String, modus: Modus): Fund =
        Import.uebernehmen(name, Dateiordner.anlegen(modus, basis)) { ByteArrayInputStream(inhalt.toByteArray()) }

    private fun inhalt(ordner: String): Map<String, String> =
        basis.resolve(ordner).listFiles().orEmpty().associate { it.name to it.readText() }

    @Test
    @DisplayName("Beim ersten Start entstehen Musik/ und Hörbücher/; ein weiterer lässt Dateien in Ruhe")
    fun anlegen() {
        Modus.entries.forEach { Dateiordner.anlegen(it, basis) }
        gleich(basis.list()?.toSet(), setOf("Musik", "Hörbücher"))
        val buch = basis.resolve("Hörbücher/Buch.m4b").also { it.writeText("x") }

        Modus.entries.forEach { Dateiordner.anlegen(it, basis) }

        gleich(buch.readText(), "x")
    }

    @Test
    @DisplayName("Der Ordner „Hörbücher“ gilt auch mit zerlegten Umlauten")
    fun zerlegterName() {
        wahr(Quellordner.heisst("Ho\u0308rbu\u0308cher", "Hörbücher"))
        wahr(!Quellordner.heisst("Musik", "Hörbücher"))
    }

    @Test
    @DisplayName("Versteckte Dateien und Ordner gehören nicht dazu; Pfade sind relativ")
    fun aufzaehlen() {
        for (pfad in listOf(".versteckt/a.mp3", "Album/.b.mp3", "Album/c.mp3", "d.mp3")) {
            basis.resolve(pfad).also { it.parentFile.mkdirs() }.writeText("x")
        }

        gleich(Dateiordner(basis).dateien().map { it.pfad }.toSet(), setOf("Album/c.mp3", "d.mp3"))
    }

    @Test
    @DisplayName("Die Kopie landet im gewählten Quellordner")
    fun kopie() {
        uebernehmen("Feuerkelch.mp3", "buch", Modus.HOERBUECHER)

        gleich(inhalt("Hörbücher"), mapOf("Feuerkelch.mp3" to "buch"))
        gleich(inhalt("Musik"), emptyMap<String, String>())
    }

    @Test
    @DisplayName("Namenskonflikt: Die vorhandene Datei bleibt, die neue bekommt eine Nummer")
    fun namenskonflikt() {
        uebernehmen("Lied.mp3", "alt", Modus.MUSIK)
        uebernehmen("Lied 2.mp3", "auch alt", Modus.MUSIK)

        val neu = uebernehmen("Lied.mp3", "neu", Modus.MUSIK)

        gleich(inhalt("Musik"), mapOf("Lied.mp3" to "alt", "Lied 2.mp3" to "auch alt", "Lied 3.mp3" to "neu"))
        gleich(neu.pfad, "Lied 3.mp3")
    }

    @Test
    @DisplayName("Ein Name mit Schrägstrich verlässt den Quellordner nicht")
    fun boeserName() {
        val fund = uebernehmen("../../böse.mp3", "x", Modus.MUSIK)

        wahr('/' !in fund.pfad)
        gleich(inhalt("Musik").size, 1)
        gleich(basis.list()?.toSet(), setOf("Musik"))
    }

    @Test
    @DisplayName("Vorauswahl: Hörbuch nur, wenn alle Dateien .m4b sind")
    fun vorauswahl() {
        for (name in listOf("Feuerkelch.m4b", "FEUERKELCH.M4B")) gleich(Import.vorauswahl(listOf(name)), Modus.HOERBUECHER, name)
        for (name in listOf("Lange Lesung.mp3", "Lied.m4a", "Lied.flac", "ohne Endung")) gleich(Import.vorauswahl(listOf(name)), Modus.MUSIK, name)
        gleich(Import.vorauswahl(listOf("Band 1.m4b", "Band 2.m4b")), Modus.HOERBUECHER)
        gleich(Import.vorauswahl(listOf("Band 1.m4b", "Lied.mp3")), Modus.MUSIK)
        gleich(Import.vorauswahl(emptyList()), Modus.MUSIK)
    }
}
