package io.github.zacdet.audioplayer.ui

import android.animation.ValueAnimator
import androidx.compose.animation.core.animate
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.basicMarquee
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.draggable
import androidx.compose.foundation.gestures.horizontalDrag
import androidx.compose.foundation.gestures.rememberDraggableState
import androidx.compose.foundation.gestures.waitForUpOrCancellation
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material.icons.automirrored.rounded.StarHalf
import androidx.compose.material.icons.rounded.Replay
import androidx.compose.material.icons.rounded.Star
import androidx.compose.material.icons.rounded.StarBorder
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.ripple
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.setProgress
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import io.github.zacdet.audioplayer.Coverquelle
import io.github.zacdet.audioplayer.Zustand
import io.github.zacdet.audioplayer.kern.Playlist
import io.github.zacdet.audioplayer.kern.Sterne
import io.github.zacdet.audioplayer.ui.Schrift.ziffern
import kotlin.math.abs
import kotlin.math.roundToInt

// Cover

private val coverfarben = listOf(
    0xFF5B6B5A, 0xFF7A4E3B, 0xFF46607A, 0xFF8A8064, 0xFF4B3B5C, 0xFF3F362B, 0xFF2B3A55, 0xFF8C7A6B,
).map { Color(it) }

/** Immer dieselbe Farbe für denselben Namen. */
private fun ersatzfarbe(name: String): Color =
    coverfarben[name.codePoints().toArray().fold(0) { summe, zeichen -> (summe * 31 + zeichen) and 0xFFFF } % coverfarben.size]

/** Das Cover; ohne Bild eine Farbfläche, auf Wunsch [mitName]. */
@Composable
fun Cover(zustand: Zustand, quelle: Coverquelle, modifier: Modifier = Modifier, ecken: Dp = 5.dp, mitName: Boolean = false) {
    BoxWithConstraints(
        modifier.aspectRatio(1f).clip(RoundedCornerShape(ecken)).background(ersatzfarbe(quelle.name)).clearAndSetSemantics { },
        contentAlignment = Alignment.Center,
    ) {
        val kante = with(LocalDensity.current) { maxWidth.roundToPx() }
        var bild by remember(quelle.kennung, quelle.vorhanden) { mutableStateOf(zustand.bilder.vorhanden(quelle.kennung, kante)) }
        // Nach geänderten Dateien neu laden; bis dahin bleibt das alte Bild stehen.
        LaunchedEffect(quelle.kennung, quelle.vorhanden, zustand.bilder.stand) {
            if (quelle.vorhanden) bild = zustand.bilder.lade(quelle.kennung, kante) { zustand.cover(quelle) }
        }
        val da = bild
        if (da != null) {
            Image(remember(da) { da.asImageBitmap() }, null, Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
        } else if (mitName) {
            Schriftzug(
                quelle.name, Modifier.padding(16.dp), Schrift.titel3, Color.White.copy(alpha = 0.9f), FontWeight.SemiBold,
                zeilen = 5, mittig = true,
            )
        }
    }
}

// Schrift, die läuft

/** Passt [text] in [zeilen], steht er still; sonst läuft er als eine Zeile durch. */
@Composable
fun Laufschrift(
    text: String,
    modifier: Modifier = Modifier,
    stil: TextStyle = Schrift.normal,
    farbe: Color = farben.schrift,
    gewicht: FontWeight? = null,
    zeilen: Int = 1,
    mittig: Boolean = false,
) {
    // Wer in Android „Animationen entfernen“ gewählt hat, bekommt „…“ statt Bewegung.
    val steht = remember { !ValueAnimator.areAnimatorsEnabled() }
    var zuLang by remember(text, zeilen) { mutableStateOf(zeilen == 1) }
    if (steht) {
        Text(
            text, modifier, color = farbe, style = stil, fontWeight = gewicht, maxLines = zeilen, overflow = TextOverflow.Ellipsis,
            textAlign = if (mittig) TextAlign.Center else null,
        )
    } else if (zuLang) {
        Text(
            text, modifier.basicMarquee(iterations = Int.MAX_VALUE, initialDelayMillis = 2000, repeatDelayMillis = 2000, velocity = 35.dp),
            color = farbe, style = stil, fontWeight = gewicht, maxLines = 1, softWrap = false,
        )
    } else {
        Text(
            text, modifier, color = farbe, style = stil, fontWeight = gewicht, maxLines = zeilen,
            textAlign = if (mittig) TextAlign.Center else null,
            onTextLayout = { if (it.hasVisualOverflow) zuLang = true },
        )
    }
}

// Knöpfe

/** Ein Symbol zum Antippen; [name] liest TalkBack vor. */
@Composable
fun Symbolknopf(
    symbol: ImageVector,
    name: String,
    modifier: Modifier = Modifier,
    groesse: Dp = 24.dp,
    flaeche: Dp = 48.dp,
    farbe: Color = farben.schrift,
    aktiv: Boolean = true,
    zustandstext: String? = null,
    tue: () -> Unit,
) {
    Box(
        modifier.size(flaeche)
            .runder(tue, aktiv)
            .semantics {
                contentDescription = name
                zustandstext?.let { stateDescription = it }
            },
        contentAlignment = Alignment.Center,
    ) { Icon(symbol, null, Modifier.size(groesse), tint = if (aktiv) farbe else farbe.copy(alpha = 0.35f)) }
}

@Composable
fun Modifier.runder(tue: () -> Unit, aktiv: Boolean = true): Modifier =
    clickable(remember { MutableInteractionSource() }, ripple(bounded = false), aktiv, role = Role.Button, onClick = tue)

/** Zurück- bzw. Vorspringen um [sekunden]. */
@Composable
fun Sprungknopf(sekunden: Int, vor: Boolean, modifier: Modifier = Modifier, groesse: Dp = 38.dp, flaeche: Dp = 56.dp, tue: () -> Unit) {
    val name = if (vor) "$sekunden Sekunden vor" else "$sekunden Sekunden zurück"
    Box(
        modifier.size(flaeche).runder(tue).clearAndSetSemantics {
            contentDescription = name
            role = Role.Button
            onClick(name) { tue(); true }
        },
        contentAlignment = Alignment.Center,
    ) {
        Icon(Icons.Rounded.Replay, null, Modifier.size(groesse).scale(if (vor) -1f else 1f, 1f), tint = farben.schrift)
        val schrift = with(LocalDensity.current) { (groesse * 0.27f).toSp() }
        Text("$sekunden", Modifier.offset(y = groesse * 0.05f), color = farben.schrift, fontSize = schrift, lineHeight = schrift, fontWeight = FontWeight.Bold)
    }
}

/** Der große runde Knopf der Player. */
@Composable
fun Spielknopf(spielt: Boolean, flaeche: Color, symbolfarbe: Color, tue: () -> Unit) {
    Box(
        Modifier.size(72.dp).clip(CircleShape).background(flaeche).clickable(role = Role.Button, onClick = tue)
            .semantics { contentDescription = if (spielt) "Pause" else "Abspielen" },
        contentAlignment = Alignment.Center,
    ) { Icon(if (spielt) Symbole.pause else Symbole.abspielen, null, Modifier.size(40.dp), tint = symbolfarbe) }
}

/** Breiter Knopf über die halbe oder ganze Zeile. */
@Composable
fun Breitknopf(text: String, modifier: Modifier = Modifier, symbol: ImageVector? = null, voll: Boolean = true, aktiv: Boolean = true, tue: () -> Unit) {
    val schrift = (if (voll) farben.hintergrund else farben.schrift).copy(alpha = if (aktiv) 1f else 0.5f)
    Row(
        modifier.fillMaxWidth().defaultMinSize(minHeight = 48.dp).clip(RoundedCornerShape(12.dp))
            .background((if (voll) farben.schrift else farben.fuellung).copy(alpha = if (aktiv) 1f else 0.4f))
            .clickable(enabled = aktiv, role = Role.Button, onClick = tue)
            .padding(horizontal = 12.dp),
        horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.CenterVertically,
    ) {
        if (symbol != null) {
            Icon(symbol, null, Modifier.size(22.dp), tint = schrift)
            Spacer(Modifier.width(6.dp))
        }
        Schriftzug(text, farbe = schrift, gewicht = FontWeight.SemiBold)
    }
}

/** Auswahl aus wenigen Werten nebeneinander. */
@Composable
fun <T> Umschalter(werte: List<T>, gewaehlt: T, modifier: Modifier = Modifier, name: (T) -> String, waehle: (T) -> Unit) {
    Row(modifier.fillMaxWidth().clip(RoundedCornerShape(9.dp)).background(farben.fuellung).padding(2.dp)) {
        for (wert in werte) {
            val an = wert == gewaehlt
            Box(
                Modifier.weight(1f).defaultMinSize(minHeight = 40.dp).clip(RoundedCornerShape(7.dp))
                    .background(if (an) farben.hintergrund else Color.Transparent)
                    .auswahl(an, Role.RadioButton) { waehle(wert) },
                contentAlignment = Alignment.Center,
            ) { Schriftzug(name(wert), stil = Schrift.klein, gewicht = if (an) FontWeight.SemiBold else FontWeight.Normal) }
        }
    }
}

/** Antippbar und für TalkBack als gewählt erkennbar. */
fun Modifier.auswahl(an: Boolean, rolle: Role = Role.Button, tue: () -> Unit): Modifier =
    clickable(role = rolle, onClick = tue).semantics { selected = an }

fun Modifier.antippbar(wozu: String?, tue: () -> Unit): Modifier = clickable(role = Role.Button, onClickLabel = wozu, onClick = tue)

// Listen

@Composable
fun Linie(einzug: Dp = 0.dp) = HorizontalDivider(Modifier.padding(start = einzug), 0.5.dp, farben.linie)

@Composable
fun Listenkopf(text: String, modifier: Modifier = Modifier) = Schriftzug(
    text.uppercase(), modifier.semantics { heading() }, Schrift.winzig.copy(letterSpacing = 0.6.sp), farben.zweitschrift, FontWeight.SemiBold,
)

@Composable
fun Pfeil() = Icon(Icons.AutoMirrored.Rounded.KeyboardArrowRight, null, Modifier.size(22.dp), tint = farben.blass)

/** Eine leere Ansicht mit Symbol, Überschrift und Erklärung. */
@Composable
fun Leer(symbol: ImageVector, titel: String, text: String? = null, modifier: Modifier = Modifier, mehr: @Composable ColumnScope.() -> Unit = {}) {
    Column(
        modifier.fillMaxSize().padding(horizontal = 36.dp),
        verticalArrangement = Arrangement.Center, horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Icon(symbol, null, Modifier.size(52.dp), tint = farben.zweitschrift)
        Spacer(Modifier.height(14.dp))
        Schriftzug(titel, Modifier.semantics { heading() }, Schrift.titel2, gewicht = FontWeight.Bold, zeilen = 4, mittig = true)
        if (text != null) {
            Spacer(Modifier.height(6.dp))
            Schriftzug(text, stil = Schrift.klein, farbe = farben.zweitschrift, zeilen = 12, mittig = true)
        }
        mehr()
    }
}

/** Ein Menüpunkt; [warnend] für Löschen. */
class Menuepunkt(val text: String, val symbol: ImageVector? = null, val warnend: Boolean = false, val tue: () -> Unit)

/** Was ein Menü zeigt; null trennt Gruppen. */
typealias Menuepunkte = List<Menuepunkt?>

@Composable
fun Menue(offen: Boolean, schliessen: () -> Unit, punkte: () -> Menuepunkte) {
    DropdownMenu(offen, schliessen, containerColor = farben.karte) {
        if (!offen) return@DropdownMenu
        for (punkt in punkte()) {
            if (punkt == null) {
                HorizontalDivider(Modifier.padding(vertical = 4.dp), color = farben.linie)
                continue
            }
            val farbe = if (punkt.warnend) warnfarbe else farben.schrift
            DropdownMenuItem(
                text = { Schriftzug(punkt.text, farbe = farbe, zeilen = 2) },
                onClick = {
                    schliessen()
                    punkt.tue()
                },
                leadingIcon = punkt.symbol?.let { { Icon(it, null, tint = farbe) } },
            )
        }
    }
}

val warnfarbe: Color @Composable get() = if (farben.dunkel) Color(0xFFFF6961) else Color(0xFFD70015)

/** Tippen führt [tue] aus, langes Drücken öffnet das Menü mit [punkte]. */
@Composable
fun MitMenue(
    punkte: (() -> Menuepunkte)?,
    modifier: Modifier = Modifier,
    aktiv: Boolean = true,
    tue: () -> Unit,
    inhalt: @Composable () -> Unit,
) {
    var offen by remember { mutableStateOf(false) }
    val puls = LocalHapticFeedback.current
    Box(
        modifier.combinedClickable(
            role = Role.Button,
            onLongClickLabel = if (punkte != null) "Menü öffnen" else null,
            onLongClick = punkte?.let {
                {
                    puls.performHapticFeedback(HapticFeedbackType.LongPress)
                    offen = true
                }
            },
            onClick = { if (aktiv) tue() },
        ),
    ) {
        inhalt()
        if (punkte != null) Menue(offen, { offen = false }, punkte)
    }
}

/** Was ein Wisch auslöst; TalkBack bietet es als Aktion an. */
class Wischaktion(val name: String, val symbol: ImageVector, val farbe: Color, val schrift: Color = Color.White, val tue: () -> Unit)

/** Eine Zeile, die sich nach rechts ([rechts]) und links ([links]) wischen lässt. */
@Composable
fun Wischzeile(rechts: Wischaktion?, links: Wischaktion?, modifier: Modifier = Modifier, inhalt: @Composable () -> Unit) {
    var versatz by remember { mutableFloatStateOf(0f) }
    var gegriffen by remember { mutableStateOf(false) }
    var breite by remember { mutableIntStateOf(1) }
    val jetztRechts by rememberUpdatedState(rechts)
    val jetztLinks by rememberUpdatedState(links)
    val puls = LocalHapticFeedback.current
    Box(
        modifier.fillMaxWidth().onSizeChanged { breite = it.width }
            .semantics { customActions = listOfNotNull(rechts, links).map { CustomAccessibilityAction(it.name) { it.tue(); true } } },
    ) {
        val aktion = if (versatz > 0) rechts else if (versatz < 0) links else null
        if (aktion != null) {
            Row(
                Modifier.matchParentSize().background(aktion.farbe).padding(horizontal = 20.dp),
                horizontalArrangement = if (versatz > 0) Arrangement.Start else Arrangement.End,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Icon(aktion.symbol, null, tint = aktion.schrift)
                Spacer(Modifier.width(8.dp))
                Schriftzug(aktion.name, stil = Schrift.klein, farbe = aktion.schrift, gewicht = FontWeight.SemiBold)
            }
        }
        Box(
            Modifier.offset { IntOffset(versatz.roundToInt(), 0) }.background(farben.hintergrund).draggable(
                rememberDraggableState { weg ->
                    val grenze = breite * 0.6f
                    versatz = (versatz + weg).coerceIn(if (jetztLinks == null) 0f else -grenze, if (jetztRechts == null) 0f else grenze)
                },
                Orientation.Horizontal,
                onDragStarted = { gegriffen = true },
                onDragStopped = {
                    gegriffen = false
                    if (abs(versatz) > breite * 0.28f) {
                        puls.performHapticFeedback(HapticFeedbackType.LongPress)
                        (if (versatz > 0) jetztRechts else jetztLinks)?.tue?.invoke()
                    }
                    animate(versatz, 0f) { wert, _ -> if (!gegriffen) versatz = wert }
                },
            ),
        ) { inhalt() }
    }
}

// Sterne

/** Fünf Sterne; ein Tipp auf die linke Hälfte setzt einen halben. */
@Composable
fun Sterneleiste(sterne: Sterne?, modifier: Modifier = Modifier, groesse: Dp = 24.dp, setze: (Sterne?) -> Unit) {
    val jetzt by rememberUpdatedState(sterne)
    val setzen by rememberUpdatedState(setze)
    val breite = maxOf(groesse + 10.dp, 34.dp)
    Row(
        modifier.pointerInput(Unit) {
            awaitEachGesture {
                val unten = awaitFirstDown()
                val hoch = waitForUpOrCancellation() ?: return@awaitEachGesture
                hoch.consume()
                val haelfte = (unten.position.x / (size.width / 10f)).toInt().coerceIn(0, 9)
                setzen(Sterne.nachTipp(haelfte / 2 + 1, haelfte % 2 == 1, jetzt))
            }
        }.semantics {
            contentDescription = "Sterne"
            stateDescription = sterne?.let { "${it.text} von 5" } ?: "keine"
            progressBarRangeInfo = ProgressBarRangeInfo((sterne?.halbe ?: 0).toFloat(), 0f..10f, 9)
            setProgress("Sterne setzen") { setze(Sterne.ausHalben(it.roundToInt())); true }
        },
    ) {
        for (stern in 1..5) {
            val halbe = ((sterne?.halbe ?: 0) - (stern - 1) * 2).coerceIn(0, 2)
            val symbol = when (halbe) {
                2 -> Icons.Rounded.Star
                1 -> Icons.AutoMirrored.Rounded.StarHalf
                else -> Icons.Rounded.StarBorder
            }
            Box(Modifier.size(breite, 44.dp), contentAlignment = Alignment.Center) {
                Icon(symbol, null, Modifier.size(groesse), tint = if (halbe > 0) farben.akzent else farben.zweitschrift)
            }
        }
    }
}

val Sterne.kurz: String get() = "★ $text"

// Balken

/** Ein Balken zum Ziehen und Antippen. [gezogen] meldet die Stelle unter dem Finger, null danach. */
@Composable
fun Ziehbalken(stelle: Double, dauer: Double, farbe: Color, name: String, ansage: String, gezogen: (Double?) -> Unit, spule: (Double) -> Unit) {
    val spulen by rememberUpdatedState(spule)
    val melden by rememberUpdatedState(gezogen)
    var zieht by remember { mutableStateOf(false) }
    val anteil = if (dauer > 0) (stelle / dauer).coerceIn(0.0, 1.0).toFloat() else 0f
    val knopf = if (zieht) 20.dp else 14.dp
    BoxWithConstraints(
        Modifier.fillMaxWidth().height(44.dp)
            .pointerInput(dauer) {
                awaitEachGesture {
                    val unten = awaitFirstDown()
                    unten.consume()
                    fun wert(x: Float) = (x / size.width).coerceIn(0f, 1f) * dauer
                    var letzte = wert(unten.position.x)
                    zieht = true
                    try {
                        melden(letzte)
                        val losgelassen = horizontalDrag(unten.id) {
                            it.consume()
                            letzte = wert(it.position.x)
                            melden(letzte)
                        }
                        if (losgelassen) spulen(letzte)
                    } finally {
                        // Auch wenn der Titel mitten im Ziehen wechselt.
                        zieht = false
                        melden(null)
                    }
                }
            }
            .semantics {
                contentDescription = name
                stateDescription = ansage
                progressBarRangeInfo = ProgressBarRangeInfo(anteil, 0f..1f)
                setProgress("Stelle wählen") { spule(it.coerceIn(0f, 1f) * dauer); true }
            },
        contentAlignment = Alignment.CenterStart,
    ) {
        Fortschritt(anteil, 4.dp, farbe)
        Box(Modifier.offset(x = maxWidth * anteil - knopf / 2).size(knopf).clip(CircleShape).background(farbe))
    }
}

@Composable
fun Fortschritt(anteil: Float, hoehe: Dp, farbe: Color, modifier: Modifier = Modifier) {
    Box(modifier.fillMaxWidth().height(hoehe).clip(CircleShape).background(farben.fuellung)) {
        Box(Modifier.fillMaxHeight().fillMaxWidth(anteil.coerceIn(0f, 1f)).background(farbe))
    }
}

/** Links die gespielte Zeit, rechts der Rest. */
@Composable
fun Zeitzeile(links: String, rechts: String) {
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
        Schriftzug(links, stil = Schrift.winzig.ziffern, farbe = farben.zweitschrift)
        Schriftzug(rechts, stil = Schrift.winzig.ziffern, farbe = farben.zweitschrift)
    }
}

// Bild einer eigenen Playlist

private val playlistfarben = listOf(0xFF5C6B57, 0xFF4A5461, 0xFF8C7A6B, 0xFF6B5C78, 0xFF4F6E73, 0xFF806154).map { Color(it) }

@Composable
fun Playlistbild(zustand: Zustand, playlist: Playlist, groesse: Dp) {
    val kante = with(LocalDensity.current) { groesse.roundToPx() }
    val kennung = "playlist:${playlist.id}"
    val vorhanden = zustand.daten.hatCover(playlist)
    // Beim Ersetzen bleibt „vorhanden“ gleich; der geleerte Bildspeicher zeigt, dass neu zu laden ist.
    val stand = zustand.bilder.stand
    val bild by produceState(zustand.bilder.vorhanden(kennung, kante), vorhanden, stand) {
        value = if (vorhanden) zustand.bilder.lade(kennung, kante) { zustand.daten.cover(playlist) } else null
    }
    Box(
        Modifier.size(groesse).clip(RoundedCornerShape(if (groesse > 80.dp) 8.dp else 6.dp))
            .background(playlistfarben[playlist.id.hashCode().mod(playlistfarben.size)]),
        contentAlignment = Alignment.Center,
    ) {
        val da = bild
        if (da != null) Image(remember(da) { da.asImageBitmap() }, null, Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
        else Icon(Symbole.alsNaechstes, null, Modifier.size(groesse * 0.45f), tint = Color.White.copy(alpha = 0.85f))
    }
}
