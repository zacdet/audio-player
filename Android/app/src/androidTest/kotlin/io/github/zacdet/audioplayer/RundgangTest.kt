package io.github.zacdet.audioplayer

import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.net.Uri
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.uiautomator.By
import androidx.test.uiautomator.BySelector
import androidx.test.uiautomator.Configurator
import androidx.test.uiautomator.UiDevice
import androidx.test.uiautomator.UiObject2
import androidx.test.uiautomator.Until
import io.github.zacdet.audioplayer.kern.Bewertung
import io.github.zacdet.audioplayer.kern.Modus
import java.io.File
import java.util.regex.Pattern
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.FixMethodOrder
import org.junit.Test
import org.junit.runner.RunWith
import org.junit.runners.MethodSorters

/**
 * Bedient die App im Emulator wie ein Mensch: Ordner über die Ordnerauswahl von Android freigeben, dann Musik,
 * Hörbücher und Einstellungen. Die Teile laufen in dieser Reihenfolge und bauen auf der Freigabe aus dem ersten auf.
 * Die Bibliothek kommt von `scripts/android/demo-bibliothek.sh` und liegt unter `/sdcard/Music/Lauscher`.
 */
@RunWith(AndroidJUnit4::class)
@FixMethodOrder(MethodSorters.NAME_ASCENDING)
class RundgangTest {
    private val instrumentierung = InstrumentationRegistry.getInstrumentation()
    private val app: Context = instrumentierung.targetContext
    private val geraet = UiDevice.getInstance(instrumentierung)
    private val z get() = app.zustand

    @Before
    fun starten() {
        Configurator.getInstance().setWaitForIdleTimeout(300)
        app.startActivity(
            Intent(app, Hauptaktivitaet::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK),
        )
        assertTrue(geraet.wait(Until.hasObject(By.pkg(app.packageName).depth(0)), 15_000))
    }

    // Handgriffe

    private fun text(teil: String): BySelector = By.text(Pattern.compile(".*${Pattern.quote(teil)}.*", Pattern.DOTALL or Pattern.CASE_INSENSITIVE))
    private fun name(teil: String): BySelector = By.desc(Pattern.compile("${Pattern.quote(teil)}.*", Pattern.DOTALL))

    private fun finde(was: BySelector, frist: Long = 8_000): UiObject2 = geraet.wait(Until.findObject(was), frist) ?: run {
        bild("fehler")
        val baum = File(bilder, "fehler.xml").also { geraet.dumpWindowHierarchy(it) }.readText()
        val texte = Regex("""(?:text|content-desc)="([^"]+)"""").findAll(baum).map { it.groupValues[1] }.toList()
        throw AssertionError("Nicht gefunden: $was. Zu sehen: $texte")
    }

    private fun tippe(teil: String) = finde(text(teil)).click()
    private fun druecke(teil: String) = finde(name(teil)).click()
    private fun zurueck() = geraet.pressBack()

    /** Tippt erst, wenn der Knopf stillsteht: Die Tastatur schiebt das Fenster, ein früher Tipp träfe daneben und schlösse es. */
    private fun tippeRuhend(was: BySelector) {
        var vorher = finde(was).visibleBounds
        repeat(20) {
            Thread.sleep(300)
            val jetzt = finde(was)
            if (jetzt.visibleBounds == vorher) return jetzt.click()
            vorher = jetzt.visibleBounds
        }
        throw AssertionError("Kommt nicht zur Ruhe: $was")
    }

    private fun wischeRechts(zeile: String) {
        val hoehe = finde(text(zeile)).visibleCenter.y
        geraet.swipe(geraet.displayWidth / 5, hoehe, geraet.displayWidth * 4 / 5, hoehe, 20)
    }

    private val bilder = File(app.filesDir, "bilder").also { it.mkdirs() }

    private fun bild(name: String) {
        Thread.sleep(700)
        File(bilder, "$name.png").outputStream().use {
            instrumentierung.uiAutomation.takeScreenshot().compress(Bitmap.CompressFormat.PNG, 100, it)
        }
    }

    private fun <T> amHaupt(tue: () -> T): T {
        var wert: Result<T>? = null
        instrumentierung.runOnMainSync { wert = runCatching(tue) }
        return wert!!.getOrThrow()
    }

    private fun warteBis(worauf: String, frist: Long = 12_000, stimmt: () -> Boolean) {
        val ende = System.currentTimeMillis() + frist
        while (!amHaupt(stimmt)) {
            if (System.currentTimeMillis() > ende) {
                bild("fehler")
                throw AssertionError("Nicht eingetreten: $worauf")
            }
            Thread.sleep(100)
        }
    }

    /** Die Wiedergabe läuft wirklich: Die Position steigt mit. */
    private fun laeuft() {
        val anfang = amHaupt { z.steuerung.position }
        warteBis("die Position steigt") { z.steuerung.spielt && z.steuerung.position > anfang + 1.5 }
    }

    private fun modus(ziel: Modus) {
        if (amHaupt { z.steuerung.aktiverModus } != ziel) tippe(if (ziel == Modus.MUSIK) "Hörbücher" else "Musik")
        warteBis("${ziel.bezeichnung} eingelesen", 30_000) { ziel in z.eingelesen }
    }

    // Rundgang

    @Test
    fun t1_ordnerFreigeben() {
        bild("01-willkommen")
        tippe("Ordner wählen")
        finde(By.text("Music"), 20_000).click()
        finde(By.text("Lauscher")).click()
        bild("02-ordnerauswahl")
        finde(By.clickable(true).text(Pattern.compile("(use this folder|diesen ordner verwenden)", Pattern.CASE_INSENSITIVE)), 10_000).click()
        finde(By.text(Pattern.compile("(allow|zulassen)", Pattern.CASE_INSENSITIVE)), 10_000).click()

        warteBis("Musik eingelesen", 30_000) { Modus.MUSIK in z.eingelesen && z.musik.titel.size == 17 }
        bild("03-alben")
        amHaupt {
            // Jedes Format hat eine Länge und ist abspielbar; die kaputte Datei nicht.
            val formate = z.musik.titel.filter { "Formate" in it.pfad }
            assertEquals(listOf("9 Kaputt"), formate.filter { !it.abspielbar }.map { it.name })
            assertTrue(formate.filter { it.abspielbar }.all { it.dauer in 11.5..12.5 })
            assertTrue(z.musik.titel.filter { "Formate" !in it.pfad }.all { it.hatCover })
        }
    }

    @Test
    fun t2_musik() {
        modus(Modus.MUSIK)
        tippe("Nordlicht")
        finde(text("Zufällig"))
        bild("04-album")
        tippe("Eisblumen")
        finde(name("Player schließen"))
        laeuft()
        bild("05-musikplayer")
        assertEquals("Eisblumen", amHaupt { z.steuerung.titel?.name })

        druecke("Gefällt mir")
        warteBis("Daumen gesetzt") { z.daten.bewertung(z.steuerung.titel!!) == Bewertung.GEFAELLT_MIR }
        druecke("Nächster Titel")
        warteBis("nächster Titel") { z.steuerung.titel?.titelnummer == 3 }
        laeuft()
        bild("06-langer-titel")
        druecke("Pause")
        warteBis("Pause") { !z.steuerung.spielt }
        druecke("Zufallswiedergabe")
        warteBis("Shuffle an") { z.steuerung.shuffle }
        druecke("Zufallswiedergabe")

        druecke("Zu Playlist hinzufügen")
        tippe("Neue Playlist")
        finde(By.clazz("android.widget.EditText")).text = "Für unterwegs"
        bild("07-neue-playlist")
        tippeRuhend(By.text("Sichern"))
        warteBis("Playlist angelegt") { z.daten.playlists.singleOrNull()?.eintraege?.size == 1 }

        // Nach unten gezogen schließt der Player; der Mini-Player bleibt.
        geraet.swipe(geraet.displayWidth / 2, geraet.displayHeight / 4, geraet.displayWidth / 2, geraet.displayHeight * 3 / 4, 15)
        wischeRechts("Heimweg")
        warteBis("hängt an der Warteschlange") { z.steuerung.warteschlange.singleOrNull()?.titel?.name == "Heimweg" }
        wischeRechts("Morgenrot")
        warteBis("zwei in der Warteschlange") { z.steuerung.warteschlange.size == 2 }
        bild("08-album-mit-miniplayer")
        // Der Mini-Player ist die unterste Fundstelle des laufenden Titels.
        geraet.findObjects(text("Ein sehr langer Titel")).maxBy { it.visibleBounds.top }.click()
        finde(name("Player schließen"))
        tippe("Als Nächstes")
        val griff = finde(name("Heimweg verschieben"))
        bild("09-als-naechstes")
        val mitte = griff.visibleCenter
        val ziel = finde(name("Morgenrot verschieben")).visibleCenter
        geraet.swipe(mitte.x, mitte.y, ziel.x, ziel.y + 40, 40)
        warteBis("umgeordnet") { z.steuerung.warteschlange.map { it.titel.name } == listOf("Morgenrot", "Heimweg") }
        zurueck()
        zurueck()

        druecke("Suchen")
        finde(By.clazz("android.widget.EditText")).text = "sander"
        finde(text("Mila Sander"))
        bild("10-suche")
        tippe("Abbrechen")
        tippe("Künstler")
        bild("11-kuenstler")
        tippe("Mila Sander")
        finde(text("Singles"))
        bild("12-kuenstlerseite")
        zurueck()
        tippe("Playlists")
        bild("13-playlists")
        tippe("Gefällt mir")
        finde(text("Eisblumen"))
        bild("14-playlist")
        zurueck()
    }

    @Test
    fun t3_hoerbuecher() {
        modus(Modus.HOERBUECHER)
        warteBis("Bücher da", 30_000) { z.buecher.size == 3 }
        bild("20-hoerbuecher")
        tippe("Der Leuchtturm")
        laeuft()
        assertEquals(8, amHaupt { z.steuerung.buch?.kapitel?.size })
        druecke("30 Sekunden vor")
        warteBis("vorgesprungen") { z.steuerung.position > 30 }
        druecke("Nächstes Kapitel")
        warteBis("zweites Kapitel") { z.steuerung.kapitelnummer == 2 }
        laeuft()
        bild("21-buchplayer")
        druecke("Tempo")
        druecke("Schneller")
        warteBis("1,25-fach") { z.steuerung.tempo == 1.25 }
        bild("22-tempo")
        zurueck()
        druecke("Lesezeichen setzen")
        finde(By.clazz("android.widget.EditText")).text = "Hier weiter"
        tippeRuhend(By.text("Setzen"))
        warteBis("Lesezeichen da") { z.daten.lesezeichen(z.steuerung.buch!!).singleOrNull()?.notiz == "Hier weiter" }
        tippe("Kapitel 2 von 8")
        finde(text("Kapitel 5"))
        bild("23-kapitel")
        tippe("Kapitel 5")
        warteBis("fünftes Kapitel") { z.steuerung.kapitelnummer == 5 }

        // Im Hintergrund geht es weiter, und die Tasten am Kopfhörer wirken.
        geraet.pressHome()
        laeuft()
        val sitzungen = geraet.executeShellCommand("dumpsys media_session")
        assertTrue("Keine Mediensitzung", app.packageName in sitzungen)
        assertTrue("Kein Vordergrunddienst", "isForeground=true" in geraet.executeShellCommand("dumpsys activity services ${app.packageName}"))
        geraet.openNotification()
        geraet.wait(Until.hasObject(text("Der Leuchtturm")), 5_000)
        bild("24-benachrichtigung")
        geraet.pressHome()
        geraet.executeShellCommand("cmd media_session dispatch pause")
        warteBis("angehalten") { !z.steuerung.spielt }
        geraet.executeShellCommand("cmd media_session dispatch play")
        warteBis("spielt wieder") { z.steuerung.spielt }
        val vorher = amHaupt { z.steuerung.position }
        geraet.executeShellCommand("cmd media_session dispatch next")
        warteBis("Kopfhörertaste springt 30 Sekunden") { z.steuerung.position > vorher + 25 && z.steuerung.buch != null }
        geraet.executeShellCommand("cmd media_session dispatch pause")
        warteBis("angehalten") { !z.steuerung.spielt }
    }

    @Test
    fun t4_einstellungen() {
        modus(Modus.MUSIK)
        druecke("Einstellungen")
        finde(text("Linkshänder"))
        bild("30-einstellungen")
        tippe("Dunkel")
        druecke("Blau")
        tippe("Linkshänder")
        warteBis("Linkshänder") { z.linkshaender }
        bild("31-einstellungen-dunkel")
        tippe("Fertig")
        bild("32-dunkel-linkshaender")
        modus(Modus.HOERBUECHER)
        bild("33-hoerbuecher-dunkel")
        geraet.pressHome()
    }

    @Test
    fun t5_ueberblendenUndLoeschen() {
        modus(Modus.MUSIK)
        amHaupt {
            z.linkshaender = false
            z.steuerung.setzeUeberblenden(3.0)
            // Zwei Titel aus verschiedenen Alben: zwischen ihnen wird überblendet.
            z.steuerung.leereWarteschlange()
            z.steuerung.abspielen(listOf(z.musik.titel.first { it.name == "Kiosk" }, z.musik.titel.first { it.name == "Polarnacht" }), 0)
            z.steuerung.spulen(22.0)
        }
        warteBis("übergeblendet", 15_000) { z.steuerung.titel?.name == "Polarnacht" }
        laeuft()
        // Erst nach der Blende: Der neue Player spielt allein weiter.
        Thread.sleep(3_500)
        laeuft()
        amHaupt { z.steuerung.pausieren() }

        tippe("Titel")
        finde(text("Drei Uhr früh")).longClick()
        bild("40-titelmenue")
        finde(By.text("Löschen")).click()
        bild("41-loeschen")
        tippe("Titel löschen")
        warteBis("gelöscht") { z.musik.titel.none { it.name == "Drei Uhr früh" } }
        val dateien = geraet.executeShellCommand("ls -R /sdcard/Music/Lauscher/Musik")
        assertTrue("Die Datei ist noch da", "Drei Uhr" !in dateien)
        assertTrue("Zu viel gelöscht", "04 Kiosk.mp3" in dateien)
    }

    @Test
    fun t6_import() {
        modus(Modus.HOERBUECHER)
        val vorher = amHaupt { z.buecher.size }
        val quelle = amHaupt { z.musik.titel.first { it.name == "Kiosk" }.url }
        // Schreibt wie beim Teilen über die Ordnerfreigabe von Android.
        amHaupt { z.importiere(listOf(Zustand.Importdatei(Uri.parse(quelle), "Mein Hörbuch.mp3")), Modus.HOERBUECHER) {} }
        warteBis("Import fertig") { !z.importiert && z.buecher.size == vorher + 1 }
        assertEquals(null, amHaupt { z.meldung })
        val dateien = geraet.executeShellCommand("ls -l /sdcard/Music/Lauscher/Hörbücher")
        assertTrue("Die Kopie fehlt: $dateien", "Mein Hörbuch.mp3" in dateien)
        bild("42-importiert")
    }
}
