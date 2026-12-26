package io.github.zacdet.audioplayer

import android.graphics.Bitmap
import android.graphics.ImageDecoder
import android.util.LruCache
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.setValue
import java.io.ByteArrayOutputStream
import java.io.IOException
import java.nio.ByteBuffer
import kotlin.math.max
import kotlin.math.min
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** Lädt Cover verkleinert und hält die zuletzt gezeigten im Speicher. */
class Bilder {
    private val zuletzt = object : LruCache<String, Bitmap>(SPEICHER) {
        override fun sizeOf(key: String, value: Bitmap): Int = value.allocationByteCount
    }
    private val lesende = Dispatchers.IO.limitedParallelism(4)

    fun vorhanden(kennung: String, kante: Int): Bitmap? = zuletzt.get("$kennung@${stufe(kante)}")

    /** Das Bild mit mindestens [kante] Pixeln Kantenlänge (oder so groß, wie es ist); null, wenn es keins gibt. */
    suspend fun lade(kennung: String, kante: Int, daten: suspend () -> ByteArray?): Bitmap? = withContext(lesende) {
        val stufe = stufe(kante)
        zuletzt.get("$kennung@$stufe") ?: daten()?.let { lies(it, stufe) }?.also { zuletzt.put("$kennung@$stufe", it) }
    }

    /** Nach neuem Einlesen können dieselben Dateien andere Cover haben. */
    fun vergiss() {
        zuletzt.evictAll()
        stand++
    }

    /** Zählt mit, wie oft [vergiss] alles verworfen hat; gezeigte Bilder laden dann neu. */
    var stand by mutableIntStateOf(0)
        private set

    companion object {
        private const val SPEICHER = 48 shl 20

        /** Wenige feste Größen, damit Liste und Raster sich Bilder teilen. */
        private fun stufe(kante: Int): Int = when {
            kante <= 192 -> 192
            kante <= 640 -> 640
            else -> 1200
        }

        /** Beachtet die EXIF-Ausrichtung; die kurze Seite misst danach etwa [kante] oder weniger. */
        fun lies(daten: ByteArray, kante: Int): Bitmap? = try {
            ImageDecoder.decodeBitmap(ImageDecoder.createSource(ByteBuffer.wrap(daten))) { leser, info, _ ->
                leser.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
                val kurz = min(info.size.width, info.size.height)
                if (kurz > kante) {
                    val faktor = kante.toDouble() / kurz
                    leser.setTargetSize(
                        max((info.size.width * faktor).toInt(), 1), max((info.size.height * faktor).toInt(), 1),
                    )
                }
            }
        } catch (_: IOException) {
            null
        }

        /** Mittig quadratisch, höchstens [kante] Pixel, als JPEG; null, wenn [daten] kein lesbares Bild ist. */
        fun quadrat(daten: ByteArray, kante: Int = 600): ByteArray? {
            val bild = lies(daten, kante) ?: return null
            val seite = min(bild.width, bild.height)
            val mitte = Bitmap.createBitmap(bild, (bild.width - seite) / 2, (bild.height - seite) / 2, seite, seite)
            return ByteArrayOutputStream().also { mitte.compress(Bitmap.CompressFormat.JPEG, 85, it) }.toByteArray()
        }
    }
}
