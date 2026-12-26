package io.github.zacdet.audioplayer.kern

import java.util.UUID
import kotlin.math.min

/** Musik oder Hörbücher. Immer ist genau ein Modus aktiv. */
enum class Modus(val bezeichnung: String) {
    MUSIK("Musik"),
    HOERBUECHER("Hörbücher"),
}

/** Was die Abspielsteuerung abspielt: ein Buch oder ein Titel, nie beides. */
sealed interface Abspielinhalt {
    val modus: Modus
    val name: String
    val dauer: Double

    /** Anteil von [position] an der Dauer, 0…1. */
    fun anteil(position: Double): Double = if (dauer > 0) (position / dauer).coerceIn(0.0, 1.0) else 0.0

    data class EinBuch(val buch: Buch) : Abspielinhalt {
        override val modus get() = Modus.HOERBUECHER
        override val name get() = buch.name
        override val dauer get() = buch.dauer
    }

    data class EinTitel(val titel: Titel) : Abspielinhalt {
        override val modus get() = Modus.MUSIK
        override val name get() = titel.name
        override val dauer get() = titel.dauer
    }
}

/** Was der Mini-Player zeigt: einen Inhalt, wie weit er ist und ob er gerade läuft. */
data class MiniPlayer(val inhalt: Abspielinhalt, val position: Double, val spielt: Boolean)

/** Spielt eine Datei ab. In der App Media3, im Test ein Fake. Zeiten sind Sekunden. */
interface AudioEngine {
    /**
     * Lädt [url] und steht danach pausiert bei [position]. Eine Vormerkung verfällt. [ueberblenden] über 0: Die
     * laufende Datei klingt über so viele Sekunden aus; die neue setzt mit [abspielen] leise ein.
     */
    fun laden(url: String, modus: Modus, position: Double, ueberblenden: Double = 0.0)

    /**
     * Merkt [url] als nächste Datei vor (null: keine). Endet die aktuelle, läuft sie ohne Lücke weiter, und statt
     * [beiEnde] kommt [beiWechsel]. [ueberblenden] über 0: So viele Sekunden vor dem Ende setzt sie ein;
     * [beiWechsel] kommt, sobald die Überblendung beginnt.
     */
    fun vormerken(url: String?, ueberblenden: Double = 0.0)

    /** Hält an und gibt die Datei frei. */
    fun entladen()
    fun abspielen()
    fun pausieren()
    fun spulen(position: Double)

    /** 1 = normal; die Tonhöhe bleibt gleich. Gilt auch für später geladene Dateien. */
    fun setzeTempo(tempo: Double)

    var beiFortschritt: ((Double) -> Unit)?
    var beiEnde: (() -> Unit)?
    var beiWechsel: (() -> Unit)?

    /** Das System hat die Wiedergabe angehalten (Anruf, Kopfhörer abgezogen). */
    var beiAnhalten: (() -> Unit)?
}

/** Ein Titel unter „Als Nächstes“. Derselbe Titel kann mehrfach anstehen. */
data class Warteschlangeneintrag(val titel: Titel, val id: String = UUID.randomUUID().toString())

/** Wie die Musik am Ende eines Titels bzw. nach dem letzten weitergeht. */
enum class Wiederholen {
    AUS, ALLE, EINER;

    internal val naechste: Wiederholen
        get() = when (this) {
            AUS -> ALLE
            ALLE -> EINER
            EINER -> AUS
        }
}

/** Verschiebt die Elemente an [von] vor die Stelle [nach] (gezählt vor dem Verschieben). */
internal fun <T> List<T>.verschoben(von: Set<Int>, nach: Int): List<T> {
    val bewegt = filterIndexed { stelle, _ -> stelle in von }
    val rest = filterIndexed { stelle, _ -> stelle !in von }
    val ziel = (nach - von.count { it < nach }).coerceIn(0, rest.size)
    return rest.subList(0, ziel) + bewegt + rest.subList(ziel, rest.size)
}

/** Wann und wie lange zwischen zwei Musiktiteln übergeblendet wird. Hörbücher blenden nie über. */
internal object Ueberblendung {
    /** Höchstens so lange blendet „Weiter“ von Hand über. */
    const val VON_HAND = 2.0

    /** Sekunden der Überblendung; 0 heißt lückenlos. */
    fun dauer(von: Titel, zu: Titel, eingestellt: Double, vonHand: Boolean): Double {
        if (eingestellt <= 0 || zu.id == von.id || zu.folgtDirektAuf(von)) return 0.0
        val gewuenscht = if (vonHand) min(eingestellt, VON_HAND) else eingestellt
        // Die Überblendung darf keinen der beiden Titel zur Hälfte überdecken.
        return min(gewuenscht, min(von.dauer, zu.dauer) / 2)
    }
}

/**
 * Ob der Titel im selben Album direkt nach [vorher] steht: nächste Titelnummer auf derselben CD oder Titel 1 der
 * nächsten. Fehlt eine Titelnummer, gilt er als direkt folgend, damit ein Album im Zweifel lückenlos bleibt.
 */
internal fun Titel.folgtDirektAuf(vorher: Titel): Boolean {
    if (album != vorher.album || kuenstlerDesAlbums != vorher.kuenstlerDesAlbums) return false
    val nummer = titelnummer ?: return true
    val vorige = vorher.titelnummer ?: return true
    val cd = cdNummer ?: 1
    val vorigeCD = vorher.cdNummer ?: 1
    return cd == vorigeCD && nummer == vorige + 1 || cd == vorigeCD + 1 && nummer == 1
}
