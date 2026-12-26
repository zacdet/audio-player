package io.github.zacdet.audioplayer.kern

import kotlin.math.pow
import kotlin.math.roundToInt

/** Hell und Dunkel: wie das Handy (System) oder fest gewählt. */
enum class Erscheinungsbild(val bezeichnung: String, val hinweis: String) {
    SYSTEM("System", "Folgt der Einstellung des Handys."),
    HELL("Hell", "Immer hell."),
    DUNKEL("Dunkel", "Immer dunkel."),
}

/** Eine Farbe im sRGB-Raum, je Kanal 0…255. */
@ConsistentCopyVisibility
data class Farbwert private constructor(val rot: Int, val gruen: Int, val blau: Int) {
    /** `#RRGGBB` in Großbuchstaben. */
    val hex: String get() = "#" + listOf(rot, gruen, blau).joinToString("") { it.toString(16).uppercase().padStart(2, '0') }

    /** Ob dunkle Schrift auf dieser Farbe besser zu lesen ist als weiße: relative Helligkeit (WCAG) über 0,5. */
    val istHell: Boolean
        get() {
            fun linear(kanal: Int): Double {
                val anteil = kanal / 255.0
                return if (anteil <= 0.04045) anteil / 12.92 else ((anteil + 0.055) / 1.055).pow(2.4)
            }
            return 0.2126 * linear(rot) + 0.7152 * linear(gruen) + 0.0722 * linear(blau) > 0.5
        }

    companion object {
        fun von(rot: Int, gruen: Int, blau: Int) =
            Farbwert(rot.coerceIn(0, 255), gruen.coerceIn(0, 255), blau.coerceIn(0, 255))

        /** Aus Anteilen 0…1, wie Farbwähler sie liefern. */
        fun ausAnteilen(rot: Double, gruen: Double, blau: Double) = Farbwert(kanal(rot), kanal(gruen), kanal(blau))

        /** Aus `#RRGGBB` oder `RRGGBB`; null bei anderem Text. */
        fun ausHex(hex: String): Farbwert? {
            val ziffern = hex.removePrefix("#")
            if (ziffern.length != 6 || ziffern.any { it !in '0'..'9' && it !in 'a'..'f' && it !in 'A'..'F' }) return null
            val zahl = ziffern.toInt(16)
            return Farbwert(zahl shr 16 and 0xFF, zahl shr 8 and 0xFF, zahl and 0xFF)
        }

        private fun kanal(anteil: Double) = if (anteil.isFinite()) (anteil.coerceIn(0.0, 1.0) * 255).roundToInt() else 0
    }
}

/** Die sechs Vorschläge der Einstellungen, in dieser Reihenfolge. */
enum class Akzentvorschlag(val kennung: String, val bezeichnung: String, val farbwert: Farbwert) {
    ORANGE("orange", "Orange", Farbwert.von(0xD9, 0x53, 0x1E)),
    BLAU("blau", "Blau", Farbwert.von(0x2F, 0x6F, 0xDB)),
    GRUEN("gruen", "Grün", Farbwert.von(0x3C, 0x7D, 0x5A)),
    VIOLETT("violett", "Violett", Farbwert.von(0x8A, 0x4F, 0xBF)),
    ROT("rot", "Rot", Farbwert.von(0xC2, 0x36, 0x4F)),
    SCHWARZ("schwarz", "Schwarz", Farbwert.von(0x15, 0x15, 0x14)),
}

/** Die Akzentfarbe der App: einer der Vorschläge oder eine eigene aus dem Farbwähler. */
sealed interface Akzentfarbe {
    val farbwert: Farbwert

    data class Vorschlag(val vorschlag: Akzentvorschlag) : Akzentfarbe {
        override val farbwert get() = vorschlag.farbwert
    }

    data class Eigene(override val farbwert: Farbwert) : Akzentfarbe

    /** „Schwarz“ wird im Dunkeln hell, sonst verschwänden Knöpfe und Balken; alle anderen bleiben. */
    fun farbwert(dunkel: Boolean): Farbwert =
        if (dunkel && this == Vorschlag(Akzentvorschlag.SCHWARZ)) Farbwert.von(0xF2, 0xF1, 0xEE) else farbwert

    val istEigene: Boolean get() = this is Eigene

    /** Eine eigene Farbe, die genau einem Vorschlag gleicht, gilt als dieser Vorschlag. */
    val vereinheitlicht: Akzentfarbe
        get() = Akzentvorschlag.entries.firstOrNull { it.farbwert == farbwert }?.let(::Vorschlag) ?: this

    /** Zum Speichern: der Name des Vorschlags oder `#RRGGBB`. */
    val gespeichert: String
        get() = when (this) {
            is Vorschlag -> vorschlag.kennung
            is Eigene -> farbwert.hex
        }

    companion object {
        val standard: Akzentfarbe = Vorschlag(Akzentvorschlag.ORANGE)

        /** Aus dem gespeicherten Text; null bei unbekanntem. */
        fun ausGespeichertem(text: String): Akzentfarbe? =
            Akzentvorschlag.entries.firstOrNull { it.kennung == text }?.let(::Vorschlag)
                ?: Farbwert.ausHex(text)?.let { Eigene(it).vereinheitlicht }
    }
}

/** Erscheinungsbild und Akzentfarbe, wie die Einstellungen sie festlegen. */
data class Darstellung(
    val erscheinungsbild: Erscheinungsbild = Erscheinungsbild.SYSTEM,
    val akzentfarbe: Akzentfarbe = Akzentfarbe.standard,
)
