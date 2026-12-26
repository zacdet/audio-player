package io.github.zacdet.audioplayer.kern

import kotlin.test.Test
import org.junit.jupiter.api.DisplayName

// Single oder Album (#65): Regel aus Tags und Titelnamen, deine Wahl geht vor.

@DisplayName("Albumart: Single oder Album")
class AlbumartTest {
    private fun titel(name: String, album: String = "Album", jahr: Int? = null): Titel {
        return Titel(
            url = "/Musik/${album}/${name}.mp3", pfad = "${album}/${name}.mp3", name = name,
            kuenstler = "Band", album = album, jahr = jahr, dauer = 180.0)
    }

    private fun album(namen: List<String>, name: String = "Album"): Album {
        return Album(name = name, kuenstler = "Band", titel = namen.map { titel(it, album = name) })
    }

    @Test
    @DisplayName("Ein Titel ist eine Single")
    fun einTitel() {
        gleich(album(listOf("Song")).artNachRegel, Albumart.SINGLE)
    }

    @Test
    @DisplayName("Versionen desselben Songs sind eine Single")
    fun versionen() {
        val versionen = album(listOf(
            "Song", "Song (Acoustic)", "Song - Live", "Song [Extended Mix]", "song feat. Gast", "Song (Remix) - Radio Edit",
        ))
        gleich(versionen.artNachRegel, Albumart.SINGLE)
    }

    @Test
    @DisplayName("Verschiedene Songs sind ein Album")
    fun verschiedeneSongs() {
        gleich(album(listOf("Song", "Anderer Song")).artNachRegel, Albumart.ALBUM)
        gleich(album(listOf("Song", "Songs of Love")).artNachRegel, Albumart.ALBUM)
    }

    @Test
    @DisplayName("Albumname „… - Single“ oder „(Single)“ macht es zur Single, „- EP“ zum Album")
    fun albumname() {
        gleich(album(listOf("Eins", "Zwei"), name = "Song - Single").artNachRegel, Albumart.SINGLE)
        gleich(album(listOf("Eins", "Zwei"), name = "Song (Single)").artNachRegel, Albumart.SINGLE)
        gleich(album(listOf("Eins"), name = "Song - EP").artNachRegel, Albumart.ALBUM)
    }

    @Test
    @DisplayName("Der MusicBrainz-Typ aus ID3, Vorbis und iTunes geht der Namensregel vor")
    fun tags() {
        val ordner = fixtures.resolve("Albumart")
        val bibliothek = musik(ordner)
        val arten = bibliothek.alben.associate { it.name to it.artNachRegel }

        gleich(arten["Tag Single MP3"], Albumart.SINGLE)
        gleich(arten["Tag Single FLAC"], Albumart.SINGLE)
        gleich(arten["Tag Single M4A"], Albumart.SINGLE)
        gleich(arten["Tag Album"], Albumart.ALBUM)
    }

    @Test
    @DisplayName("Deine Wahl geht der Regel vor, bleibt gespeichert und fällt weg, wenn sie der Regel gleicht")
    fun eigeneWahl() {
        val speicher = SpeicherImArbeitsspeicher()
        val daten = Bibliotheksdaten(speicher)
        val ep = album(listOf("Eins", "Zwei"), name = "Kleine EP")
        val single = album(listOf("Song"), name = "Song")
        gleich(daten.art(ep), Albumart.ALBUM)

        daten.setze(Albumart.SINGLE, ep)
        daten.setze(Albumart.ALBUM, single)
        gleich(daten.art(ep), Albumart.SINGLE)
        gleich(daten.art(single), Albumart.ALBUM)
        gleich(Bibliotheksdaten(speicher).art(ep), Albumart.SINGLE, "nach Neustart")

        daten.setze(Albumart.SINGLE, single)
        gleich(speicher.gemerktes.albumarten.size, 1, "die Wahl gleich der Regel wird nicht gemerkt")
    }

    @Test
    @DisplayName("Alben und Singles getrennt, je nach Jahr, ohne Jahr am Ende")
    fun trennen() {
        val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())
        val alben = listOf(
            Album(name = "Spät", kuenstler = "Band", titel = listOf(titel("A", album = "Spät", jahr = 2020), titel("B", album = "Spät"))),
            Album(name = "Früh", kuenstler = "Band", titel = listOf(titel("A", album = "Früh", jahr = 2001), titel("C", album = "Früh"))),
            Album(name = "Ohne Jahr", kuenstler = "Band", titel = listOf(titel("D", album = "Ohne Jahr"), titel("E", album = "Ohne Jahr"))),
            album(listOf("Hit"), name = "Hit"),
        )
        val (nurAlben, singles) = daten.getrennt(alben, nachJahr = true)
        gleich(nurAlben.map { it.name }, listOf("Früh", "Spät", "Ohne Jahr"))
        gleich(singles.map { it.name }, listOf("Hit"))
        gleich(daten.getrennt(alben, nachJahr = false).first.map { it.name }, listOf("Spät", "Früh", "Ohne Jahr"))
    }
}
