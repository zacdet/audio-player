package io.github.zacdet.audioplayer.kern

import java.io.File
import kotlin.test.Test
import org.junit.jupiter.api.DisplayName

// Testpunkt 1, Korrekturen: Vorrang Korrektur → Tags → Ordner/Dateiname.

@DisplayName("Bibliothek: Vorrang der Korrekturen")
class KorrekturVorrangTest {
    private val hoerbuecher: File get() = hoerbuchfixtures

    // Die Bücher des Fixtures mit den Korrekturen aus `daten`.
    private fun buecher(daten: Bibliotheksdaten): List<Buch> {
        return daten.korrigiert(buecher(hoerbuecher))
    }

    private fun buch(pfad: String, buecher: List<Buch>): Buch {
        return (buecher.firstOrNull { it.pfad == pfad })!!
    }

    private val band2 = "Die Testreihe/Band 2 [dQw4w9WgXcQ].m4b"
    private val ohneTitel = "Ohne Titel [aBcDeFgHiJ0].mp3"

    @Test
    @DisplayName("Name: Korrektur vor Titel-Tag vor Dateiname")
    fun name() {
        val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())
        val vorher = buecher(daten)
        // Ohne Korrektur: Titel-Tag bzw. Dateiname ohne YouTube-ID.
        gleich(buch(band2, vorher).name, "Der zweite Band")
        gleich(buch(ohneTitel, vorher).name, "Ohne Titel")

        daten.benenne(buch(band2, vorher), "Band zwei")
        daten.benenne(buch(ohneTitel, vorher), "Stille")

        val nachher = buecher(daten)
        gleich(buch(band2, nachher).name, "Band zwei")
        gleich(buch(band2, nachher).originalname, "Der zweite Band")
        gleich(buch(ohneTitel, nachher).name, "Stille")
    }

    @Test
    @DisplayName("Serie: Korrektur vor SERIES-Tag vor Ordner; neu Zugeordnete kommen ans Ende")
    fun serie() {
        val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())
        val vorher = buecher(daten)
        // Ohne Korrektur: „Band 2“ liegt im Ordner „Die Testreihe“, sein Tag sagt „Die Tagreihe“.
        gleich(Hoerbuchordnung.serien(vorher).map { it.name }, listOf("Die Tagreihe"))

        // „Ohne Titel“ hat weder Tag noch Ordner und kommt ans Ende der Tagreihe.
        daten.fuegeZuSerie(buch(ohneTitel, vorher), "Die Tagreihe", vorher)
        val mitDreien = Hoerbuchordnung.serien(buecher(daten))
        gleich(mitDreien.map { it.name }, listOf("Die Tagreihe"))
        gleich(mitDreien.firstOrNull()?.buecher?.map { it.name }, listOf("Die lose Folge", "Der zweite Band", "Ohne Titel"))

        // Eine Korrektur schlägt das SERIES-Tag.
        daten.fuegeZuSerie(buch(band2, vorher), "Andere Reihe", buecher(daten))
        val serien = Hoerbuchordnung.serien(buecher(daten))
        gleich(serien.map { it.name }, listOf("Andere Reihe", "Die Tagreihe"))
        gleich(serien.firstOrNull()?.buecher?.map { it.name }, listOf("Der zweite Band"))
        gleich(serien.lastOrNull()?.buecher?.map { it.name }, listOf("Die lose Folge", "Ohne Titel"))
    }

    @Test
    @DisplayName("Aus der Serie entfernt bleibt ein Buch ohne Serie, gleich ob Tag oder Ordner")
    fun ausSerieEntfernen() {
        val ordner = neuerOrdner()
        for (pfad in listOf("Ordnerreihe/1 Eins.mp3", "Ordnerreihe/2 Zwei.mp3")) {
            val ziel = ordner.resolve(pfad)
            ziel.parentFile.mkdirs()
            kopiere(hoerbuecher.resolve(ohneTitel), ziel)
        }
        kopiere(hoerbuecher.resolve("Lose Folge.m4b"), ordner.resolve("Lose Folge.m4b"))
        val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())
        val vorher = buecher(ordner)
        gleich(Hoerbuchordnung.serien(vorher).map { it.name }, listOf("Die Tagreihe", "Ordnerreihe"))

        daten.entferneAusSerie(buch("Ordnerreihe/1 Eins.mp3", vorher))
        daten.entferneAusSerie(buch("Lose Folge.m4b", vorher))

        val nachher = daten.korrigiert(buecher(ordner))
        gleich(Hoerbuchordnung.serien(nachher).map { it.name }, listOf("Ordnerreihe"))
        gleich(Hoerbuchordnung.serien(nachher).firstOrNull()?.buecher?.map { it.pfad }, listOf("Ordnerreihe/2 Zwei.mp3"))
        // „Ordnerreihe“ hat nur noch einen Band und erscheint deshalb als Buch.
        gleich(Hoerbuchordnung.eintraege(nachher).map { it.name }, listOf("1 Eins", "2 Zwei", "Die lose Folge"))
    }

    @Test
    @DisplayName("Reihenfolge: deine Reihenfolge vor PART-Tag vor Nummer im Dateinamen")
    fun reihenfolge() {
        val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())
        val vorher = buecher(daten)
        val tagreihe = (Hoerbuchordnung.serien(vorher).firstOrNull())!!
        gleich(tagreihe.buecher.map { it.name }, listOf("Die lose Folge", "Der zweite Band"))

        daten.ordne(tagreihe.buecher.reversed())

        val nachher = Hoerbuchordnung.serien(buecher(daten))
        gleich(nachher.firstOrNull()?.buecher?.map { it.name }, listOf("Der zweite Band", "Die lose Folge"))
    }

    @Test
    @DisplayName("Nach deiner Reihenfolge neu hinzugekommene Bände stehen hinten, auch mit kleiner Nummer")
    fun neuerBandNachUmsortieren() {
        val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())
        fun band(pfad: String, teil: String? = null): Buch {
            return Buch(
                url = "/Hörbücher/${pfad}", pfad = pfad,
                originalname = pfad.substringAfterLast('/'), dauer = 60.0, teilAusTag = teil
            )
        }
        val eins = band("Reihe/1 Eins.mp3"); val zwei = band("Reihe/2 Zwei.mp3"); val drei = band("Reihe/3 Drei.mp3")
        daten.ordne(listOf(drei, eins, zwei))

        // Später kommt eine Datei mit Nummer 1 dazu; deine Reihenfolge bleibt vorn.
        val serien = Hoerbuchordnung.serien(daten.korrigiert(listOf(eins, zwei, drei, band("Reihe/Neu.mp3", teil = "1"))))

        gleich(serien.firstOrNull()?.buecher?.map { it.pfad }, listOf(
            "Reihe/3 Drei.mp3", "Reihe/1 Eins.mp3", "Reihe/2 Zwei.mp3", "Reihe/Neu.mp3",
        ))
    }
}

// Testpunkt 3, Korrekturen in den Bibliotheksdaten: Sie hängen an der Buchkennung aus dem
// Originalnamen und ändern die Datei nie.

@DisplayName("Bibliotheksdaten: Korrekturen")
class KorrekturDatenTest {
    // Eine Kopie des Hörbücher-Fixtures, die der Test umbauen darf.
    private fun eigenerQuellordner(): File {
        val quelle = hoerbuchfixtures
        val ziel = neuerOrdner()
        kopiere(quelle, ziel)
        return ziel
    }

    private fun buch(originalname: String, ordner: File, daten: Bibliotheksdaten): Buch {
        val buecher = daten.korrigiert(buecher(ordner))
        return (buecher.firstOrNull { it.originalname == originalname })!!
    }

    @Test
    @DisplayName("Korrekturen überstehen Neustart, Neu-Einlesen und Umbenennen der Datei")
    fun nachNeustartUndUmbenennen() {
        val ablage = temporaereAblage()
        val ordner = eigenerQuellordner()

        val vorher = Bibliotheksdaten(testspeicher(ablage))
        val alle = vorher.korrigiert(buecher(ordner))
        val band = buch("Der zweite Band", ordner, daten = vorher)
        val lose = buch("Die lose Folge", ordner, daten = vorher)
        vorher.benenne(band, "Band zwei")
        vorher.fuegeZuSerie(buch("Ohne Titel", ordner, daten = vorher), "Die Tagreihe", alle)
        val tagreihe = (Hoerbuchordnung.serien(vorher.korrigiert(buecher(ordner))).firstOrNull())!!
        gleich(tagreihe.buecher.map { it.originalname }, listOf("Die lose Folge", "Der zweite Band", "Ohne Titel"))
        vorher.ordne(listOf(tagreihe.buecher[1], tagreihe.buecher[2], tagreihe.buecher[0]))
        vorher.entferneAusSerie(lose)

        verschiebe(ordner.resolve("Die Testreihe/Band 2 [dQw4w9WgXcQ].m4b"),
            ordner.resolve("Zweiter Band.m4b"))

        // Frisch geöffnete Ablage und neu eingelesener Ordner, wie nach einem Neustart der App.
        val nachher = Bibliotheksdaten(testspeicher(ablage))
        val buecher = nachher.korrigiert(buecher(ordner))
        gleich(buecher.firstOrNull { it.pfad == "Zweiter Band.m4b" }?.name, "Band zwei")
        val serien = Hoerbuchordnung.serien(buecher)
        gleich(serien.map { it.name }, listOf("Die Tagreihe"))
        gleich(serien.firstOrNull()?.buecher?.map { it.name }, listOf("Band zwei", "Ohne Titel"))
        gleich(buecher.firstOrNull { it.originalname == "Die lose Folge" }?.serienname, null)
    }

    @Test
    @DisplayName("Erkennung nutzt nach dem Umbenennen in der App weiter den Originalnamen")
    fun erkennungUeberOriginalname() {
        val ordner = eigenerQuellordner()
        val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())
        val vorher = buch("Der zweite Band", ordner, daten = daten)
        daten.merkePosition(1.5, vorher)

        daten.benenne(vorher, "Band zwei")
        val umbenannt = buch("Der zweite Band", ordner, daten = daten)
        gleich(umbenannt.name, "Band zwei")
        gleich(umbenannt.kennung, vorher.kennung)
        gleich(umbenannt.kennung, Buchkennung.aus("Der zweite Band", dauer = vorher.dauer))
        gleich(daten.position(umbenannt), 1.5)

        // Eine zweite Korrektur trifft denselben Eintrag, statt einen neuen anzulegen.
        daten.benenne(umbenannt, "Band 2")
        val nochmal = buch("Der zweite Band", ordner, daten = daten)
        gleich(nochmal.name, "Band 2")
        gleich(daten.position(nochmal), 1.5)

        // Leer oder der Originalname hebt die Korrektur auf.
        daten.benenne(nochmal, "  ")
        gleich(buch("Der zweite Band", ordner, daten = daten).name, "Der zweite Band")
    }

    @Test
    @DisplayName("Player und Mini-Player zeigen den neuen Namen, auch für das geladene Buch")
    fun geladenesBuchUmbenennen() {
        val ordner = eigenerQuellordner()
        val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())
        val steuerung = Abspielsteuerung(engine = FakeEngine(), daten = daten)
        steuerung.wechsleModus(Modus.HOERBUECHER)
        val band = buch("Der zweite Band", ordner, daten = daten)
        val lose = buch("Die lose Folge", ordner, daten = daten)

        // Nach einem Neustart: nur im Mini-Player, nicht geladen.
        steuerung.zuletztGespielt(lose)
        steuerung.benenne(lose, "Lose")
        gleich(steuerung.miniPlayer?.inhalt?.name, "Lose")

        steuerung.abspielen(band)
        steuerung.benenne(band, "Band zwei")
        gleich(steuerung.buch?.name, "Band zwei")
        gleich(steuerung.miniPlayer?.inhalt?.name, "Band zwei")
    }

    @Test
    @DisplayName("Korrekturen ändern die Datei nicht")
    fun dateiUnveraendert() {
        val ordner = eigenerQuellordner()
        val pfad = "Die Testreihe/Band 2 [dQw4w9WgXcQ].m4b"
        val datei = ordner.resolve(pfad)
        val inhaltVorher = datei.readBytes().toList()
        val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())
        val band = buch("Der zweite Band", ordner, daten = daten)

        daten.benenne(band, "Band zwei")
        daten.fuegeZuSerie(band, "Andere Reihe", listOf(band))
        daten.entferneAusSerie(band)

        gleich(datei.readBytes().toList(), inhaltVorher)
        val neuEingelesen = (buecher(ordner).firstOrNull { it.pfad == pfad })!!
        gleich(neuEingelesen.originalname, "Der zweite Band")
        gleich(neuEingelesen.serieAusTag, "Die Tagreihe")
    }
}
