package io.github.zacdet.audioplayer.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import io.github.zacdet.audioplayer.Coverquelle
import io.github.zacdet.audioplayer.Zeitangabe
import io.github.zacdet.audioplayer.Zustand
import io.github.zacdet.audioplayer.kern.Abspielsteuerung
import io.github.zacdet.audioplayer.kern.Buch
import io.github.zacdet.audioplayer.kern.Kapitelstand
import io.github.zacdet.audioplayer.kern.Titel
import io.github.zacdet.audioplayer.ui.Schrift.ziffern

/** Ein Blatt, das sich von unten hereinschiebt. */
@Composable
fun Unterblatt(schliessen: () -> Unit, inhalt: @Composable ColumnScope.() -> Unit) = ModalBottomSheet(
    schliessen, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
    containerColor = farben.hintergrund, contentColor = farben.schrift, content = inhalt,
)

// Als Nächstes

@Composable
fun AlsNaechstes(ansicht: Ansicht) {
    val z = ansicht.zustand
    val steuerung = z.steuerung
    val schlange = steuerung.warteschlange
    val liste = rememberLazyListState()
    val umordner = rememberUmordner(liste) { neu ->
        val alt = schlange.map { it.id }
        // Genau ein Eintrag ist gewandert: zwischen der ersten und der letzten Stelle, die sich unterscheiden.
        val erste = alt.indices.firstOrNull { alt[it] != neu.getOrNull(it) }
        if (erste != null) {
            val letzte = alt.indices.last { alt[it] != neu.getOrNull(it) }
            if (neu[erste] == alt[letzte]) steuerung.verschiebeInWarteschlange(setOf(letzte), erste)
            else steuerung.verschiebeInWarteschlange(setOf(erste), letzte + 1)
        }
    }
    LazyColumn(Modifier.fillMaxHeight(0.92f), liste, PaddingValues(start = Rand, end = Rand, bottom = 32.dp)) {
        steuerung.titel?.let { titel ->
            item(key = "jetzt") { Titelangabe(z, titel, "${titel.kuenstler} · ${if (steuerung.spielt) "läuft" else "pausiert"}", Modifier.padding(bottom = 8.dp)) }
        }
        item(key = "kopf") {
            Row(Modifier.fillMaxWidth().height(52.dp), verticalAlignment = Alignment.CenterVertically) {
                Schriftzug("Als Nächstes", Modifier.weight(1f).semantics { heading() }, gewicht = FontWeight.SemiBold)
                if (schlange.isNotEmpty()) Textknopf("Leeren") { steuerung.leereWarteschlange() }
            }
            if (schlange.isEmpty()) {
                Schriftzug("Wische einen Titel in einer Liste nach rechts, um ihn hier anzuhängen.", stil = Schrift.fuss, farbe = farben.zweitschrift, zeilen = 4)
            }
        }
        items(umordner.geordnet(schlange) { it.id }, key = { it.id }) { eintrag ->
            Row(Modifier.umordenbar(umordner, eintrag.id).background(farben.hintergrund), verticalAlignment = Alignment.CenterVertically) {
                Titelangabe(z, eintrag.titel, eintrag.titel.kuenstler, Modifier.weight(1f))
                Griff(umordner, eintrag.id, eintrag.titel.name, schlange.map { it.id })
            }
        }
        val danach = steuerung.danach
        if (danach.isNotEmpty()) {
            item(key = "danach") {
                val einAlbum = steuerung.folge.distinctBy { it.album }.size == 1
                Listenkopf(if (einAlbum) "Danach aus dem Album" else "Danach", Modifier.padding(top = 22.dp, bottom = 6.dp))
            }
            itemsIndexed(danach, key = { stelle, _ -> "danach:$stelle" }) { _, titel -> Titelangabe(z, titel, titel.kuenstler, Modifier.alpha(0.6f)) }
        }
    }
}

@Composable
private fun Titelangabe(z: Zustand, titel: Titel, unterzeile: String, modifier: Modifier = Modifier) {
    Row(modifier.fillMaxWidth().padding(vertical = 6.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
        Cover(z, Coverquelle.VonTitel(titel), Modifier.size(44.dp))
        Column(Modifier.weight(1f)) {
            Laufschrift(titel.name)
            Schriftzug(unterzeile, stil = Schrift.fuss, farbe = farben.zweitschrift)
        }
    }
}

// Kapitel und Lesezeichen

enum class Kapitelreiter(val text: String) { KAPITEL("Kapitel"), LESEZEICHEN("Lesezeichen") }

@Composable
fun ColumnScope.Kapitelblatt(ansicht: Ansicht, anfang: Kapitelreiter) {
    val buch = ansicht.zustand.steuerung.buch ?: return
    var reiter by remember { mutableStateOf(anfang) }
    Umschalter(Kapitelreiter.entries, reiter, Modifier.padding(horizontal = Rand).padding(bottom = 6.dp), { it.text }) { reiter = it }
    Box(Modifier.fillMaxHeight(0.92f)) {
        when (reiter) {
            Kapitelreiter.KAPITEL -> Kapitelliste(ansicht, buch)
            Kapitelreiter.LESEZEICHEN -> Lesezeichenliste(ansicht, buch)
        }
    }
}

@Composable
private fun Kapitelliste(ansicht: Ansicht, buch: Buch) {
    val z = ansicht.zustand
    val staende = buch.kapitelstaende(z.laufend.position)
    val liste = rememberLazyListState(((z.steuerung.kapitelnummer ?: 1) - 4).coerceAtLeast(0))
    LazyColumn(Modifier.fillMaxWidth(), liste, PaddingValues(bottom = 32.dp)) {
        itemsIndexed(buch.kapitel) { index, kapitel ->
            val stand = staende[index]
            Column(
                Modifier.auswahl(stand == Kapitelstand.AKTUELL) {
                    z.steuerung.spulen(kapitel.beginn)
                    ansicht.blatt = null
                }.semantics { if (stand == Kapitelstand.GEHOERT) stateDescription = "Gehört" }.padding(horizontal = Rand),
            ) {
                Row(
                    Modifier.fillMaxWidth().defaultMinSize(minHeight = 50.dp).padding(vertical = 8.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically,
                ) {
                    Schriftzug("${index + 1}", Modifier.defaultMinSize(minWidth = 26.dp), Schrift.fuss.ziffern, farben.zweitschrift, FontWeight.SemiBold)
                    Schriftzug(
                        kapitel.name, Modifier.weight(1f), zeilen = 3,
                        farbe = when (stand) {
                            Kapitelstand.GEHOERT -> farben.zweitschrift
                            Kapitelstand.AKTUELL -> farben.akzent
                            Kapitelstand.SPAETER -> farben.schrift
                        },
                        gewicht = when (stand) {
                            Kapitelstand.GEHOERT -> FontWeight.Normal
                            Kapitelstand.AKTUELL -> FontWeight.Bold
                            Kapitelstand.SPAETER -> FontWeight.Medium
                        },
                    )
                    Schriftzug(Zeitangabe.uhr(kapitel.dauer), stil = Schrift.fuss.ziffern, farbe = farben.zweitschrift)
                }
                Linie()
            }
        }
    }
}

@Composable
private fun Lesezeichenliste(ansicht: Ansicht, buch: Buch) {
    val z = ansicht.zustand
    val lesezeichen = z.daten.lesezeichen(buch)
    LazyColumn(Modifier.fillMaxWidth(), contentPadding = PaddingValues(bottom = 32.dp)) {
        if (lesezeichen.isEmpty()) item {
            Listenhinweis("Noch keine Lesezeichen. Setze eines im Player oder hier an der aktuellen Stelle.")
        }
        items(lesezeichen, key = { it.id }) { zeichen ->
            Wischzeile(null, Wischaktion("Löschen", Symbole.loeschen, warnfarbe) { z.daten.loesche(zeichen, buch) }) {
                Column(
                    Modifier.antippbar("An diese Stelle springen") {
                        z.steuerung.spulen(zeichen.position)
                        ansicht.blatt = null
                    }.padding(horizontal = Rand),
                ) {
                    Row(Modifier.fillMaxWidth().padding(top = 10.dp), verticalAlignment = Alignment.CenterVertically) {
                        Schriftzug(Zeitangabe.stelle(zeichen.position, buch), Modifier.weight(1f), Schrift.normal.ziffern, gewicht = FontWeight.SemiBold)
                        Schriftzug(Zeitangabe.tag(zeichen.erstellt), stil = Schrift.fuss, farbe = farben.zweitschrift)
                    }
                    Schriftzug(zeichen.notiz ?: "Ohne Notiz", Modifier.padding(bottom = 10.dp), Schrift.fuss, farben.zweitschrift, zeilen = 3)
                    Linie()
                }
            }
        }
        item {
            Breitknopf("Lesezeichen an aktueller Stelle", Modifier.padding(horizontal = Rand, vertical = 14.dp)) {
                ansicht.fenster = Fenster.LesezeichenSetzen(buch, z.steuerung.position)
            }
        }
    }
}

// Tempo

@Composable
fun Tempoblatt(z: Zustand) {
    val steuerung = z.steuerung
    val bereich = Abspielsteuerung.tempoBereich
    Column(
        Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(start = 24.dp, end = 24.dp, bottom = 24.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Schriftzug("Tempo", Modifier.semantics { heading() }, gewicht = FontWeight.SemiBold)
        Schriftzug("gilt nur für dieses Buch", stil = Schrift.fuss, farbe = farben.zweitschrift)
        Row(Modifier.fillMaxWidth().padding(top = 22.dp, bottom = 6.dp), Arrangement.SpaceBetween, Alignment.CenterVertically) {
            Rundknopf(vor = false, aktiv = steuerung.tempo > bereich.start) { steuerung.langsamer() }
            Schriftzug(
                Zeitangabe.tempo(steuerung.tempo), Modifier.semantics { contentDescription = "Tempo ${Zeitangabe.tempo(steuerung.tempo)}" },
                Schrift.titel2.copy(fontSize = 44.sp, lineHeight = 54.sp).ziffern, gewicht = FontWeight.Bold,
            )
            Rundknopf(vor = true, aktiv = steuerung.tempo < bereich.endInclusive) { steuerung.schneller() }
        }
        Schriftzug(
            "in Schritten von ${Zeitangabe.tempo(Abspielsteuerung.TEMPO_SCHRITT).dropLast(1)} · " +
                "${Zeitangabe.tempo(bereich.start)} bis ${Zeitangabe.tempo(bereich.endInclusive)}",
            stil = Schrift.winzig, farbe = farben.zweitschrift, zeilen = 2, mittig = true,
        )
        Row(Modifier.fillMaxWidth().padding(top = 22.dp), Arrangement.spacedBy(10.dp)) {
            for (vorschlag in listOf(1.0, 2.0, 3.0)) {
                val an = steuerung.tempo == vorschlag
                Box(
                    Modifier.weight(1f).defaultMinSize(minHeight = 48.dp).clip(RoundedCornerShape(12.dp))
                        .background(if (an) farben.schrift else farben.fuellung).auswahl(an) { steuerung.setzeTempo(vorschlag) },
                    Alignment.Center,
                ) { Schriftzug(Zeitangabe.tempo(vorschlag), farbe = if (an) farben.hintergrund else farben.schrift, gewicht = FontWeight.SemiBold) }
            }
        }
        Schriftzug(
            "Restzeit bei diesem Tempo: ${Zeitangabe.dauer(z.laufend.restzeitBeiTempo)}", Modifier.padding(top = 18.dp),
            Schrift.winzig, farben.zweitschrift, zeilen = 2, mittig = true,
        )
    }
}

@Composable
private fun Rundknopf(vor: Boolean, aktiv: Boolean, tue: () -> Unit) = Box(Modifier.clip(CircleShape).background(farben.fuellung)) {
    Symbolknopf(if (vor) Symbole.plus else Symbole.minus, if (vor) "Schneller" else "Langsamer", flaeche = 56.dp, aktiv = aktiv, tue = tue)
}
