package io.github.zacdet.audioplayer.ui

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.material3.ColorScheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import io.github.zacdet.audioplayer.kern.Akzentfarbe
import io.github.zacdet.audioplayer.kern.Darstellung
import io.github.zacdet.audioplayer.kern.Erscheinungsbild
import io.github.zacdet.audioplayer.kern.Farbwert

/** Die Farben der App, dieselben Rollen wie auf dem iPhone. */
class Farben(
    val dunkel: Boolean,
    val hintergrund: Color,
    /** Karten, Mini-Player und Blätter. */
    val karte: Color,
    val schrift: Color,
    val zweitschrift: Color,
    /** Pfeile und andere Nebensachen. */
    val blass: Color,
    val fuellung: Color,
    val linie: Color,
    val akzent: Color,
    val aufAkzent: Color,
)

private val LocalFarben = staticCompositionLocalOf<Farben> { error("Die Darstellung fehlt.") }

val farben: Farben @Composable get() = LocalFarben.current

val Farbwert.farbe: Color get() = Color(rot, gruen, blau)

/** Schrift, die auf dieser Farbe lesbar ist. */
val Farbwert.schrift: Color get() = if (istHell) Color.Black else Color.White

/** Erscheinungsbild und Akzentfarbe gelten für alles darin. */
@Composable
fun Darstellungsrahmen(darstellung: Darstellung, inhalt: @Composable () -> Unit) {
    val dunkel = istDunkel(darstellung)
    val satz = remember(dunkel, darstellung.akzentfarbe) { farbsatz(dunkel, darstellung.akzentfarbe) }
    CompositionLocalProvider(LocalFarben provides satz) {
        MaterialTheme(colorScheme = material(satz), content = inhalt)
    }
}

@Composable
fun istDunkel(darstellung: Darstellung): Boolean = when (darstellung.erscheinungsbild) {
    Erscheinungsbild.SYSTEM -> isSystemInDarkTheme()
    Erscheinungsbild.HELL -> false
    Erscheinungsbild.DUNKEL -> true
}

private fun farbsatz(dunkel: Boolean, akzent: Akzentfarbe): Farben {
    val wert = akzent.farbwert(dunkel)
    return if (dunkel) Farben(
        true, Color.Black, Color(0xFF1C1C1E), Color.White, Color(0xFFA0A0A8), Color(0xFF636366),
        Color(0xFF39393D), Color(0xFF2C2C2E), wert.farbe, wert.schrift,
    ) else Farben(
        false, Color.White, Color(0xFFF2F2F7), Color.Black, Color(0xFF6C6C72), Color(0xFFB5B5BA),
        Color(0xFFE5E5EA), Color(0xFFE0E0E4), wert.farbe, wert.schrift,
    )
}

/** Für Dialoge, Menüs und Schieberegler von Material. */
private fun material(f: Farben): ColorScheme =
    (if (f.dunkel) darkColorScheme() else lightColorScheme()).copy(
        primary = f.akzent, onPrimary = f.aufAkzent, secondary = f.akzent, onSecondary = f.aufAkzent,
        secondaryContainer = f.schrift, onSecondaryContainer = f.hintergrund,
        background = f.hintergrund, onBackground = f.schrift, surface = f.hintergrund, onSurface = f.schrift,
        onSurfaceVariant = f.zweitschrift, surfaceVariant = f.fuellung, surfaceTint = Color.Transparent,
        surfaceContainerLowest = f.hintergrund, surfaceContainerLow = f.hintergrund, surfaceContainer = f.karte,
        surfaceContainerHigh = f.karte, surfaceContainerHighest = f.fuellung, outline = f.blass, outlineVariant = f.linie,
    )

/** Schriftgrößen wie auf dem iPhone; sie wachsen mit der Einstellung des Handys. */
object Schrift {
    val titel2 = TextStyle(fontSize = 22.sp, lineHeight = 28.sp)
    val titel3 = TextStyle(fontSize = 20.sp, lineHeight = 25.sp)
    val normal = TextStyle(fontSize = 17.sp, lineHeight = 22.sp)
    val klein = TextStyle(fontSize = 15.sp, lineHeight = 20.sp)
    val fuss = TextStyle(fontSize = 13.sp, lineHeight = 18.sp)
    val winzig = TextStyle(fontSize = 12.sp, lineHeight = 16.sp)
    val kopf = TextStyle(fontSize = 11.sp, lineHeight = 14.sp)

    /** Zeiten, die nicht zappeln sollen. */
    val TextStyle.ziffern: TextStyle get() = copy(fontFeatureSettings = "tnum")
}

@Composable
fun Schriftzug(
    text: String,
    modifier: Modifier = Modifier,
    stil: TextStyle = Schrift.normal,
    farbe: Color = farben.schrift,
    gewicht: FontWeight? = null,
    zeilen: Int = 1,
    mittig: Boolean = false,
) = Text(
    text, modifier, color = farbe, style = stil, fontWeight = gewicht, maxLines = zeilen,
    overflow = TextOverflow.Ellipsis, textAlign = if (mittig) TextAlign.Center else null,
)

/** Bei sehr großer Schrift stehen Dinge untereinander statt nebeneinander. */
val grosseSchrift: Boolean @Composable get() = LocalDensity.current.fontScale > 1.4f

@Composable
fun NebenOderUntereinander(
    modifier: Modifier = Modifier,
    abstand: Dp = 10.dp,
    unten: Boolean = false,
    inhalt: @Composable (Modifier) -> Unit,
) {
    if (grosseSchrift) {
        Column(modifier, verticalArrangement = Arrangement.spacedBy(abstand)) { inhalt(Modifier) }
    } else {
        Row(
            modifier, horizontalArrangement = Arrangement.spacedBy(abstand),
            verticalAlignment = if (unten) Alignment.Bottom else Alignment.CenterVertically,
        ) { inhalt(Modifier.weight(1f)) }
    }
}
