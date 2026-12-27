package io.github.zacdet.audioplayer

import android.content.Context
import android.net.Uri
import android.provider.DocumentsContract
import android.provider.DocumentsContract.Document
import io.github.zacdet.audioplayer.kern.Dateistempel
import io.github.zacdet.audioplayer.kern.Datenquelle
import io.github.zacdet.audioplayer.kern.Fund
import io.github.zacdet.audioplayer.kern.Modus
import io.github.zacdet.audioplayer.kern.Quellordner
import java.io.FileInputStream
import java.io.FileNotFoundException
import java.io.IOException
import java.io.InputStream
import java.nio.ByteBuffer

/**
 * Ein Quellordner im Ordner, den der Mensch der App freigegeben hat (Storage Access Framework). Jeder Unterordner ist
 * eine Abfrage; Namen, Größe und Datum kommen mit, ohne die Dateien zu öffnen.
 */
class Geraeteordner private constructor(
    private val context: Context,
    /** Der freigegebene Ordner; die Erlaubnis hängt an ihm. */
    private val baum: Uri,
    private val wurzel: String,
) : Quellordner {
    private val inhalte get() = context.contentResolver

    override val kennung: String get() = "$baum|$wurzel"

    private class Eintrag(val id: String, val name: String, val istOrdner: Boolean, val stempel: Dateistempel?)

    override fun dateien(): List<Fund> = buildList { sammle(wurzel, "") }

    private fun MutableList<Fund>.sammle(ordner: String, pfad: String) {
        for (eintrag in kinder(ordner)) {
            if (eintrag.name.startsWith(".")) continue
            if (eintrag.istOrdner) sammle(eintrag.id, "$pfad${eintrag.name}/")
            else add(Fund(uri(eintrag.id).toString(), pfad + eintrag.name, eintrag.stempel))
        }
    }

    /** Ob [datei] schon in diesem Ordner liegt, etwa in der Dateiauswahl darin angetippt. */
    fun enthaelt(datei: Uri): Boolean = datei.authority == baum.authority && DocumentsContract.isDocumentUri(context, datei) &&
        DocumentsContract.getDocumentId(datei).startsWith("$wurzel/")

    private fun uri(id: String): Uri = DocumentsContract.buildDocumentUriUsingTree(baum, id)

    private fun kinder(ordner: String): List<Eintrag> = mitDateifehlern {
        val zeiger = inhalte.query(
            DocumentsContract.buildChildDocumentsUriUsingTree(baum, ordner),
            arrayOf(
                Document.COLUMN_DOCUMENT_ID, Document.COLUMN_DISPLAY_NAME, Document.COLUMN_MIME_TYPE,
                Document.COLUMN_SIZE, Document.COLUMN_LAST_MODIFIED,
            ),
            null, null, null,
        ) ?: throw IOException("Der Ordner lässt sich nicht lesen.")
        zeiger.use {
            buildList {
                while (it.moveToNext()) {
                    val stempel = if (it.isNull(3) || it.isNull(4)) null else Dateistempel(it.getLong(3), it.getLong(4))
                    add(Eintrag(it.getString(0), it.getString(1) ?: continue, it.getString(2) == Document.MIME_TYPE_DIR, stempel))
                }
            }
        }
    }

    override fun oeffne(url: String): Datenquelle = mitDateifehlern {
        val zugriff = inhalte.openFileDescriptor(Uri.parse(url), "r") ?: throw FileNotFoundException(url)
        object : Datenquelle {
            private val strom = FileInputStream(zugriff.fileDescriptor)
            override val laenge: Long = strom.channel.size()

            override fun lies(stelle: Long, ziel: ByteArray, anzahl: Int): Int {
                val puffer = ByteBuffer.wrap(ziel, 0, anzahl)
                while (puffer.hasRemaining()) {
                    if (strom.channel.read(puffer, stelle + puffer.position()) < 0) break
                }
                return puffer.position()
            }

            override fun close() {
                strom.close()
                zugriff.close()
            }
        }
    }

    override fun loesche(url: String) {
        try {
            mitDateifehlern {
                if (!DocumentsContract.deleteDocument(inhalte, Uri.parse(url))) throw IOException("Die Datei ließ sich nicht löschen.")
            }
        } catch (_: FileNotFoundException) {
            // Schon weg.
        }
    }

    override fun raeumeOrdner(pfad: String, entbehrlich: (String) -> Boolean) {
        try {
            val ordner = pfad.split('/').fold(wurzel as String?) { id, name ->
                id?.let { kinder(it).firstOrNull { kind -> kind.istOrdner && kind.name == name }?.id }
            } ?: return
            if (kinder(ordner).all { !it.istOrdner && entbehrlich(it.name) }) loesche(uri(ordner).toString())
        } catch (_: IOException) {
            // Dann bleibt der Ordner stehen.
        }
    }

    override fun legeAn(name: String, inhalt: InputStream): Fund = mitDateifehlern {
        if (kinder(wurzel).any { it.name.equals(name, ignoreCase = true) }) throw Quellordner.NameVergeben(name)
        // Der allgemeine Typ lässt die Endung, wie sie ist.
        val neu = DocumentsContract.createDocument(inhalte, uri(wurzel), "application/octet-stream", name)
            ?: throw IOException("„$name“ ließ sich nicht anlegen.")
        try {
            (inhalte.openOutputStream(neu) ?: throw IOException("„$name“ ließ sich nicht schreiben.")).use { inhalt.copyTo(it) }
        } catch (fehler: Exception) {
            // Sonst erscheint die halbe Datei in der Bibliothek.
            runCatching { DocumentsContract.deleteDocument(inhalte, neu) }
            throw fehler
        }
        Fund(neu.toString(), name, null)
    }

    companion object {
        /** Der Quellordner von [modus] im freigegebenen Ordner [baum]; legt ihn an, wenn er fehlt. */
        fun anlegen(context: Context, baum: Uri, modus: Modus): Geraeteordner {
            val oben = Geraeteordner(context, baum, DocumentsContract.getTreeDocumentId(baum))
            val name = Quellordner.ordnername(modus)
            val vorhanden = oben.kinder(oben.wurzel).firstOrNull { it.istOrdner && Quellordner.heisst(it.name, name) }?.id
            val id = vorhanden ?: mitDateifehlern {
                val neu = DocumentsContract.createDocument(context.contentResolver, oben.uri(oben.wurzel), Document.MIME_TYPE_DIR, name)
                    ?: throw IOException("Der Ordner „$name“ ließ sich nicht anlegen.")
                DocumentsContract.getDocumentId(neu)
            }
            return Geraeteordner(context, baum, id)
        }

        /** Fremde Ordneranbieter melden Fehler als beliebige Ausnahme; der Kern kennt nur [IOException]. */
        private inline fun <T> mitDateifehlern(tue: () -> T): T = try {
            tue()
        } catch (fehler: SecurityException) {
            throw IOException("Die App darf auf den Ordner nicht mehr zugreifen.", fehler)
        } catch (fehler: IllegalArgumentException) {
            // So meldet Android eine Datei, die es nicht mehr gibt.
            throw FileNotFoundException(fehler.message)
        } catch (fehler: RuntimeException) {
            throw IOException(fehler.message ?: "Der Ordner antwortet nicht.", fehler)
        }
    }
}
