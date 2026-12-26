package io.github.zacdet.audioplayer.kern

import kotlin.test.Test
import org.junit.jupiter.api.DisplayName

// Testpunkt 3: Bibliotheksdaten. Eigene Playlists hängen an der Titelkennung, nicht am Pfad.

@DisplayName("Bibliotheksdaten: eigene Playlists")
class PlaylistTest {
    private fun titel(name: String, nummer: Int = 1, pfad: String? = null): Titel {
        val pfad = pfad ?: "Album/${name}.mp3"
        return Titel(
            url = "/tmp/${pfad}", pfad = pfad, name = name, kuenstler = "Band", album = "Album",
            titelnummer = nummer, dauer = 200.0)
    }

    @Test
    @DisplayName("Eine neue Playlist ist leer; hinzugefügte Titel stehen in der Reihenfolge des Hinzufügens darin")
    fun anlegenUndHinzufuegen() {
        val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())
        val alle = listOf("Anton", "Berta", "Cäsar").mapIndexed { stelle, name -> titel(name, nummer = stelle + 1) }

        val playlist = daten.legePlaylistAn(name = "Zum Arbeiten")
        gleich(daten.playlists.map { it.name }, listOf("Zum Arbeiten"))
        wahr(daten.titelIn(playlist, alle).isEmpty())

        daten.fuegeHinzu(alle[2], playlist)
        daten.fuegeHinzu(alle[0], playlist)
        gleich(daten.titelIn(playlist, alle).map { it.name }, listOf("Cäsar", "Anton"))
    }

    @Test
    @DisplayName("Ein Titel steht höchstens einmal in einer Playlist")
    fun keineDoppelten() {
        val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())
        val anton = titel("Anton")
        val playlist = daten.legePlaylistAn(name = "Ruhig")

        wahr(daten.fuegeHinzu(anton, playlist))
        wahr(daten.enthaelt(playlist, anton))
        wahr(!daten.fuegeHinzu(anton, playlist))
        gleich(daten.titelIn(playlist, listOf(anton)).map { it.name }, listOf("Anton"))
    }

    @Test
    @DisplayName("Sortieren: die Titel stehen danach in der neuen Reihenfolge")
    fun sortieren() {
        val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())
        val alle = listOf("Anton", "Berta", "Cäsar").mapIndexed { stelle, name -> titel(name, nummer = stelle + 1) }
        val playlist = daten.legePlaylistAn(name = "Ruhig", titel = alle)

        val zeilen = daten.zeilen(playlist, alle)
        daten.ordne(playlist, listOf(zeilen[2].eintrag, zeilen[0].eintrag, zeilen[1].eintrag))
        gleich(daten.titelIn(playlist, alle).map { it.name }, listOf("Cäsar", "Anton", "Berta"))

        daten.entferne(zeilen[0].eintrag, playlist)
        gleich(daten.titelIn(playlist, alle).map { it.name }, listOf("Cäsar", "Berta"))
    }

    @Test
    @DisplayName("Fehlt die Datei eines Eintrags gerade, bleibt er beim Sortieren an seinem Platz und kommt zurück")
    fun fehlenderEintragBleibt() {
        val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())
        val alle = listOf("Anton", "Berta", "Cäsar").mapIndexed { stelle, name -> titel(name, nummer = stelle + 1) }
        val playlist = daten.legePlaylistAn(name = "Ruhig", titel = alle)

        // Berta fehlt gerade in der Bibliothek.
        val ohneBerta = listOf(alle[0], alle[2])
        val zeilen = daten.zeilen(playlist, ohneBerta)
        gleich(zeilen.map { it.titel.name }, listOf("Anton", "Cäsar"))
        daten.ordne(playlist, listOf(zeilen[1].eintrag, zeilen[0].eintrag))

        gleich(daten.titelIn(playlist, alle).map { it.name }, listOf("Cäsar", "Berta", "Anton"))
    }

    @Test
    @DisplayName("Playlists stehen nach Name; umbenannt behält eine Playlist ihre Titel, gelöscht ist sie weg")
    fun umbenennenUndLoeschen() {
        val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())
        val anton = titel("Anton")
        val zug = daten.legePlaylistAn(name = "Zugfahrt", titel = listOf(anton))
        val arbeit = daten.legePlaylistAn(name = "  Arbeit ")
        val leer = daten.legePlaylistAn(name = "")
        gleich(daten.playlists.map { it.name }, listOf("Arbeit", "Neue Playlist", "Zugfahrt"))

        daten.benenne(zug, "Autofahrt")
        daten.benenne(arbeit, "   ")
        gleich(daten.playlists.map { it.name }, listOf("Arbeit", "Autofahrt", "Neue Playlist"))
        gleich(daten.titelIn(zug, listOf(anton)).map { it.name }, listOf("Anton"))

        daten.loesche(leer)
        gleich(daten.playlists.map { it.name }, listOf("Arbeit", "Autofahrt"))
        wahr(!daten.fuegeHinzu(anton, leer))
        gleich(daten.playlists.map { it.name }, listOf("Arbeit", "Autofahrt"))
    }

    @Test
    @DisplayName("Playlists und ihre Reihenfolge überstehen Umbenennen und Verschieben der Datei und einen Neustart")
    fun umbenennenUndNeustart() {
        val musik = musikfixtures
        val ordner = neuerOrdner()
        kopiere(musik, ordner)
        val ablage = temporaereAblage()

        val vorher = musik(ordner)
        val daten = Bibliotheksdaten(testspeicher(ablage))
        val playlist = daten.legePlaylistAn(name = "Autofahrt")
        for (name in listOf("Zweiter Titel", "Eins", "Erster Titel")) {
            daten.fuegeHinzu((vorher.titel.firstOrNull { it.name == name })!!, playlist)
        }
        val zeilen = daten.zeilen(playlist, vorher.titel)
        daten.ordne(playlist, listOf(zeilen[1].eintrag, zeilen[0].eintrag, zeilen[2].eintrag))
        daten.loesche(daten.legePlaylistAn(name = "Gelöscht"))

        ordner.resolve("Woanders").mkdirs()
        verschiebe(ordner.resolve("Testalbum/02 Zweiter Titel.mp3"),
            ordner.resolve("Woanders/umbenannt.mp3"))

        // Frisch geöffnete Ablage und neu eingelesener Ordner, wie nach einem Neustart der App.
        val nachher = musik(ordner)
        val neu = Bibliotheksdaten(testspeicher(ablage))
        val wieder = (neu.playlists.firstOrNull())!!
        gleich(neu.playlists.map { it.name }, listOf("Autofahrt"))
        val titel = neu.titelIn(wieder, nachher.titel)
        gleich(titel.map { it.name }, listOf("Eins", "Zweiter Titel", "Erster Titel"))
        gleich(titel.map { it.pfad }[1], "Woanders/umbenannt.mp3")
    }
}
