package io.github.zacdet.audioplayer

import io.github.zacdet.audioplayer.kern.Album
import io.github.zacdet.audioplayer.kern.Buch
import io.github.zacdet.audioplayer.kern.Modus
import io.github.zacdet.audioplayer.kern.Titel

/** Wessen Cover gezeigt wird. */
sealed interface Coverquelle {
    val modus: Modus
    val kennung: String
    val vorhanden: Boolean

    /** Steht statt des Covers da und bestimmt die Ersatzfarbe. */
    val name: String

    data class VonBuch(val buch: Buch) : Coverquelle {
        override val modus get() = Modus.HOERBUECHER
        override val kennung get() = "buch:${buch.id}"
        override val vorhanden get() = buch.hatCover
        override val name get() = buch.name
    }

    data class VonTitel(val titel: Titel) : Coverquelle {
        override val modus get() = Modus.MUSIK
        override val kennung get() = "titel:${titel.id}"
        override val vorhanden get() = titel.hatCover
        override val name get() = titel.album
    }

    data class VonAlbum(val album: Album) : Coverquelle {
        override val modus get() = Modus.MUSIK
        override val kennung get() = "album:${album.id}"
        override val vorhanden get() = album.hatCover
        override val name get() = album.name
    }
}

/** Was gelöscht werden soll. */
sealed interface Loeschauftrag {
    val name: String
    val knopf: String
    val dateien: Int get() = 1
    val hinweis: String
        get() = if (dateien == 1) "Die Datei wird vom Handy entfernt." else "Die $dateien Dateien werden vom Handy entfernt."

    data class EinBuch(val buch: Buch) : Loeschauftrag {
        override val name get() = buch.name
        override val knopf get() = "Buch löschen"
    }

    data class EinTitel(val titel: Titel) : Loeschauftrag {
        override val name get() = titel.name
        override val knopf get() = "Titel löschen"
    }

    data class EinAlbum(val album: Album) : Loeschauftrag {
        override val name get() = album.name
        override val knopf get() = "Album löschen"
        override val dateien get() = album.titel.size
    }
}

fun titelzahl(anzahl: Int): String = if (anzahl == 1) "1 Titel" else "$anzahl Titel"
