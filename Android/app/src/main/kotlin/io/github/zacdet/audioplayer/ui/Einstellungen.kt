package io.github.zacdet.audioplayer.ui

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.drag
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Slider
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.setProgress
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import io.github.zacdet.audioplayer.Zustand
import io.github.zacdet.audioplayer.kern.Akzentfarbe
import io.github.zacdet.audioplayer.kern.Akzentvorschlag
import io.github.zacdet.audioplayer.kern.Bibliotheksdaten
import io.github.zacdet.audioplayer.kern.Erscheinungsbild
import io.github.zacdet.audioplayer.kern.Farbwert
import io.github.zacdet.audioplayer.kern.M3uImport
import io.github.zacdet.audioplayer.kern.importiereM3u
import io.github.zacdet.audioplayer.titelzahl
import io.github.zacdet.audioplayer.ui.Schrift.ziffern
import kotlin.math.roundToInt
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

@Composable
fun Einstellungen(ansicht: Ansicht, ordnerWaehlen: () -> Unit) {
    val z = ansicht.zustand
    var farbwahlOffen by remember { mutableStateOf(false) }
    Column(Modifier.fillMaxSize().background(farben.hintergrund).statusBarsPadding()) {
        Box(Modifier.fillMaxWidth().height(56.dp).padding(horizontal = 8.dp), Alignment.Center) {
            Schriftzug("Einstellungen", Modifier.semantics { heading() }, gewicht = FontWeight.SemiBold)
            Box(Modifier.align(Alignment.CenterEnd)) { Textknopf("Fertig") { ansicht.einstellungenOffen = false } }
        }
        Column(
            Modifier.weight(1f).verticalScroll(rememberScrollState()).imePadding().navigationBarsPadding().padding(horizontal = 16.dp).padding(bottom = 24.dp),
        ) {
            Gruppe("Darstellung") {
                Column(Modifier.padding(vertical = 14.dp), Arrangement.spacedBy(10.dp)) {
                    val bild = z.daten.darstellung.erscheinungsbild
                    Schriftzug("Erscheinungsbild")
                    Umschalter(Erscheinungsbild.entries, bild, name = { it.bezeichnung }) { z.daten.setze(it) }
                    Schriftzug(bild.hinweis, stil = Schrift.fuss, farbe = farben.zweitschrift, zeilen = 2)
                }
                Linie()
                Akzentwahl(z) { farbwahlOffen = true }
            }
            Gruppe("Vorschau") { Vorschau() }
            Gruppe(null, "Knöpfe oben und im Mini-Player sitzen links, gut mit dem linken Daumen erreichbar.") {
                Row(
                    Modifier.fillMaxWidth().toggleable(z.linkshaender, role = Role.Switch) { z.linkshaender = it }.defaultMinSize(minHeight = 56.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Schriftzug("Linkshänder", Modifier.weight(1f))
                    Switch(z.linkshaender, null)
                }
            }
            Gruppe("Musik", "Nicht zwischen direkt aufeinanderfolgenden Titeln eines Albums und nie bei Hörbüchern.") { Ueberblenden(z) }
            Bibliothek(z, ordnerWaehlen)
        }
    }
    if (farbwahlOffen) Unterblatt({ farbwahlOffen = false }) {
        Farbwaehler(z.daten.darstellung.akzentfarbe.farbwert) { z.daten.setze(Akzentfarbe.Eigene(it)) }
    }
}

@Composable
private fun Gruppe(kopf: String?, fuss: String? = null, inhalt: @Composable ColumnScope.() -> Unit) {
    if (kopf != null) Listenkopf(kopf, Modifier.padding(start = 16.dp, top = 22.dp, bottom = 7.dp)) else Box(Modifier.height(22.dp))
    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).background(farben.karte).padding(horizontal = 16.dp), content = inhalt)
    if (fuss != null) Schriftzug(fuss, Modifier.padding(start = 16.dp, end = 16.dp, top = 7.dp), Schrift.fuss, farben.zweitschrift, zeilen = 5)
}

/** Eine Zeile zum Antippen. */
@Composable
private fun Knopfzeile(text: String, unterzeile: String? = null, laeuft: Boolean = false, tue: () -> Unit) = Row(
    Modifier.fillMaxWidth().then(if (laeuft) Modifier else Modifier.antippbar(null, tue)).defaultMinSize(minHeight = 56.dp).padding(vertical = 8.dp),
    verticalAlignment = Alignment.CenterVertically,
) {
    Column(Modifier.weight(1f)) {
        Schriftzug(text, zeilen = 2)
        if (unterzeile != null) Schriftzug(unterzeile, stil = Schrift.fuss, farbe = farben.zweitschrift, zeilen = 2)
    }
    if (laeuft) CircularProgressIndicator(Modifier.size(22.dp), color = farben.akzent, strokeWidth = 2.5.dp) else Pfeil()
}

@Composable
private fun Akzentwahl(z: Zustand, eigene: () -> Unit) {
    val gewaehlt = z.daten.darstellung.akzentfarbe
    val dunkel = farben.dunkel
    Column(Modifier.padding(vertical = 14.dp), Arrangement.spacedBy(10.dp)) {
        Schriftzug("Akzentfarbe")
        Row(Modifier.fillMaxWidth()) {
            for (vorschlag in Akzentvorschlag.entries) {
                val farbe = Akzentfarbe.Vorschlag(vorschlag)
                Farbkreis(gewaehlt == farbe, farbe.farbwert(dunkel).farbe, vorschlag.bezeichnung, { z.daten.setze(farbe) }) {
                    Box(Modifier.fillMaxSize().background(farbe.farbwert(dunkel).farbe, CircleShape))
                }
            }
            val wert = gewaehlt.farbwert(dunkel)
            Farbkreis(gewaehlt.istEigene, wert.farbe, "Eigene Farbe wählen", eigene) {
                Box(Modifier.fillMaxSize().background(Brush.sweepGradient(regenbogen), CircleShape), Alignment.Center) {
                    Box(Modifier.size(22.dp).background(if (gewaehlt.istEigene) wert.farbe else farben.karte, CircleShape), Alignment.Center) {
                        Icon(Symbole.plus, null, Modifier.size(16.dp), tint = if (gewaehlt.istEigene) wert.schrift else farben.schrift)
                    }
                }
            }
        }
        Schriftzug(
            when (gewaehlt) {
                is Akzentfarbe.Vorschlag -> "Gewählt: ${gewaehlt.vorschlag.bezeichnung} · „+“ für eine eigene Farbe"
                is Akzentfarbe.Eigene -> "Eigene Farbe aus dem Farbwähler"
            },
            stil = Schrift.fuss, farbe = farben.zweitschrift, zeilen = 2,
        )
    }
}

private val regenbogen = List(7) { Color.hsv(it * 60f % 360, 1f, 1f) }

@Composable
private fun RowScope.Farbkreis(an: Boolean, rand: Color, name: String, tue: () -> Unit, inhalt: @Composable () -> Unit) = Box(
    Modifier.weight(1f).height(48.dp).auswahl(an, Role.RadioButton, tue).semantics { contentDescription = name }, Alignment.Center,
) {
    Box(Modifier.size(38.dp).then(if (an) Modifier.border(2.dp, rand, CircleShape) else Modifier).padding(4.dp)) { inhalt() }
}

@Composable
private fun Vorschau() = Row(
    Modifier.fillMaxWidth().padding(vertical = 14.dp).clearAndSetSemantics { contentDescription = "Vorschau der Akzentfarbe" },
    Arrangement.spacedBy(16.dp), Alignment.CenterVertically,
) {
    Box(Modifier.size(56.dp).background(farben.akzent, CircleShape), Alignment.Center) {
        Icon(Symbole.abspielen, null, Modifier.size(32.dp), tint = farben.aufAkzent)
    }
    Column(Modifier.weight(1f), Arrangement.spacedBy(10.dp)) {
        Fortschritt(0.31f, 3.dp, farben.zweitschrift)
        Fortschritt(0.58f, 4.dp, farben.akzent)
    }
}

@Composable
private fun Ueberblenden(z: Zustand) {
    val sekunden = z.daten.ueberblenden.roundToInt()
    val bereich = Bibliotheksdaten.ueberblendenBereich
    Column(Modifier.padding(vertical = 14.dp)) {
        Row {
            Schriftzug("Überblenden", Modifier.weight(1f))
            Schriftzug(if (sekunden == 0) "Aus" else "$sekunden s", stil = Schrift.normal.ziffern, farbe = farben.zweitschrift)
        }
        Slider(
            sekunden.toFloat(), { if (it.roundToInt() != sekunden) z.steuerung.setzeUeberblenden(it.roundToInt().toDouble()) },
            Modifier.semantics {
                contentDescription = "Überblenden"
                stateDescription = if (sekunden == 0) "Aus" else "$sekunden Sekunden"
            },
            valueRange = bereich.first.toFloat()..bereich.last.toFloat(), steps = bereich.last - bereich.first - 1,
        )
    }
}

@Composable
private fun Bibliothek(z: Zustand, ordnerWaehlen: () -> Unit) {
    val ablauf = rememberCoroutineScope()
    var importiert by remember { mutableStateOf<M3uImport?>(null) }
    var fehler by remember { mutableStateOf<String?>(null) }
    var liest by remember { mutableStateOf(false) }
    var eingelesen by remember { mutableStateOf<String?>(null) }
    val dateiwahl = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri == null) return@rememberLauncherForActivityResult
        importiert = null
        fehler = null
        ablauf.launch {
            val name = withContext(Dispatchers.IO) { z.anzeigename(uri) }
            val inhalt = z.bytes(uri)
            when {
                !Regex("""\.m3u8?$""", RegexOption.IGNORE_CASE).containsMatchIn(name) -> fehler = "„$name“ ist keine .m3u-Datei."
                inhalt == null -> fehler = "Die Datei konnte nicht gelesen werden."
                else -> importiert = z.daten.importiereM3u(name, inhalt, z.aktuelleMusik().titel)
            }
        }
    }
    Gruppe("Bibliothek") {
        Knopfzeile("Playlist aus .m3u importieren") { dateiwahl.launch(arrayOf("*/*")) }
        Linie()
        Knopfzeile("Bibliothek neu einlesen", eingelesen.takeIf { !liest }, liest) {
            liest = true
            ablauf.launch {
                eingelesen = z.allesNeuEinlesen()
                liest = false
            }
        }
        Linie()
        Knopfzeile("Ordner", z.ordnername?.let { "„$it“ mit „Musik“ und „Hörbücher“ · tippen zum Ändern" }, tue = ordnerWaehlen)
    }
    fehler?.let { Schriftzug(it, Modifier.padding(16.dp), Schrift.klein, farben.zweitschrift, zeilen = 4) }
    importiert?.let { ergebnis ->
        Gruppe("Import") {
            Row(Modifier.padding(vertical = 12.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
                Icon(Symbole.haken, null, tint = farben.akzent)
                Column {
                    Schriftzug("„${ergebnis.playlist.name}“ angelegt", zeilen = 2)
                    Schriftzug("${titelzahl(ergebnis.playlist.eintraege.size)} gefunden", stil = Schrift.fuss, farbe = farben.zweitschrift)
                }
            }
        }
        if (ergebnis.nichtGefunden.isNotEmpty()) Gruppe(
            "Nicht gefunden (${ergebnis.nichtGefunden.size})", "Diese Einträge fehlen in „Musik“. Lege die Dateien dorthin und importiere die .m3u erneut.",
        ) {
            for (zeile in ergebnis.nichtGefunden.take(200)) {
                Schriftzug(zeile, Modifier.padding(vertical = 6.dp), Schrift.fuss.copy(fontFamily = FontFamily.Monospace), farben.zweitschrift, zeilen = 2)
            }
        }
    }
}

// Farbwähler

/** Sättigung und Helligkeit in der Fläche, darunter der Farbton, dazu der Hexwert. */
@Composable
private fun Farbwaehler(anfang: Farbwert, gewaehlt: (Farbwert) -> Unit) {
    val hsv = remember { FloatArray(3).also { android.graphics.Color.RGBToHSV(anfang.rot, anfang.gruen, anfang.blau, it) } }
    var ton by remember { mutableFloatStateOf(hsv[0]) }
    var saettigung by remember { mutableFloatStateOf(hsv[1]) }
    var helligkeit by remember { mutableFloatStateOf(hsv[2]) }
    var hex by remember { mutableStateOf(anfang.hex) }
    fun waehle() {
        val farbe = Color.hsv(ton, saettigung, helligkeit)
        val wert = Farbwert.ausAnteilen(farbe.red.toDouble(), farbe.green.toDouble(), farbe.blue.toDouble())
        hex = wert.hex
        gewaehlt(wert)
    }
    Column(Modifier.padding(horizontal = 24.dp).padding(bottom = 28.dp).imePadding(), Arrangement.spacedBy(18.dp)) {
        Schriftzug("Eigene Farbe", Modifier.semantics { heading() }, Schrift.titel3, gewicht = FontWeight.Bold)
        Ziehflaeche(Modifier.height(200.dp).semantics { contentDescription = "Sättigung und Helligkeit" }, { x, y ->
            saettigung = x
            helligkeit = 1 - y
            waehle()
        }) {
            Canvas(Modifier.fillMaxSize()) {
                drawRect(Brush.horizontalGradient(listOf(Color.White, Color.hsv(ton, 1f, 1f))))
                drawRect(Brush.verticalGradient(listOf(Color.Transparent, Color.Black)))
                val stelle = Offset(size.width * saettigung, size.height * (1 - helligkeit))
                drawCircle(Color.Black.copy(alpha = 0.5f), 13.dp.toPx(), stelle, style = Stroke(1.dp.toPx()))
                drawCircle(Color.White, 11.dp.toPx(), stelle, style = Stroke(3.dp.toPx()))
            }
        }
        Ziehflaeche(
            Modifier.height(44.dp).semantics {
                contentDescription = "Farbton"
                progressBarRangeInfo = ProgressBarRangeInfo(ton, 0f..359f)
                setProgress { ton = it.coerceIn(0f, 359f); waehle(); true }
            },
            { x, _ -> ton = x * 359; waehle() },
        ) {
            Canvas(Modifier.fillMaxSize()) {
                drawRect(Brush.horizontalGradient(regenbogen.dropLast(1) + Color.hsv(359f, 1f, 1f)))
                val stelle = Offset(size.width * ton / 359, size.height / 2)
                drawCircle(Color.Black.copy(alpha = 0.5f), 15.dp.toPx(), stelle, style = Stroke(1.dp.toPx()))
                drawCircle(Color.White, 13.dp.toPx(), stelle, style = Stroke(3.dp.toPx()))
            }
        }
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(16.dp)) {
            Box(Modifier.size(52.dp).background(Color.hsv(ton, saettigung, helligkeit), CircleShape).border(1.dp, farben.linie, CircleShape))
            OutlinedTextField(
                hex,
                { neu ->
                    hex = neu.take(7)
                    Farbwert.ausHex(hex)?.let {
                        android.graphics.Color.RGBToHSV(it.rot, it.gruen, it.blau, hsv)
                        ton = hsv[0]
                        saettigung = hsv[1]
                        helligkeit = hsv[2]
                        gewaehlt(it)
                    }
                },
                Modifier.weight(1f), label = { Text("Hexwert") }, singleLine = true,
                keyboardOptions = KeyboardOptions(KeyboardCapitalization.Characters, autoCorrectEnabled = false, keyboardType = KeyboardType.Ascii),
            )
        }
    }
}

/** Meldet die Stelle unter dem Finger als Anteile 0…1. */
@Composable
private fun Ziehflaeche(modifier: Modifier, gezogen: (Float, Float) -> Unit, inhalt: @Composable () -> Unit) {
    val melden by rememberUpdatedState(gezogen)
    Box(
        modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).pointerInput(Unit) {
            fun melde(stelle: Offset) = melden((stelle.x / size.width).coerceIn(0f, 1f), (stelle.y / size.height).coerceIn(0f, 1f))
            awaitEachGesture {
                val unten = awaitFirstDown()
                unten.consume()
                melde(unten.position)
                drag(unten.id) {
                    it.consume()
                    melde(it.position)
                }
            }
        },
    ) { inhalt() }
}
