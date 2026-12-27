package io.github.zacdet.audioplayer.kern

import java.io.IOException
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.roundToInt
import kotlin.random.Random
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/**
 * Nimmt Befehle (abspielen, Pause, springen, spulen, Tempo, Titel weiter/zurück, Warteschlange, Bewertung, Shuffle,
 * Wiederholen, Moduswechsel) und liefert den Zustand der Wiedergabe samt Mini-Player-Inhalt. Geladen ist ein Buch
 * oder ein Titel, nie beides; das zuletzt Gespielte des anderen Modus bleibt für den Mini-Player gemerkt. Musik merkt
 * sich ihre Stelle nur, solange die App läuft.
 *
 * Nur vom Haupt-Thread nutzen. [beiAenderung] meldet jede Änderung außer der bloßen Position, die [beiPosition] meldet.
 */
class Abspielsteuerung(
    private val engine: AudioEngine,
    val daten: Bibliotheksdaten,
    /** Millisekunden seit 1970. */
    private val uhr: () -> Long = System::currentTimeMillis,
    private val zufall: Random = Random.Default,
) {
    var beiAenderung: (() -> Unit)? = null
    var beiPosition: ((Double) -> Unit)? = null

    var buch: Buch? = null
        private set
    var titel: Titel? = null
        private set

    /**
     * „Als Nächstes“: von Hand angehängte Titel. Sie laufen nach dem aktuellen Titel und vor dem Rest der Folge. Die
     * Warteschlange bleibt, wenn ein anderes Album oder ein Buch startet.
     */
    var warteschlange: List<Warteschlangeneintrag> = emptyList()
        private set
    var shuffle = false
        private set
    var wiederholen = Wiederholen.AUS
        private set
    var position = 0.0
        private set(wert) {
            field = wert
            beiPosition?.invoke(wert)
        }
    var spielt = false
        private set

    /** Tempo des aktuellen Buchs, 1 = normal. */
    var tempo = 1.0
        private set

    /** Der Modus, den die App gerade zeigt; unabhängig davon, was geladen ist. */
    var aktiverModus: Modus = daten.letzterModus ?: Modus.MUSIK
        private set

    private var geparktesBuch: Buch? = null
    private var geparkteMusik: GeparkteMusik? = null
    private var gemerkt: Double? = null

    /**
     * Die Titel, aus denen gespielt wird (etwa ein Album), nur abspielbare; [reihenfolge] sind Indizes darin, bei
     * Shuffle gemischt; [stelle] zeigt in [reihenfolge] auf den zuletzt gespielten Titel der Folge.
     */
    private data class Folge(
        val quelle: List<Titel> = emptyList(),
        val reihenfolge: List<Int> = emptyList(),
        val stelle: Int = 0,
        /** Ob der laufende Titel aus der Warteschlange kam; dann ist [stelle] der Titel davor. */
        val ausWarteschlange: Boolean = false,
        /** Ob die Folge abgelehnte Titel spielt, weil beim Start jeder abgelehnt war. */
        val ueberspringtNichts: Boolean = false,
    ) {
        /** Ohne die Titel, für die [weg] gilt. War der Titel an [stelle] selbst dabei, gilt der verbliebene davor. */
        fun ohne(weg: (Titel) -> Boolean): Folge {
            val bleibende = quelle.indices.filter { !weg(quelle[it]) }
            val neuerIndex = bleibende.withIndex().associate { (neu, alt) -> alt to neu }
            val davor = reihenfolge.take(stelle).count { it in neuerIndex }
            val bleibt = reihenfolge.getOrNull(stelle)?.let { it in neuerIndex } ?: false
            return copy(
                quelle = bleibende.map { quelle[it] },
                reihenfolge = reihenfolge.mapNotNull { neuerIndex[it] },
                stelle = if (bleibt) davor else max(davor - 1, 0),
            )
        }
    }

    private var spielfolge = Folge()

    /** Wo die Musik stand, als ein Buch sie abgelöst hat. */
    private class GeparkteMusik(val folge: Folge, val titel: Titel, val position: Double)

    init {
        engine.beiFortschritt = ::fortschritt
        engine.beiEnde = { befehl(::zuEnde) }
        engine.beiWechsel = { befehl(::gewechselt) }
        engine.beiAnhalten = {
            befehl {
                spielt = false
                merken(gehoert = true)
            }
        }
    }

    private inline fun befehl(tue: () -> Unit) {
        tue()
        beiAenderung?.invoke()
    }

    /** Das geladene Buch bzw. der geladene Titel. */
    val geladen: Abspielinhalt?
        get() = buch?.let { Abspielinhalt.EinBuch(it) } ?: titel?.let { Abspielinhalt.EinTitel(it) }

    // Modus und Mini-Player

    /** Die Wiedergabe bleibt, wie sie ist. */
    fun wechsleModus(neu: Modus) = befehl {
        aktiverModus = neu
        daten.merkeModus(neu)
    }

    /**
     * Was läuft, auch aus dem anderen Modus; läuft nichts, das zuletzt Gespielte des aktiven Modus. Hat der noch
     * nichts gespielt, bleibt das Pausierte aus dem anderen Modus stehen.
     */
    val miniPlayer: MiniPlayer?
        get() {
            val jetzt = geladen?.let { MiniPlayer(it, position, spielt) }
            if (spielt || jetzt?.inhalt?.modus == aktiverModus) return jetzt
            return geparkt(aktiverModus) ?: jetzt
        }

    private fun geparkt(modus: Modus): MiniPlayer? = when (modus) {
        Modus.HOERBUECHER ->
            geparktesBuch?.let { MiniPlayer(Abspielinhalt.EinBuch(it), daten.position(it) ?: 0.0, false) }
        Modus.MUSIK -> geparkteMusik?.let { MiniPlayer(Abspielinhalt.EinTitel(it.titel), it.position, false) }
    }

    /** Nach einem Neustart: Das zuletzt gehörte Buch erscheint im Mini-Player, ohne geladen zu werden. */
    fun zuletztGespielt(buch: Buch) {
        if (this.buch == null && geparktesBuch == null) befehl { geparktesBuch = buch }
    }

    // Kapitel

    val kapitel: Kapitel? get() = buch?.kapitelBei(position)
    val positionImKapitel: Double get() = kapitel?.let { (position - it.beginn).coerceIn(0.0, it.dauer) } ?: 0.0
    val anteilGehoert: Double get() = buch?.let { Abspielinhalt.EinBuch(it).anteil(position) } ?: 0.0

    /** Ab 1. */
    val kapitelnummer: Int? get() = buch?.kapitelnummer(position)
    val hatNaechstesKapitel: Boolean get() = kapitelnummer?.let { it < buch!!.kapitel.size } ?: false

    // Befehle

    /** Spielt [buch] ab der gemerkten Position. Läuft es schon, spielt es einfach weiter. */
    fun abspielen(buch: Buch) {
        if (!buch.abspielbar) return
        befehl {
            buchLaden(buch)
            fortsetzen()
        }
    }

    /**
     * Lädt den Inhalt pausiert an seiner Stelle, ohne etwas zu starten. Musik setzt beim gemerkten Titel und an der
     * gemerkten Stelle fort. Ist der Inhalt schon geladen, bleibt alles, wie es ist.
     */
    fun laden(inhalt: Abspielinhalt) = befehl {
        when (inhalt) {
            is Abspielinhalt.EinBuch -> if (inhalt.buch.abspielbar) buchLaden(inhalt.buch)
            is Abspielinhalt.EinTitel -> {
                val neu = inhalt.titel
                if (!neu.abspielbar || titel?.id == neu.id) return@befehl
                val musik = geparkteMusik
                if (musik != null && musik.titel.id == neu.id) {
                    spielfolge = musik.folge
                    titelLaden(musik.titel, musik.position)
                } else {
                    spielfolge = Folge(listOf(neu), listOf(0))
                    titelLaden(neu)
                }
            }
        }
    }

    /** Lädt [buch] pausiert an seiner gemerkten Position; lief Musik, merkt sie sich Titel, Folge und Stelle. */
    private fun buchLaden(neu: Buch) {
        val alt = buch
        if (alt?.kennung != neu.kennung) {
            merken(gehoert = spielt)
            titel?.let { geparkteMusik = GeparkteMusik(spielfolge, it, position) }
            geparktesBuch = null
            spielt = false
            titel = null
            spielfolge = Folge()
            buch = neu
            position = daten.position(neu) ?: 0.0
            gemerkt = position
            tempo = daten.tempo(neu) ?: 1.0
            engine.setzeTempo(tempo)
            engine.laden(neu.url, Modus.HOERBUECHER, position)
        } else if (alt.url != neu.url) {
            // Dasselbe Buch, inzwischen umbenannt oder verschoben: `laden` hält an, gespielt wird erst wieder auf Befehl.
            buch = neu
            spielt = false
            engine.laden(neu.url, Modus.HOERBUECHER, position)
        }
    }

    /** Lief das Buch länger als eine Stunde nicht, setzt es 10 Sekunden früher ein. */
    fun fortsetzen() {
        val buch = buch
        if (buch == null) {
            if (titel != null) befehl {
                engine.abspielen()
                spielt = true
            }
            return
        }
        befehl {
            val zuletzt = daten.zuletztGehoert(buch)
            if (position >= buch.dauer) {
                spulen(0.0)
            } else if (!spielt && zuletzt != null && uhr() - zuletzt > LANGE_PAUSE) {
                spulen(position - WIEDEREINSTIEG)
            }
            engine.abspielen()
            spielt = true
            merken(gehoert = true)
        }
    }

    fun pausieren() = befehl {
        val lief = spielt
        engine.pausieren()
        spielt = false
        merken(gehoert = lief)
    }

    fun abspielenOderPausieren() = if (spielt) pausieren() else fortsetzen()
    fun zurueckspringen() = spulen(position - SPRUNG_ZURUECK)
    fun vorspringen() = spulen(position + SPRUNG_VOR)

    fun kapitelVor() {
        val nummer = kapitelnummer ?: return
        if (hatNaechstesKapitel) spulen(buch!!.kapitel[nummer].beginn)
    }

    /** An den Anfang des aktuellen Kapitels; steht die Position noch kurz dahinter, an den des vorigen. */
    fun kapitelZurueck() {
        val nummer = kapitelnummer ?: return
        val aktuell = kapitel ?: return
        spulen(if (positionImKapitel > ZURUECK_SCHWELLE || nummer == 1) aktuell.beginn else buch!!.kapitel[nummer - 2].beginn)
    }

    /** Begrenzt auf den Inhalt. Eine in der Pause gewählte Stelle gilt als frisch gehört. */
    fun spulen(ziel: Double) {
        val dauer = geladen?.dauer ?: return
        befehl {
            position = ziel.coerceIn(0.0, dauer)
            engine.spulen(position)
            merken(gehoert = true)
        }
    }

    // Lesezeichen, Status, Korrekturen

    /** Ohne [stelle] an der aktuellen. Wer erst nach einer Notiz fragt, merkt sich die Stelle vorher. */
    fun lesezeichenSetzen(stelle: Double? = null, notiz: String? = null) {
        buch?.let { daten.setzeLesezeichen(stelle ?: position, it, uhr(), notiz) }
    }

    /** Ist es das geladene Buch, hält die Wiedergabe an und steht danach dort, wo der Status es verlangt. */
    fun setzeStatus(status: Buchstatus, buch: Buch) {
        if (buch.kennung != this.buch?.kennung) return daten.setzeStatus(status, buch)
        befehl {
            if (spielt) pausieren()
            daten.setzeStatus(status, buch)
            position = daten.position(buch) ?: 0.0
            gemerkt = position
            engine.spulen(position)
        }
    }

    /** Player, Mini-Player und Sperrbildschirm zeigen danach den neuen Namen. */
    fun benenne(buch: Buch, name: String) {
        daten.benenne(buch, name)
        korrekturUebernehmen(buch)
    }

    fun setzeAutor(autor: String, buch: Buch) {
        daten.setzeAutor(autor, buch)
        korrekturUebernehmen(buch)
    }

    private fun korrekturUebernehmen(geaendert: Buch) = befehl {
        buch?.let { if (it.kennung == geaendert.kennung) buch = daten.korrigiert(it) }
        geparktesBuch?.let { if (it.kennung == geaendert.kennung) geparktesBuch = daten.korrigiert(it) }
    }

    // Tempo

    val restzeitBeiTempo: Double get() = buch?.let { max(it.dauer - position, 0.0) / tempo } ?: 0.0
    fun schneller() = setzeTempo(tempo + TEMPO_SCHRITT)
    fun langsamer() = setzeTempo(tempo - TEMPO_SCHRITT)

    /** Gerundet auf den nächsten Schritt und begrenzt. */
    fun setzeTempo(neu: Double) {
        val buch = buch ?: return
        befehl {
            tempo = ((neu / TEMPO_SCHRITT).roundToInt() * TEMPO_SCHRITT).coerceIn(tempoBereich)
            engine.setzeTempo(tempo)
            daten.merkeTempo(tempo, buch)
        }
    }

    // Musik

    /** Die Titel in Spielreihenfolge; bei Shuffle gemischt. */
    val folge: List<Titel> get() = spielfolge.reihenfolge.map { spielfolge.quelle[it] }

    /** Was nach der Warteschlange aus der Folge kommt, ohne Wiederholung und ohne abgelehnte Titel. */
    val danach: List<Titel>
        get() {
            if (titel == null) return emptyList()
            val weg = uebersprungen()
            return spielfolge.reihenfolge.drop(spielfolge.stelle + 1).filter { !weg[it] }.map { spielfolge.quelle[it] }
        }

    /**
     * Spielt [titel] der Reihe nach ab dem an [start]; nicht abspielbare und abgelehnte werden übersprungen. Der
     * gewählte Titel spielt auch, wenn er abgelehnt ist; ohne [start] beginnt die Folge beim ersten nicht
     * übersprungenen. Bei Shuffle kommt er zuerst, die übrigen gemischt.
     */
    fun abspielen(titel: List<Titel>, start: Int? = null) {
        val abspielbar = titel.filter { it.abspielbar }
        if (abspielbar.isEmpty()) return
        val abgelehnt = abgelehnt(abspielbar)
        val alleAbgelehnt = abgelehnt.all { it }
        val erster = if (start != null) {
            // Über die Zahl der abspielbaren davor, nicht über Gleichheit: Derselbe Titel kann mehrfach vorkommen.
            val gewaehlt = if (start in titel.indices) (start until titel.size).firstOrNull { titel[it].abspielbar } else null
            gewaehlt?.let { titel.take(it).count { davor -> davor.abspielbar } } ?: 0
        } else {
            if (alleAbgelehnt) 0 else abgelehnt.indexOf(false)
        }
        befehl {
            spielfolge = Folge(abspielbar, ueberspringtNichts = alleAbgelehnt).mitReihenfolge(erster)
            titelLaden(abspielbar[erster])
            fortsetzen()
        }
    }

    private fun Folge.mitReihenfolge(erster: Int): Folge =
        if (shuffle) copy(reihenfolge = listOf(erster) + quelle.indices.filter { it != erster }.shuffled(zufall), stelle = 0)
        else copy(reihenfolge = quelle.indices.toList(), stelle = erster)

    /** Schaltet Shuffle ein und spielt jeden abspielbaren, nicht abgelehnten Titel einmal in zufälliger Folge. */
    fun zufaelligAbspielen(titel: List<Titel>) {
        val abgelehnt = abgelehnt(titel)
        val alleAbgelehnt = titel.indices.all { !titel[it].abspielbar || abgelehnt[it] }
        val kandidaten = titel.indices.filter { titel[it].abspielbar && (alleAbgelehnt || !abgelehnt[it]) }
        if (kandidaten.isEmpty()) return
        shuffle = true
        abspielen(titel, kandidaten.random(zufall))
    }

    fun shuffleUmschalten() = setzeShuffle(!shuffle)

    /** Der laufende Titel bleibt; danach kommen die übrigen gemischt bzw. wieder in ihrer eigenen Reihenfolge. */
    fun setzeShuffle(an: Boolean) {
        if (an == shuffle) return
        befehl {
            shuffle = an
            spielfolge.reihenfolge.getOrNull(spielfolge.stelle)?.let { aktuell ->
                spielfolge = spielfolge.mitReihenfolge(aktuell)
                vormerkungAktualisieren()
            }
        }
    }

    /** Aus → alle → einer → aus. */
    fun wiederholenUmschalten() = setzeWiederholen(wiederholen.naechste)

    fun setzeWiederholen(neu: Wiederholen) = befehl {
        wiederholen = neu
        vormerkungAktualisieren()
    }

    /** Gilt sofort, auch für den schon vorgemerkten Titel. */
    fun setzeUeberblenden(sekunden: Double) = befehl {
        daten.setzeUeberblenden(sekunden)
        vormerkungAktualisieren()
    }

    /** Hat der Titel die Bewertung schon, hebt der Tipp sie auf. Was als Nächstes läuft, folgt sofort. */
    fun bewertungUmschalten(bewertung: Bewertung, titel: Titel) = befehl {
        daten.setzeBewertung(if (daten.bewertung(titel) == bewertung) null else bewertung, titel)
        vormerkungAktualisieren()
    }

    // Warteschlange

    /** Läuft gerade keine Musik, wartet der Titel auf die nächste. */
    fun anhaengen(titel: Titel) {
        if (!titel.abspielbar) return
        befehl {
            warteschlange = warteschlange + Warteschlangeneintrag(titel)
            vormerkungAktualisieren()
        }
    }

    /** [nach] zählt vor dem Verschieben. */
    fun verschiebeInWarteschlange(von: Set<Int>, nach: Int) = befehl {
        warteschlange = warteschlange.verschoben(von, nach)
        vormerkungAktualisieren()
    }

    fun entferneAusWarteschlange(eintrag: Warteschlangeneintrag) = befehl {
        warteschlange = warteschlange.filter { it.id != eintrag.id }
        vormerkungAktualisieren()
    }

    fun leereWarteschlange() = befehl {
        warteschlange = emptyList()
        vormerkungAktualisieren()
    }

    // Weiter und zurück

    private sealed interface Naechster {
        data object Derselbe : Naechster
        data object AusWarteschlange : Naechster
        data class InFolge(val stelle: Int) : Naechster
    }

    /**
     * Die eine Regel für „was kommt als Nächstes“: Wiederholen einer (nur [automatisch]), dann die Warteschlange, dann
     * der nächste nicht abgelehnte Titel der Folge, am Ende mit Wiederholen wieder ab dem Anfang; sonst nichts.
     */
    private fun naechster(automatisch: Boolean): Naechster? {
        if (titel == null) return null
        if (automatisch && wiederholen == Wiederholen.EINER) return Naechster.Derselbe
        if (warteschlange.isNotEmpty()) return Naechster.AusWarteschlange
        val weg = uebersprungen()
        val stellen = spielfolge.reihenfolge.indices.filter { !weg[spielfolge.reihenfolge[it]] }
        val neu = stellen.firstOrNull { it > spielfolge.stelle }
            ?: if (wiederholen != Wiederholen.AUS) stellen.firstOrNull() else null
        return neu?.let { Naechster.InFolge(it) }
    }

    /** Je Titel der Quelle, ob die Folge ihn überspringt. */
    private fun uebersprungen(): List<Boolean> =
        if (spielfolge.ueberspringtNichts) spielfolge.quelle.map { false } else abgelehnt(spielfolge.quelle)

    private fun abgelehnt(titel: List<Titel>): List<Boolean> =
        daten.bewertungen(titel).map { it == Bewertung.GEFAELLT_MIR_NICHT }

    private fun titelFuer(naechster: Naechster): Titel? = when (naechster) {
        Naechster.Derselbe -> titel
        Naechster.AusWarteschlange -> warteschlange.firstOrNull()?.titel
        is Naechster.InFolge -> spielfolge.quelle[spielfolge.reihenfolge[naechster.stelle]]
    }

    private fun vorruecken(naechster: Naechster) {
        val neu = titelFuer(naechster)
        when (naechster) {
            Naechster.Derselbe -> return
            Naechster.AusWarteschlange -> {
                warteschlange = warteschlange.drop(1)
                spielfolge = spielfolge.copy(ausWarteschlange = true)
            }
            is Naechster.InFolge -> spielfolge = spielfolge.copy(stelle = naechster.stelle, ausWarteschlange = false)
        }
        titel = neu
    }

    /** Merkt den nächsten Titel vor, nach jeder Änderung an Titel, Folge, Warteschlange, Shuffle oder Wiederholen. */
    private fun vormerkungAktualisieren() {
        val titel = titel ?: return
        val naechster = naechster(automatisch = true)?.let(::titelFuer) ?: return engine.vormerken(null)
        engine.vormerken(naechster.url, Ueberblendung.dauer(titel, naechster, daten.ueberblenden, vonHand = false))
    }

    /** Die Warteschlange, dann die Folge, auch bei Wiederholen einer. Kommt nichts mehr, endet die Folge. */
    fun naechsterTitel() {
        if (titel == null) return
        befehl { naechster(automatisch = false)?.let(::titelWechseln) ?: folgeZuEnde() }
    }

    /**
     * An den Anfang des Titels; steht die Position noch kurz dahinter, zum vorigen nicht abgelehnten der Folge. Ein
     * Titel aus der Warteschlange führt zurück zum Titel der Folge, der vor ihm lief.
     */
    fun vorigerTitel() {
        if (titel == null) return
        val weg = uebersprungen()
        val ziel = if (spielfolge.ausWarteschlange) spielfolge.stelle
        else (0 until spielfolge.stelle).lastOrNull { !weg[spielfolge.reihenfolge[it]] }
        if (position > ZURUECK_SCHWELLE || ziel == null) spulen(0.0)
        else befehl { titelWechseln(Naechster.InFolge(ziel)) }
    }

    /** Lief die Wiedergabe, läuft sie weiter und blendet kurz über. */
    private fun titelWechseln(naechster: Naechster) {
        val lief = spielt
        val vorher = titel
        vorruecken(naechster)
        val neu = titel ?: return
        val dauer = if (lief && vorher != null) Ueberblendung.dauer(vorher, neu, daten.ueberblenden, vonHand = true) else 0.0
        titelLaden(neu, ueberblenden = dauer)
        if (lief) fortsetzen()
    }

    /** Lädt [neu] pausiert und merkt den nächsten vor. Kommt die Steuerung von einem Buch, merkt sie dessen Position. */
    private fun titelLaden(neu: Titel, start: Double = 0.0, ueberblenden: Double = 0.0) {
        buch?.let {
            merken(gehoert = spielt)
            geparktesBuch = it
            buch = null
        }
        geparkteMusik = null
        spielt = false
        tempo = 1.0
        engine.setzeTempo(1.0)
        titel = neu
        position = start
        engine.laden(neu.url, Modus.MUSIK, start, ueberblenden)
        vormerkungAktualisieren()
    }

    /** Hält an und steht wieder am Anfang der Folge, beim ersten Titel, den sie nicht überspringt. */
    private fun folgeZuEnde() {
        if (spielfolge.reihenfolge.isEmpty()) return
        val weg = uebersprungen()
        vorruecken(Naechster.InFolge(spielfolge.reihenfolge.indexOfFirst { !weg[it] }.coerceAtLeast(0)))
        titel?.let { titelLaden(it) }
    }

    // Löschen

    /**
     * Löscht die Datei des Buchs aus dem Quellordner und vergisst, was die App zu ihm merkt. Bleibt in [bibliothek]
     * eine andere Datei desselben Buchs, behält sie ihre Daten.
     */
    @Throws(IOException::class)
    suspend fun loesche(buch: Buch, bibliothek: List<Buch>, ordner: Quellordner) {
        nimmHeraus(buch)
        withContext(Dispatchers.IO) { ordner.loesche(buch.url) }
        daten.vergiss(buch, bibliothek.filter { it.url != buch.url })
    }

    /**
     * Löscht die Dateien der Titel und vergisst Bewertung und Playlisteinträge. Scheitert eine Datei, gehen die
     * übrigen trotzdem; danach kommt der erste Fehler.
     */
    @Throws(IOException::class)
    suspend fun loesche(titel: List<Titel>, bibliothek: List<Titel>, ordner: Quellordner) {
        nimmHeraus(titel)
        val weg = mutableListOf<Titel>()
        var fehler: IOException? = null
        withContext(Dispatchers.IO) {
            for (eintrag in titel) {
                try {
                    ordner.loesche(eintrag.url)
                    weg.add(eintrag)
                } catch (neuer: IOException) {
                    fehler = fehler ?: neuer
                }
            }
            // Liegt ein Titel direkt im Quellordner, bleibt der Quellordner.
            for (pfad in weg.map { ordnerpfad(it.pfad) }.filter { it.isNotEmpty() }.toSet()) {
                ordner.raeumeOrdner(pfad) { it.startsWith(".") || it.lowercase() in ordnercoverNamen }
            }
        }
        val orte = weg.mapTo(HashSet()) { it.url }
        daten.vergiss(weg, bibliothek.filter { it.url !in orte })
        fehler?.let { throw it }
    }

    /** Ist das Buch geladen, hält die Engine an und gibt die Datei frei; seine Stelle wird nicht gemerkt. */
    private fun nimmHeraus(weg: Buch) = befehl {
        if (buch?.url == weg.url) {
            engine.entladen()
            buch = null
            spielt = false
            position = 0.0
            gemerkt = null
            tempo = 1.0
        }
        if (geparktesBuch?.url == weg.url) geparktesBuch = null
    }

    /** Nimmt die Titel aus „Als Nächstes“, der Folge und dem Mini-Player. Ist einer geladen, endet die Folge. */
    private fun nimmHeraus(geloescht: List<Titel>) = befehl {
        val orte = geloescht.mapTo(HashSet()) { it.url }
        val weg = { titel: Titel -> titel.url in orte }
        warteschlange = warteschlange.filter { !weg(it.titel) }
        geparkteMusik = geparkteMusik?.takeIf { !weg(it.titel) }?.let { GeparkteMusik(it.folge.ohne(weg), it.titel, it.position) }
        val laufend = titel ?: return@befehl
        if (weg(laufend)) {
            engine.entladen()
            titel = null
            spielt = false
            position = 0.0
            spielfolge = Folge()
            return@befehl
        }
        val rest = spielfolge.ohne(weg)
        // Blieb nur der Titel aus „Als Nächstes“, ist er jetzt die ganze Folge.
        spielfolge = if (rest.quelle.isEmpty()) Folge(listOf(laufend), listOf(0)) else rest
        vormerkungAktualisieren()
    }

    // Meldungen der Engine

    /** Der vorgemerkte Titel läuft schon; nur der Zustand rückt nach derselben Regel nach. */
    private fun gewechselt() {
        vorruecken(naechster(automatisch = true) ?: return)
        position = 0.0
        vormerkungAktualisieren()
    }

    private fun fortschritt(neu: Double) {
        position = neu
        if (buch != null && abs(neu - (gemerkt ?: Double.NEGATIVE_INFINITY)) >= SPEICHERABSTAND) merken(gehoert = true)
    }

    private fun zuEnde() {
        if (titel != null) return folgeZuEnde()
        position = buch?.dauer ?: position
        spielt = false
        merken(gehoert = true)
    }

    /** [gehoert]: Das Buch lief bis eben, der Zeitpunkt wird mit gemerkt. */
    private fun merken(gehoert: Boolean) {
        val buch = buch ?: return
        daten.merkePosition(position, buch, if (gehoert) uhr() else null)
        gemerkt = position
    }

    companion object {
        const val SPRUNG_ZURUECK = 15.0
        const val SPRUNG_VOR = 30.0
        const val TEMPO_SCHRITT = 0.25
        val tempoBereich = 0.5..3.0

        /** Während der Wiedergabe wird die Position höchstens so oft gespeichert; bei Pause, Sprung und Ende immer. */
        private const val SPEICHERABSTAND = 5.0

        /** So lange nach dem Anfang führt „Zurück“ zum vorigen Kapitel bzw. Titel. */
        private const val ZURUECK_SCHWELLE = 3.0
        private const val LANGE_PAUSE = 60 * 60 * 1000L
        private const val WIEDEREINSTIEG = 10.0
    }
}
