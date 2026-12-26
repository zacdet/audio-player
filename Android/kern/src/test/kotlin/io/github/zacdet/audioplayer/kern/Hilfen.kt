package io.github.zacdet.audioplayer.kern

import java.io.File
import java.nio.file.Files
import java.text.Normalizer
import kotlin.test.assertEquals
import kotlin.test.assertNotEquals
import kotlin.test.assertTrue
import kotlinx.coroutines.runBlocking

/** Dieselben Testdateien wie im Swift-Kern. */
val fixtures = File(System.getProperty("fixtures"))
val hoerbuchfixtures: File = fixtures.resolve("Quellordner/Hörbücher")
val musikfixtures: File = fixtures.resolve("Quellordner/Musik")

const val JETZT = 1_800_000_000_000L

private fun zahl(wert: Any?): Any? = when (wert) {
    is Int -> wert.toDouble()
    is Long -> wert.toDouble()
    is Set<*> -> wert.map(::zahl).toSet()
    is List<*> -> wert.map(::zahl)
    else -> wert
}

/** Zahlen gelten als gleich, ob ganz oder nicht. */
fun gleich(ist: Any?, soll: Any?, warum: String? = null) = assertEquals(zahl(soll), zahl(ist), warum)
fun ungleich(ist: Any?, soll: Any?, warum: String? = null) = assertNotEquals(zahl(soll), zahl(ist), warum)
fun wahr(bedingung: Boolean, warum: String? = null) = assertTrue(bedingung, warum)

fun String.nfc(): String = Normalizer.normalize(this, Normalizer.Form.NFC)

/** Ein leerer Ordner; er verschwindet mit dem Testlauf. */
fun neuerOrdner(): File {
    val ordner = Files.createTempDirectory("KernTests-").toFile()
    Runtime.getRuntime().addShutdownHook(Thread { ordner.deleteRecursively() })
    return ordner
}

fun kopiere(von: File, nach: File) {
    check(von.copyRecursively(nach)) { "$von ließ sich nicht kopieren" }
}

fun verschiebe(von: File, nach: File) {
    nach.parentFile.mkdirs()
    Files.move(von.toPath(), nach.toPath())
}

/** Eine Kopie von [quelle], die der Test umbauen darf. */
fun kopieVon(quelle: File): File = neuerOrdner().resolve("Ordner").also { kopiere(quelle, it) }

fun buecher(ordner: File, stand: Einlesestand? = null, allesNeu: Boolean = false): Abgleich<List<Buch>> =
    runBlocking { Bibliothek().buecher(Dateiordner(ordner), stand, allesNeu) }

fun musik(ordner: File, stand: Einlesestand? = null, allesNeu: Boolean = false): Abgleich<Musikbibliothek> =
    runBlocking { Bibliothek().musik(Dateiordner(ordner), stand, allesNeu) }

fun buecher(ordner: File): List<Buch> = buecher(ordner, null).inhalt
fun musik(ordner: File): Musikbibliothek = musik(ordner, null).inhalt

fun gemerkteBuecher(ordner: File, stand: Einlesestand): List<Buch>? =
    runBlocking { Bibliothek().gemerkteBuecher(Dateiordner(ordner), stand) }

fun gemerkteMusik(ordner: File, stand: Einlesestand): Musikbibliothek? =
    runBlocking { Bibliothek().gemerkteMusik(Dateiordner(ordner), stand) }

fun cover(album: Album): ByteArray? = runBlocking { Bibliothek.cover(album, Dateiordner(fixtures)) }
fun cover(titel: Titel): ByteArray? = runBlocking { Bibliothek.cover(titel, Dateiordner(fixtures)) }
fun cover(buch: Buch): ByteArray? = runBlocking { Bibliothek.cover(buch, Dateiordner(fixtures)) }

fun ByteArray.beginntMit(vararg bytes: Int): Boolean = bytes.withIndex().all { (stelle, wert) -> this[stelle] == wert.toByte() }

fun temporaereAblage(): File = neuerOrdner().resolve("Bibliotheksdaten.json")

/** Wie in der App, nur dass jede Änderung sofort auf der Platte ist. */
fun testspeicher(ablage: File): Speicher {
    val speicher = Dateispeicher(ablage)
    return object : Speicher by speicher {
        override fun speichere(gemerktes: Gemerktes) {
            speicher.speichere(gemerktes)
            speicher.abwarten()
        }
    }
}

/** Eine Audio-Engine ohne Ton. */
class FakeEngine : AudioEngine {
    var geladen: String? = null
        private set
    var geladenerModus: Modus? = null
        private set
    var spielt = false
        private set
    var position = 0.0
        private set
    var tempo = 1.0
        private set
    var vorgemerkt: String? = null
        private set
    var vorgemerktUeberblenden = 0.0
        private set
    var geladenUeberblenden = 0.0
        private set
    var ladevorgaenge = 0
        private set

    override var beiFortschritt: ((Double) -> Unit)? = null
    override var beiEnde: (() -> Unit)? = null
    override var beiWechsel: (() -> Unit)? = null
    override var beiAnhalten: (() -> Unit)? = null

    override fun laden(url: String, modus: Modus, position: Double, ueberblenden: Double) {
        geladen = url
        geladenerModus = modus
        geladenUeberblenden = ueberblenden
        vorgemerkt = null
        vorgemerktUeberblenden = 0.0
        ladevorgaenge++
        this.position = position
        spielt = false
    }

    override fun vormerken(url: String?, ueberblenden: Double) {
        vorgemerkt = url
        vorgemerktUeberblenden = if (url == null) 0.0 else ueberblenden
    }

    override fun entladen() {
        geladen = null
        vorgemerkt = null
        spielt = false
        position = 0.0
    }

    override fun abspielen() {
        spielt = true
    }

    override fun pausieren() {
        spielt = false
    }

    override fun spulen(position: Double) {
        this.position = position
    }

    override fun setzeTempo(tempo: Double) {
        this.tempo = tempo
    }

    fun laeuftBis(stelle: Number) {
        position = stelle.toDouble()
        beiFortschritt?.invoke(position)
    }

    fun wirdAngehalten() {
        spielt = false
        beiAnhalten?.invoke()
    }

    /** Der vorgemerkte Titel hat lückenlos begonnen. */
    fun wechselt() {
        val naechster = vorgemerkt ?: return endet()
        geladen = naechster
        vorgemerkt = null
        position = 0.0
        beiWechsel?.invoke()
    }

    fun endet() {
        spielt = false
        beiEnde?.invoke()
    }
}

class FakeUhr : () -> Long {
    var jetzt = JETZT
        private set

    fun vergeht(sekunden: Int) {
        jetzt += sekunden * 1000L
    }

    override fun invoke(): Long = jetzt
}
