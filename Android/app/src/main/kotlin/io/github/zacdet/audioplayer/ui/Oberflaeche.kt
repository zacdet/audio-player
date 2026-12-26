package io.github.zacdet.audioplayer.ui

import android.net.Uri
import android.provider.DocumentsContract
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import io.github.zacdet.audioplayer.Bilder
import io.github.zacdet.audioplayer.Coverquelle
import io.github.zacdet.audioplayer.Loeschauftrag
import io.github.zacdet.audioplayer.Zeitangabe
import io.github.zacdet.audioplayer.Zustand
import io.github.zacdet.audioplayer.kern.Abspielinhalt
import io.github.zacdet.audioplayer.kern.Album
import io.github.zacdet.audioplayer.kern.Autor
import io.github.zacdet.audioplayer.kern.Bewertung
import io.github.zacdet.audioplayer.kern.Buch
import io.github.zacdet.audioplayer.kern.Kuenstler
import io.github.zacdet.audioplayer.kern.M3uImport
import io.github.zacdet.audioplayer.kern.MiniPlayer
import io.github.zacdet.audioplayer.kern.Modus
import io.github.zacdet.audioplayer.kern.Playlist
import io.github.zacdet.audioplayer.kern.Playlistcover
import io.github.zacdet.audioplayer.kern.Titel
import io.github.zacdet.audioplayer.kern.importiereM3u
import java.io.IOException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** Eine Seite über der Übersicht. Sie merkt sich nur Kennungen, der Inhalt kommt immer frisch aus der Bibliothek. */
sealed interface Seite {
    val kennung: String

    data class EinAlbum(val id: String) : Seite {
        override val kennung get() = "album:$id"
    }

    data class EinKuenstler(val id: String) : Seite {
        override val kennung get() = "kuenstler:$id"
    }

    data class EigenePlaylist(val id: String) : Seite {
        override val kennung get() = "playlist:$id"
    }

    data class AutomatischePlaylist(val bewertung: Bewertung) : Seite {
        override val kennung get() = "automatisch:$bewertung"
    }

    data class EinAutor(val id: String) : Seite {
        override val kennung get() = "autor:$id"
    }

    data class EineSerie(val name: String) : Seite {
        override val kennung get() = "serie:$name"
    }
}

/** Ein Dialog oder Blatt über allem. */
sealed interface Fenster {
    data class BuchUmbenennen(val buch: Buch) : Fenster
    data class AutorAendern(val buch: Buch) : Fenster
    data class Serienwahl(val buch: Buch) : Fenster
    data class NeueSerie(val buch: Buch) : Fenster
    data class Loeschen(val auftrag: Loeschauftrag) : Fenster
    data class Playlistwahl(val titel: Titel) : Fenster

    /** [titel] kommt gleich hinein. */
    data class NeuePlaylist(val titel: Titel? = null) : Fenster
    data class PlaylistUmbenennen(val playlist: Playlist) : Fenster
    data class PlaylistLoeschen(val playlist: Playlist) : Fenster
    data class LesezeichenSetzen(val buch: Buch, val stelle: Double) : Fenster
    data class Importfrage(val dateien: List<Zustand.Importdatei>) : Fenster
    data class Meldung(val titel: String, val text: String) : Fenster
}

/** Ein Blatt des Players. */
enum class Blatt { ALS_NAECHSTES, KAPITEL, LESEZEICHEN, TEMPO }

/** Wo man in der App gerade ist. */
@Stable
class Ansicht(val zustand: Zustand, private val bereich: CoroutineScope) {
    val seiten = mutableStateListOf<Seite>()
    var sucht by mutableStateOf(false)
    var suchbegriff by mutableStateOf("")
    var playerOffen by mutableStateOf(false)
    var einstellungenOffen by mutableStateOf(false)
    var fenster by mutableStateOf<Fenster?>(null)
    var blatt by mutableStateOf<Blatt?>(null)
    var coverFuer by mutableStateOf<Playlist?>(null)

    /** Für welche Playlist die Bildauswahl gerade offen ist. */
    var coverziel: Playlist? = null

    // „Bibliothek neu einlesen“ und m3u-Import laufen weiter, wenn man die Einstellungen schließt.

    var liestNeu by mutableStateOf(false)
        private set
    var einleseergebnis by mutableStateOf<String?>(null)
        private set
    var m3uErgebnis by mutableStateOf<M3uImport?>(null)
        private set
    var m3uFehler by mutableStateOf<String?>(null)
        private set

    fun liesNeuEin() {
        if (liestNeu) return
        liestNeu = true
        bereich.launch {
            einleseergebnis = zustand.allesNeuEinlesen()
            liestNeu = false
        }
    }

    fun importiereM3u(datei: Uri) {
        m3uErgebnis = null
        m3uFehler = null
        bereich.launch {
            val name = zustand.importdateien(listOf(datei)).single().name
            // Erst die Endung: Eine versehentlich gewählte Audiodatei gehört nicht in den Speicher.
            if (!Regex("""\.m3u8?$""", RegexOption.IGNORE_CASE).containsMatchIn(name)) {
                m3uFehler = "„$name“ ist keine .m3u-Datei."
                return@launch
            }
            val inhalt = zustand.bytes(datei, hoechstens = 8 shl 20)
            val musik = zustand.aktuelleMusik()
            when {
                inhalt == null -> m3uFehler = "Die Datei konnte nicht gelesen werden."
                musik == null -> m3uFehler = "Dein Ordner ist gerade nicht erreichbar."
                else -> m3uErgebnis = zustand.daten.importiereM3u(name, inhalt, musik.titel)
            }
        }
    }

    fun setzeCover(bild: Uri) {
        val playlist = coverziel ?: return
        bereich.launch {
            try {
                // Große Fotos zuerst abseits des Haupt-Threads verkleinern.
                val klein = zustand.bytes(bild, hoechstens = 64 shl 20)?.let { withContext(Dispatchers.Default) { Bilder.quadrat(it, 1200) } }
                zustand.daten.setzeCover(klein ?: throw Playlistcover.KeinBild(), playlist)
                zustand.bilder.vergiss()
            } catch (_: IOException) {
                fenster = Fenster.Meldung("Cover nicht gesetzt", "Das Bild ließ sich nicht laden.")
            }
        }
    }

    fun oeffne(seite: Seite) {
        if (seiten.lastOrNull() != seite) seiten.add(seite)
    }

    fun oeffne(album: Album) = oeffne(Seite.EinAlbum(album.id))
    fun oeffne(kuenstler: Kuenstler) = oeffne(Seite.EinKuenstler(kuenstler.id))
    fun oeffne(autor: Autor) = oeffne(Seite.EinAutor(autor.id))

    fun zurueck() {
        seiten.removeLastOrNull()
    }

    /** Vom Player zu einem Künstler oder Album: Die Übersicht liegt danach direkt darunter. */
    fun vomPlayerZu(seite: Seite) {
        playerOffen = false
        sucheBeenden()
        zustand.wechsleModus(Modus.MUSIK)
        seiten.clear()
        seiten.add(seite)
    }

    fun sucheOeffnen() {
        seiten.clear()
        sucht = true
    }

    fun sucheBeenden() {
        sucht = false
        suchbegriff = ""
    }

    fun spiele(buch: Buch) {
        zustand.steuerung.abspielen(buch)
        playerOffen = true
    }

    fun spiele(titel: List<Titel>, start: Int?) {
        zustand.steuerung.abspielen(titel, start)
        playerOffen = true
    }

    fun spieleZufaellig(titel: List<Titel>) {
        zustand.steuerung.zufaelligAbspielen(titel)
        playerOffen = true
    }

    /** Dateien aus Dateiauswahl, „Öffnen mit“ oder „Teilen“: Erst die Frage, dann der Import. */
    fun importiereNachFrage(uris: List<Uri>) {
        if (uris.isEmpty()) return
        if (zustand.ordnerlage == Zustand.Ordnerlage.FEHLT) {
            fenster = Fenster.Meldung("Noch kein Ordner", "Wähle zuerst einen Ordner für deine Dateien und teile sie danach noch einmal.")
            return
        }
        bereich.launch {
            val dateien = zustand.importdateien(uris)
            playerOffen = false
            einstellungenOffen = false
            val offen = (fenster as? Fenster.Importfrage)?.dateien.orEmpty()
            fenster = Fenster.Importfrage(offen + dateien)
        }
    }
}

/** Hier öffnet sich die Ordnerauswahl; sonst beginnt sie bei „Zuletzt“, wo sich kein Ordner anlegen lässt. */
private val Hauptspeicher: Uri = DocumentsContract.buildDocumentUri("com.android.externalstorage.documents", "primary:")

/** So viel Platz lassen Listen unten für Mini-Player und Navigationsleiste. */
val LocalPlatzUnten = compositionLocalOf { 0.dp }

@Composable
fun Hauptansicht(ansicht: Ansicht) {
    val z = ansicht.zustand
    val ablauf = rememberCoroutineScope()
    val meldungen = remember { SnackbarHostState() }
    LaunchedEffect(z.hinweis) {
        z.hinweis?.let {
            z.hinweis = null
            ablauf.launch { meldungen.showSnackbar(it) }
        }
    }

    val ordnerwahl = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocumentTree()) { it?.let(z::waehleOrdner) }
    val dateiwahl = rememberLauncherForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) { ansicht.importiereNachFrage(it) }
    val bildwahl = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { it?.let(ansicht::setzeCover) }
    LaunchedEffect(ansicht.coverFuer) {
        ansicht.coverFuer?.let {
            ansicht.coverziel = it
            ansicht.coverFuer = null
            bildwahl.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
        }
    }

    Box(Modifier.fillMaxSize().background(farben.hintergrund)) {
        when (z.ordnerlage) {
            Zustand.Ordnerlage.FEHLT -> Willkommen { ordnerwahl.launch(Hauptspeicher) }
            Zustand.Ordnerlage.UNERREICHBAR -> Leer(
                Symbole.ordner, "Ordner nicht erreichbar",
                "Die App kommt gerade nicht an „${z.ordnername ?: "deinen Ordner"}“. Wurde er verschoben oder die Speicherkarte entfernt?",
            ) {
                Spacer(Modifier.height(20.dp))
                Breitknopf("Noch einmal versuchen") { z.ordnerNochmal() }
                Spacer(Modifier.height(10.dp))
                Breitknopf("Anderen Ordner wählen", voll = false) { ordnerwahl.launch(Hauptspeicher) }
            }
            else -> {
                // Unter Player und Einstellungen soll TalkBack nichts von der Bibliothek vorlesen.
                val verdeckt = ansicht.playerOffen || ansicht.einstellungenOffen
                Box(if (verdeckt) Modifier.clearAndSetSemantics { } else Modifier) { Bibliotheksansicht(ansicht) { dateiwahl.launch(arrayOf("audio/*", "application/ogg", "application/octet-stream")) } }
                // Ist nichts mehr geladen (etwa nach dem Löschen), schließt der Player von selbst.
                val geladen = z.steuerung.geladen != null
                LaunchedEffect(geladen) {
                    if (!geladen) {
                        ansicht.playerOffen = false
                        ansicht.blatt = null
                    }
                }
                AnimatedVisibility(ansicht.playerOffen && geladen, enter = slideInVertically { it }, exit = slideOutVertically { it }) {
                    BackHandler { ansicht.playerOffen = false }
                    if (z.steuerung.titel != null) MusikPlayer(ansicht) else HoerbuchPlayer(ansicht)
                }
            }
        }
        AnimatedVisibility(ansicht.einstellungenOffen, enter = slideInVertically { it }, exit = slideOutVertically { it }) {
            BackHandler { ansicht.einstellungenOffen = false }
            Einstellungen(ansicht) { ordnerwahl.launch(Hauptspeicher) }
        }
        if (z.importiert) {
            Box(Modifier.fillMaxSize().clickable(enabled = false) { }, contentAlignment = Alignment.Center) {
                Row(
                    Modifier.shadow(12.dp, RoundedCornerShape(14.dp)).background(farben.karte).padding(20.dp),
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp),
                ) {
                    CircularProgressIndicator(Modifier.size(24.dp), color = farben.akzent, strokeWidth = 3.dp)
                    Schriftzug("Wird importiert …")
                }
            }
        }
        LaunchedEffect(z.meldung) {
            z.meldung?.let {
                ansicht.fenster = Fenster.Meldung(it.titel, it.text)
                z.meldung = null
            }
        }
        SnackbarHost(meldungen, Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(bottom = 76.dp))
        Fensterinhalt(ansicht)
    }
}

@Composable
private fun Willkommen(waehle: () -> Unit) = Leer(
    Symbole.ordner, "Willkommen bei Lauscher",
    "Lauscher spielt Musik und Hörbücher, die als Dateien auf deinem Handy liegen.\n\n" +
        "Wähle dafür einen Ordner oder lege in der Auswahl einen neuen an, zum Beispiel „Lauscher“. " +
        "Darin entstehen die Unterordner „Musik“ und „Hörbücher“ für deine Dateien.\n\n" +
        "Den Hauptspeicher selbst und „Download“ gibt Android nicht frei.",
) {
    Spacer(Modifier.height(24.dp))
    Breitknopf("Ordner wählen", symbol = Symbole.ordner, tue = waehle)
}

@Composable
private fun Bibliotheksansicht(ansicht: Ansicht, importieren: () -> Unit) {
    val z = ansicht.zustand
    BackHandler(ansicht.sucht) { ansicht.sucheBeenden() }
    BackHandler(ansicht.seiten.isNotEmpty()) { ansicht.zurueck() }
    val merker = rememberSaveableStateHolder()
    val dichte = LocalDensity.current
    var hoehe by remember { mutableIntStateOf(0) }
    val leiste = WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()
    // Bei der Suche gehört der Platz den Treffern und der Tastatur.
    val mini = z.laufend.miniPlayer.takeIf { !ansicht.sucht || ansicht.seiten.isNotEmpty() }
    val platz = if (mini == null) leiste + 8.dp else with(dichte) { hoehe.toDp() }

    Box(Modifier.fillMaxSize()) {
        CompositionLocalProvider(LocalPlatzUnten provides platz) {
            val seite = ansicht.seiten.lastOrNull()
            merker.SaveableStateProvider(seite?.kennung ?: if (ansicht.sucht) "suche" else "start:${z.steuerung.aktiverModus}") {
                when (seite) {
                    is Seite.EinAlbum -> Albumseite(ansicht, seite.id)
                    is Seite.EinKuenstler -> Kuenstlerseite(ansicht, seite.id)
                    is Seite.EigenePlaylist -> EigenePlaylistseite(ansicht, seite.id)
                    is Seite.AutomatischePlaylist -> AutomatischePlaylistseite(ansicht, seite.bewertung)
                    is Seite.EinAutor -> Autorseite(ansicht, seite.id)
                    is Seite.EineSerie -> Serienseite(ansicht, seite.name)
                    null -> if (ansicht.sucht) Suchseite(ansicht) else Startseite(ansicht, importieren)
                }
            }
        }
        if (mini != null) {
            Box(Modifier.align(Alignment.BottomCenter).imePadding().onSizeChanged { hoehe = it.height }) {
                MiniPlayerLeiste(ansicht, mini)
            }
        }
    }
}

@Composable
private fun Startseite(ansicht: Ansicht, importieren: () -> Unit) {
    val z = ansicht.zustand
    val modus = z.steuerung.aktiverModus
    Column(Modifier.fillMaxSize()) {
        Row(
            Modifier.statusBarsPadding().fillMaxWidth().height(56.dp).padding(horizontal = 4.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            // Suchen und Importieren sitzen am Daumen, die Einstellungen gegenüber.
            val daumen: @Composable () -> Unit = {
                Symbolknopf(Symbole.suchen, "Suchen", farbe = farben.akzent) { ansicht.sucheOeffnen() }
                Symbolknopf(Symbole.plus, "Importieren", farbe = farben.akzent, tue = importieren)
            }
            val gegenueber: @Composable () -> Unit = {
                Symbolknopf(Symbole.einstellungen, "Einstellungen", farbe = farben.akzent) { ansicht.einstellungenOffen = true }
                Spacer(Modifier.width(48.dp))
            }
            if (z.linkshaender) daumen() else gegenueber()
            Box(Modifier.weight(1f), contentAlignment = Alignment.Center) {
                Row(
                    Modifier.height(48.dp).clip(RoundedCornerShape(10.dp))
                        .clickable(role = Role.Button, onClickLabel = "Zwischen Musik und Hörbüchern wechseln") {
                            z.wechsleModus(if (modus == Modus.MUSIK) Modus.HOERBUECHER else Modus.MUSIK)
                        }
                        .padding(horizontal = 10.dp),
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp),
                ) {
                    Schriftzug(modus.bezeichnung, gewicht = FontWeight.SemiBold)
                    Icon(Symbole.wechseln, null, Modifier.size(20.dp), tint = farben.schrift)
                }
            }
            if (z.linkshaender) {
                Spacer(Modifier.width(48.dp))
                Symbolknopf(Symbole.einstellungen, "Einstellungen", farbe = farben.akzent) { ansicht.einstellungenOffen = true }
            } else daumen()
        }
        Box(Modifier.weight(1f).fillMaxWidth()) {
            when {
                modus !in z.eingelesen -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    CircularProgressIndicator(
                        Modifier.semantics { contentDescription = "${modus.bezeichnung} werden eingelesen" }, color = farben.akzent,
                    )
                }
                modus == Modus.MUSIK -> Musikansicht(ansicht)
                else -> Hoerbuchansicht(ansicht)
            }
        }
    }
}

/** Kopf einer Unterseite: zurück, Name, Lupe und eigene Knöpfe am Daumen. */
@Composable
fun Seitenkopf(ansicht: Ansicht, titel: String, knoepfe: @Composable () -> Unit = {}) {
    Row(
        Modifier.statusBarsPadding().fillMaxWidth().height(56.dp).padding(horizontal = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        val links = ansicht.zustand.linkshaender
        val lupe: @Composable () -> Unit = { Symbolknopf(Symbole.suchen, "Suchen", farbe = farben.akzent) { ansicht.sucheOeffnen() } }
        Symbolknopf(Symbole.zurueckPfeil, "Zurück", farbe = farben.akzent) { ansicht.zurueck() }
        if (links) {
            knoepfe()
            lupe()
        }
        Laufschrift(titel, Modifier.weight(1f).padding(horizontal = 8.dp), gewicht = FontWeight.SemiBold)
        if (!links) {
            knoepfe()
            lupe()
        }
    }
}

/** Kopf mit Suchfeld; es bekommt gleich die Tastatur. */
@Composable
fun Suchkopf(ansicht: Ansicht, hinweis: String) {
    val fokus = remember { FocusRequester() }
    val tastatur = LocalFocusManager.current
    LaunchedEffect(Unit) { if (ansicht.suchbegriff.isEmpty()) fokus.requestFocus() }
    Row(
        Modifier.statusBarsPadding().fillMaxWidth().padding(start = 16.dp, end = 4.dp, top = 4.dp, bottom = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Row(
            Modifier.weight(1f).height(48.dp).clip(RoundedCornerShape(12.dp)).background(farben.karte).padding(start = 12.dp),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Icon(Symbole.suchen, null, tint = farben.zweitschrift)
            Box(Modifier.weight(1f)) {
                if (ansicht.suchbegriff.isEmpty()) Schriftzug(hinweis, farbe = farben.zweitschrift)
                BasicTextField(
                    ansicht.suchbegriff, { ansicht.suchbegriff = it },
                    Modifier.fillMaxWidth().focusRequester(fokus).semantics { contentDescription = "Suchbegriff" },
                    textStyle = Schrift.normal.copy(color = farben.schrift), singleLine = true, cursorBrush = SolidColor(farben.akzent),
                    keyboardOptions = KeyboardOptions(autoCorrectEnabled = false, imeAction = ImeAction.Search),
                    keyboardActions = KeyboardActions(onSearch = { tastatur.clearFocus() }),
                )
            }
            if (ansicht.suchbegriff.isNotEmpty()) {
                Symbolknopf(Symbole.schliessen, "Suchbegriff löschen", groesse = 20.dp, farbe = farben.zweitschrift) { ansicht.suchbegriff = "" }
            }
        }
        Box(
            Modifier.height(48.dp).clip(RoundedCornerShape(10.dp)).clickable(role = Role.Button) { ansicht.sucheBeenden() }.padding(horizontal = 12.dp),
            contentAlignment = Alignment.Center,
        ) { Schriftzug("Abbrechen", farbe = farben.akzent) }
    }
}

@Composable
private fun MiniPlayerLeiste(ansicht: Ansicht, mini: MiniPlayer) {
    val z = ansicht.zustand
    val inhalt = mini.inhalt
    val unterzeile = when (inhalt) {
        is Abspielinhalt.EinBuch -> listOfNotNull(
            Zeitangabe.kapitelangabe(mini.position, inhalt.buch),
            "noch ${Zeitangabe.dauer(z.daten.restzeit(inhalt.buch, mini.position))}",
        ).joinToString(" · ")
        is Abspielinhalt.EinTitel -> "${inhalt.titel.kuenstler} · ${inhalt.titel.album}"
    }
    // Der Inhalt kann aus dem letzten Mal stammen und ist dann noch nicht geladen.
    fun mitGeladenem(tue: () -> Unit) {
        z.steuerung.laden(inhalt)
        if (z.steuerung.geladen?.modus == inhalt.modus) tue()
    }
    val knoepfe: @Composable () -> Unit = {
        if (inhalt is Abspielinhalt.EinBuch) {
            Sprungknopf(15, vor = false, groesse = 28.dp, flaeche = 48.dp) { mitGeladenem { z.steuerung.zurueckspringen() } }
        }
        Symbolknopf(if (mini.spielt) Symbole.pause else Symbole.abspielen, if (mini.spielt) "Pause" else "Abspielen", groesse = 30.dp) {
            mitGeladenem { z.steuerung.abspielenOderPausieren() }
        }
        if (inhalt is Abspielinhalt.EinTitel) {
            Symbolknopf(Symbole.weiter, "Nächster Titel", groesse = 28.dp) { mitGeladenem { z.steuerung.naechsterTitel() } }
        }
    }
    Column(
        Modifier.navigationBarsPadding().padding(start = 8.dp, end = 8.dp, bottom = 6.dp, top = 6.dp)
            .shadow(6.dp, RoundedCornerShape(12.dp)).background(farben.karte),
    ) {
        Fortschritt(inhalt.anteil(mini.position).toFloat(), 2.dp, farben.akzent)
        Row(Modifier.padding(horizontal = 4.dp, vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            if (z.linkshaender) knoepfe()
            Row(
                Modifier.weight(1f).clip(RoundedCornerShape(8.dp))
                    .clickable(role = Role.Button, onClickLabel = "Player öffnen") {
                        z.steuerung.laden(inhalt)
                        ansicht.playerOffen = true
                    }
                    .padding(6.dp),
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                Cover(z, quelle(inhalt), Modifier.size(42.dp))
                Column(Modifier.weight(1f)) {
                    Laufschrift(inhalt.name, stil = Schrift.klein, gewicht = FontWeight.SemiBold)
                    Schriftzug(unterzeile, stil = Schrift.winzig, farbe = farben.zweitschrift)
                }
            }
            if (!z.linkshaender) knoepfe()
        }
    }
}

fun quelle(inhalt: Abspielinhalt): Coverquelle = when (inhalt) {
    is Abspielinhalt.EinBuch -> Coverquelle.VonBuch(inhalt.buch)
    is Abspielinhalt.EinTitel -> Coverquelle.VonTitel(inhalt.titel)
}
