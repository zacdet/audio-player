package io.github.zacdet.audioplayer.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.unit.dp
import io.github.zacdet.audioplayer.Zeitangabe
import io.github.zacdet.audioplayer.kern.Buch
import io.github.zacdet.audioplayer.kern.Hoerbuchordnung
import io.github.zacdet.audioplayer.kern.Import
import io.github.zacdet.audioplayer.kern.Modus
import io.github.zacdet.audioplayer.kern.Titel
import kotlinx.coroutines.launch

/** Zeigt das offene Fenster der Ansicht. */
@Composable
fun Fensterinhalt(ansicht: Ansicht) {
    val z = ansicht.zustand
    val ablauf = rememberCoroutineScope()
    // Ein Fenster kann beim Schließen schon das nächste geöffnet haben; das bleibt.
    val fenster = ansicht.fenster ?: return
    val schliessen = { if (ansicht.fenster === fenster) ansicht.fenster = null }
    when (fenster) {
        is Fenster.BuchUmbenennen -> Namensabfrage(
            "Buch umbenennen", "Die Datei bleibt unverändert. Leer lassen für „${fenster.buch.originalname}“.", fenster.buch.name, schliessen,
        ) { z.steuerung.benenne(fenster.buch, it) }
        is Fenster.AutorAendern -> Namensabfrage(
            "Autor ändern",
            "Die Datei bleibt unverändert." + fenster.buch.originalautor?.let { " Leer lassen für „$it“." }.orEmpty(),
            fenster.buch.autor.orEmpty(), schliessen, feld = "Autor",
        ) { z.steuerung.setzeAutor(it, fenster.buch) }
        is Fenster.Serienwahl -> Unterblatt(schliessen) { Serienwahl(ansicht, fenster.buch, schliessen) }
        is Fenster.NeueSerie -> Namensabfrage("Neue Serie", null, "", schliessen) { z.daten.fuegeZuSerie(fenster.buch, it, z.buecher) }
        is Fenster.Playlistwahl -> Unterblatt(schliessen) { Playlistwahl(ansicht, fenster.titel, schliessen) }
        is Fenster.NeuePlaylist -> Namensabfrage("Neue Playlist", null, "", schliessen) { z.daten.legePlaylistAn(it, listOfNotNull(fenster.titel)) }
        is Fenster.PlaylistUmbenennen -> Namensabfrage("Playlist umbenennen", null, fenster.playlist.name, schliessen) { z.daten.benenne(fenster.playlist, it) }
        is Fenster.PlaylistLoeschen -> Loeschabfrage(fenster.playlist.name, "Die Titel bleiben in der Bibliothek.", "Playlist löschen", schliessen) {
            z.daten.loesche(fenster.playlist)
        }
        is Fenster.Loeschen -> Loeschabfrage(fenster.auftrag.name, fenster.auftrag.hinweis, fenster.auftrag.knopf, schliessen) {
            z.loesche(fenster.auftrag)?.let { ansicht.fenster = Fenster.Meldung("Nicht gelöscht", it) }
        }
        is Fenster.LesezeichenSetzen -> Namensabfrage(
            "Lesezeichen setzen", "an der Stelle ${Zeitangabe.stelle(fenster.stelle, fenster.buch)}", "", schliessen, "Notiz (optional)", "Setzen",
        ) { if (z.steuerung.buch?.kennung == fenster.buch.kennung) z.steuerung.lesezeichenSetzen(fenster.stelle, it) }
        is Fenster.Importfrage -> Unterblatt(schliessen) {
            Importfrage(fenster) { ziel ->
                schliessen()
                ablauf.launch {
                    val gescheitert = z.importiere(fenster.dateien, ziel)
                    if (gescheitert.isNotEmpty()) ansicht.fenster = Fenster.Meldung(
                        "Nicht importiert", gescheitert.take(8).joinToString("\n") + if (gescheitert.size > 8) "\n… und ${gescheitert.size - 8} weitere" else "",
                    )
                }
            }
        }
        is Fenster.Meldung -> AlertDialog(
            schliessen, { TextButton(schliessen) { Text("OK") } }, title = { Text(fenster.titel) },
            text = { Text(fenster.text, Modifier.verticalScroll(rememberScrollState())) }, containerColor = farben.karte,
        )
    }
}

@Composable
private fun Namensabfrage(
    titel: String, hinweis: String?, vorschlag: String, schliessen: () -> Unit, feld: String = "Name", knopf: String = "Sichern", fertig: (String) -> Unit,
) {
    var text by remember { mutableStateOf(TextFieldValue(vorschlag, TextRange(vorschlag.length))) }
    val fokus = remember { FocusRequester() }
    LaunchedEffect(Unit) { fokus.requestFocus() }
    val sichern = {
        fertig(text.text)
        schliessen()
    }
    AlertDialog(
        schliessen, { TextButton(sichern) { Text(knopf, fontWeight = FontWeight.SemiBold) } },
        dismissButton = { TextButton(schliessen) { Text("Abbrechen") } },
        title = { Text(titel) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                hinweis?.let { Text(it) }
                OutlinedTextField(
                    text, { text = it }, Modifier.fillMaxWidth().focusRequester(fokus), label = { Text(feld) }, singleLine = true,
                    keyboardOptions = KeyboardOptions(KeyboardCapitalization.Sentences, autoCorrectEnabled = false, imeAction = ImeAction.Done),
                    keyboardActions = KeyboardActions(onDone = { sichern() }),
                )
            }
        },
        containerColor = farben.karte,
    )
}

@Composable
private fun Loeschabfrage(name: String, hinweis: String, knopf: String, schliessen: () -> Unit, loesche: () -> Unit) = AlertDialog(
    schliessen,
    {
        TextButton({
            schliessen()
            loesche()
        }) { Text(knopf, color = warnfarbe, fontWeight = FontWeight.SemiBold) }
    },
    dismissButton = { TextButton(schliessen) { Text("Abbrechen") } },
    title = { Text("„$name“ löschen?") }, text = { Text(hinweis) }, containerColor = farben.karte,
)

/** Kopf eines Wahlblatts: worum es geht und für wen. */
@Composable
private fun Wahlkopf(titel: String, fuer: String) = Column(Modifier.padding(start = Rand, end = Rand, bottom = 8.dp)) {
    Schriftzug(titel, Modifier.semantics { heading() }, Schrift.titel3, gewicht = FontWeight.Bold)
    Schriftzug(fuer, stil = Schrift.fuss, farbe = farben.zweitschrift)
}

@Composable
private fun Wahlzeile(name: String, unterzeile: String?, schonDrin: Boolean, bild: @Composable () -> Unit = {}, tue: () -> Unit) = Column(
    Modifier.then(if (schonDrin) Modifier else Modifier.antippbar(null, tue)).semantics { selected = schonDrin },
) {
    Row(Modifier.fillMaxWidth().padding(vertical = 8.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
        bild()
        Column(Modifier.weight(1f)) {
            Schriftzug(name, zeilen = 2)
            if (unterzeile != null) Schriftzug(unterzeile, stil = Schrift.fuss, farbe = farben.zweitschrift)
        }
        if (schonDrin) Icon(Symbole.haken, null, tint = farben.akzent)
    }
    Linie()
}

@Composable
private fun Serienwahl(ansicht: Ansicht, wahl: Buch, schliessen: () -> Unit) {
    val z = ansicht.zustand
    val buch = z.daten.korrigiert(wahl)
    Wahlkopf("Zur Serie hinzufügen", buch.name)
    LazyColumn(Modifier.heightIn(max = 520.dp), contentPadding = PaddingValues(start = Rand, end = Rand, bottom = 32.dp)) {
        item { NeuZeile("Neue Serie", 44.dp) { ansicht.fenster = Fenster.NeueSerie(buch) } }
        items(Hoerbuchordnung.serien(z.buecher), key = { it.id }) { serie ->
            Wahlzeile(serie.name, if (serie.buecher.size == 1) "1 Band" else "${serie.buecher.size} Bände", serie.name == buch.serienname) {
                z.daten.fuegeZuSerie(buch, serie.name, z.buecher)
                schliessen()
            }
        }
    }
}

@Composable
private fun Playlistwahl(ansicht: Ansicht, titel: Titel, schliessen: () -> Unit) {
    val z = ansicht.zustand
    Wahlkopf("Zu Playlist hinzufügen", titel.name)
    LazyColumn(Modifier.heightIn(max = 520.dp), contentPadding = PaddingValues(start = Rand, end = Rand, bottom = 32.dp)) {
        item { NeuZeile("Neue Playlist", 44.dp) { ansicht.fenster = Fenster.NeuePlaylist(titel) } }
        items(z.daten.playlists, key = { it.id }) { playlist ->
            val schonDrin = z.daten.enthaelt(playlist, titel)
            Wahlzeile(playlist.name, if (schonDrin) "enthält diesen Titel" else null, schonDrin, { Playlistbild(z, playlist, 44.dp) }) {
                z.daten.fuegeHinzu(titel, playlist)
                schliessen()
            }
        }
    }
}

@Composable
private fun Importfrage(fenster: Fenster.Importfrage, importieren: (Modus) -> Unit) {
    val dateien = fenster.dateien
    var ziel by remember(fenster) { mutableStateOf(Import.vorauswahl(dateien.map { it.name })) }
    Column(Modifier.padding(horizontal = Rand).padding(bottom = 28.dp)) {
        Schriftzug("Musik oder Hörbuch?", Modifier.padding(bottom = 14.dp).semantics { heading() }, Schrift.titel2, gewicht = FontWeight.Bold, zeilen = 2)
        Umschalter(Modus.entries, ziel, name = { if (it == Modus.MUSIK) "Musik" else "Hörbuch" }) { ziel = it }
        Schriftzug(
            if (ziel == Modus.HOERBUECHER) "Kommt nach „Hörbücher“. Jede Datei ist ein Buch." else "Kommt nach „Musik“ und wird nach Tags geordnet.",
            Modifier.padding(vertical = 8.dp), Schrift.fuss, farben.zweitschrift, zeilen = 3,
        )
        Listenkopf(if (dateien.size == 1) "Datei" else "${dateien.size} Dateien", Modifier.padding(top = 10.dp, bottom = 4.dp))
        LazyColumn(Modifier.heightIn(max = 260.dp).padding(bottom = 16.dp)) {
            items(dateien) { datei ->
                Row(Modifier.padding(vertical = 7.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
                    Icon(Symbole.welle, null, Modifier.size(20.dp), tint = farben.akzent)
                    Schriftzug(datei.name, stil = Schrift.klein, zeilen = 2)
                }
            }
        }
        Breitknopf("Importieren") { importieren(ziel) }
    }
}
