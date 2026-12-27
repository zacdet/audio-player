package io.github.zacdet.audioplayer

import android.app.Application
import android.content.Context
import android.content.Intent
import android.media.MediaCodecList
import android.net.Uri
import android.provider.DocumentsContract
import android.provider.OpenableColumns
import android.util.Log
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import io.github.zacdet.audioplayer.kern.Abspielinhalt
import io.github.zacdet.audioplayer.kern.Abspielsteuerung
import io.github.zacdet.audioplayer.kern.Albensortierung
import io.github.zacdet.audioplayer.kern.Bibliothek
import io.github.zacdet.audioplayer.kern.Bibliotheksdaten
import io.github.zacdet.audioplayer.kern.Buch
import io.github.zacdet.audioplayer.kern.Dateispeicher
import io.github.zacdet.audioplayer.kern.Einlesestand
import io.github.zacdet.audioplayer.kern.Hoerbuchsortierung
import io.github.zacdet.audioplayer.kern.Import
import io.github.zacdet.audioplayer.kern.Modus
import io.github.zacdet.audioplayer.kern.Musikbibliothek
import io.github.zacdet.audioplayer.kern.Playlistcover
import io.github.zacdet.audioplayer.kern.Quellordner
import io.github.zacdet.audioplayer.kern.Titel
import io.github.zacdet.audioplayer.kern.istAudiodatei
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileNotFoundException
import java.io.IOException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext

/** Der Zustand der App: Bibliothek, Wiedergabe und Einstellungen. Nur vom Haupt-Thread nutzen. */
class Zustand(private val app: Application) {
    private val bereich = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val einstellungen = app.getSharedPreferences("einstellungen", Context.MODE_PRIVATE)
    val bilder = Bilder()

    // Der Kern kennt Compose nicht. Wer `steuerung` oder `daten` in einer Ansicht liest, liest `stand` mit und
    // zeichnet sich nach jeder Änderung neu. Deshalb reichen Ansichten den Zustand weiter, nie die Steuerung.

    private var stand by mutableIntStateOf(0)
    private var position by mutableDoubleStateOf(0.0)

    private val kerndaten = Bibliotheksdaten(
        Dateispeicher(File(app.filesDir, "Bibliotheksdaten.json")),
        Playlistcover(File(app.filesDir, "Playlistcover")) { Bilder.quadrat(it) },
    )
    private val engine = Media3Engine(app)
    private val kernsteuerung = Abspielsteuerung(engine, kerndaten)

    val daten: Bibliotheksdaten
        get() {
            stand
            return kerndaten
        }

    val steuerung: Abspielsteuerung
        get() {
            stand
            return kernsteuerung
        }

    /** Wie [steuerung], für Ansichten, die auch mit der laufenden Position mitgehen. */
    val laufend: Abspielsteuerung
        get() {
            position
            return steuerung
        }

    /** Der Wiedergabedienst zeigt Änderungen auf dem Sperrbildschirm. */
    var beiSitzung: (() -> Unit)? = null

    /** Eine kurze Meldung für den unteren Bildschirmrand. */
    var hinweis by mutableStateOf<String?>(null)

    init {
        kerndaten.beiAenderung = { stand++ }
        kernsteuerung.beiAenderung = {
            stand++
            beiSitzung?.invoke()
        }
        kernsteuerung.beiPosition = { position = it }
        engine.beiFehler = { hinweis = "„${kernsteuerung.geladen?.name ?: "Die Datei"}“ lässt sich nicht abspielen." }
    }

    // Gewählte Ansichten

    var linkshaender by gemerkt("linkshaender", false, { it.toString() }, { it.toBoolean() })
    var alsListe by gemerkt("albenAlsListe", false, { it.toString() }, { it.toBoolean() })
    var albensortierung by gemerkt("albensortierung", Albensortierung.NAME, { it.name }, { Albensortierung.valueOf(it) })
    var hoerbuchsortierung by gemerkt("hoerbuchsortierung", Hoerbuchsortierung.TITEL, { it.name }, { Hoerbuchsortierung.valueOf(it) })

    private inner class Gemerkt<T>(private val name: String, anfang: T, private val alsText: (T) -> String) {
        private var wert by mutableStateOf(anfang)
        operator fun getValue(dies: Any?, feld: Any?): T = wert
        operator fun setValue(dies: Any?, feld: Any?, neu: T) {
            wert = neu
            einstellungen.edit().putString(name, alsText(neu)).apply()
        }
    }

    private fun <T> gemerkt(name: String, vorgabe: T, alsText: (T) -> String, ausText: (String) -> T): Gemerkt<T> {
        val gespeichert = einstellungen.getString(name, null)?.let { runCatching { ausText(it) }.getOrNull() }
        return Gemerkt(name, gespeichert ?: vorgabe, alsText)
    }

    // Quellordner

    enum class Ordnerlage { FEHLT, OEFFNET, BEREIT, UNERREICHBAR }

    var ordnerlage by mutableStateOf(Ordnerlage.FEHLT)
        private set

    /** Wie der freigegebene Ordner heißt, für die Einstellungen. */
    var ordnername by mutableStateOf<String?>(null)
        private set
    private var quellen: Map<Modus, Quellordner> = emptyMap()
    private var baum: Uri? = null
    private var oeffnend: Job? = null

    /** Der Mensch hat einen Ordner gewählt: Die Erlaubnis bleibt über Neustarts bestehen. */
    fun waehleOrdner(neu: Uri) {
        val rechte = Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
        try {
            app.contentResolver.takePersistableUriPermission(neu, rechte)
        } catch (fehler: SecurityException) {
            Log.w(MARKE, "Ordner nicht freigegeben", fehler)
            hinweis = "Diesen Ordner gibt Android nicht frei. Wähle bitte einen anderen."
            return
        }
        baum?.takeIf { it != neu }?.let { alt -> runCatching { app.contentResolver.releasePersistableUriPermission(alt, rechte) } }
        einstellungen.edit().putString(BAUM, neu.toString()).apply()
        oeffne(neu)
    }

    /** Noch einmal versuchen, etwa nachdem die Speicherkarte wieder da ist. */
    fun ordnerNochmal() {
        baum?.let(::oeffne)
    }

    private fun oeffne(neu: Uri) {
        baum = neu
        ordnername = DocumentsContract.getTreeDocumentId(neu).substringAfter(':').ifEmpty { "Gerätespeicher" }
        ordnerlage = Ordnerlage.OEFFNET
        oeffnend?.cancel()
        oeffnend = bereich.launch {
            try {
                nimm(withContext(Dispatchers.IO) { Modus.entries.associateWith { Geraeteordner.anlegen(app, neu, it) } })
            } catch (fehler: IOException) {
                Log.w(MARKE, "Quellordner nicht erreichbar", fehler)
                ordnerlage = Ordnerlage.UNERREICHBAR
            }
        }
    }

    /** Ab jetzt gelten diese Quellordner; Tests geben Ordner im Dateisystem herein. */
    fun nimm(neu: Map<Modus, Quellordner>) {
        if (quellen.mapValues { it.value.kennung } != neu.mapValues { it.value.kennung }) {
            buecherDerDateien = emptyList()
            musik = Musikbibliothek.leer
            eingelesen = emptySet()
            vergissBilder()
        }
        quellen = neu
        ordnerlage = Ordnerlage.BEREIT
        einlesen()
    }

    // Bibliothek

    /** Wie die Dateien sie nennen, ohne Korrekturen. */
    private var buecherDerDateien by mutableStateOf(emptyList<Buch>())

    /** Mit deinen Korrekturen an Name, Autor und Serie. */
    val buecher: List<Buch> by derivedStateOf { daten.korrigiert(buecherDerDateien) }
    var musik: Musikbibliothek by mutableStateOf(Musikbibliothek.leer)
        private set
    var eingelesen by mutableStateOf(emptySet<Modus>())
        private set

    private val bibliothek by lazy { Bibliothek(alacAbspielbar = kannAlac()) }
    private val lesesperre = Mutex()
    private var lesend: Job? = null

    private fun kannAlac() = MediaCodecList(MediaCodecList.REGULAR_CODECS).codecInfos
        .any { !it.isEncoder && it.supportedTypes.any { typ -> typ.equals("audio/alac", ignoreCase = true) } }

    /** Liest den aktiven Modus ein: beim Start, bei jeder Rückkehr in die App und nach Änderungen. */
    fun einlesen() {
        if (ordnerlage != Ordnerlage.BEREIT) return
        val modus = kernsteuerung.aktiverModus
        lesend?.cancel()
        lesend = bereich.launch { lies(modus, allesNeu = false) }
    }

    private suspend fun lies(modus: Modus, allesNeu: Boolean) = lesesperre.withLock {
        val ordner = quellen[modus] ?: return@withLock
        val gelesen = Einlesestand(modus, app.noBackupFilesDir)
        try {
            when (modus) {
                Modus.HOERBUECHER -> {
                    // Zuerst das vom letzten Mal, damit die Liste sofort da ist.
                    if (buecherDerDateien.isEmpty()) bibliothek.gemerkteBuecher(ordner, gelesen)?.let(::zeige)
                    zeige(bibliothek.buecher(ordner, gelesen, allesNeu).inhalt)
                }
                Modus.MUSIK -> {
                    if (musik.titel.isEmpty()) bibliothek.gemerkteMusik(ordner, gelesen)?.let(::zeige)
                    zeige(bibliothek.musik(ordner, gelesen, allesNeu).inhalt)
                }
            }
        } catch (fehler: IOException) {
            // Kein leeres Regal zeigen, wenn nur der Ordner gerade nicht antwortet.
            Log.w(MARKE, "${modus.bezeichnung} nicht eingelesen", fehler)
            ordnerlage = Ordnerlage.UNERREICHBAR
        }
    }

    private fun zeige(neu: List<Buch>) {
        if (neu != buecherDerDateien) {
            // Geänderte Dateien können andere Cover haben.
            if (buecherDerDateien.isNotEmpty()) vergissBilder()
            buecherDerDateien = neu
        }
        eingelesen = eingelesen + Modus.HOERBUECHER
        kerndaten.weiterhoeren(neu)?.let { kernsteuerung.zuletztGespielt(kerndaten.korrigiert(it)) }
    }

    private fun zeige(neu: Musikbibliothek) {
        if (neu != musik) {
            if (musik.titel.isNotEmpty()) vergissBilder()
            musik = neu
        }
        eingelesen = eingelesen + Modus.MUSIK
    }

    /** Liest jede Datei noch einmal und sagt, was da ist. */
    suspend fun allesNeuEinlesen(): String {
        vergissBilder()
        lies(Modus.HOERBUECHER, allesNeu = true)
        lies(Modus.MUSIK, allesNeu = true)
        val buchzahl = buecherDerDateien.size.let { if (it == 1) "1 Buch" else "$it Bücher" }
        return "Eingelesen: $buchzahl, ${titelzahl(musik.titel.size)}"
    }

    /** Alle Titel, frisch eingelesen, für den m3u-Import; null, wenn der Ordner nicht antwortet. */
    suspend fun aktuelleMusik(): Musikbibliothek? {
        lies(Modus.MUSIK, allesNeu = false)
        return musik.takeIf { ordnerlage == Ordnerlage.BEREIT }
    }

    fun wechsleModus(neu: Modus) {
        kernsteuerung.wechsleModus(neu)
        einlesen()
    }

    suspend fun cover(inhalt: Coverquelle): ByteArray? {
        val ordner = quellen[inhalt.modus] ?: return null
        return when (inhalt) {
            is Coverquelle.VonBuch -> Bibliothek.cover(inhalt.buch, ordner)
            is Coverquelle.VonTitel -> Bibliothek.cover(inhalt.titel, ordner)
            is Coverquelle.VonAlbum -> Bibliothek.cover(inhalt.album, ordner)
        }
    }

    private var sitzungsbild: Pair<String, ByteArray?>? = null

    private fun vergissBilder() {
        bilder.vergiss()
        sitzungsbild = null
    }

    /** Das Cover für den Sperrbildschirm; ein neues lädt im Hintergrund und meldet sich dann. */
    fun sitzungscover(kennung: String, inhalt: Abspielinhalt): ByteArray? {
        sitzungsbild?.let { (fuer, bild) -> if (fuer == kennung) return bild }
        sitzungsbild = kennung to null
        val quelle = when (inhalt) {
            is Abspielinhalt.EinBuch -> Coverquelle.VonBuch(inhalt.buch)
            is Abspielinhalt.EinTitel -> Coverquelle.VonTitel(inhalt.titel)
        }
        if (quelle.vorhanden) bereich.launch {
            val bild = withContext(Dispatchers.IO) { cover(quelle)?.let { Bilder.quadrat(it, 512) } } ?: return@launch
            if (sitzungsbild?.first == kennung) {
                sitzungsbild = kennung to bild
                beiSitzung?.invoke()
            }
        }
        return null
    }

    // Löschen

    /** Eine Meldung mit Titel und Text, die bestätigt werden will. */
    data class Meldung(val titel: String, val text: String)

    /** Löschen und Import laufen auch weiter, wenn die Ansicht neu entsteht; was schiefging, steht danach hier. */
    var meldung by mutableStateOf<Meldung?>(null)

    fun loesche(auftrag: Loeschauftrag) {
        bereich.launch {
            try {
                when (auftrag) {
                    is Loeschauftrag.EinBuch -> {
                        kernsteuerung.loesche(auftrag.buch, buecherDerDateien, quellen.getValue(Modus.HOERBUECHER))
                        buecherDerDateien = buecherDerDateien.filter { it.url != auftrag.buch.url }
                    }
                    is Loeschauftrag.EinTitel -> loesche(listOf(auftrag.titel))
                    is Loeschauftrag.EinAlbum -> loesche(auftrag.album.titel)
                }
            } catch (fehler: IOException) {
                Log.w(MARKE, "Nicht gelöscht", fehler)
                meldung = Meldung("Nicht gelöscht", fehler.message ?: "Die Datei ließ sich nicht löschen.")
            }
            einlesen()
        }
    }

    private suspend fun loesche(titel: List<Titel>) {
        kernsteuerung.loesche(titel, musik.titel, quellen.getValue(Modus.MUSIK))
        val weg = titel.mapTo(HashSet()) { it.url }
        musik = Musikbibliothek(musik.titel.filter { it.url !in weg })
    }

    // Import

    data class Importdatei(val uri: Uri, val name: String)

    /** Die Dateinamen kommen vom Anbieter der Datei. */
    suspend fun importdateien(uris: List<Uri>): List<Importdatei> = withContext(Dispatchers.IO) {
        uris.map { Importdatei(it, anzeigename(it)) }
    }

    fun anzeigename(uri: Uri): String = runCatching {
        app.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use {
            if (it.moveToFirst()) it.getString(0) else null
        }
    }.getOrNull() ?: uri.lastPathSegment?.substringAfterLast('/') ?: "Datei"

    var importiert by mutableStateOf(false)
        private set

    /** Kopiert die Dateien in den Quellordner von [ziel]; [angekommen] läuft, wenn mindestens eine dort liegt. */
    fun importiere(dateien: List<Importdatei>, ziel: Modus, angekommen: () -> Unit) {
        val ordner = quellen[ziel]
        if (ordner == null) {
            meldung = Meldung("Nicht importiert", "Wähle zuerst einen Ordner für deine Dateien.")
            return
        }
        importiert = true
        bereich.launch {
            val gescheitert = try {
                withContext(Dispatchers.IO) { dateien.filterNot { uebernimm(it, ordner) }.map { it.name } }
            } finally {
                importiert = false
            }
            if (gescheitert.isNotEmpty()) {
                val rest = if (gescheitert.size > 8) "\n… und ${gescheitert.size - 8} weitere" else ""
                meldung = Meldung("Nicht importiert", gescheitert.take(8).joinToString("\n") + rest)
            }
            if (gescheitert.size < dateien.size) {
                wechsleModus(ziel)
                angekommen()
            }
        }
    }

    private fun uebernimm(datei: Importdatei, ordner: Quellordner): Boolean = try {
        if ((ordner as? Geraeteordner)?.enthaelt(datei.uri) != true) {
            if (!istAudiodatei(datei.name)) throw IOException("Keine Audiodatei")
            Import.uebernehmen(datei.name, ordner) {
                app.contentResolver.openInputStream(datei.uri) ?: throw FileNotFoundException(datei.name)
            }
        }
        true
    } catch (fehler: Exception) {
        // Fremde Anbieter werfen auch anderes als IOException, etwa ohne Leserecht.
        Log.w(MARKE, "Import gescheitert: ${datei.name}", fehler)
        false
    }

    /** Der Inhalt einer gewählten Datei; null, wenn sie nicht lesbar oder größer als [hoechstens] ist. */
    suspend fun bytes(uri: Uri, hoechstens: Int): ByteArray? = withContext(Dispatchers.IO) {
        try {
            app.contentResolver.openInputStream(uri)?.use { strom ->
                val ziel = ByteArrayOutputStream()
                val puffer = ByteArray(1 shl 16)
                var anzahl = strom.read(puffer)
                while (anzahl >= 0 && ziel.size() + anzahl <= hoechstens) {
                    ziel.write(puffer, 0, anzahl)
                    anzahl = strom.read(puffer)
                }
                if (anzahl < 0) ziel.toByteArray() else null
            }
        } catch (fehler: IOException) {
            Log.w(MARKE, "Datei nicht lesbar", fehler)
            null
        } catch (fehler: SecurityException) {
            Log.w(MARKE, "Datei nicht erlaubt", fehler)
            null
        }
    }

    // Ganz unten, damit alles darüber schon da ist.
    init {
        // Aus einer Sicherung auf einem neuen Handy kommt die Adresse ohne die Erlaubnis: Dann gilt kein Ordner als gewählt.
        einstellungen.getString(BAUM, null)?.let(Uri::parse)
            ?.takeIf { gemerkt -> app.contentResolver.persistedUriPermissions.any { it.uri == gemerkt && it.isReadPermission } }
            ?.let(::oeffne)
    }

    private companion object {
        const val MARKE = "Lauscher"
        const val BAUM = "ordner"
    }
}
