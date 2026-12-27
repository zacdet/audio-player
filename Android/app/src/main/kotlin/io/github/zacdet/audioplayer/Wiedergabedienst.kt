package io.github.zacdet.audioplayer

import android.app.PendingIntent
import android.content.Intent
import android.os.Looper
import android.view.KeyEvent
import androidx.annotation.OptIn
import androidx.core.content.IntentCompat
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.Player
import androidx.media3.common.SimpleBasePlayer
import androidx.media3.common.util.UnstableApi
import androidx.media3.session.CommandButton
import androidx.media3.session.MediaSession
import androidx.media3.session.MediaSessionService
import com.google.common.collect.ImmutableList
import com.google.common.util.concurrent.Futures
import com.google.common.util.concurrent.ListenableFuture
import io.github.zacdet.audioplayer.kern.Abspielinhalt
import io.github.zacdet.audioplayer.kern.Abspielsteuerung
import io.github.zacdet.audioplayer.kern.Modus

/**
 * Hält die Wiedergabe im Hintergrund am Leben und zeigt sie auf dem Sperrbildschirm, in der Benachrichtigung und auf
 * Bluetooth-Geräten. Tasten von dort gehen an die Abspielsteuerung.
 */
@OptIn(UnstableApi::class)
class Wiedergabedienst : MediaSessionService() {
    private var sitzung: MediaSession? = null
    private var modus: Modus? = null

    override fun onCreate() {
        super.onCreate()
        val zustand = this.zustand
        val spieler = Sitzungsspieler(zustand)
        val oeffnen = PendingIntent.getActivity(
            this, 0, Intent(this, Hauptaktivitaet::class.java), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val sitzung = MediaSession.Builder(this, spieler)
            .setSessionActivity(oeffnen)
            .setCallback(Tasten(zustand))
            .build()
        this.sitzung = sitzung
        zustand.beiSitzung = {
            spieler.neu()
            tastenAnordnen(sitzung, zustand.steuerung.geladen?.modus)
        }
        tastenAnordnen(sitzung, zustand.steuerung.geladen?.modus)
    }

    /** Hörbücher springen −15/+30 Sekunden, Musik wechselt den Titel (die Vorgabe von Media3). */
    private fun tastenAnordnen(sitzung: MediaSession, neu: Modus?) {
        if (neu == modus) return
        modus = neu
        sitzung.setMediaButtonPreferences(if (neu == Modus.HOERBUECHER) sprungtasten else ImmutableList.of())
    }

    override fun onGetSession(controllerInfo: MediaSession.ControllerInfo): MediaSession? = sitzung

    override fun onDestroy() {
        zustand.beiSitzung = null
        sitzung?.release()
        sitzung = null
        super.onDestroy()
    }

    /** Kopfhörer kennen nur „nächster“ und „voriger“; bei Hörbüchern springen sie. */
    private class Tasten(private val zustand: Zustand) : MediaSession.Callback {
        override fun onMediaButtonEvent(session: MediaSession, controllerInfo: MediaSession.ControllerInfo, intent: Intent): Boolean {
            if (zustand.steuerung.buch == null) return false
            val taste = IntentCompat.getParcelableExtra(intent, Intent.EXTRA_KEY_EVENT, KeyEvent::class.java) ?: return false
            val tue: () -> Unit = when (taste.keyCode) {
                KeyEvent.KEYCODE_MEDIA_NEXT -> zustand.steuerung::vorspringen
                KeyEvent.KEYCODE_MEDIA_PREVIOUS -> zustand.steuerung::zurueckspringen
                else -> return false
            }
            if (taste.action == KeyEvent.ACTION_DOWN) tue()
            return true
        }
    }

    private companion object {
        val sprungtasten: ImmutableList<CommandButton> = ImmutableList.of(
            CommandButton.Builder(CommandButton.ICON_SKIP_BACK_15)
                .setPlayerCommand(Player.COMMAND_SEEK_BACK)
                .setDisplayName("15 Sekunden zurück")
                .setSlots(CommandButton.SLOT_BACK)
                .build(),
            CommandButton.Builder(CommandButton.ICON_SKIP_FORWARD_30)
                .setPlayerCommand(Player.COMMAND_SEEK_FORWARD)
                .setDisplayName("30 Sekunden vor")
                .setSlots(CommandButton.SLOT_FORWARD)
                .build(),
        )
    }
}

/** Zeigt der Mediensitzung den Zustand der Abspielsteuerung, als wäre sie ein Player mit genau einem Eintrag. */
@OptIn(UnstableApi::class)
private class Sitzungsspieler(private val zustand: Zustand) : SimpleBasePlayer(Looper.getMainLooper()) {
    private val steuerung: Abspielsteuerung get() = zustand.steuerung

    fun neu() = invalidateState()

    override fun getState(): State {
        val inhalt = steuerung.geladen
        val bau = State.Builder()
            .setAvailableCommands(befehle(inhalt?.modus))
            .setPlayWhenReady(steuerung.spielt, Player.PLAY_WHEN_READY_CHANGE_REASON_USER_REQUEST)
            .setPlaybackParameters(PlaybackParameters(steuerung.tempo.toFloat()))
            .setSeekBackIncrementMs((Abspielsteuerung.SPRUNG_ZURUECK * 1000).toLong())
            .setSeekForwardIncrementMs((Abspielsteuerung.SPRUNG_VOR * 1000).toLong())
        if (inhalt == null) return bau.setPlaybackState(Player.STATE_IDLE).build()
        val stelle = (steuerung.position * 1000).toLong()
        return bau
            .setPlaybackState(Player.STATE_READY)
            .setPlaylist(listOf(eintrag(inhalt)))
            .setCurrentMediaItemIndex(0)
            .setContentPositionMs(
                if (steuerung.spielt) PositionSupplier.getExtrapolating(stelle, steuerung.tempo.toFloat())
                else PositionSupplier.getConstant(stelle),
            )
            .build()
    }

    private fun befehle(modus: Modus?): Player.Commands {
        val bau = Player.Commands.Builder().addAll(
            Player.COMMAND_PLAY_PAUSE, Player.COMMAND_STOP, Player.COMMAND_SEEK_IN_CURRENT_MEDIA_ITEM,
            Player.COMMAND_GET_CURRENT_MEDIA_ITEM, Player.COMMAND_GET_TIMELINE, Player.COMMAND_GET_METADATA,
            Player.COMMAND_RELEASE,
        )
        when (modus) {
            Modus.HOERBUECHER -> bau.addAll(Player.COMMAND_SEEK_BACK, Player.COMMAND_SEEK_FORWARD)
            Modus.MUSIK -> bau.addAll(Player.COMMAND_SEEK_TO_NEXT, Player.COMMAND_SEEK_TO_PREVIOUS)
            null -> Unit
        }
        return bau.build()
    }

    private fun eintrag(inhalt: Abspielinhalt): MediaItemData {
        val angaben = MediaMetadata.Builder().setTitle(inhalt.name)
        val kennung = when (inhalt) {
            is Abspielinhalt.EinBuch -> {
                angaben.setArtist(inhalt.buch.autor).setMediaType(MediaMetadata.MEDIA_TYPE_AUDIO_BOOK)
                "buch:${inhalt.buch.id}"
            }
            is Abspielinhalt.EinTitel -> {
                angaben.setArtist(inhalt.titel.kuenstler).setAlbumTitle(inhalt.titel.album).setMediaType(MediaMetadata.MEDIA_TYPE_MUSIC)
                "titel:${inhalt.titel.id}"
            }
        }
        zustand.sitzungscover(kennung, inhalt)?.let { angaben.setArtworkData(it, MediaMetadata.PICTURE_TYPE_FRONT_COVER) }
        val metadaten = angaben.build()
        return MediaItemData.Builder(kennung)
            .setMediaItem(MediaItem.Builder().setMediaId(kennung).setMediaMetadata(metadaten).build())
            .setMediaMetadata(metadaten)
            .setDurationUs((inhalt.dauer * C.MICROS_PER_SECOND).toLong())
            .setIsSeekable(true)
            .build()
    }

    override fun handleSetPlayWhenReady(playWhenReady: Boolean): ListenableFuture<*> {
        val buch = steuerung.buch
        when {
            !playWhenReady -> steuerung.pausieren()
            buch != null -> steuerung.abspielen(buch)
            else -> steuerung.fortsetzen()
        }
        return Futures.immediateVoidFuture()
    }

    override fun handleStop(): ListenableFuture<*> {
        steuerung.pausieren()
        return Futures.immediateVoidFuture()
    }

    /** Der Player gehört der App, nicht dem Dienst: Beim Ende des Dienstes ist hier nichts freizugeben. */
    override fun handleRelease(): ListenableFuture<*> = Futures.immediateVoidFuture()

    override fun handleSeek(mediaItemIndex: Int, positionMs: Long, seekCommand: Int): ListenableFuture<*> {
        when (seekCommand) {
            Player.COMMAND_SEEK_TO_NEXT -> steuerung.naechsterTitel()
            Player.COMMAND_SEEK_TO_PREVIOUS -> steuerung.vorigerTitel()
            Player.COMMAND_SEEK_BACK -> steuerung.zurueckspringen()
            Player.COMMAND_SEEK_FORWARD -> steuerung.vorspringen()
            else -> if (positionMs != C.TIME_UNSET) steuerung.spulen(positionMs / 1000.0)
        }
        return Futures.immediateVoidFuture()
    }
}
