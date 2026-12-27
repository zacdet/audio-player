package io.github.zacdet.audioplayer.ui

import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.gestures.scrollBy
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.compose.ui.zIndex

/**
 * Zeilen einer Liste am Griff verschieben. Während des Ziehens gilt die Reihenfolge hier, beim Loslassen meldet
 * [fertig] die neue. Zeilen brauchen als Schlüssel dieselbe Kennung, die sie hier haben.
 */
@Stable
class Umordner(private val liste: LazyListState, private val fertig: (List<String>) -> Unit) {
    private var folge by mutableStateOf<List<String>?>(null)
    var gezogen by mutableStateOf<String?>(null)
        private set
    private var versatz by mutableFloatStateOf(0f)

    /** Nach einem Tausch gilt die alte Lage, bis die Liste neu gelegt ist. */
    private var alteLage: Int? = null

    fun <T> geordnet(zeilen: List<T>, kennung: (T) -> String): List<T> {
        val jetzt = folge ?: return zeilen
        val nachKennung = zeilen.associateBy(kennung)
        return jetzt.mapNotNull { nachKennung[it] }
    }

    fun versatzVon(kennung: String): Float = if (kennung == gezogen) versatz else 0f

    internal fun beginne(kennung: String, alle: List<String>) {
        folge = alle
        gezogen = kennung
        versatz = 0f
        alteLage = null
    }

    internal fun bewege(weg: Float) {
        val kennung = gezogen ?: return
        val jetzt = folge ?: return
        versatz += weg
        val sichtbar = liste.layoutInfo.visibleItemsInfo
        val zeile = sichtbar.firstOrNull { it.key == kennung } ?: return
        if (zeile.offset == alteLage) return
        alteLage = null
        val mitte = zeile.offset + versatz + zeile.size / 2f
        val ziel = sichtbar.firstOrNull { it.key != kennung && it.key in jetzt && mitte >= it.offset && mitte < it.offset + it.size } ?: return
        val von = jetzt.indexOf(kennung)
        val nach = jetzt.indexOf(ziel.key)
        val neueLage = if (nach > von) ziel.offset + ziel.size - zeile.size else ziel.offset
        // Sonst folgt die Liste der obersten Zeile, wenn gerade die wandert.
        if (minOf(zeile.index, ziel.index) <= liste.firstVisibleItemIndex) {
            liste.requestScrollToItem(liste.firstVisibleItemIndex, liste.firstVisibleItemScrollOffset)
        }
        alteLage = zeile.offset
        versatz += zeile.offset - neueLage
        folge = jetzt.toMutableList().apply { add(nach, removeAt(von)) }
    }

    internal fun beende() {
        folge?.let(fertig)
        folge = null
        gezogen = null
        versatz = 0f
    }

    internal fun verschiebe(kennung: String, alle: List<String>, um: Int) {
        val von = alle.indexOf(kennung)
        val nach = von + um
        if (von >= 0 && nach in alle.indices) fertig(alle.toMutableList().apply { add(nach, removeAt(von)) })
    }

    /** Am Rand der Liste rollt sie weiter. */
    internal suspend fun rolleAmRand() {
        val kennung = gezogen ?: return
        while (true) {
            withFrameNanos { }
            val lage = liste.layoutInfo
            val zeile = lage.visibleItemsInfo.firstOrNull { it.key == kennung } ?: continue
            val oben = zeile.offset + versatz - lage.viewportStartOffset
            val unten = zeile.offset + versatz + zeile.size - (lage.viewportEndOffset - lage.afterContentPadding)
            val weg = if (oben < 0) maxOf(oben / 6, -24f) else if (unten > 0) minOf(unten / 6, 24f) else continue
            bewege(liste.scrollBy(weg))
        }
    }
}

@Composable
fun rememberUmordner(liste: LazyListState, fertig: (List<String>) -> Unit): Umordner {
    val jetzt by rememberUpdatedState(fertig)
    val umordner = remember(liste) { Umordner(liste) { jetzt(it) } }
    LaunchedEffect(umordner.gezogen) { umordner.rolleAmRand() }
    return umordner
}

/** Für die ganze Zeile: Sie folgt dem Finger und liegt über den anderen. */
fun Modifier.umordenbar(umordner: Umordner, kennung: String): Modifier =
    zIndex(if (umordner.gezogen == kennung) 1f else 0f).graphicsLayer {
        translationY = umordner.versatzVon(kennung)
        shadowElevation = if (umordner.gezogen == kennung) 8.dp.toPx() else 0f
    }

@Composable
fun Griff(umordner: Umordner, kennung: String, name: String, alle: List<String>) {
    val jetzt by rememberUpdatedState(alle)
    val puls = LocalHapticFeedback.current
    Box(
        Modifier.size(48.dp)
            .pointerInput(kennung) {
                detectDragGestures(
                    onDragStart = {
                        puls.performHapticFeedback(HapticFeedbackType.LongPress)
                        umordner.beginne(kennung, jetzt)
                    },
                    onDragEnd = umordner::beende,
                    onDragCancel = umordner::beende,
                ) { aenderung, weg ->
                    aenderung.consume()
                    umordner.bewege(weg.y)
                }
            }
            .semantics {
                contentDescription = "$name verschieben"
                customActions = listOf(
                    CustomAccessibilityAction("Nach oben") { umordner.verschiebe(kennung, jetzt, -1); true },
                    CustomAccessibilityAction("Nach unten") { umordner.verschiebe(kennung, jetzt, 1); true },
                )
            },
        contentAlignment = Alignment.Center,
    ) { Icon(Symbole.griff, null, tint = farben.zweitschrift) }
}
