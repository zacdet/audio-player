package io.github.zacdet.audioplayer.kern

import java.io.ByteArrayOutputStream
import kotlin.random.Random
import kotlin.test.Test
import org.junit.jupiter.api.DisplayName

@DisplayName("Tagleser: kaputte und ungewöhnliche Dateien")
class TagleserTest {
    /** MPEG 1 Layer III, 128 kbit/s, 44,1 kHz: 417 Bytes je Rahmen. */
    private val rahmen = ByteArray(417).also { byteArrayOf(-1, 0xFB.toByte(), 0x90.toByte(), 0).copyInto(it) }

    private fun mp3(rahmenzahl: Int, vararg tags: Pair<String, String>): ByteArray {
        val inhalt = ByteArrayOutputStream()
        for ((name, text) in tags) {
            val daten = if (text.isEmpty()) ByteArray(0) else byteArrayOf(3) + text.toByteArray()
            inhalt.write(name.toByteArray())
            inhalt.write(byteArrayOf(0, 0, 0, daten.size.toByte(), 0, 0))
            inhalt.write(daten)
        }
        val datei = ByteArrayOutputStream()
        datei.write("ID3".toByteArray() + byteArrayOf(3, 0, 0, 0, 0, 0, inhalt.size().toByte()))
        datei.write(inhalt.toByteArray())
        repeat(rahmenzahl) { datei.write(rahmen) }
        return datei.toByteArray()
    }

    private fun lies(daten: ByteArray) = Tagleser.lies(Speicherquelle(daten))

    @Test
    @DisplayName("Ein leeres Feld im ID3-Tag beendet das Lesen nicht")
    fun leeresFeld() {
        val angaben = lies(mp3(10, "TIT2" to "Name", "TCOM" to "", "TALB" to "Album"))
        gleich(angaben?.titel, "Name")
        gleich(angaben?.album, "Album")
    }

    @Test
    @DisplayName("Zufällige Bytes gelten nicht als MP3")
    fun zufall() {
        val zufall = Random(7)
        val erkannt = (1..300).count { lies(zufall.nextBytes(20_000)) != null }
        wahr(erkannt <= 1)
    }

    @Test
    @DisplayName("Eine MP3 aus zwei Rahmen ist abspielbar")
    fun kurz() = wahr((lies(mp3(2))?.dauer ?: 0.0) > 0)

    @Test
    @DisplayName("Die Fassung steht in der Datei mit den gemerkten Angaben")
    fun fassung() {
        val datei = neuerOrdner().resolve("daten.json")
        Dateispeicher(datei).apply {
            speichere(Gemerktes(letzterModus = Modus.MUSIK))
            abwarten()
        }
        wahr("\"version\":1" in datei.readText())
    }
}
