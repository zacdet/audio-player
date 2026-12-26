package io.github.zacdet.audioplayer

import android.content.ComponentName
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.util.Log
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.runtime.LaunchedEffect
import androidx.core.content.IntentCompat
import androidx.lifecycle.lifecycleScope
import androidx.media3.session.MediaController
import androidx.media3.session.SessionToken
import com.google.common.util.concurrent.ListenableFuture
import io.github.zacdet.audioplayer.ui.Ansicht
import io.github.zacdet.audioplayer.ui.Darstellungsrahmen
import io.github.zacdet.audioplayer.ui.Hauptansicht
import io.github.zacdet.audioplayer.ui.istDunkel
import kotlinx.coroutines.launch

class Hauptaktivitaet : ComponentActivity() {
    private val ansicht by lazy { Ansicht(zustand) }
    private var verbindung: ListenableFuture<MediaController>? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent {
            Darstellungsrahmen(zustand.daten.darstellung) {
                val dunkel = istDunkel(zustand.daten.darstellung)
                LaunchedEffect(dunkel) {
                    val leiste = SystemBarStyle.auto(android.graphics.Color.TRANSPARENT, android.graphics.Color.TRANSPARENT) { dunkel }
                    enableEdgeToEdge(leiste, leiste)
                    window.isNavigationBarContrastEnforced = false
                }
                Hauptansicht(ansicht)
            }
        }
        if (savedInstanceState == null) nimmDateien(intent)
    }

    /** Die Verbindung startet den Wiedergabedienst; sobald etwas spielt, hält er sich selbst im Vordergrund. */
    override fun onStart() {
        super.onStart()
        verbindung = MediaController.Builder(this, SessionToken(this, ComponentName(this, Wiedergabedienst::class.java))).buildAsync()
    }

    override fun onResume() {
        super.onResume()
        zustand.einlesen()
    }

    override fun onStop() {
        verbindung?.let(MediaController::releaseFuture)
        verbindung = null
        super.onStop()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        nimmDateien(intent)
    }

    /** „Öffnen mit“ und „Teilen“ aus anderen Apps. */
    private fun nimmDateien(absicht: Intent) {
        val dateien = when (absicht.action) {
            Intent.ACTION_VIEW -> listOfNotNull(absicht.data)
            Intent.ACTION_SEND -> listOfNotNull(IntentCompat.getParcelableExtra(absicht, Intent.EXTRA_STREAM, Uri::class.java))
            Intent.ACTION_SEND_MULTIPLE -> IntentCompat.getParcelableArrayListExtra(absicht, Intent.EXTRA_STREAM, Uri::class.java).orEmpty()
            else -> return
        }.filter { it.scheme == "content" && it.authority?.startsWith(packageName) != true }
        Log.i("Lauscher", "${dateien.size} Dateien zum Importieren")
        lifecycleScope.launch { ansicht.importiereNachFrage(dateien) }
    }
}
