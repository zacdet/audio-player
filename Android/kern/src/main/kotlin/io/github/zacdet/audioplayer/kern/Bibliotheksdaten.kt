package io.github.zacdet.audioplayer.kern

import java.io.File
import java.util.UUID
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.roundToInt

/**
 * Fortschritt, Tempo, Status, Lesezeichen und Korrekturen je Buch (über die Buchkennung), Bewertungen und eigene
 * Playlists (über die Titelkennung), Sterne, Albumarten, der letzte Modus und die Darstellung.
 *
 * Nur vom Haupt-Thread nutzen. [beiAenderung] meldet jede Änderung, damit Ansichten sich erneuern.
 */
class Bibliotheksdaten(
    private val speicher: Speicher,
    private val playlistcover: Playlistcover = Playlistcover(File(System.getProperty("java.io.tmpdir"), "Playlistcover-" + UUID.randomUUID())) { it },
) {
    var beiAenderung: (() -> Unit)? = null

    var gemerktes: Gemerktes = speicher.laden()
        private set

    private fun aendere(aenderung: (Gemerktes) -> Gemerktes) {
        val neu = aenderung(gemerktes)
        if (neu == gemerktes) return
        gemerktes = neu
        speicher.speichere(neu)
        beiAenderung?.invoke()
    }

    // Buchdaten

    /**
     * Der Eintrag, dessen Kennung passt; bei mehreren der mit der nächsten Länge. Eine frühere Kennung wie auf dem
     * iPhone (ADR 0002, Nachtrag #56) braucht es nicht: So alte Einträge gibt es auf Android nie.
     */
    private fun eintrag(kennung: Buchkennung): Buchdaten? =
        gemerktes.buecher.filter { it.kennung.passt(kennung) }.minByOrNull { abs(it.kennung.dauer - kennung.dauer) }

    /** Ändert den Eintrag des Buchs (oder legt ihn an); er bekommt dabei die heutige Kennung. */
    private fun aendere(buch: Buch, aenderung: (Buchdaten) -> Buchdaten) {
        val alt = eintrag(buch.kennung)
        val neu = aenderung((alt ?: Buchdaten(buch.kennung)).copy(kennung = buch.kennung))
        aendere { stand ->
            stand.copy(buecher = if (alt == null) stand.buecher + neu else stand.buecher.map { if (it === alt) neu else it })
        }
    }

    /** Die gemerkte Position, auch wenn die Datei inzwischen anders heißt oder liegt. */
    fun position(buch: Buch): Double? = eintrag(buch.kennung)?.position

    /**
     * [zuletztGehoert]: Das Buch lief bis zu diesem Zeitpunkt; ohne Angabe bleibt der alte Wert. Der Status folgt:
     * am Ende gehört, nach Hören oder mit Fortschritt angefangen, sonst wie bisher.
     */
    fun merkePosition(position: Double, buch: Buch, zuletztGehoert: Long? = null) = aendere(buch) { daten ->
        daten.copy(
            position = position,
            zuletztGehoert = zuletztGehoert ?: daten.zuletztGehoert,
            status = when {
                buch.istAmEnde(position) -> Buchstatus.GEHOERT
                zuletztGehoert != null || position > 0 -> Buchstatus.ANGEFANGEN
                else -> daten.status
            },
        )
    }

    fun status(buch: Buch): Buchstatus = eintrag(buch.kennung)?.status ?: Buchstatus.NEU

    /**
     * Setzt den Status von Hand. Neu beginnt das Buch vorn und vergisst, wann es lief; gehört steht es am Ende;
     * angefangen beginnt ein gehörtes Buch vorn.
     */
    fun setzeStatus(status: Buchstatus, buch: Buch) = aendere(buch) { daten ->
        when (status) {
            Buchstatus.NEU -> daten.copy(status = status, position = 0.0, zuletztGehoert = null)
            Buchstatus.GEHOERT -> daten.copy(status = status, position = buch.dauer)
            Buchstatus.ANGEFANGEN ->
                daten.copy(status = status, position = if (buch.istAmEnde(daten.position)) 0.0 else daten.position)
        }
    }

    fun zuletztGehoert(buch: Buch): Long? = eintrag(buch.kennung)?.zuletztGehoert
    fun tempo(buch: Buch): Double? = eintrag(buch.kennung)?.tempo
    fun merkeTempo(tempo: Double, buch: Buch) = aendere(buch) { it.copy(tempo = tempo) }

    /** Wie lange das Buch ab [position] beim gemerkten Tempo noch dauert. */
    fun restzeit(buch: Buch, position: Double): Double = max(buch.dauer - position, 0.0) / (tempo(buch) ?: 1.0)

    /** Das Buch, das zuletzt lief und angefangen ist; gehörte und neue zählen nicht. */
    fun weiterhoeren(buecher: List<Buch>): Buch? = buecher
        .mapNotNull { buch ->
            eintrag(buch.kennung)?.takeIf { it.status == Buchstatus.ANGEFANGEN }?.zuletztGehoert?.let { buch to it }
        }
        .maxByOrNull { it.second }?.first

    // Lesezeichen

    /** Nach Position. */
    fun lesezeichen(buch: Buch): List<Lesezeichen> = eintrag(buch.kennung)?.lesezeichen.orEmpty().sortedBy { it.position }

    /** Eine leere Notiz zählt als keine. */
    fun setzeLesezeichen(position: Double, buch: Buch, erstellt: Long, notiz: String? = null): Lesezeichen {
        val neu = Lesezeichen(UUID.randomUUID().toString(), position, notiz.oderNull(), erstellt)
        aendere(buch) { it.copy(lesezeichen = it.lesezeichen + neu) }
        return neu
    }

    fun loesche(lesezeichen: Lesezeichen, buch: Buch) =
        aendere(buch) { daten -> daten.copy(lesezeichen = daten.lesezeichen.filter { it.id != lesezeichen.id }) }

    // Korrekturen

    /** [buch] mit deiner heutigen Korrektur. */
    fun korrigiert(buch: Buch): Buch = buch.mit(eintrag(buch.kennung)?.korrektur ?: Buchkorrektur.keine)
    fun korrigiert(buecher: List<Buch>): List<Buch> = buecher.map(::korrigiert)

    private fun korrigiere(buch: Buch, aenderung: (Buchkorrektur) -> Buchkorrektur) =
        aendere(buch) { it.copy(korrektur = aenderung(it.korrektur)) }

    /** Ein leerer Name oder der Originalname hebt die Korrektur auf. Kennung und Datei bleiben unverändert. */
    fun benenne(buch: Buch, name: String) =
        korrigiere(buch) { it.copy(name = name.oderNull()?.takeIf { text -> text != buch.originalname }) }

    /** Leer oder gleich dem Autor aus der Datei hebt die Korrektur auf. */
    fun setzeAutor(autor: String, buch: Buch) =
        korrigiere(buch) { it.copy(autor = autor.oderNull()?.takeIf { text -> text != buch.originalautor }) }

    /**
     * Stellt das Buch ans Ende der Serie [name]; gibt es sie in [bibliothek] (mit Korrekturen) noch nicht, beginnt
     * es eine neue. Die bisherige Reihenfolge wird als deine festgehalten, damit das Buch hinten bleibt.
     */
    fun fuegeZuSerie(buch: Buch, name: String, bibliothek: List<Buch>) {
        val serie = name.oderNull() ?: return
        val andere = Hoerbuchordnung.serien(bibliothek).firstOrNull { it.name == serie }?.buecher.orEmpty()
            .filter { !it.kennung.passt(buch.kennung) }
        ordne(andere)
        korrigiere(buch) {
            it.copy(serie = Serienzuordnung.Serie(serie), teil = if (andere.isEmpty()) null else andere.size + 1.0)
        }
    }

    /** Nimmt das Buch aus seiner Serie, auch wenn Tag oder Ordner eine nennen. */
    fun entferneAusSerie(buch: Buch) = korrigiere(buch) { it.copy(serie = Serienzuordnung.Keine, teil = null) }

    /** Hält [baende] (umsortiert) als deine Reihenfolge fest. */
    fun ordne(baende: List<Buch>) =
        baende.forEachIndexed { stelle, band -> korrigiere(band) { it.copy(teil = stelle + 1.0) } }

    // Modus und Darstellung

    val letzterModus: Modus? get() = gemerktes.letzterModus
    fun merkeModus(modus: Modus) = aendere { it.copy(letzterModus = modus) }

    val darstellung: Darstellung
        get() = Darstellung(
            gemerktes.erscheinungsbild,
            gemerktes.akzentfarbe?.let { Akzentfarbe.ausGespeichertem(it) } ?: Akzentfarbe.standard,
        )

    fun setze(erscheinungsbild: Erscheinungsbild) = aendere { it.copy(erscheinungsbild = erscheinungsbild) }

    /** Eine eigene Farbe, die genau einem Vorschlag gleicht, wird als dieser Vorschlag gemerkt. */
    fun setze(akzentfarbe: Akzentfarbe) = aendere { it.copy(akzentfarbe = akzentfarbe.vereinheitlicht.gespeichert) }

    /** Wie viele Sekunden zwischen zwei Musiktiteln übergeblendet wird; 0 heißt aus. */
    val ueberblenden: Double get() = gemerktes.ueberblenden.toDouble()

    /** Gerundet auf ganze Sekunden, 0…12. Während Musik läuft über [Abspielsteuerung.setzeUeberblenden]. */
    fun setzeUeberblenden(sekunden: Double) =
        aendere { it.copy(ueberblenden = sekunden.roundToInt().coerceIn(ueberblendenBereich)) }

    // Alben

    /** Deine Wahl, sonst die Regel. */
    fun art(album: Album): Albumart = gemerktes.albumarten[album.id] ?: album.artNachRegel

    /** Gleicht die Wahl der Regel, wird nichts gemerkt. */
    fun setze(art: Albumart, album: Album) = aendere {
        it.copy(albumarten = if (art == album.artNachRegel) it.albumarten - album.id else it.albumarten + (album.id to art))
    }

    /** Teilt in Alben und Singles. [nachJahr]: je Teil nach Jahr, ohne Jahr am Ende; sonst bleibt die Reihenfolge. */
    fun getrennt(alle: List<Album>, nachJahr: Boolean): Pair<List<Album>, List<Album>> {
        val geordnet = if (nachJahr) alle.sortedBy { it.jahr ?: Int.MAX_VALUE } else alle
        return geordnet.partition { art(it) == Albumart.ALBUM }
    }

    fun sterne(album: Album): Sterne? = gemerktes.albumsterne[album.id]?.let(Sterne::ausHalben)
    fun setze(sterne: Sterne?, album: Album) = aendere {
        it.copy(albumsterne = if (sterne == null) it.albumsterne - album.id else it.albumsterne + (album.id to sterne.halbe))
    }

    fun sterne(buch: Buch): Sterne? = eintrag(buch.kennung)?.halbeSterne?.let(Sterne::ausHalben)
    fun setze(sterne: Sterne?, buch: Buch) = aendere(buch) { it.copy(halbeSterne = sterne?.halbe) }

    // Bewertung

    private fun titeleintrag(kennung: Titelkennung, eintraege: List<Titeldaten> = gemerktes.titel): Titeldaten? =
        eintraege.filter { it.kennung.passt(kennung) }.minByOrNull { abs(it.kennung.dauer - kennung.dauer) }

    fun bewertung(titel: Titel): Bewertung? = titeleintrag(titel.kennung)?.bewertung

    /** Die Bewertungen in derselben Reihenfolge; sucht je Titel nur unter Einträgen mit gleichem Namen. */
    fun bewertungen(titel: List<Titel>): List<Bewertung?> {
        val jeName = gemerktes.titel.filter { it.bewertung != null }.groupBy { it.kennung.name }
        if (jeName.isEmpty()) return titel.map { null }
        return titel.map { eintrag -> jeName[eintrag.kennung.name]?.let { titeleintrag(eintrag.kennung, it) }?.bewertung }
    }

    /** Die automatische Playlist „Gefällt mir“ bzw. „Gefällt mir nicht“. */
    fun titelMit(bewertung: Bewertung, titel: List<Titel>): List<Titel> {
        val bewertungen = bewertungen(titel)
        return titel.filterIndexed { stelle, _ -> bewertungen[stelle] == bewertung }
    }

    /** null hebt sie auf. Während Musik läuft über [Abspielsteuerung.bewertungUmschalten]. */
    fun setzeBewertung(bewertung: Bewertung?, titel: Titel) {
        val alt = titeleintrag(titel.kennung)
        if (alt == null && bewertung == null) return
        val neu = Titeldaten(titel.kennung, bewertung)
        aendere { stand ->
            stand.copy(titel = if (alt == null) stand.titel + neu else stand.titel.map { if (it === alt) neu else it })
        }
    }

    // Eigene Playlists

    /** Nach Name. */
    val playlists: List<Playlist>
        get() = gemerktes.playlists.sortedWith(compareBy<Playlist, String>(Natuerlich) { it.name }.thenBy { it.erstellt })

    /** Der heutige Stand; null, wenn sie gelöscht ist. */
    fun playlist(id: String): Playlist? = gemerktes.playlists.firstOrNull { it.id == id }

    /** Ein leerer Name wird zu „Neue Playlist“; doppelte Titel kommen nur einmal hinein. */
    fun legePlaylistAn(
        name: String, titel: List<Titel> = emptyList(), ausM3u: Boolean = false, erstellt: Long = System.currentTimeMillis(),
    ): Playlist {
        val eintraege = mutableListOf<Playlisteintrag>()
        val jeName = HashMap<String, MutableList<Titelkennung>>()
        for (kennung in titel.map { it.kennung }) {
            val gleiche = jeName.getOrPut(kennung.name) { mutableListOf() }
            if (gleiche.any { it.passt(kennung) }) continue
            gleiche.add(kennung)
            eintraege.add(neuerEintrag(kennung))
        }
        val neu = Playlist(UUID.randomUUID().toString(), name.oderNull() ?: "Neue Playlist", eintraege, ausM3u, erstellt)
        aendere { it.copy(playlists = it.playlists + neu) }
        return neu
    }

    private fun neuerEintrag(kennung: Titelkennung) = Playlisteintrag(UUID.randomUUID().toString(), kennung)

    /** Ändert den heutigen Stand; gelöschte bleiben gelöscht. */
    private fun aendere(playlist: Playlist, aenderung: (Playlist) -> Playlist) = aendere { stand ->
        stand.copy(playlists = stand.playlists.map { if (it.id == playlist.id) aenderung(it) else it })
    }

    /** Ein leerer Name lässt den alten stehen. */
    fun benenne(playlist: Playlist, name: String) {
        val neu = name.oderNull() ?: return
        aendere(playlist) { it.copy(name = neu) }
    }

    /** Mit der Playlist verschwindet auch ihr Cover. */
    fun loesche(playlist: Playlist) {
        playlistcover.entferne(playlist.id)
        aendere { stand -> stand.copy(playlists = stand.playlists.filter { it.id != playlist.id }) }
    }

    fun hatCover(playlist: Playlist): Boolean = playlistcover.vorhanden(playlist.id)

    /** Das eigene Cover als JPEG; null ohne Cover. */
    fun cover(playlist: Playlist): ByteArray? = playlistcover.daten(playlist.id)

    /** Wirft, wenn [bild] kein lesbares Bild ist; ein altes Cover bleibt dann. */
    fun setzeCover(bild: ByteArray, playlist: Playlist) {
        if (playlist(playlist.id) == null) return
        playlistcover.lege(bild, playlist.id)
        beiAenderung?.invoke()
    }

    fun entferneCover(playlist: Playlist) {
        playlistcover.entferne(playlist.id)
        beiAenderung?.invoke()
    }

    /** Hängt den Titel ans Ende an; steht er schon darin, bleibt alles, wie es ist (Rückgabe false). */
    fun fuegeHinzu(titel: Titel, playlist: Playlist): Boolean {
        val heute = playlist(playlist.id) ?: return false
        if (enthaelt(heute, titel)) return false
        aendere(heute) { it.copy(eintraege = it.eintraege + neuerEintrag(titel.kennung)) }
        return true
    }

    fun enthaelt(playlist: Playlist, titel: Titel): Boolean =
        playlist(playlist.id)?.eintraege.orEmpty().any { it.kennung.passt(titel.kennung) }

    fun titelIn(playlist: Playlist, titel: List<Titel>): List<Titel> = zeilen(playlist, titel).map { it.titel }

    /** Einträge, deren Datei gerade fehlt, erscheinen nicht, bleiben aber gespeichert. */
    fun zeilen(playlist: Playlist, titel: List<Titel>): List<Playlistzeile> {
        val heute = playlist(playlist.id) ?: return emptyList()
        val jeName = titel.groupBy { it.kennung.name }
        return heute.eintraege.mapNotNull { eintrag ->
            jeName[eintrag.kennung.name].orEmpty().filter { it.kennung.passt(eintrag.kennung) }
                .minByOrNull { abs(it.dauer - eintrag.kennung.dauer) }?.let { Playlistzeile(eintrag, it) }
        }
    }

    /** Bringt die Einträge in [reihenfolge] (die sichtbaren, umsortiert). Einträge, die darin fehlen, behalten ihren Platz. */
    fun ordne(playlist: Playlist, reihenfolge: List<Playlisteintrag>) = aendere(playlist) { heute ->
        val vorhanden = heute.eintraege.mapTo(HashSet()) { it.id }
        val neue = reihenfolge.filter { it.id in vorhanden }
        val ids = neue.mapTo(HashSet()) { it.id }
        val folge = neue.iterator()
        heute.copy(eintraege = heute.eintraege.map { if (it.id in ids && folge.hasNext()) folge.next() else it })
    }

    fun entferne(eintrag: Playlisteintrag, playlist: Playlist) =
        aendere(playlist) { heute -> heute.copy(eintraege = heute.eintraege.filter { it.id != eintrag.id }) }

    // Löschen

    /** Vergisst alles zum Buch, außer eine Datei in [bleibende] hat dieselbe Kennung. */
    internal fun vergiss(buch: Buch, bleibende: List<Buch>) {
        if (bleibende.any { it.kennung.passt(buch.kennung) }) return
        val alt = eintrag(buch.kennung) ?: return
        aendere { stand -> stand.copy(buecher = stand.buecher.filter { it !== alt }) }
    }

    /** Vergisst Bewertung und Playlisteinträge der Titel, außer eine Datei in [bleibende] passt dazu. */
    internal fun vergiss(titel: List<Titel>, bleibende: List<Titel>) {
        val weg = titel.map { it.kennung }.filter { kennung -> bleibende.none { it.kennung.passt(kennung) } }
        if (weg.isEmpty()) return
        fun trifft(kennung: Titelkennung) = weg.any { it.passt(kennung) }
        aendere { stand ->
            stand.copy(
                titel = stand.titel.filter { !trifft(it.kennung) },
                playlists = stand.playlists.map { liste -> liste.copy(eintraege = liste.eintraege.filter { !trifft(it.kennung) }) },
            )
        }
    }

    companion object {
        /** Wählbare Dauer des Überblendens in Sekunden; 0 heißt aus. */
        val ueberblendenBereich = 0..12
    }
}
