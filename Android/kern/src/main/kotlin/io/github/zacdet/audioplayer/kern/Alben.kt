package io.github.zacdet.audioplayer.kern

/** Ob ein Album in der Musik unter „Alben“ oder „Singles“ steht. */
enum class Albumart { ALBUM, SINGLE }

private val nameSingle = Regex("""(\s[-–]\s*single|[(\[]single[)\]])\s*$""", RegexOption.IGNORE_CASE)
private val nameEP = Regex("""(\s[-–]\s*ep|[(\[]ep[)\]])\s*$""", RegexOption.IGNORE_CASE)
private val kerntrenner = listOf("(", "[", " - ", " – ", " feat.", " feat ", " ft.", " featuring ")

/**
 * Was die Regel sagt, ohne deine Wahl: der MusicBrainz-Typ, sonst der Albumname („… - Single“, „… - EP“),
 * sonst eine Single, wenn alle Titel Versionen desselben Songs sind.
 */
val Album.artNachRegel: Albumart
    get() {
        titel.firstNotNullOfOrNull { it.veroeffentlichungstyp }?.let {
            return if (it.startsWith("single", ignoreCase = true)) Albumart.SINGLE else Albumart.ALBUM
        }
        if (nameSingle.containsMatchIn(name)) return Albumart.SINGLE
        if (nameEP.containsMatchIn(name)) return Albumart.ALBUM
        return if (titel.map { songkern(it.name) }.toSet().size <= 1) Albumart.SINGLE else Albumart.ALBUM
    }

/** „Song (Remix) - Radio Edit“, „Song feat. Gast“, „Song [Live]“ → „song“. */
internal fun songkern(name: String): String {
    var kern = name
    for (trenner in kerntrenner) {
        val stelle = kern.indexOf(trenner, ignoreCase = true)
        if (stelle >= 0) kern = kern.substring(0, stelle)
    }
    return normalisiert(kern)
}

/** Wie Alben und Singles in der Musik sortiert sind. */
enum class Albensortierung(val bezeichnung: String) {
    NAME("A–Z"),
    INTERPRET("Interpret"),
    JAHR_AUFSTEIGEND("Jahr, älteste zuerst"),
    JAHR_ABSTEIGEND("Jahr, neueste zuerst"),
    STERNE("Sterne");

    /** Ohne Jahr bzw. ohne Sterne am Ende; bei Gleichstand nach Name, dann Künstler. */
    fun sortiert(alben: List<Album>, sterne: (Album) -> Sterne? = { null }): List<Album> {
        val nachName = compareBy<Album, String>(Natuerlich) { it.name }.thenBy(Natuerlich) { it.kuenstler }
        val aufsteigend = compareBy<Album> { it.jahr ?: Int.MAX_VALUE }
        val folge: Comparator<Album> = when (this) {
            NAME -> nachName
            INTERPRET -> compareBy<Album, String>(Natuerlich) { it.kuenstler }.then(aufsteigend).then(nachName)
            JAHR_AUFSTEIGEND -> aufsteigend.then(nachName)
            JAHR_ABSTEIGEND -> compareByDescending<Album> { it.jahr ?: Int.MIN_VALUE }.then(nachName)
            STERNE -> {
                val wertungen = alben.associate { it.id to (sterne(it)?.halbe ?: 0) }
                compareByDescending<Album> { wertungen[it.id] ?: 0 }.then(nachName)
            }
        }
        return alben.sortedWith(folge)
    }
}
