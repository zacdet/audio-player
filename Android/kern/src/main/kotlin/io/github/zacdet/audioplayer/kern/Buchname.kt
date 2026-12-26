package io.github.zacdet.audioplayer.kern

/** Was der Dateiname eines Buchs über Titel und Autor sagt, für Dateien ohne Tags. */
internal object Buchname {
    data class Erkannt(val titel: String, val autor: String?)

    private val youTubeID = Regex("""\s*\[[A-Za-z0-9_-]{11}]""")
    private val klammer = Regex("""\s*[(\[][^)\]]*[)\]]""")
    private val leerraum = Regex("""\s+""")

    /** Wörter, an denen ein Klammerzusatz als Zusatz erkannt wird, nicht als Teil des Titels. */
    private val zusatzwoerter = listOf("hörbuch", "audiobook", "kbps", "ungekürzt", "gekürzt")

    /**
     * Bereinigt den Dateinamen (ohne Endung) und trennt den Autor ab, wo er zu erkennen ist: „Autor - Titel“ und
     * „Titel Hörbuch Autor“. Zusätze wie „(Hörbuch)“ oder „(128 kbps)“ und YouTube-IDs fallen weg.
     */
    fun ausDateiname(dateiname: String): Erkannt {
        val ohneID = dateiname.replace(youTubeID, "").trim().ifEmpty { dateiname }
        val ohneZusatz = ohneID.replace(klammer) { treffer ->
            if (zusatzwoerter.any { treffer.value.enthaeltUngefaehr(it) }) "" else treffer.value
        }
        val bereinigt = ohneZusatz.trim().replace(leerraum, " ")
        anHoerbuch(bereinigt)?.let { erkannt ->
            // „Autor - Titel Hörbuch“: links von „Hörbuch“ steht noch der Autor.
            return if (erkannt.autor == null) anBindestrich(erkannt.titel) ?: erkannt else erkannt
        }
        return anBindestrich(bereinigt) ?: Erkannt(bereinigt.ifEmpty { dateiname }, null)
    }

    private fun anHoerbuch(text: String): Erkannt? {
        val woerter = text.split(' ')
        val stelle = woerter.indexOfFirst { normalisiert(it) == "horbuch" }
        if (stelle < 0) return null
        val titel = ohneRandstriche(woerter.take(stelle).joinToString(" "))
        val autor = ohneRandstriche(woerter.drop(stelle + 1).joinToString(" "))
        return if (titel.isEmpty()) null else Erkannt(titel, autor.ifEmpty { null })
    }

    /** Nur ein Bindestrich mit Leerzeichen trennt, und nur, wenn links Buchstaben stehen; „01 - Band eins“ nicht. */
    private fun anBindestrich(text: String): Erkannt? {
        if (" - " !in text) return null
        val autor = ohneRandstriche(text.substringBefore(" - "))
        val titel = ohneRandstriche(text.substringAfter(" - "))
        return if (autor.any { it.isLetter() } && titel.isNotEmpty()) Erkannt(titel, autor) else null
    }

    private fun ohneRandstriche(text: String): String = text.trim { it in "-–—" || it.isWhitespace() }
}
