package io.github.zacdet.audioplayer.ui

import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.automirrored.rounded.LibraryBooks
import androidx.compose.material.icons.automirrored.rounded.PlaylistAdd
import androidx.compose.material.icons.automirrored.rounded.QueueMusic
import androidx.compose.material.icons.automirrored.rounded.ViewList
import androidx.compose.material.icons.outlined.ThumbDown
import androidx.compose.material.icons.outlined.ThumbUp
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.Album
import androidx.compose.material.icons.rounded.BookmarkAdd
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Delete
import androidx.compose.material.icons.rounded.DragHandle
import androidx.compose.material.icons.rounded.Edit
import androidx.compose.material.icons.rounded.Folder
import androidx.compose.material.icons.rounded.GraphicEq
import androidx.compose.material.icons.rounded.GridView
import androidx.compose.material.icons.rounded.Image
import androidx.compose.material.icons.rounded.KeyboardArrowDown
import androidx.compose.material.icons.rounded.Mic
import androidx.compose.material.icons.rounded.MoreVert
import androidx.compose.material.icons.rounded.MusicNote
import androidx.compose.material.icons.rounded.Pause
import androidx.compose.material.icons.rounded.Person
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.Remove
import androidx.compose.material.icons.rounded.RemoveCircleOutline
import androidx.compose.material.icons.rounded.Repeat
import androidx.compose.material.icons.rounded.RepeatOne
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material.icons.rounded.Settings
import androidx.compose.material.icons.rounded.Shuffle
import androidx.compose.material.icons.rounded.SkipNext
import androidx.compose.material.icons.rounded.SkipPrevious
import androidx.compose.material.icons.rounded.Speaker
import androidx.compose.material.icons.rounded.SwapHoriz
import androidx.compose.material.icons.rounded.SwapVert
import androidx.compose.material.icons.rounded.ThumbDown
import androidx.compose.material.icons.rounded.ThumbUp
import androidx.compose.ui.graphics.vector.ImageVector
import io.github.zacdet.audioplayer.kern.Bewertung

/** Alle Symbole der App an einer Stelle. */
object Symbole {
    val abspielen = Icons.Rounded.PlayArrow
    val pause = Icons.Rounded.Pause
    val weiter = Icons.Rounded.SkipNext
    val zurueck = Icons.Rounded.SkipPrevious
    val zufall = Icons.Rounded.Shuffle
    val wiederholen = Icons.Rounded.Repeat
    val einerWiederholen = Icons.Rounded.RepeatOne
    val ausgabe = Icons.Rounded.Speaker
    val runter = Icons.Rounded.KeyboardArrowDown
    val mehr = Icons.Rounded.MoreVert
    val liste = Icons.AutoMirrored.Rounded.ViewList
    val raster = Icons.Rounded.GridView
    val sortieren = Icons.Rounded.SwapVert
    val wechseln = Icons.Rounded.SwapHoriz
    val einstellungen = Icons.Rounded.Settings
    val plus = Icons.Rounded.Add
    val minus = Icons.Rounded.Remove
    val suchen = Icons.Rounded.Search
    val zurueckPfeil = Icons.AutoMirrored.Rounded.ArrowBack
    val schliessen = Icons.Rounded.Close
    val haken = Icons.Rounded.Check
    val loeschen = Icons.Rounded.Delete
    val stift = Icons.Rounded.Edit
    val person = Icons.Rounded.Person
    val buecher = Icons.AutoMirrored.Rounded.LibraryBooks
    val herausnehmen = Icons.Rounded.RemoveCircleOutline
    val note = Icons.Rounded.MusicNote
    val album = Icons.Rounded.Album
    val mikrofon = Icons.Rounded.Mic
    val alsNaechstes = Icons.AutoMirrored.Rounded.QueueMusic
    val zuPlaylist = Icons.AutoMirrored.Rounded.PlaylistAdd
    val bild = Icons.Rounded.Image
    val lesezeichen = Icons.Rounded.BookmarkAdd
    val griff = Icons.Rounded.DragHandle
    val ordner = Icons.Rounded.Folder
    val welle = Icons.Rounded.GraphicEq
}

fun Bewertung.symbol(gefuellt: Boolean): ImageVector = when (this) {
    Bewertung.GEFAELLT_MIR -> if (gefuellt) Icons.Rounded.ThumbUp else Icons.Outlined.ThumbUp
    Bewertung.GEFAELLT_MIR_NICHT -> if (gefuellt) Icons.Rounded.ThumbDown else Icons.Outlined.ThumbDown
}

val Bewertung.playlistname: String
    get() = when (this) {
        Bewertung.GEFAELLT_MIR -> "Gefällt mir"
        Bewertung.GEFAELLT_MIR_NICHT -> "Gefällt mir nicht"
    }
