package io.github.zacdet.audioplayer.kern

import java.text.Normalizer
import java.util.Locale

private val akzente = Regex("\\p{InCombiningDiacriticalMarks}+")
private val leerraum = Regex("\\s+")

/** Ohne Groß-/Kleinschreibung, Akzente und Zeichenbreite; Leerzeichen bleiben. */
internal fun gefaltet(text: String): String {
    if (text.all { it.code < 128 }) return text.lowercase(Locale.ROOT)
    val schmal = buildString(text.length) {
        for (zeichen in text) {
            append(if (zeichen in '\uFF01'..'\uFF5E') (zeichen.code - 0xFEE0).toChar() else zeichen)
        }
    }
    val ohneAkzente = Normalizer.normalize(schmal, Normalizer.Form.NFD).replace(akzente, "")
    return Normalizer.normalize(ohneAkzente, Normalizer.Form.NFC).lowercase(Locale.ROOT).replace("ß", "ss")
}

/** Für Kennungen: wie [gefaltet], dazu ohne doppelte und ohne Leerzeichen am Rand. */
fun normalisiert(text: String): String = gefaltet(text).trim().replace(leerraum, " ")

/** Ob [gesucht] in diesem Text vorkommt, ohne Rücksicht auf Groß-/Kleinschreibung und Akzente. */
internal fun String.enthaeltUngefaehr(gesucht: String): Boolean = gefaltet(this).contains(gefaltet(gesucht))

/**
 * Sortierung wie im Finder: „2“ vor „10“, ohne Rücksicht auf Groß-/Kleinschreibung und Akzente. Erst wenn
 * sonst alles gleich ist, entscheiden Akzente (ohne zuerst) und dann Großbuchstaben (klein zuerst).
 */
object Natuerlich : Comparator<String> {
    override fun compare(a: String, b: String): Int {
        if (a == b) return 0
        val grob = vergleicheGefaltet(gefaltet(a), gefaltet(b))
        if (grob != 0) return grob
        val links = Normalizer.normalize(a, Normalizer.Form.NFC)
        val rechts = Normalizer.normalize(b, Normalizer.Form.NFC)
        val akzente = links.lowercase(Locale.ROOT).compareTo(rechts.lowercase(Locale.ROOT))
        // Kleinbuchstaben stehen in Unicode hinter den großen; daher umgekehrt.
        return if (akzente != 0) akzente else rechts.compareTo(links)
    }

    private fun rang(zeichen: Char): Int = when {
        zeichen.isWhitespace() -> 0
        zeichen.isDigit() -> 2
        zeichen.isLetter() -> 3
        else -> 1
    }

    private fun vergleicheGefaltet(a: String, b: String): Int {
        var i = 0
        var j = 0
        while (i < a.length && j < b.length) {
            val x = a[i]
            val y = b[j]
            if (x.isDigit() && y.isDigit()) {
                val endeX = zahlende(a, i)
                val endeY = zahlende(b, j)
                val zahlX = a.substring(i, endeX).trimStart('0')
                val zahlY = b.substring(j, endeY).trimStart('0')
                if (zahlX.length != zahlY.length) return zahlX.length.compareTo(zahlY.length)
                val vergleich = zahlX.compareTo(zahlY)
                if (vergleich != 0) return vergleich
                i = endeX
                j = endeY
            } else {
                if (x != y) {
                    val raenge = rang(x).compareTo(rang(y))
                    return if (raenge != 0) raenge else x.compareTo(y)
                }
                i++
                j++
            }
        }
        return (a.length - i).compareTo(b.length - j)
    }

    private fun zahlende(text: String, ab: Int): Int {
        var ende = ab
        while (ende < text.length && text[ende].isDigit()) ende++
        return ende
    }
}

/** Der Dateiname eines relativen Pfads. */
internal fun dateiname(pfad: String): String = pfad.substringAfterLast('/')

/** Der Ordner eines relativen Pfads; leer, wenn die Datei direkt im Quellordner liegt. */
internal fun ordnerpfad(pfad: String): String = pfad.substringBeforeLast('/', "")

/** Ohne Endung; ein Punkt am Anfang ist keine. */
internal fun ohneEndung(name: String): String {
    val punkt = name.lastIndexOf('.')
    return if (punkt > 0) name.substring(0, punkt) else name
}

internal fun endung(name: String): String {
    val punkt = name.lastIndexOf('.')
    return if (punkt > 0) name.substring(punkt + 1).lowercase(Locale.ROOT) else ""
}

/** Ohne Leerraum am Rand; null, wenn nichts übrig bleibt. */
internal fun String?.oderNull(): String? = this?.trim()?.takeIf { it.isNotEmpty() }
