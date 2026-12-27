package io.github.zacdet.audioplayer.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyGridScope
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import io.github.zacdet.audioplayer.Coverquelle
import io.github.zacdet.audioplayer.Loeschauftrag
import io.github.zacdet.audioplayer.Zeitangabe
import io.github.zacdet.audioplayer.Zustand
import io.github.zacdet.audioplayer.kern.Album
import io.github.zacdet.audioplayer.kern.Albensortierung
import io.github.zacdet.audioplayer.kern.Albumart
import io.github.zacdet.audioplayer.kern.Bewertung
import io.github.zacdet.audioplayer.kern.Kuenstler
import io.github.zacdet.audioplayer.kern.Playlist
import io.github.zacdet.audioplayer.kern.Titel
import io.github.zacdet.audioplayer.titelzahl
import io.github.zacdet.audioplayer.ui.Schrift.ziffern

/** Abstand der Inhalte zum Rand. */
val Rand = 20.dp

enum class Musikauswahl(val text: String) {
    ALBEN("Alben"), SINGLES("Singles"), KUENSTLER("Künstler"), TITEL("Titel"), PLAYLISTS("Playlists")
}

@Composable
fun <T> Chips(werte: List<T>, gewaehlt: T, modifier: Modifier = Modifier, name: (T) -> String, waehle: (T) -> Unit) {
    Row(modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        for (wert in werte) {
            val an = wert == gewaehlt
            Box(
                Modifier.clip(CircleShape).auswahl(an) { waehle(wert) }.padding(vertical = 6.dp).defaultMinSize(minHeight = 36.dp)
                    .background(if (an) farben.schrift else farben.fuellung, CircleShape).padding(horizontal = 14.dp),
                contentAlignment = Alignment.Center,
            ) { Schriftzug(name(wert), stil = Schrift.klein, farbe = if (an) farben.hintergrund else farben.schrift, gewicht = FontWeight.Medium) }
        }
    }
}

@Composable
fun Musikansicht(ansicht: Ansicht) {
    val z = ansicht.zustand
    if (z.musik.titel.isEmpty()) {
        Leer(
            Symbole.note, "Noch nichts da",
            "Lege Dateien in den Ordner „Musik“ in „${z.ordnername ?: "deinem Ordner"}“ oder hole sie oben mit „+“.",
        )
        return
    }
    var auswahl by rememberSaveable { mutableStateOf(Musikauswahl.ALBEN) }
    val kopf: @Composable () -> Unit = {
        val chips: @Composable (Modifier) -> Unit = { Chips(Musikauswahl.entries, auswahl, it, { wahl -> wahl.text }) { wahl -> auswahl = wahl } }
        Row(Modifier.fillMaxWidth().padding(vertical = 3.dp), verticalAlignment = Alignment.CenterVertically) {
            val alben = auswahl == Musikauswahl.ALBEN || auswahl == Musikauswahl.SINGLES
            if (!z.linkshaender) chips(Modifier.weight(1f))
            if (alben) {
                Sortierknopf(Albensortierung.entries, z.albensortierung, { it.bezeichnung }) { z.albensortierung = it }
                Darstellungsknopf(z)
            }
            if (z.linkshaender) chips(Modifier.weight(1f))
        }
    }
    when (auswahl) {
        Musikauswahl.ALBEN, Musikauswahl.SINGLES -> {
            val (alben, singles) = z.daten.getrennt(z.musik.alben, nachJahr = false)
            val gezeigt = z.albensortierung.sortiert(if (auswahl == Musikauswahl.ALBEN) alben else singles) { z.daten.sterne(it) }
            Albengitter(ansicht) {
                voll { kopf() }
                if (gezeigt.isEmpty()) voll {
                    Schriftzug(
                        if (auswahl == Musikauswahl.ALBEN) "Keine Alben." else "Keine Singles.",
                        Modifier.fillMaxWidth().padding(top = 40.dp), farbe = farben.zweitschrift, mittig = true,
                    )
                }
                alben(ansicht, gezeigt) { listOfNotNull(it.kuenstler, it.jahr?.toString()).joinToString(" · ") }
            }
        }
        Musikauswahl.TITEL -> LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(bottom = LocalPlatzUnten.current)) {
            item { Box(Modifier.padding(horizontal = Rand)) { kopf() } }
            titelzeilen(ansicht, z.musik.titel)
        }
        Musikauswahl.KUENSTLER -> LazyColumn(
            Modifier.fillMaxSize(), contentPadding = PaddingValues(start = Rand, end = Rand, bottom = LocalPlatzUnten.current),
        ) {
            item { kopf() }
            items(z.musik.kuenstler, key = { it.id }) { Kuenstlerzeile(ansicht, it) }
        }
        Musikauswahl.PLAYLISTS -> LazyColumn(
            Modifier.fillMaxSize(), contentPadding = PaddingValues(start = Rand, end = Rand, bottom = LocalPlatzUnten.current),
        ) {
            item { kopf() }
            playlists(ansicht)
        }
    }
}

@Composable
fun <T> Sortierknopf(werte: List<T>, gewaehlt: T, name: (T) -> String, mitText: Boolean = false, waehle: (T) -> Unit) {
    var offen by remember { mutableStateOf(false) }
    Box {
        if (mitText) {
            Row(
                Modifier.height(48.dp).antippbar("Sortieren") { offen = true }.padding(horizontal = 8.dp),
                Arrangement.spacedBy(6.dp), Alignment.CenterVertically,
            ) {
                Icon(Symbole.sortieren, "Sortieren", Modifier.size(20.dp), tint = farben.akzent)
                Schriftzug(name(gewaehlt), stil = Schrift.klein, farbe = farben.akzent)
            }
        } else {
            Symbolknopf(Symbole.sortieren, "Sortieren", farbe = farben.akzent, zustandstext = name(gewaehlt)) { offen = true }
        }
        Menue(offen, { offen = false }) {
            werte.map { wert -> Menuepunkt(name(wert), if (wert == gewaehlt) Symbole.haken else null) { waehle(wert) } }
        }
    }
}

@Composable
private fun Darstellungsknopf(z: Zustand) = Symbolknopf(
    if (z.alsListe) Symbole.raster else Symbole.liste, if (z.alsListe) "Als Raster zeigen" else "Als Liste zeigen", farbe = farben.akzent,
) { z.alsListe = !z.alsListe }

// Alben

@Composable
private fun Albengitter(ansicht: Ansicht, inhalt: LazyGridScope.() -> Unit) = LazyVerticalGrid(
    if (ansicht.zustand.alsListe) GridCells.Fixed(1) else GridCells.Fixed(2),
    Modifier.fillMaxSize(),
    contentPadding = PaddingValues(start = Rand, end = Rand, bottom = LocalPlatzUnten.current),
    horizontalArrangement = Arrangement.spacedBy(14.dp),
    content = inhalt,
)

private fun LazyGridScope.voll(inhalt: @Composable () -> Unit) = item(span = { GridItemSpan(maxLineSpan) }) { inhalt() }

private fun LazyGridScope.alben(ansicht: Ansicht, alben: List<Album>, unterzeile: (Album) -> String) =
    items(alben, key = { it.id }) { album ->
        if (ansicht.zustand.alsListe) Albumzeile(ansicht, album, unterzeile(album)) else Albumkachel(ansicht, album, unterzeile(album))
    }

private fun albummenue(ansicht: Ansicht, album: Album): Menuepunkte {
    val daten = ansicht.zustand.daten
    val einordnen = if (daten.art(album) == Albumart.ALBUM) {
        Menuepunkt("Als Single einordnen", Symbole.note) { daten.setze(Albumart.SINGLE, album) }
    } else {
        Menuepunkt("Als Album einordnen", Symbole.album) { daten.setze(Albumart.ALBUM, album) }
    }
    return listOf(einordnen, null, loeschpunkt(ansicht, Loeschauftrag.EinAlbum(album)))
}

fun loeschpunkt(ansicht: Ansicht, auftrag: Loeschauftrag) =
    Menuepunkt(if (auftrag is Loeschauftrag.EinAlbum) auftrag.knopf else "Löschen", Symbole.loeschen, warnend = true) {
        ansicht.fenster = Fenster.Loeschen(auftrag)
    }

@Composable
private fun Albumkachel(ansicht: Ansicht, album: Album, unterzeile: String) {
    val z = ansicht.zustand
    MitMenue({ albummenue(ansicht, album) }, Modifier.clip(RoundedCornerShape(8.dp)).padding(bottom = 18.dp), tue = { ansicht.oeffne(album) }) {
        Column {
            Box {
                Cover(z, Coverquelle.VonAlbum(album), Modifier.fillMaxWidth(), 8.dp, mitName = true)
                z.daten.sterne(album)?.let {
                    Schriftzug(
                        it.kurz,
                        Modifier.align(Alignment.BottomStart).padding(6.dp).background(farben.hintergrund.copy(alpha = 0.85f), CircleShape)
                            .padding(horizontal = 8.dp, vertical = 3.dp).semantics { contentDescription = "${it.text} Sterne" },
                        Schrift.winzig, gewicht = FontWeight.SemiBold,
                    )
                }
            }
            Spacer(Modifier.height(7.dp))
            Schriftzug(album.name, stil = Schrift.klein, gewicht = FontWeight.SemiBold)
            Schriftzug(unterzeile, stil = Schrift.fuss, farbe = farben.zweitschrift)
        }
    }
}

@Composable
fun Albumzeile(ansicht: Ansicht, album: Album, unterzeile: String) {
    val z = ansicht.zustand
    MitMenue({ albummenue(ansicht, album) }, tue = { ansicht.oeffne(album) }) {
        Column {
            Row(Modifier.fillMaxWidth().padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                Cover(z, Coverquelle.VonAlbum(album), Modifier.size(56.dp), 6.dp)
                Namenszeilen(album.name, listOfNotNull(unterzeile.ifEmpty { null }, z.daten.sterne(album)?.kurz).joinToString(" · "))
                Pfeil()
            }
            Linie()
        }
    }
}

/** Name und Unterzeile neben einem Bild, wie in allen Listen. */
@Composable
fun RowScope.Namenszeilen(name: String, unterzeile: String, blass: Boolean = false, laeuft: Boolean = false) {
    Column(Modifier.weight(1f).padding(horizontal = 14.dp)) {
        Laufschrift(name, gewicht = FontWeight.SemiBold, zeilen = 2, farbe = if (blass) farben.zweitschrift else if (laeuft) farben.akzent else farben.schrift)
        if (unterzeile.isNotEmpty()) {
            Schriftzug(unterzeile, stil = Schrift.fuss, farbe = farben.zweitschrift, zeilen = if (grosseSchrift) 2 else 1)
        }
    }
}

@Composable
private fun Kuenstlerzeile(ansicht: Ansicht, kuenstler: Kuenstler) {
    val z = ansicht.zustand
    val (alben, singles) = z.daten.getrennt(kuenstler.alben, nachJahr = false)
    val umfang = listOfNotNull(
        alben.size.takeIf { it > 0 }?.let { if (it == 1) "1 Album" else "$it Alben" },
        singles.size.takeIf { it > 0 }?.let { if (it == 1) "1 Single" else "$it Singles" },
    ).joinToString(" · ")
    MitMenue(null, tue = { ansicht.oeffne(kuenstler) }) {
        Column {
            Row(Modifier.fillMaxWidth().padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                kuenstler.alben.firstOrNull()?.let { Cover(z, Coverquelle.VonAlbum(it), Modifier.size(48.dp), 24.dp) }
                Namenszeilen(kuenstler.name, umfang)
                Pfeil()
            }
            Linie()
        }
    }
}

@Composable
fun Kuenstlerseite(ansicht: Ansicht, id: String) {
    val z = ansicht.zustand
    val kuenstler = z.musik.kuenstler(id)
    if (kuenstler == null) return Verschwunden(ansicht)
    Column(Modifier.fillMaxSize()) {
        Seitenkopf(ansicht, kuenstler.name) { Darstellungsknopf(z) }
        val (alben, singles) = z.daten.getrennt(kuenstler.alben, nachJahr = true)
        Albengitter(ansicht) {
            for ((name, liste) in listOf("Alben" to alben, "Singles" to singles)) {
                if (liste.isEmpty()) continue
                voll {
                    Schriftzug(
                        name, Modifier.padding(top = 8.dp, bottom = 12.dp).semantics { heading() }, Schrift.titel3, gewicht = FontWeight.Bold,
                    )
                }
                alben(ansicht, liste) { it.jahr?.toString().orEmpty() }
            }
        }
    }
}

/** Was die Seite zeigen sollte, gibt es nicht mehr (gelöscht oder umbenannt): zurück. */
@Composable
fun Verschwunden(ansicht: Ansicht) {
    LaunchedEffect(Unit) { ansicht.zurueck() }
}

@Composable
fun Albumseite(ansicht: Ansicht, id: String) {
    val z = ansicht.zustand
    val album = z.musik.album(id)
    if (album == null) return Verschwunden(ansicht)
    Column(Modifier.fillMaxSize()) {
        Seitenkopf(ansicht, album.name) { Menueknopf("Album-Menü") { albummenue(ansicht, album) } }
        LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(bottom = LocalPlatzUnten.current)) {
            item {
                Listentitel(
                    bild = { Cover(z, Coverquelle.VonAlbum(album), Modifier.size(132.dp), 8.dp) }, name = album.name,
                    unterzeile = {
                        val kuenstler = z.musik.kuenstlerVon(album)
                        Row(
                            if (kuenstler == null) Modifier else Modifier.clip(RoundedCornerShape(6.dp)).antippbar("Künstler öffnen") { ansicht.oeffne(kuenstler) }
                                .defaultMinSize(minHeight = 40.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Schriftzug(album.kuenstler, Modifier.weight(1f, fill = false), Schrift.klein, farben.zweitschrift, zeilen = 2)
                            if (kuenstler != null) Pfeil()
                        }
                    },
                    umfang = listOfNotNull(album.jahr?.toString(), titelzahl(album.titel.size), Zeitangabe.dauer(album.dauer)).joinToString(" · "),
                ) {
                    Sterneleiste(z.daten.sterne(album), Modifier.offset(x = (-5).dp)) { z.daten.setze(it, album) }
                }
                AbspielenUndZufaellig(ansicht, album.titel)
            }
            titelzeilen(ansicht, album.titel, album)
        }
    }
}

@Composable
fun Menueknopf(name: String, punkte: () -> Menuepunkte) {
    var offen by remember { mutableStateOf(false) }
    Box {
        Symbolknopf(Symbole.mehr, name, farbe = farben.akzent) { offen = true }
        Menue(offen, { offen = false }, punkte)
    }
}

/** Kopf von Album und Playlist: Bild, Name, Umfang. */
@Composable
fun Listentitel(bild: @Composable () -> Unit, name: String, unterzeile: @Composable () -> Unit, umfang: String, mehr: @Composable () -> Unit = {}) {
    NebenOderUntereinander(Modifier.fillMaxWidth().padding(start = Rand, end = Rand, top = 8.dp, bottom = 20.dp), 16.dp, unten = true) { breite ->
        bild()
        Column(breite) {
            Schriftzug(name, Modifier.semantics { heading() }, Schrift.titel3, gewicht = FontWeight.Bold, zeilen = 3)
            unterzeile()
            Schriftzug(umfang, stil = Schrift.winzig, farbe = farben.zweitschrift)
            mehr()
        }
    }
}

@Composable
fun AbspielenUndZufaellig(ansicht: Ansicht, titel: List<Titel>) {
    val aktiv = titel.any { it.abspielbar }
    NebenOderUntereinander(Modifier.fillMaxWidth().padding(start = Rand, end = Rand, bottom = 12.dp)) { breite ->
        Breitknopf("Abspielen", breite, Symbole.abspielen, aktiv = aktiv) {
            ansicht.zustand.steuerung.setzeShuffle(false)
            ansicht.spiele(titel, null)
        }
        Breitknopf("Zufällig", breite, Symbole.zufall, voll = false, aktiv = aktiv) { ansicht.spieleZufaellig(titel) }
    }
}

// Titel

/** [album]: Die Zeilen stehen in diesem Album, mit Nummer statt Cover. */
fun LazyListScope.titelzeilen(ansicht: Ansicht, titel: List<Titel>, album: Album? = null) =
    itemsIndexed(titel, key = { _, eintrag -> eintrag.id }) { stelle, eintrag ->
        Titelzeile(
            ansicht, eintrag,
            when {
                album == null -> "${eintrag.kuenstler} · ${eintrag.album}"
                eintrag.kuenstler != album.kuenstler -> eintrag.kuenstler
                else -> null
            },
            nummer = if (album != null) eintrag.titelnummer ?: (stelle + 1) else null,
        ) { ansicht.spiele(titel, stelle) }
    }

@Composable
fun Titelzeile(ansicht: Ansicht, titel: Titel, unterzeile: String?, nummer: Int? = null, wischbar: Boolean = true, spiele: () -> Unit) {
    val z = ansicht.zustand
    val laeuft = z.steuerung.titel?.id == titel.id
    val bewertung = z.daten.bewertung(titel)
    val alsNaechstes = Wischaktion("Als Nächstes", Symbole.alsNaechstes, farben.akzent, farben.aufAkzent) {
        z.steuerung.anhaengen(titel)
        z.hinweis = "„${titel.name}“ steht jetzt in „Als Nächstes“."
    }
    val zuPlaylist = Wischaktion("Zu Playlist", Symbole.zuPlaylist, Color(0xFF5856D6)) { ansicht.fenster = Fenster.Playlistwahl(titel) }
    Wischzeile(alsNaechstes.takeIf { titel.abspielbar && wischbar }, zuPlaylist.takeIf { wischbar }) {
        MitMenue(
            {
                listOfNotNull(
                    if (titel.abspielbar) Menuepunkt(alsNaechstes.name, alsNaechstes.symbol, tue = alsNaechstes.tue) else null,
                    Menuepunkt("Zu Playlist …", zuPlaylist.symbol, tue = zuPlaylist.tue),
                    z.musik.kuenstlerVon(titel)?.let { Menuepunkt("Gehe zu Künstler", Symbole.mikrofon) { ansicht.oeffne(it) } },
                    if (nummer == null) z.musik.albumVon(titel)?.let { Menuepunkt("Gehe zu Album", Symbole.album) { ansicht.oeffne(it) } } else null,
                ) + listOf(null, loeschpunkt(ansicht, Loeschauftrag.EinTitel(titel)))
            },
            Modifier.semantics { selected = laeuft },
            aktiv = titel.abspielbar, tue = spiele,
        ) {
            Column(Modifier.padding(horizontal = Rand)) {
                Row(
                    Modifier.fillMaxWidth().defaultMinSize(minHeight = 56.dp).padding(vertical = 5.dp),
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp),
                ) {
                    if (nummer != null) {
                        Schriftzug("$nummer", Modifier.defaultMinSize(minWidth = 22.dp), Schrift.fuss.ziffern.copy(textAlign = TextAlign.End), farben.zweitschrift)
                    } else {
                        Cover(z, Coverquelle.VonTitel(titel), Modifier.size(44.dp).alpha(if (titel.abspielbar) 1f else 0.4f))
                    }
                    Column(Modifier.weight(1f)) {
                        val grau = !titel.abspielbar || bewertung == Bewertung.GEFAELLT_MIR_NICHT
                        Laufschrift(titel.name, farbe = if (laeuft) farben.akzent else if (grau) farben.zweitschrift else farben.schrift)
                        if (unterzeile != null) Schriftzug(unterzeile, stil = Schrift.fuss, farbe = farben.zweitschrift)
                    }
                    if (bewertung != null) {
                        Icon(
                            bewertung.symbol(gefuellt = true), bewertung.playlistname, Modifier.size(16.dp),
                            tint = if (bewertung == Bewertung.GEFAELLT_MIR) farben.akzent else farben.zweitschrift,
                        )
                    }
                    Schriftzug(
                        if (titel.abspielbar) Zeitangabe.uhr(titel.dauer) else "nicht abspielbar",
                        stil = Schrift.fuss.ziffern, farbe = farben.zweitschrift,
                    )
                }
                Linie(if (nummer != null) 36.dp else 58.dp)
            }
        }
    }
}

// Playlists

private fun LazyListScope.playlists(ansicht: Ansicht) {
    val z = ansicht.zustand
    items(Bewertung.entries, key = { "automatisch:$it" }) { bewertung ->
        MitMenue(null, tue = { ansicht.oeffne(Seite.AutomatischePlaylist(bewertung)) }) {
            Listenzeile({ Bewertungsbild(bewertung, 52.dp) }, bewertung.playlistname, "automatisch · ${titelzahl(z.daten.titelMit(bewertung, z.musik.titel).size)}")
        }
    }
    item { Listenkopf("Eigene", Modifier.padding(top = 22.dp, bottom = 4.dp)) }
    items(z.daten.playlists, key = { it.id }) { playlist ->
        MitMenue({ playlistmenue(ansicht, playlist) }, tue = { ansicht.oeffne(Seite.EigenePlaylist(playlist.id)) }) {
            val umfang = titelzahl(z.daten.titelIn(playlist, z.musik.titel).size)
            Listenzeile({ Playlistbild(z, playlist, 52.dp) }, playlist.name, if (playlist.ausM3u) "$umfang · aus .m3u importiert" else umfang)
        }
    }
    item { NeuZeile("Neue Playlist", 52.dp) { ansicht.fenster = Fenster.NeuePlaylist() } }
}

@Composable
private fun Listenzeile(bild: @Composable () -> Unit, name: String, unterzeile: String) = Column {
    Row(Modifier.fillMaxWidth().padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
        bild()
        Namenszeilen(name, unterzeile)
        Pfeil()
    }
    Linie()
}

fun playlistmenue(ansicht: Ansicht, playlist: Playlist): Menuepunkte {
    val z = ansicht.zustand
    return listOfNotNull(
        Menuepunkt("Umbenennen …", Symbole.stift) { ansicht.fenster = Fenster.PlaylistUmbenennen(playlist) },
        Menuepunkt("Cover wählen …", Symbole.bild) { ansicht.coverFuer = playlist },
        if (z.daten.hatCover(playlist)) Menuepunkt("Cover entfernen", Symbole.schliessen) {
            z.daten.entferneCover(playlist)
            z.bilder.vergiss()
        } else null,
    ) + listOf(null, Menuepunkt("Löschen", Symbole.loeschen, warnend = true) { ansicht.fenster = Fenster.PlaylistLoeschen(playlist) })
}

@Composable
fun NeuZeile(text: String, groesse: Dp, tue: () -> Unit) {
    Row(
        Modifier.fillMaxWidth().antippbar(null, tue).padding(vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Box(Modifier.size(groesse).background(farben.fuellung, RoundedCornerShape(6.dp)), contentAlignment = Alignment.Center) {
            Icon(Symbole.plus, null, tint = farben.akzent)
        }
        Schriftzug(text, farbe = farben.akzent, gewicht = FontWeight.SemiBold)
    }
}

@Composable
private fun Bewertungsbild(bewertung: Bewertung, groesse: Dp) {
    val gut = bewertung == Bewertung.GEFAELLT_MIR
    Box(
        Modifier.size(groesse).background(if (gut) farben.akzent else Color.Gray, RoundedCornerShape(if (groesse > 80.dp) 8.dp else 6.dp)),
        contentAlignment = Alignment.Center,
    ) { Icon(bewertung.symbol(gefuellt = true), null, Modifier.size(groesse * 0.48f), tint = if (gut) farben.aufAkzent else Color.White) }
}

@Composable
fun AutomatischePlaylistseite(ansicht: Ansicht, bewertung: Bewertung) {
    val z = ansicht.zustand
    val titel = z.daten.titelMit(bewertung, z.musik.titel)
    Column(Modifier.fillMaxSize()) {
        Seitenkopf(ansicht, bewertung.playlistname)
        LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(bottom = LocalPlatzUnten.current)) {
            item {
                Listentitel(
                    { Bewertungsbild(bewertung, 132.dp) }, bewertung.playlistname,
                    { Schriftzug("automatisch", stil = Schrift.klein, farbe = farben.zweitschrift) }, umfang(titel),
                )
                AbspielenUndZufaellig(ansicht, titel)
                if (titel.isEmpty()) Listenhinweis(
                    when (bewertung) {
                        Bewertung.GEFAELLT_MIR -> "Noch keine Titel. Tippe im Player neben dem Titel auf „Gefällt mir“."
                        Bewertung.GEFAELLT_MIR_NICHT -> "Keine Titel. Abgelehnte Titel werden bei Shuffle und beim Weiterspielen übersprungen."
                    },
                )
            }
            titelzeilen(ansicht, titel)
        }
    }
}

private fun umfang(titel: List<Titel>) = "${titelzahl(titel.size)} · ${Zeitangabe.dauer(titel.sumOf { it.dauer })}"

@Composable
fun Listenhinweis(text: String) =
    Schriftzug(text, Modifier.padding(horizontal = Rand, vertical = 8.dp), Schrift.klein, farben.zweitschrift, zeilen = 6)

@Composable
fun EigenePlaylistseite(ansicht: Ansicht, id: String) {
    val z = ansicht.zustand
    val playlist = z.daten.playlist(id)
    if (playlist == null) return Verschwunden(ansicht)
    val zeilen = z.daten.zeilen(playlist, z.musik.titel)
    val titel = zeilen.map { it.titel }
    var bearbeiten by rememberSaveable { mutableStateOf(false) }
    val liste = rememberLazyListState()
    val umordner = rememberUmordner(liste) { folge ->
        val nachId = zeilen.associateBy { it.id }
        z.daten.ordne(playlist, folge.mapNotNull { nachId[it]?.eintrag })
    }
    Column(Modifier.fillMaxSize()) {
        Seitenkopf(ansicht, playlist.name) {
            if (zeilen.isNotEmpty() || bearbeiten) Textknopf(if (bearbeiten) "Fertig" else "Bearbeiten") { bearbeiten = !bearbeiten }
            Menueknopf("Playlist-Menü") { playlistmenue(ansicht, playlist) }
        }
        LazyColumn(Modifier.fillMaxSize(), liste, PaddingValues(bottom = LocalPlatzUnten.current)) {
            item {
                Listentitel(
                    { Playlistbild(z, playlist, 132.dp) }, playlist.name,
                    { Schriftzug(if (playlist.ausM3u) "aus .m3u importiert" else "eigene Playlist", stil = Schrift.klein, farbe = farben.zweitschrift) },
                    umfang(titel),
                )
                AbspielenUndZufaellig(ansicht, titel)
                if (titel.isEmpty()) Listenhinweis("Noch keine Titel. Wische einen Titel nach links oder tippe im Player auf „Zu Playlist“.")
            }
            itemsIndexed(umordner.geordnet(zeilen) { it.id }, key = { _, zeile -> zeile.id }) { stelle, zeile ->
                Row(Modifier.umordenbar(umordner, zeile.id).background(farben.hintergrund), verticalAlignment = Alignment.CenterVertically) {
                    if (bearbeiten) Symbolknopf(Symbole.herausnehmen, "${zeile.titel.name} entfernen", Modifier.padding(start = 6.dp), farbe = warnfarbe) {
                        z.daten.entferne(zeile.eintrag, playlist)
                    }
                    Box(Modifier.weight(1f)) {
                        Titelzeile(ansicht, zeile.titel, "${zeile.titel.kuenstler} · ${zeile.titel.album}", wischbar = !bearbeiten) {
                            ansicht.spiele(titel, stelle)
                        }
                    }
                    if (bearbeiten) Griff(umordner, zeile.id, zeile.titel.name, zeilen.map { it.id })
                }
            }
        }
    }
}

@Composable
fun Textknopf(text: String, tue: () -> Unit) = Box(
    Modifier.height(48.dp).clip(RoundedCornerShape(10.dp)).antippbar(null, tue).padding(horizontal = 10.dp), contentAlignment = Alignment.Center,
) { Schriftzug(text, farbe = farben.akzent) }
