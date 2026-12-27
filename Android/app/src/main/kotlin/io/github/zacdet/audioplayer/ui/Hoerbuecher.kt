package io.github.zacdet.audioplayer.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import io.github.zacdet.audioplayer.Coverquelle
import io.github.zacdet.audioplayer.Loeschauftrag
import io.github.zacdet.audioplayer.Zeitangabe
import io.github.zacdet.audioplayer.bezeichnung
import io.github.zacdet.audioplayer.kern.Autor
import io.github.zacdet.audioplayer.kern.Buch
import io.github.zacdet.audioplayer.kern.Buchstatus
import io.github.zacdet.audioplayer.kern.Hoerbucheintrag
import io.github.zacdet.audioplayer.kern.Hoerbuchordnung
import io.github.zacdet.audioplayer.kern.Hoerbuchsortierung
import io.github.zacdet.audioplayer.kern.Modus
import io.github.zacdet.audioplayer.kern.Serie
import io.github.zacdet.audioplayer.kern.Suche
import io.github.zacdet.audioplayer.kern.Suchergebnis
import io.github.zacdet.audioplayer.statusangabe
import io.github.zacdet.audioplayer.ui.Schrift.ziffern

private enum class Hoerbuchauswahl(val text: String) { BUECHER("Bücher"), AUTOREN("Autoren") }

@Composable
fun Hoerbuchansicht(ansicht: Ansicht) {
    val z = ansicht.zustand
    val buecher = z.buecher
    if (buecher.isEmpty()) {
        Leer(
            Symbole.buecher, "Noch keine Hörbücher",
            "Lege Dateien in den Ordner „Hörbücher“ in „${z.ordnername ?: "deinem Ordner"}“ oder hole sie oben mit „+“.",
        )
        return
    }
    var auswahl by rememberSaveable { mutableStateOf(Hoerbuchauswahl.BUECHER) }
    LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(start = Rand, end = Rand, bottom = LocalPlatzUnten.current)) {
        item { Chips(Hoerbuchauswahl.entries, auswahl, Modifier.padding(vertical = 3.dp), { it.text }) { auswahl = it } }
        z.daten.weiterhoeren(buecher)?.let { buch ->
            item(key = "weiterhoeren") {
                Listenkopf("Weiterhören", Modifier.padding(top = 10.dp, bottom = 8.dp))
                Weiterhoeren(ansicht, buch)
            }
        }
        when (auswahl) {
            Hoerbuchauswahl.BUECHER -> {
                item {
                    val sortieren: @Composable () -> Unit = {
                        Sortierknopf(Hoerbuchsortierung.entries, z.hoerbuchsortierung, { it.bezeichnung }, mitText = true) { z.hoerbuchsortierung = it }
                    }
                    Row(Modifier.fillMaxWidth().padding(top = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                        if (z.linkshaender) sortieren()
                        Listenkopf("Bibliothek", Modifier.weight(1f))
                        if (!z.linkshaender) sortieren()
                    }
                }
                items(Hoerbuchordnung.eintraege(buecher, z.hoerbuchsortierung) { z.daten.sterne(it) }, key = { it.id }) { Eintragszeile(ansicht, it) }
            }
            Hoerbuchauswahl.AUTOREN -> {
                item { Listenkopf("Autoren", Modifier.padding(top = 20.dp, bottom = 6.dp)) }
                items(Hoerbuchordnung.autoren(buecher), key = { "autor:${it.id}" }) { Autorzeile(ansicht, it) }
            }
        }
    }
}

@Composable
private fun Eintragszeile(ansicht: Ansicht, eintrag: Hoerbucheintrag) = when (eintrag) {
    is Hoerbucheintrag.EinBuch -> Buchzeile(ansicht, eintrag.buch)
    is Hoerbucheintrag.EineSerie -> Stapelzeile(ansicht, eintrag.buecher, eintrag.name, serienangabe(eintrag.serie)) {
        ansicht.oeffne(Seite.EineSerie(eintrag.serie.name))
    }
}

@Composable
private fun Autorzeile(ansicht: Ansicht, autor: Autor) =
    Stapelzeile(ansicht, autor.buecher, autor.name, buchzahl(autor.buecher.size)) { ansicht.oeffne(autor) }

private fun buchzahl(anzahl: Int) = if (anzahl == 1) "1 Buch" else "$anzahl Bücher"

private fun serienangabe(serie: Serie): String {
    val baende = if (serie.buecher.size == 1) "1 Band" else "${serie.buecher.size} Bände"
    val autoren = serie.buecher.map { it.autor }.distinct()
    return listOfNotNull(baende, autoren.singleOrNull()).joinToString(" · ")
}

@Composable
private fun Stapelzeile(ansicht: Ansicht, buecher: List<Buch>, name: String, unterzeile: String, oeffne: () -> Unit) {
    MitMenue(null, tue = oeffne) {
        Column {
            Row(Modifier.fillMaxWidth().padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                Coverstapel(ansicht, buecher, 48.dp)
                Namenszeilen(name, unterzeile)
                Pfeil()
            }
            Linie(62.dp)
        }
    }
}

/** Bis zu drei Cover, versetzt hintereinander. */
@Composable
private fun Coverstapel(ansicht: Ansicht, buecher: List<Buch>, groesse: Dp) {
    val stapel = buecher.take(3)
    val versatz = groesse * 0.08f
    val seite = groesse - versatz * (stapel.size - 1)
    val ecken = if (seite > 80.dp) 10.dp else 5.dp
    Box(Modifier.size(groesse)) {
        for ((stelle, buch) in stapel.withIndex().reversed()) {
            Box(Modifier.offset(versatz * stelle, versatz * (stapel.size - 1 - stelle)).size(seite)) {
                Cover(ansicht.zustand, Coverquelle.VonBuch(buch), Modifier.fillMaxSize(), ecken)
                if (stelle > 0) Box(
                    Modifier.fillMaxSize().clip(RoundedCornerShape(ecken)).background(Color.Black.copy(alpha = 0.12f * stelle))
                        .border(1.dp, farben.hintergrund, RoundedCornerShape(ecken)),
                )
            }
        }
    }
}

@Composable
private fun Weiterhoeren(ansicht: Ansicht, buch: Buch) {
    val z = ansicht.zustand
    // Läuft das Buch gerade, geht der Balken mit.
    val position = z.laufend.takeIf { it.buch?.kennung == buch.kennung }?.position ?: z.daten.position(buch) ?: 0.0
    MitMenue(
        { buchmenue(ansicht, buch) },
        Modifier.clip(RoundedCornerShape(12.dp)).semantics { contentDescription = "Weiterhören: ${buch.name}" }, tue = { ansicht.spiele(buch) },
    ) {
        Row(Modifier.fillMaxWidth().background(farben.karte).padding(14.dp), horizontalArrangement = Arrangement.spacedBy(14.dp)) {
            Cover(z, Coverquelle.VonBuch(buch), Modifier.size(72.dp))
            Column(Modifier.weight(1f)) {
                Laufschrift(buch.name, gewicht = FontWeight.SemiBold, zeilen = 2)
                Schriftzug(
                    listOfNotNull(buch.autor, Zeitangabe.kapitelangabe(position, buch)).joinToString(" · "),
                    stil = Schrift.fuss, farbe = farben.zweitschrift, zeilen = if (grosseSchrift) 2 else 1,
                )
                Fortschritt(if (buch.dauer > 0) (position / buch.dauer).toFloat() else 0f, 4.dp, farben.akzent, Modifier.padding(top = 10.dp))
                Schriftzug(
                    "noch ${Zeitangabe.dauer(z.daten.restzeit(buch, position))}", Modifier.padding(top = 4.dp), Schrift.winzig, farben.zweitschrift,
                )
            }
        }
    }
}

@Composable
fun Buchzeile(ansicht: Ansicht, buch: Buch) {
    val z = ansicht.zustand
    MitMenue(
        { if (buch.abspielbar) buchmenue(ansicht, buch) else listOf(loeschpunkt(ansicht, Loeschauftrag.EinBuch(buch))) },
        aktiv = buch.abspielbar, tue = { ansicht.spiele(buch) },
    ) {
        Column {
            Row(Modifier.fillMaxWidth().padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                Cover(z, Coverquelle.VonBuch(buch), Modifier.size(48.dp).alpha(if (buch.abspielbar) 1f else 0.4f))
                Namenszeilen(
                    buch.name,
                    if (!buch.abspielbar) "Nicht abspielbar"
                    else listOfNotNull(buch.autor, Zeitangabe.dauer(buch.dauer), z.daten.sterne(buch)?.kurz).joinToString(" · "),
                    blass = !buch.abspielbar,
                )
                if (buch.abspielbar) Schriftzug(z.daten.statusangabe(buch), stil = Schrift.winzig.ziffern, farbe = farben.zweitschrift)
            }
            Linie(62.dp)
        }
    }
}

fun buchmenue(ansicht: Ansicht, wahl: Buch, mitLoeschen: Boolean = true): Menuepunkte {
    val z = ansicht.zustand
    val buch = z.daten.korrigiert(wahl)
    val status = z.daten.status(buch)
    return buildList {
        for (neu in Buchstatus.entries) add(Menuepunkt(neu.bezeichnung, if (neu == status) Symbole.haken else null) { z.steuerung.setzeStatus(neu, buch) })
        add(null)
        add(Menuepunkt("Umbenennen …", Symbole.stift) { ansicht.fenster = Fenster.BuchUmbenennen(buch) })
        add(Menuepunkt("Autor ändern …", Symbole.person) { ansicht.fenster = Fenster.AutorAendern(buch) })
        add(Menuepunkt("Zur Serie hinzufügen …", Symbole.buecher) { ansicht.fenster = Fenster.Serienwahl(buch) })
        if (buch.serienname != null) add(Menuepunkt("Aus Serie entfernen", Symbole.herausnehmen) { z.daten.entferneAusSerie(buch) })
        if (mitLoeschen) {
            add(null)
            add(loeschpunkt(ansicht, Loeschauftrag.EinBuch(buch)))
        }
    }
}

@Composable
fun Autorseite(ansicht: Ansicht, id: String) {
    val autor = Hoerbuchordnung.autoren(ansicht.zustand.buecher).firstOrNull { it.id == id }
    if (autor == null) return Verschwunden(ansicht)
    Column(Modifier.fillMaxSize()) {
        Seitenkopf(ansicht, autor.name)
        LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(start = Rand, end = Rand, bottom = LocalPlatzUnten.current)) {
            items(autor.eintraege, key = { it.id }) { Eintragszeile(ansicht, it) }
        }
    }
}

@Composable
fun Serienseite(ansicht: Ansicht, name: String) {
    val z = ansicht.zustand
    val serie = Hoerbuchordnung.serien(z.buecher).firstOrNull { it.name == name }
    if (serie == null) return Verschwunden(ansicht)
    var bearbeiten by rememberSaveable { mutableStateOf(false) }
    val liste = rememberLazyListState()
    val umordner = rememberUmordner(liste) { folge ->
        val nachId = serie.buecher.associateBy { it.id }
        z.daten.ordne(folge.mapNotNull { nachId[it] })
    }
    Column(Modifier.fillMaxSize()) {
        Seitenkopf(ansicht, serie.name) {
            if (serie.buecher.size > 1 || bearbeiten) Textknopf(if (bearbeiten) "Fertig" else "Bearbeiten") { bearbeiten = !bearbeiten }
        }
        LazyColumn(Modifier.fillMaxSize(), liste, PaddingValues(start = Rand, end = Rand, bottom = LocalPlatzUnten.current)) {
            item {
                Column(Modifier.fillMaxWidth().padding(vertical = 12.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                    Coverstapel(ansicht, serie.buecher, 150.dp)
                    Spacer(Modifier.height(12.dp))
                    Schriftzug(serie.name, Modifier.semantics { heading() }, Schrift.titel2, gewicht = FontWeight.Bold, zeilen = 4, mittig = true)
                    Schriftzug(serienangabe(serie), stil = Schrift.klein, farbe = farben.zweitschrift, zeilen = 2, mittig = true)
                }
                Listenkopf("Bände", Modifier.padding(top = 8.dp, bottom = 4.dp))
            }
            items(umordner.geordnet(serie.buecher) { it.id }, key = { it.id }) { buch ->
                Row(Modifier.umordenbar(umordner, buch.id).background(farben.hintergrund), verticalAlignment = Alignment.CenterVertically) {
                    Box(Modifier.weight(1f)) { Buchzeile(ansicht, buch) }
                    if (bearbeiten) Griff(umordner, buch.id, buch.name, serie.buecher.map { it.id })
                }
            }
        }
    }
}

@Composable
fun Suchseite(ansicht: Ansicht) {
    val z = ansicht.zustand
    val modus = z.steuerung.aktiverModus
    val musik = modus == Modus.MUSIK
    Column(Modifier.fillMaxSize()) {
        Suchkopf(ansicht, if (musik) "Titel, Künstler, Album" else "Titel, Autor, Serie")
        if (ansicht.suchbegriff.isBlank()) {
            Listenhinweis(if (musik) "Die Suche findet nur Musik. Hörbücher erscheinen hier nie." else "Die Suche findet nur Hörbücher. Musik erscheint hier nie.")
            return@Column
        }
        val ergebnis = Suche.treffer(ansicht.suchbegriff, modus, z.buecher, z.musik)
        if (ergebnis.istLeer) return@Column Leer(Symbole.suchen, "Keine Treffer", "Nichts gefunden für „${ansicht.suchbegriff.trim()}“.")
        // Beim Blättern geht die Tastatur weg; solange sie da ist, endet die Liste über ihr.
        val liste = rememberLazyListState()
        val tastatur = LocalFocusManager.current
        LaunchedEffect(liste.isScrollInProgress) { if (liste.isScrollInProgress) tastatur.clearFocus() }
        LazyColumn(Modifier.fillMaxSize().imePadding(), liste, PaddingValues(bottom = LocalPlatzUnten.current)) {
            when (ergebnis) {
                is Suchergebnis.Hoerbuecher -> items(ergebnis.buecher, key = { it.id }) { Box(Modifier.padding(horizontal = Rand)) { Buchzeile(ansicht, it) } }
                is Suchergebnis.Musik -> {
                    if (ergebnis.kuenstler.isNotEmpty()) {
                        item { Listenkopf("Künstler", Modifier.padding(start = Rand, top = 14.dp, bottom = 4.dp)) }
                        items(ergebnis.kuenstler, key = { "kuenstler:${it.id}" }) { kuenstler ->
                            Column(Modifier.antippbar("Künstler öffnen") { ansicht.oeffne(kuenstler) }.padding(horizontal = Rand)) {
                                Row(Modifier.fillMaxWidth().height(50.dp), verticalAlignment = Alignment.CenterVertically) {
                                    Schriftzug(kuenstler.name, Modifier.weight(1f))
                                    Pfeil()
                                }
                                Linie()
                            }
                        }
                    }
                    if (ergebnis.alben.isNotEmpty()) {
                        item { Listenkopf("Alben", Modifier.padding(start = Rand, top = 14.dp, bottom = 4.dp)) }
                        items(ergebnis.alben, key = { "album:${it.id}" }) { Box(Modifier.padding(horizontal = Rand)) { Albumzeile(ansicht, it, it.kuenstler) } }
                    }
                    if (ergebnis.titel.isNotEmpty()) {
                        item { Listenkopf("Titel", Modifier.padding(start = Rand, top = 14.dp, bottom = 4.dp)) }
                        titelzeilen(ansicht, ergebnis.titel)
                    }
                }
            }
        }
    }
}
