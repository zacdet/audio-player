package io.github.zacdet.audioplayer

import android.content.Context
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import androidx.annotation.OptIn
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.PlaybackException
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
import androidx.media3.extractor.DefaultExtractorsFactory
import io.github.zacdet.audioplayer.kern.AudioEngine
import io.github.zacdet.audioplayer.kern.Modus
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

/**
 * Die Audio-Engine der App: ein ExoPlayer hinter der Schnittstelle des Kerns. Seine Playlist hält höchstens die
 * aktuelle und die vorgemerkte Datei; so geht Musik lückenlos weiter.
 *
 * Überblenden braucht einen zweiten Player: Der laufende wird zum ausklingenden und leiser, ein neuer übernimmt mit
 * der nächsten Datei und wird lauter. Danach ist der neue der einzige.
 */
@OptIn(UnstableApi::class)
class Media3Engine(private val context: Context) : AudioEngine {
    override var beiFortschritt: ((Double) -> Unit)? = null
    override var beiEnde: (() -> Unit)? = null
    override var beiWechsel: (() -> Unit)? = null
    override var beiAnhalten: (() -> Unit)? = null

    /** Die Datei ließ sich nicht abspielen; die Wiedergabe hat angehalten. */
    var beiFehler: (() -> Unit)? = null

    private val handler = Handler(Looper.getMainLooper())
    private var tempo = 1f

    /** Der Player, der die aktuelle Datei spielt und alles meldet. */
    private var player = neuerPlayer()

    /** Während einer Überblendung der leiser werdende. */
    private var ausklingend: ExoPlayer? = null

    private class Vormerkung(val url: String, val dauer: Double)

    /** Mit Überblenden vorgemerkt: steht nicht in der Playlist, sondern startet kurz vor dem Ende im eigenen Player. */
    private var ueberblendVormerkung: Vormerkung? = null

    /** Nach [laden] mit Überblenden: So lange wird die neue Datei beim Start lauter. */
    private var einblendenBeimStart: Double? = null

    private class Rampe(val player: ExoPlayer, val von: Float, val nach: Float, val beginn: Long, val dauer: Long)

    private val rampen = mutableListOf<Rampe>()

    private fun neuerPlayer(): ExoPlayer = ExoPlayer.Builder(context)
        .setLooper(Looper.getMainLooper())
        // MP3 ohne Sprungtabelle: Bei fester Bitrate lässt sich die Stelle ausrechnen.
        .setMediaSourceFactory(DefaultMediaSourceFactory(context, DefaultExtractorsFactory().setConstantBitrateSeekingEnabled(true)))
        // Den Audiofokus verwaltet die Engine selbst: Beim Überblenden laufen zwei Player zugleich.
        .setAudioAttributes(
            AudioAttributes.Builder().setUsage(C.USAGE_MEDIA).setContentType(C.AUDIO_CONTENT_TYPE_MUSIC).build(), false,
        )
        .setHandleAudioBecomingNoisy(true)
        .setWakeMode(C.WAKE_MODE_LOCAL)
        .build()
        .also { it.playbackParameters = PlaybackParameters(tempo) }

    /** Meldungen des aktuellen Players; ein abgelöster hört nicht mehr zu. */
    private val meldungen: Player.Listener by lazy {
        object : Player.Listener {
            override fun onMediaItemTransition(mediaItem: MediaItem?, reason: Int) {
                if (reason != Player.MEDIA_ITEM_TRANSITION_REASON_AUTO) return
                // Lückenlos weiter: Die ausgespielte Datei fällt aus der Playlist.
                if (player.currentMediaItemIndex > 0) player.removeMediaItems(0, player.currentMediaItemIndex)
                beiWechsel?.invoke()
            }

            override fun onPlaybackStateChanged(playbackState: Int) {
                if (playbackState == Player.STATE_ENDED && player.playWhenReady) zuEnde()
            }

            override fun onPlayWhenReadyChanged(playWhenReady: Boolean, reason: Int) {
                if (!playWhenReady && reason == Player.PLAY_WHEN_READY_CHANGE_REASON_AUDIO_BECOMING_NOISY) vomSystemAngehalten()
            }

            override fun onPlayerError(error: PlaybackException) {
                Log.w(MARKE, "Wiedergabe gescheitert", error)
                vomSystemAngehalten()
                beiFehler?.invoke()
            }
        }
    }

    // Audiofokus

    private val audio = context.getSystemService(AudioManager::class.java)
    private val fokus = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
        .setAudioAttributes(
            android.media.AudioAttributes.Builder()
                .setUsage(android.media.AudioAttributes.USAGE_MEDIA)
                .setContentType(android.media.AudioAttributes.CONTENT_TYPE_MUSIC)
                .build(),
        )
        .setOnAudioFocusChangeListener({ aenderung ->
            // Anruf oder andere App: anhalten wie auf dem iPhone. Kurze Ansagen macht Android selbst leiser.
            if (aenderung == AudioManager.AUDIOFOCUS_LOSS || aenderung == AudioManager.AUDIOFOCUS_LOSS_TRANSIENT) vomSystemAngehalten()
        }, handler)
        .build()

    private fun vomSystemAngehalten() {
        blendenBeenden()
        player.pause()
        ruhen()
        beiAnhalten?.invoke()
    }

    private fun ruhen() {
        handler.removeCallbacks(takt)
        handler.removeCallbacks(nochmal)
        audio.abandonAudioFocusRequest(fokus)
    }

    // Befehle

    override fun laden(url: String, modus: Modus, position: Double, ueberblenden: Double) {
        blendenBeenden()
        if (ueberblenden > 0 && player.isPlaying) {
            abloesen(ueberblenden)
            einblendenBeimStart = ueberblenden
        } else {
            player.pause()
        }
        ueberblendVormerkung = null
        player.setMediaItem(MediaItem.fromUri(url), millis(position))
        player.prepare()
    }

    override fun vormerken(url: String?, ueberblenden: Double) {
        if (player.mediaItemCount > 1) player.removeMediaItems(player.currentMediaItemIndex + 1, player.mediaItemCount)
        ueberblendVormerkung = null
        when {
            url == null -> Unit
            // Nicht in die Playlist: Die Datei startet vor dem Ende in einem eigenen Player.
            ueberblenden > 0 -> ueberblendVormerkung = Vormerkung(url, ueberblenden)
            else -> player.addMediaItem(MediaItem.fromUri(url))
        }
    }

    override fun entladen() {
        blendenBeenden()
        ueberblendVormerkung = null
        player.pause()
        player.stop()
        player.clearMediaItems()
        ruhen()
    }

    override fun abspielen() {
        handler.removeCallbacks(nochmal)
        fokusversuche = 0
        starten()
    }

    private var fokusversuche = 0
    private val nochmal = Runnable { starten() }

    private fun starten() {
        if (audio.requestAudioFocus(fokus) != AudioManager.AUDIOFOCUS_REQUEST_GRANTED) {
            // Ab Android 15 bekommt den Fokus nur, wer sichtbar ist oder einen Vordergrunddienst hat. Nach langer
            // Pause startet der Dienst erst, wenn die Steuerung „spielt“ meldet: deshalb kurz darauf noch einmal.
            // Bleibt es dabei (etwa während eines Anrufs), hält die Wiedergabe an.
            if (fokusversuche++ < FOKUSVERSUCHE) handler.postDelayed(nochmal, FOKUSPAUSE) else handler.post { vomSystemAngehalten() }
            return
        }
        einblendenBeimStart?.let {
            einblendenBeimStart = null
            player.volume = 0f
            rampe(player, 1f, it)
        }
        // Nach einem Fehler steht der Player still, bis er neu ansetzt.
        if (player.playbackState == Player.STATE_IDLE) player.prepare()
        player.play()
        if (player.playbackState == Player.STATE_ENDED) handler.post { if (player.playWhenReady) zuEnde() }
        handler.removeCallbacks(takt)
        handler.postDelayed(takt, TAKT)
    }

    override fun pausieren() {
        blendenBeenden()
        player.pause()
        ruhen()
    }

    override fun spulen(position: Double) {
        if (einblendenBeimStart == null) blendenBeenden()
        player.seekTo(millis(position))
    }

    override fun setzeTempo(tempo: Double) {
        this.tempo = tempo.toFloat()
        player.playbackParameters = PlaybackParameters(this.tempo)
    }

    // Fortschritt und Ende

    private var letzteMeldung = 0L

    /** Prüft oft, ob die Überblendung beginnen muss, und meldet einmal je Sekunde den Fortschritt. */
    private val takt = object : Runnable {
        override fun run() {
            handler.postDelayed(this, TAKT)
            if (!player.isPlaying) return
            val jetzt = SystemClock.elapsedRealtime()
            val stelle = player.currentPosition / 1000.0
            if (jetzt - letzteMeldung >= 1000) {
                letzteMeldung = jetzt
                beiFortschritt?.invoke(stelle)
            }
            val vormerkung = ueberblendVormerkung ?: return
            if (player.duration == C.TIME_UNSET) return
            val rest = player.duration / 1000.0 - stelle
            if (rest <= vormerkung.dauer) ueberblendungStarten(max(rest, 0.0))
        }
    }

    private fun zuEnde() {
        // Die Überblendung hat nicht rechtzeitig begonnen (etwa ein Sprung bis ans Ende): Die nächste startet jetzt.
        if (ueberblendVormerkung != null) return ueberblendungStarten(0.0)
        player.pause()
        ruhen()
        beiEnde?.invoke()
    }

    // Überblenden

    /**
     * Die vorgemerkte Datei startet leise in einem neuen Player, der bisherige klingt in [rest] Sekunden aus. Die
     * Steuerung erfährt den Wechsel sofort: Ab jetzt ist die neue Datei die aktuelle.
     */
    private fun ueberblendungStarten(rest: Double) {
        val vormerkung = ueberblendVormerkung ?: return
        ueberblendVormerkung = null
        blendenBeenden()
        if (rest > 0) {
            abloesen(rest)
            // Beide über dieselbe Zeit, sonst sackt die Lautstärke ab.
            player.volume = 0f
            rampe(player, 1f, rest)
        }
        player.setMediaItem(MediaItem.fromUri(vormerkung.url))
        player.prepare()
        player.play()
        Log.d(MARKE, "Überblenden $rest s (eingestellt ${vormerkung.dauer} s)")
        beiWechsel?.invoke()
    }

    /** Der laufende Player klingt über [dauer] aus, ein neuer übernimmt alle Meldungen. */
    private fun abloesen(dauer: Double) {
        val alt = player
        alt.removeListener(meldungen)
        if (alt.mediaItemCount > 1) alt.removeMediaItems(alt.currentMediaItemIndex + 1, alt.mediaItemCount)
        ausklingend = alt
        rampe(alt, 0f, dauer)
        player = neuerPlayer().also { it.addListener(meldungen) }
    }

    /** Beendet jede Blende sofort: Der ausklingende Player verstummt, der aktuelle spielt in voller Lautstärke. */
    private fun blendenBeenden() {
        rampen.clear()
        handler.removeCallbacks(rampentakt)
        einblendenBeimStart = null
        ausklingend?.release()
        ausklingend = null
        player.volume = 1f
    }

    private fun rampe(ziel: ExoPlayer, nach: Float, dauer: Double) {
        rampen.removeAll { it.player === ziel }
        rampen.add(Rampe(ziel, ziel.volume, nach, SystemClock.elapsedRealtime(), max(millis(dauer), 50)))
        handler.removeCallbacks(rampentakt)
        handler.post(rampentakt)
    }

    /** Lautstärke mit gleicher Leistung, damit die Mitte nicht einsackt. */
    private val rampentakt = object : Runnable {
        override fun run() {
            val jetzt = SystemClock.elapsedRealtime()
            for (rampe in rampen) {
                val anteil = min((jetzt - rampe.beginn).toFloat() / rampe.dauer, 1f)
                val winkel = anteil * PI.toFloat() / 2
                val kurve = if (rampe.nach == 1f) sin(winkel) else 1 - cos(winkel)
                rampe.player.volume = rampe.von + (rampe.nach - rampe.von) * kurve
            }
            val fertig = rampen.filter { jetzt - it.beginn >= it.dauer }
            rampen.removeAll(fertig)
            if (fertig.any { it.player === ausklingend }) {
                ausklingend?.release()
                ausklingend = null
            }
            if (rampen.isNotEmpty()) handler.postDelayed(this, 30)
        }
    }

    init {
        player.addListener(meldungen)
    }

    private companion object {
        const val MARKE = "Lauscher"
        const val TAKT = 200L
        const val FOKUSVERSUCHE = 6
        const val FOKUSPAUSE = 250L
        fun millis(sekunden: Double): Long = (sekunden * 1000).toLong()
    }
}
