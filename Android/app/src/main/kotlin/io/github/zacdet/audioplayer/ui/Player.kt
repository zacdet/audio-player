package io.github.zacdet.audioplayer.ui

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.media.MediaRouter2
import android.os.Build
import android.provider.Settings
import androidx.compose.animation.core.animate
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.gestures.draggable
import androidx.compose.foundation.gestures.rememberDraggableState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import io.github.zacdet.audioplayer.Coverquelle
import io.github.zacdet.audioplayer.Zeitangabe
import io.github.zacdet.audioplayer.Zustand
import io.github.zacdet.audioplayer.kern.Bewertung
import io.github.zacdet.audioplayer.kern.Buch
import io.github.zacdet.audioplayer.kern.Titel
import io.github.zacdet.audioplayer.kern.Wiederholen
import io.github.zacdet.audioplayer.titelzahl
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/** Der ganze Bildschirm eines Players: nach unten ziehen schließt ihn, [unten] steht fest am unteren Rand. */
@Composable
private fun Playerrahmen(ansicht: Ansicht, unten: @Composable () -> Unit, inhalt: @Composable ColumnScope.(Coverplatz) -> Unit) {
    var zug by remember { mutableFloatStateOf(0f) }
    var gegriffen by remember { mutableStateOf(false) }
    val schliessweg = with(LocalDensity.current) { 120.dp.toPx() }
    // Bei sehr großer Schrift passt nicht alles auf den Schirm; dann rollt der Player, statt sich ziehen zu lassen.
    val rollt = grosseSchrift
    val ziehen = Modifier.draggable(
        rememberDraggableState { weg -> zug = max(zug + weg, 0f) },
        Orientation.Vertical,
        enabled = !rollt,
        onDragStarted = { gegriffen = true },
        onDragStopped = { tempo ->
            gegriffen = false
            if (zug > schliessweg || (tempo > 2000 && zug > 0)) ansicht.playerOffen = false
            else animate(zug, 0f) { wert, _ -> if (!gegriffen) zug = wert }
        },
    )
    Column(
        Modifier.fillMaxSize().offset { IntOffset(0, zug.roundToInt()) }.background(farben.hintergrund).then(ziehen)
            .systemBarsPadding().padding(horizontal = 28.dp),
        verticalArrangement = Arrangement.SpaceBetween,
    ) {
        Column(
            Modifier.weight(1f, fill = false).then(if (rollt) Modifier.verticalScroll(rememberScrollState()) else Modifier),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            inhalt { modifier, cover -> Box(if (rollt) modifier else modifier.weight(1f, fill = false)) { cover() } }
        }
        unten()
    }
}

/** Das Cover gibt nach, wenn der Schirm niedrig ist. */
private typealias Coverplatz = @Composable ColumnScope.(Modifier, @Composable () -> Unit) -> Unit

@Composable
private fun Coverbild(zustand: Zustand, quelle: Coverquelle, ecken: Dp, modifier: Modifier = Modifier) =
    Cover(zustand, quelle, modifier.shadow(16.dp, RoundedCornerShape(ecken)), ecken, mitName = true)

@Composable
private fun Playerkopf(ansicht: Ansicht, mitte: @Composable () -> Unit, rechts: @Composable () -> Unit = {}) {
    Row(Modifier.fillMaxWidth().padding(top = 4.dp), verticalAlignment = Alignment.CenterVertically) {
        Symbolknopf(Symbole.runter, "Player schließen", Modifier.offset(x = (-12).dp), 30.dp) { ansicht.playerOffen = false }
        Box(Modifier.weight(1f), contentAlignment = Alignment.Center) { mitte() }
        Box(Modifier.size(48.dp).offset(x = 12.dp)) { rechts() }
    }
}

// Musik

@Composable
fun MusikPlayer(ansicht: Ansicht) {
    val z = ansicht.zustand
    val titel = z.steuerung.titel ?: return
    Playerrahmen(
        ansicht,
        unten = {
            Row(Modifier.fillMaxWidth().padding(bottom = 8.dp), Arrangement.SpaceBetween, Alignment.CenterVertically) {
                val kontext = LocalContext.current
                Symbolknopf(Symbole.ausgabe, "Ausgabegerät wählen", Modifier.offset(x = (-12).dp), farbe = farben.zweitschrift) { waehleAusgabe(kontext) }
                Row(
                    Modifier.clip(RoundedCornerShape(10.dp)).antippbar("Zeigen, was als Nächstes läuft") { ansicht.blatt = Blatt.ALS_NAECHSTES }
                        .defaultMinSize(minHeight = 48.dp).padding(horizontal = 6.dp),
                    Arrangement.spacedBy(8.dp), Alignment.CenterVertically,
                ) {
                    val anzahl = z.steuerung.warteschlange.size
                    Schriftzug(if (anzahl == 0) "Als Nächstes" else "Als Nächstes · ${titelzahl(anzahl)}", stil = Schrift.klein, farbe = farben.zweitschrift)
                    Icon(Symbole.liste, null, Modifier.size(20.dp), tint = farben.zweitschrift)
                }
            }
        },
    ) { coverplatz ->
        Playerkopf(ansicht, mitte = { Albumname(ansicht, titel) })
        coverplatz(Modifier.padding(top = 20.dp, bottom = 24.dp)) { Coverbild(z, Coverquelle.VonTitel(titel), 12.dp) }
        Laufschrift(titel.name, Modifier.fillMaxWidth(), Schrift.titel3, gewicht = FontWeight.Bold)
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            val kuenstler = z.musik.kuenstlerVon(titel)
            Box(
                Modifier.weight(1f).defaultMinSize(minHeight = 48.dp)
                    .then(if (kuenstler == null) Modifier else Modifier.antippbar("Künstler öffnen") { ansicht.vomPlayerZu(Seite.EinKuenstler(kuenstler.id)) }),
                contentAlignment = Alignment.CenterStart,
            ) { Laufschrift(titel.kuenstler, farbe = farben.zweitschrift) }
            Bewertungsknoepfe(ansicht, titel)
        }
        Titelbalken(z, titel)
        Musikknoepfe(z)
    }
    when (ansicht.blatt) {
        Blatt.ALS_NAECHSTES -> Unterblatt({ ansicht.blatt = null }) { AlsNaechstes(ansicht) }
        else -> Unit
    }
}

@Composable
private fun Albumname(ansicht: Ansicht, titel: Titel) {
    val album = ansicht.zustand.musik.albumVon(titel)
    Column(
        Modifier.clip(RoundedCornerShape(10.dp))
            .then(if (album == null) Modifier else Modifier.antippbar("Album öffnen") { ansicht.vomPlayerZu(Seite.EinAlbum(album.id)) })
            .defaultMinSize(minHeight = 48.dp).padding(horizontal = 8.dp),
        Arrangement.Center, Alignment.CenterHorizontally,
    ) {
        Listenkopf("Album")
        Laufschrift(titel.album, stil = Schrift.fuss, gewicht = FontWeight.SemiBold)
    }
}

@Composable
private fun Bewertungsknoepfe(ansicht: Ansicht, titel: Titel) {
    val z = ansicht.zustand
    val aktuell = z.daten.bewertung(titel)
    for (bewertung in Bewertung.entries) {
        val gesetzt = aktuell == bewertung
        Symbolknopf(
            bewertung.symbol(gesetzt), if (gesetzt) "${bewertung.playlistname} entfernen" else bewertung.playlistname,
            Modifier.semantics { selected = gesetzt }, 22.dp,
            farbe = if (!gesetzt) farben.schrift else if (bewertung == Bewertung.GEFAELLT_MIR) farben.akzent else farben.zweitschrift,
        ) { z.steuerung.bewertungUmschalten(bewertung, titel) }
    }
    Symbolknopf(Symbole.zuPlaylist, "Zu Playlist hinzufügen", groesse = 24.dp) { ansicht.fenster = Fenster.Playlistwahl(titel) }
}

@Composable
private fun Titelbalken(z: Zustand, titel: Titel) {
    var gezogen by remember(titel.id) { mutableStateOf<Double?>(null) }
    val stelle = min(gezogen ?: z.laufend.position, titel.dauer)
    Column {
        Ziehbalken(
            stelle, titel.dauer, farben.schrift, "Position im Titel", "${Zeitangabe.uhr(stelle)} von ${Zeitangabe.uhr(titel.dauer)}",
            { gezogen = it },
        ) { z.steuerung.spulen(it) }
        Zeitzeile(Zeitangabe.uhr(stelle), "−" + Zeitangabe.uhr(titel.dauer - stelle))
    }
}

@Composable
private fun Musikknoepfe(z: Zustand) {
    val steuerung = z.steuerung
    Row(Modifier.fillMaxWidth().padding(top = 14.dp, bottom = 8.dp), Arrangement.SpaceBetween, Alignment.CenterVertically) {
        Symbolknopf(
            Symbole.zufall, "Zufallswiedergabe", Modifier.offset(x = (-12).dp), farbe = if (steuerung.shuffle) farben.akzent else farben.zweitschrift,
            zustandstext = if (steuerung.shuffle) "an" else "aus",
        ) { steuerung.shuffleUmschalten() }
        Symbolknopf(Symbole.zurueck, "Vorheriger Titel", groesse = 40.dp, flaeche = 56.dp) { steuerung.vorigerTitel() }
        Spielknopf(steuerung.spielt, farben.schrift, farben.hintergrund) { steuerung.abspielenOderPausieren() }
        Symbolknopf(Symbole.weiter, "Nächster Titel", groesse = 40.dp, flaeche = 56.dp) { steuerung.naechsterTitel() }
        Symbolknopf(
            if (steuerung.wiederholen == Wiederholen.EINER) Symbole.einerWiederholen else Symbole.wiederholen, "Wiederholen", Modifier.offset(x = 12.dp),
            farbe = if (steuerung.wiederholen == Wiederholen.AUS) farben.zweitschrift else farben.akzent,
            zustandstext = when (steuerung.wiederholen) {
                Wiederholen.AUS -> "aus"
                Wiederholen.ALLE -> "alle"
                Wiederholen.EINER -> "einer"
            },
        ) { steuerung.wiederholenUmschalten() }
    }
}

/** Lautsprecher, Kopfhörer oder Bluetooth: Die Auswahl gehört Android, und jede Version öffnet sie anders. */
private fun waehleAusgabe(kontext: Context) {
    when {
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE ->
            if (MediaRouter2.getInstance(kontext).showSystemOutputSwitcher()) return
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.S -> {
            kontext.sendBroadcast(
                Intent("com.android.systemui.action.LAUNCH_MEDIA_OUTPUT_DIALOG").setPackage("com.android.systemui")
                    .putExtra("package_name", kontext.packageName),
            )
            return
        }
        else -> if (kontext.starte(
                Intent("com.android.settings.panel.action.MEDIA_OUTPUT")
                    .putExtra("com.android.settings.panel.extra.PACKAGE_NAME", kontext.packageName),
            )
        ) return
    }
    kontext.starte(Intent(Settings.ACTION_BLUETOOTH_SETTINGS))
}

private fun Context.starte(absicht: Intent): Boolean = try {
    startActivity(absicht)
    true
} catch (_: ActivityNotFoundException) {
    false
}

// Hörbuch

@Composable
fun HoerbuchPlayer(ansicht: Ansicht) {
    val z = ansicht.zustand
    val buch = z.steuerung.buch ?: return
    Playerrahmen(ansicht, unten = { Buchleiste(ansicht, buch) }) { coverplatz ->
        Playerkopf(
            ansicht,
            mitte = { Schriftzug(buch.autor.orEmpty(), stil = Schrift.winzig, farbe = farben.zweitschrift, gewicht = FontWeight.SemiBold) },
            rechts = {
                var offen by remember { mutableStateOf(false) }
                Symbolknopf(Symbole.mehr, "Mehr", groesse = 26.dp) { offen = true }
                Menue(offen, { offen = false }) { buchmenue(ansicht, buch, mitLoeschen = false) }
            },
        )
        coverplatz(Modifier.padding(top = 14.dp, bottom = 22.dp)) { Coverbild(z, Coverquelle.VonBuch(buch), 10.dp, Modifier.widthIn(max = 250.dp)) }
        Laufschrift(buch.name, stil = Schrift.titel2, gewicht = FontWeight.Bold, zeilen = 2, mittig = true)
        buch.sprecher?.let { Schriftzug("gelesen von $it", stil = Schrift.klein, farbe = farben.zweitschrift) }
        Sterneleiste(z.daten.sterne(buch), groesse = 20.dp) { z.daten.setze(it, buch) }
        val position = z.laufend.position
        val lesezeichen = z.daten.lesezeichen(buch).size
        val kapitelangabe = Zeitangabe.kapitelangabe(position, buch)
        if (kapitelangabe != null) {
            Aufklappknopf(kapitelangabe, "Kapitelliste öffnen") { ansicht.blatt = Blatt.KAPITEL }
        } else if (lesezeichen > 0) {
            Aufklappknopf(if (lesezeichen == 1) "1 Lesezeichen" else "$lesezeichen Lesezeichen", "Lesezeichen öffnen") { ansicht.blatt = Blatt.LESEZEICHEN }
        }
        val prozent = Zeitangabe.prozent(z.laufend.anteilGehoert)
        Buchbalken(buch, position, listOfNotNull("$prozent Prozent", kapitelangabe).joinToString())
        Kapitelbalken(z)
        Schriftzug(
            "Buch: noch ${Zeitangabe.dauer(z.laufend.restzeitBeiTempo)} · $prozent %", Modifier.padding(top = 4.dp), Schrift.winzig, farben.zweitschrift,
        )
        Buchknoepfe(z, buch)
    }
    val schliesse = { ansicht.blatt = null }
    when (ansicht.blatt) {
        Blatt.KAPITEL -> Unterblatt(schliesse) { Kapitelblatt(ansicht, Kapitelreiter.KAPITEL) }
        Blatt.LESEZEICHEN -> Unterblatt(schliesse) { Kapitelblatt(ansicht, Kapitelreiter.LESEZEICHEN) }
        Blatt.TEMPO -> Unterblatt(schliesse) { Tempoblatt(z) }
        else -> Unit
    }
}

@Composable
private fun Aufklappknopf(text: String, wozu: String, tue: () -> Unit) = Row(
    Modifier.clip(RoundedCornerShape(10.dp)).antippbar(wozu, tue).defaultMinSize(minHeight = 48.dp).padding(horizontal = 10.dp),
    Arrangement.spacedBy(2.dp), Alignment.CenterVertically,
) {
    Schriftzug(text, stil = Schrift.klein, farbe = farben.zweitschrift)
    Icon(Symbole.runter, null, Modifier.size(20.dp), tint = farben.zweitschrift)
}

/** Das ganze Buch, je Kapitel ein Stück. */
@Composable
private fun Buchbalken(buch: Buch, position: Double, beschreibung: String) {
    if (buch.dauer <= 0) return
    val farbe = farben.zweitschrift
    Canvas(
        Modifier.fillMaxWidth().padding(top = 10.dp).height(4.dp).semantics {
            contentDescription = "Buchfortschritt"
            stateDescription = beschreibung
        },
    ) {
        val anzahl = buch.kapitel.size
        val luecke = min(2.dp.toPx(), size.width / anzahl * 0.3f)
        val jeSekunde = (size.width - luecke * (anzahl - 1)) / buch.dauer.toFloat()
        val rund = CornerRadius(1.dp.toPx())
        for ((index, kapitel) in buch.kapitel.withIndex()) {
            val links = Offset(kapitel.beginn.toFloat() * jeSekunde + index * luecke, 0f)
            val breite = max(kapitel.dauer.toFloat() * jeSekunde, 0f)
            drawRoundRect(farbe.copy(alpha = 0.25f), links, Size(breite, size.height), rund)
            val gehoert = breite * kapitel.anteilGehoert(position).toFloat()
            if (gehoert > 0) drawRoundRect(farbe, links, Size(gehoert, size.height), rund)
        }
    }
}

@Composable
private fun Kapitelbalken(z: Zustand) {
    val steuerung = z.laufend
    val kapitel = steuerung.kapitel ?: return
    if (kapitel.dauer <= 0) return
    var gezogen by remember(kapitel) { mutableStateOf<Double?>(null) }
    val stelle = gezogen ?: steuerung.positionImKapitel
    Column {
        Ziehbalken(
            stelle, kapitel.dauer, farben.akzent, "Position im Kapitel", "${Zeitangabe.uhr(stelle)} von ${Zeitangabe.uhr(kapitel.dauer)}",
            { gezogen = it },
        ) { steuerung.spulen(kapitel.beginn + it) }
        Zeitzeile(Zeitangabe.uhr(stelle), "−" + Zeitangabe.uhr(max(kapitel.dauer - stelle, 0.0) / steuerung.tempo))
    }
}

@Composable
private fun Buchknoepfe(z: Zustand, buch: Buch) {
    val steuerung = z.steuerung
    Row(Modifier.fillMaxWidth().padding(top = 14.dp, bottom = 8.dp), Arrangement.SpaceBetween, Alignment.CenterVertically) {
        if (buch.hatKapitelmarken) {
            Symbolknopf(Symbole.zurueck, "Vorheriges Kapitel", groesse = 30.dp, farbe = farben.zweitschrift) { steuerung.kapitelZurueck() }
        } else Spacer(Modifier.size(48.dp))
        Sprungknopf(15, vor = false) { steuerung.zurueckspringen() }
        Spielknopf(steuerung.spielt, farben.akzent, farben.aufAkzent) { steuerung.abspielenOderPausieren() }
        Sprungknopf(30, vor = true) { steuerung.vorspringen() }
        if (buch.hatKapitelmarken) {
            Symbolknopf(Symbole.weiter, "Nächstes Kapitel", groesse = 30.dp, farbe = farben.zweitschrift, aktiv = z.laufend.hatNaechstesKapitel) {
                steuerung.kapitelVor()
            }
        } else Spacer(Modifier.size(48.dp))
    }
}

@Composable
private fun Buchleiste(ansicht: Ansicht, buch: Buch) {
    val z = ansicht.zustand
    val kontext = LocalContext.current
    @Composable
    fun Teil(modifier: Modifier, unter: String, name: String, tue: () -> Unit, oben: @Composable () -> Unit) = Column(
        modifier.clip(RoundedCornerShape(10.dp)).antippbar(null, tue).semantics { contentDescription = name }.defaultMinSize(minHeight = 52.dp),
        Arrangement.Center, Alignment.CenterHorizontally,
    ) {
        Box(Modifier.defaultMinSize(minHeight = 24.dp), Alignment.Center) { oben() }
        Schriftzug(unter, stil = Schrift.kopf, farbe = farben.zweitschrift)
    }
    Row(Modifier.fillMaxWidth().padding(bottom = 8.dp)) {
        val tempo = Zeitangabe.tempo(z.steuerung.tempo)
        Teil(Modifier.weight(1f), "Tempo", "Tempo $tempo", { ansicht.blatt = Blatt.TEMPO }) {
            Schriftzug(tempo, stil = Schrift.klein, gewicht = FontWeight.SemiBold)
        }
        Teil(Modifier.weight(1f), "Lesezeichen", "Lesezeichen setzen", {
            ansicht.fenster = Fenster.LesezeichenSetzen(buch, z.steuerung.position)
        }) { Icon(Symbole.lesezeichen, null, Modifier.size(22.dp), tint = farben.schrift) }
        Teil(Modifier.weight(1f), "Ausgabe", "Ausgabegerät wählen", { waehleAusgabe(kontext) }) {
            Icon(Symbole.ausgabe, null, Modifier.size(22.dp), tint = farben.schrift)
        }
    }
}
