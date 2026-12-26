package io.github.zacdet.audioplayer.kern

import java.io.IOException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.Serializable

/** Formate, die Android mit Media3 selbst abspielt. Andere Audiodateien erscheinen als „nicht abspielbar“. */
internal val abspielbareEndungen =
    setOf("mp3", "m4a", "m4b", "aac", "flac", "wav", "ogg", "oga", "opus")

private val weitereAudioendungen = setOf(
    "aif", "aiff", "aifc", "caf", "wma", "ape", "wv", "mpc", "dsf", "dff", "ac3", "eac3", "dts", "amr", "mka", "tta",
    "au", "m4p", "aax", "aa", "mp2", "ra",
)

internal fun istAudiodatei(pfad: String): Boolean =
    endung(dateiname(pfad)).let { it in abspielbareEndungen || it in weitereAudioendungen }

/** Dateinamen, die als Ordnercover gelten, ohne Groß-/Kleinschreibung. */
internal val ordnercoverNamen = setOf("cover.jpg", "cover.jpeg", "folder.jpg", "folder.jpeg")

/**
 * Liest einen Quellordner ein. Nur Tags und Ordnerlage zählen, keine Hilfsdateien. [alacAbspielbar]: ob das
 * Gerät Apple Lossless dekodieren kann; viele Android-Geräte können es nicht.
 */
class Bibliothek(private val alacAbspielbar: Boolean = true) {
    /**
     * Jede Audiodatei unter [ordner] als Buch, nach Name. Mit [stand] werden nur neue und geänderte Dateien
     * geöffnet; [allesNeu] liest trotzdem jede.
     */
    suspend fun buecher(ordner: Quellordner, stand: Einlesestand? = null, allesNeu: Boolean = false): Abgleich<List<Buch>> {
        val abgleich = abgleichen(ordner, stand, Buchangaben.serializer(), allesNeu, { buchangaben(ordner, it) })
        return Abgleich(buecher(abgleich.inhalt), abgleich.gelesen, abgleich.entfernt)
    }

    /** Die Bücher aus dem Einlesestand, ohne eine Datei anzufassen; null ohne brauchbaren Stand. */
    suspend fun gemerkteBuecher(ordner: Quellordner, stand: Einlesestand): List<Buch>? = withContext(Dispatchers.IO) {
        gemerkt(ordner, stand, Buchangaben.serializer())?.let(::buecher)
    }

    private fun buecher(inhalt: List<Pair<Fund, Buchangaben>>): List<Buch> =
        inhalt.map { (fund, angaben) -> angaben.buch(fund) }.sortedWith(compareBy(Natuerlich) { it.name })

    /** Jede Audiodatei unter [ordner] als Titel, geordnet nach Tags. Sonst wie [buecher]. */
    suspend fun musik(ordner: Quellordner, stand: Einlesestand? = null, allesNeu: Boolean = false): Abgleich<Musikbibliothek> {
        // Das Ordnercover hängt nicht an der Audiodatei: bei jedem Abgleich je Ordner neu nachsehen.
        val abgleich = abgleichen(ordner, stand, Titelangaben.serializer(), allesNeu, { titelangaben(ordner, it) }) { jeOrdner, fund, angaben ->
            val cover = jeOrdner[ordnerpfad(fund.pfad)].orEmpty()
                .filter { dateiname(it.pfad).lowercase() in ordnercoverNamen }
                .minByOrNull { dateiname(it.pfad).lowercase() }
            angaben.copy(ordnercover = cover?.url)
        }
        return Abgleich(musik(abgleich.inhalt), abgleich.gelesen, abgleich.entfernt)
    }

    suspend fun gemerkteMusik(ordner: Quellordner, stand: Einlesestand): Musikbibliothek? = withContext(Dispatchers.IO) {
        gemerkt(ordner, stand, Titelangaben.serializer())?.let(::musik)
    }

    private fun musik(inhalt: List<Pair<Fund, Titelangaben>>) =
        Musikbibliothek(inhalt.map { (fund, angaben) -> angaben.titel(fund) })

    // Einlesen

    private class Datei(val angaben: Dateiangaben?, val merken: Boolean)

    private fun liesDatei(ordner: Quellordner, fund: Fund): Datei {
        if (endung(dateiname(fund.pfad)) !in abspielbareEndungen) return Datei(null, true)
        val angaben = try {
            ordner.oeffne(fund.url).use { Tagleser.lies(it) }
        } catch (_: IOException) {
            null
        } catch (_: SecurityException) {
            null
        } ?: return Datei(null, false)
        return Datei(angaben.takeIf { alacAbspielbar || !it.istAlac }, true)
    }

    private fun buchangaben(ordner: Quellordner, fund: Fund): Gelesen<Buchangaben> {
        val ausDateiname = Buchname.ausDateiname(ohneEndung(dateiname(fund.pfad)))
        val datei = liesDatei(ordner, fund)
        val a = datei.angaben
            ?: return Gelesen(Buchangaben(ausDateiname.titel, ausDateiname.autor, dauer = 0.0, abspielbar = false), datei.merken)
        val autor = a.kuenstler ?: a.albumkuenstler ?: a.autor ?: a.komponist ?: ausDateiname.autor
        val titelIstAutor = a.titel != null && autor != null && normalisiert(a.titel) == normalisiert(autor)
        val name = a.album ?: a.titel?.takeIf { !titelIstAutor } ?: ausDateiname.titel
        return Gelesen(
            Buchangaben(name, autor, a.sprecher, a.dauer, a.hatCover, true, a.kapitel, a.serie, a.teil), true,
        )
    }

    private fun titelangaben(ordner: Quellordner, fund: Fund): Gelesen<Titelangaben> {
        val name = ohneEndung(dateiname(fund.pfad))
        val albumAusOrdner = dateiname(ordnerpfad(fund.pfad)).ifEmpty { Titel.UNBEKANNT }
        val datei = liesDatei(ordner, fund)
        val a = datei.angaben
            ?: return Gelesen(Titelangaben(name, album = albumAusOrdner, dauer = 0.0, abspielbar = false), datei.merken)
        return Gelesen(
            Titelangaben(
                name = a.titel ?: name,
                kuenstler = a.kuenstler ?: Titel.UNBEKANNT,
                albumkuenstler = a.albumkuenstler,
                album = a.album ?: albumAusOrdner,
                titelnummer = a.titelnummer,
                cdNummer = a.cdNummer,
                jahr = a.jahr,
                veroeffentlichungstyp = a.veroeffentlichungstyp,
                dauer = a.dauer,
                hatEingebettetesCover = a.hatCover,
            ),
            true,
        )
    }

    companion object {
        /** Das eingebettete Cover eines Buchs. */
        suspend fun cover(buch: Buch, ordner: Quellordner): ByteArray? =
            if (buch.abspielbar && buch.hatCover) eingebettet(buch.url, ordner) else null

        /** Das Cover eines Titels: eingebettet, sonst das Ordnercover. */
        suspend fun cover(titel: Titel, ordner: Quellordner): ByteArray? =
            (if (titel.hatEingebettetesCover) eingebettet(titel.url, ordner) else null)
                ?: titel.ordnercover?.let { withContext(Dispatchers.IO) { ordner.alles(it) } }

        /** Das Cover eines Albums: ein Ordnercover hat Vorrang, sonst das des ersten Titels mit Cover. */
        suspend fun cover(album: Album, ordner: Quellordner): ByteArray? {
            album.titel.firstNotNullOfOrNull { it.ordnercover }?.let { ort ->
                withContext(Dispatchers.IO) { ordner.alles(ort) }?.let { return it }
            }
            return album.titel.firstOrNull { it.hatCover }?.let { cover(it, ordner) }
        }

        private suspend fun eingebettet(url: String, ordner: Quellordner): ByteArray? = withContext(Dispatchers.IO) {
            try {
                ordner.oeffne(url).use { Tagleser.lies(it, mitCover = true)?.cover }
            } catch (_: IOException) {
                null
            } catch (_: SecurityException) {
                null
            }
        }
    }
}

/** Was aus der Datei eines Buchs gelesen wird. Ändert sich hier etwas: [Einlesestand.VERSION] hochzählen. */
@Serializable
internal data class Buchangaben(
    val originalname: String,
    val autor: String? = null,
    val sprecher: String? = null,
    val dauer: Double,
    val hatCover: Boolean = false,
    val abspielbar: Boolean = true,
    val kapitel: List<Kapitel> = emptyList(),
    val serie: String? = null,
    val teil: String? = null,
) {
    fun buch(fund: Fund) =
        Buch(fund.url, fund.pfad, originalname, autor, sprecher, dauer, hatCover, abspielbar, kapitel, serie, teil)
}

/** Was aus der Datei eines Titels gelesen wird, dazu das Ordnercover. Sonst wie [Buchangaben]. */
@Serializable
internal data class Titelangaben(
    val name: String,
    val kuenstler: String = Titel.UNBEKANNT,
    val albumkuenstler: String? = null,
    val album: String,
    val titelnummer: Int? = null,
    val cdNummer: Int? = null,
    val jahr: Int? = null,
    val veroeffentlichungstyp: String? = null,
    val dauer: Double,
    val abspielbar: Boolean = true,
    val hatEingebettetesCover: Boolean = false,
    val ordnercover: String? = null,
) {
    fun titel(fund: Fund) = Titel(
        fund.url, fund.pfad, name, kuenstler, albumkuenstler, album, titelnummer, cdNummer, jahr, veroeffentlichungstyp,
        dauer, abspielbar, hatEingebettetesCover, ordnercover,
    )
}
