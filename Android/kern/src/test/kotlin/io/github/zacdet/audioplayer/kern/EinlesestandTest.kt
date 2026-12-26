package io.github.zacdet.audioplayer.kern

import java.io.File
import java.util.concurrent.atomic.AtomicInteger
import kotlin.coroutines.cancellation.CancellationException
import kotlin.test.Test
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.cancelAndJoin
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import org.junit.jupiter.api.DisplayName
import org.junit.jupiter.params.ParameterizedTest
import org.junit.jupiter.params.provider.ValueSource

// Der Einlesestand: Was beim letzten Mal gelesen wurde, wird nicht noch einmal gelesen.

@DisplayName("Einlesestand")
class EinlesestandTest {
    // Eine Kopie der Fixture-Quellordner in einem eigenen Ordner, daneben der Ort für den Stand.
    private class Ablage {
        private val wurzel = neuerOrdner()
        val dokumente = wurzel.resolve("Handy").also { kopiere(fixtures.resolve("Quellordner"), it) }
        val musik: File get() = dokumente.resolve("Musik")
        val hoerbuecher: File get() = dokumente.resolve("Hörbücher")
        fun stand(modus: Modus) = Einlesestand(modus, wurzel.resolve("Speicher"))
    }

    private val erster = "Testalbum/01 Erster Titel.mp3"
    private val zweiter = "Testalbum/02 Zweiter Titel.mp3"
    private val band = "Die Testreihe/Band 2 [dQw4w9WgXcQ].m4b"

    // Unverändert

    @Test
    @DisplayName("Ohne Stand wird jede Datei gelesen, danach keine mehr")
    fun unveraenderterOrdnerLiestNichts() {
        val ablage = Ablage()

        val zuerst = musik(ablage.musik, stand = ablage.stand(Modus.MUSIK))
        gleich(zuerst.gelesen.size, zuerst.inhalt.titel.size)
        wahr(zuerst.gelesen.contains(erster))

        val danach = musik(ablage.musik, stand = ablage.stand(Modus.MUSIK))
        wahr(danach.gelesen.isEmpty())
        wahr(danach.entfernt.isEmpty())

        val buecher = buecher(ablage.hoerbuecher, stand = ablage.stand(Modus.HOERBUECHER))
        gleich(buecher.gelesen.size, buecher.inhalt.size)
        wahr(buecher(ablage.hoerbuecher, stand = ablage.stand(Modus.HOERBUECHER)).gelesen.isEmpty())
    }

    @Test
    @DisplayName("Aus dem Stand kommt dasselbe wie aus den Dateien: Musik")
    fun musikAusStandGleichtDemEinlesen() {
        val ablage = Ablage()
        val voll = musik(ablage.musik)

        musik(ablage.musik, stand = ablage.stand(Modus.MUSIK))
        val abgeglichen = musik(ablage.musik, stand = ablage.stand(Modus.MUSIK))
        val gemerkt = gemerkteMusik(ablage.musik, stand = ablage.stand(Modus.MUSIK))

        wahr(abgeglichen.gelesen.isEmpty())
        gleich(abgeglichen.inhalt, voll)
        gleich(gemerkt, voll)
        gleich(abgeglichen.inhalt.titel.map { it.kennung }, voll.titel.map { it.kennung })
        // Auch was nicht in `==` der Alben auffällt: Cover gibt es weiter.
        val kompilation = (gemerkt?.alben.firstOrNull { it.name == "Kompilation" || it.titel.any { it.pfad.startsWith("Kompilation/") } })!!
        ungleich(cover(kompilation), null)
    }

    @Test
    @DisplayName("Aus dem Stand kommt dasselbe wie aus den Dateien: Hörbücher, samt Kennung und Kapiteln")
    fun buecherAusStandGleichenDemEinlesen() {
        val ablage = Ablage()
        val voll = buecher(ablage.hoerbuecher)

        buecher(ablage.hoerbuecher, stand = ablage.stand(Modus.HOERBUECHER))
        val abgeglichen = buecher(ablage.hoerbuecher, stand = ablage.stand(Modus.HOERBUECHER))
        val gemerkt = gemerkteBuecher(ablage.hoerbuecher, stand = ablage.stand(Modus.HOERBUECHER))

        wahr(abgeglichen.gelesen.isEmpty())
        gleich(abgeglichen.inhalt, voll)
        gleich(gemerkt, voll)
        gleich(abgeglichen.inhalt.map { it.kennung }, voll.map { it.kennung })
        gleich(abgeglichen.inhalt.map { it.fruehereKennung }, voll.map { it.fruehereKennung })
        gleich(abgeglichen.inhalt.firstOrNull { it.pfad == band }?.kapitel.size, 3)
    }

    @Test
    @DisplayName("Korrekturen und Daten an der Kennung finden ein Buch aus dem Stand wieder")
    fun korrekturHaeltAmBuchAusDemStand() {
        val ablage = Ablage()
        val daten = Bibliotheksdaten(SpeicherImArbeitsspeicher())
        val frisch = (buecher(ablage.hoerbuecher).firstOrNull { it.pfad == band })!!
        daten.benenne(frisch, "Mein Name")

        buecher(ablage.hoerbuecher, stand = ablage.stand(Modus.HOERBUECHER))
        val gemerkt = (gemerkteBuecher(ablage.hoerbuecher, stand = ablage.stand(Modus.HOERBUECHER)))!!

        gleich(daten.korrigiert(gemerkt).firstOrNull { it.pfad == band }?.name, "Mein Name")
    }

    // Änderungen

    @Test
    @DisplayName("Eine geänderte Datei wird neu gelesen, die anderen nicht")
    fun geaenderteDatei() {
        val ablage = Ablage()
        musik(ablage.musik, stand = ablage.stand(Modus.MUSIK))

        // Der Inhalt des zweiten Titels an der Stelle des ersten, mit neuem Änderungsdatum.
        val datei = ablage.musik.resolve(erster)
        entferne(datei)
        kopiere(ablage.musik.resolve(zweiter), datei)
        datei.setLastModified(System.currentTimeMillis() + 100_000)

        val danach = musik(ablage.musik, stand = ablage.stand(Modus.MUSIK))
        gleich(danach.gelesen, listOf(erster))
        gleich(danach.inhalt.titel.firstOrNull { it.pfad == erster }?.name, "Zweiter Titel")
        gleich(danach.inhalt, (musik(ablage.musik)))
        wahr(musik(ablage.musik, stand = ablage.stand(Modus.MUSIK)).gelesen.isEmpty())
    }

    @Test
    @DisplayName("Nur das Änderungsdatum ist neu: Die Datei wird neu gelesen")
    fun neuesAenderungsdatum() {
        val ablage = Ablage()
        buecher(ablage.hoerbuecher, stand = ablage.stand(Modus.HOERBUECHER))

        val datei = ablage.hoerbuecher.resolve(band)
        datei.setLastModified(System.currentTimeMillis() + 100_000)

        gleich(buecher(ablage.hoerbuecher, stand = ablage.stand(Modus.HOERBUECHER)).gelesen, listOf(band))
    }

    @Test
    @DisplayName("Eine neue Datei wird gelesen, die anderen nicht")
    fun neueDatei() {
        val ablage = Ablage()
        musik(ablage.musik, stand = ablage.stand(Modus.MUSIK))

        val neu = "Neu/Kopie.mp3"
        ablage.musik.resolve("Neu").mkdirs()
        kopiere(ablage.musik.resolve(erster), ablage.musik.resolve(neu))

        val danach = musik(ablage.musik, stand = ablage.stand(Modus.MUSIK))
        gleich(danach.gelesen, listOf(neu))
        wahr(danach.inhalt.titel.any { it.pfad == neu })
        gleich(gemerkteMusik(ablage.musik, stand = ablage.stand(Modus.MUSIK)), danach.inhalt)
    }

    @Test
    @DisplayName("Eine gelöschte Datei verschwindet, gelesen wird nichts")
    fun geloeschteDatei() {
        val ablage = Ablage()
        buecher(ablage.hoerbuecher, stand = ablage.stand(Modus.HOERBUECHER))

        entferne(ablage.hoerbuecher.resolve(band))

        val danach = buecher(ablage.hoerbuecher, stand = ablage.stand(Modus.HOERBUECHER))
        wahr(danach.gelesen.isEmpty())
        gleich(danach.entfernt, listOf(band))
        wahr(!danach.inhalt.any { it.pfad == band })
        val gemerkt = (gemerkteBuecher(ablage.hoerbuecher, stand = ablage.stand(Modus.HOERBUECHER)))!!
        wahr(!gemerkt.any { it.pfad == band })
    }

    @Test
    @DisplayName("Ein Ordnercover, das dazukommt oder verschwindet, gilt ohne neues Lesen der Titel")
    fun ordnercoverOhneNeuesLesen() {
        val ablage = Ablage()
        val zuerst = musik(ablage.musik, stand = ablage.stand(Modus.MUSIK))
        val ohne = (zuerst.inhalt.titel.firstOrNull { it.pfad == zweiter })!!
        wahr(!ohne.hatCover)

        val cover = ablage.musik.resolve("Testalbum/cover.jpg")
        kopiere(ablage.musik.resolve("Kompilation/cover.jpg"), cover)
        val mit = musik(ablage.musik, stand = ablage.stand(Modus.MUSIK))
        wahr(mit.gelesen.isEmpty())
        gleich(mit.inhalt.titel.firstOrNull { it.pfad == zweiter }?.hatCover, true)
        gleich(mit.inhalt, (musik(ablage.musik)))

        entferne(cover)
        val wiederOhne = musik(ablage.musik, stand = ablage.stand(Modus.MUSIK))
        wahr(wiederOhne.gelesen.isEmpty())
        gleich(wiederOhne.inhalt, zuerst.inhalt)
    }

    // Aufspielen

    @Test
    @DisplayName("Ein anderer Quellordner: Der Stand des alten gilt nicht")
    fun andererOrdner() {
        val ablage = Ablage()
        val zuerst = musik(ablage.musik, stand = ablage.stand(Modus.MUSIK))
        val anderer = kopieVon(ablage.musik)

        gleich(gemerkteMusik(anderer, ablage.stand(Modus.MUSIK)), null)
        val danach = musik(anderer, stand = ablage.stand(Modus.MUSIK))
        gleich(danach.gelesen, zuerst.gelesen)
        wahr(danach.inhalt.titel.all { it.url.startsWith(anderer.toURI().toString()) })
    }

    // Unbrauchbarer Stand

    @Test
    @DisplayName("Ein kaputter Stand führt zu vollem Einlesen und wird ersetzt")
    fun kaputterStand() {
        val ablage = Ablage()
        val stand = ablage.stand(Modus.MUSIK)
        val zuerst = musik(ablage.musik, stand = stand)

        stand.datei.writeText("kein Stand")

        gleich(gemerkteMusik(ablage.musik, stand = stand), null)
        val danach = musik(ablage.musik, stand = stand)
        gleich(danach.gelesen.size, zuerst.inhalt.titel.size)
        gleich(danach.inhalt, zuerst.inhalt)
        wahr(musik(ablage.musik, stand = stand).gelesen.isEmpty())
    }

    @Test
    @DisplayName("Ein Stand mit anderer Version führt zu vollem Einlesen")
    fun alterStand() {
        val ablage = Ablage()
        val stand = ablage.stand(Modus.HOERBUECHER)
        val zuerst = buecher(ablage.hoerbuecher, stand = stand)

        // Derselbe Stand, nur mit einer Version, die es nicht gibt.
        val text = stand.datei.readText()
        val alt = text.replaceFirst("\"version\":${Einlesestand.VERSION}", "\"version\":0")
        ungleich(alt, text)
        stand.datei.writeText(alt)

        gleich(gemerkteBuecher(ablage.hoerbuecher, stand = stand), null)
        val danach = buecher(ablage.hoerbuecher, stand = stand)
        gleich(danach.gelesen.size, zuerst.inhalt.size)
        gleich(danach.inhalt, zuerst.inhalt)
    }

    @Test
    @DisplayName("Ohne Stand gibt es nichts Gemerktes")
    fun keinStand() {
        val ablage = Ablage()

        gleich(gemerkteMusik(ablage.musik, stand = ablage.stand(Modus.MUSIK)), null)
        gleich(gemerkteBuecher(ablage.hoerbuecher, stand = ablage.stand(Modus.HOERBUECHER)), null)
    }

    @Test
    @DisplayName("„Alles neu“ liest jede Datei trotz Stand")
    fun allesNeu() {
        val ablage = Ablage()
        val zuerst = musik(ablage.musik, stand = ablage.stand(Modus.MUSIK))

        val neu = musik(ablage.musik, stand = ablage.stand(Modus.MUSIK), allesNeu = true)
        gleich(neu.gelesen.size, zuerst.inhalt.titel.size)
        gleich(neu.inhalt, zuerst.inhalt)
        wahr(musik(ablage.musik, stand = ablage.stand(Modus.MUSIK)).gelesen.isEmpty())
    }

    // Abbruch

    @ParameterizedTest
    @ValueSource(longs = [0, 2, 5, 10, 20, 40, 80])
    @DisplayName("Ein abgebrochenes Einlesen merkt sich nichts Falsches")
    fun abbruchVerdirbtDenStandNicht(nachMillisekunden: Long) = runBlocking {
        val ablage = Ablage()
        val voll = musik(ablage.musik)
        val ordner = Dateiordner(ablage.musik)
        val stand = ablage.stand(Modus.MUSIK)

        // Je nach Wartezeit trifft der Abbruch vor, mitten in oder nach dem Lesen.
        val aufgabe = async(Dispatchers.Default) {
            runCatching { Bibliothek().musik(ordner, stand).inhalt }.getOrNull()
        }
        delay(nachMillisekunden)
        aufgabe.cancel()
        aufgabe.join()

        // Was der Abbruch vom Stand übrig ließ, ist richtig oder fehlt; der Rest wird nachgelesen.
        gemerkteMusik(ablage.musik, stand)?.let { gemerkt ->
            wahr(gemerkt.titel.all { it in voll.titel })
        }
        gleich(musik(ablage.musik, stand).inhalt, voll)
    }

    @Test
    @DisplayName("Mitten im Lesen abgebrochen: Der Aufruf wirft, und was fertig war, ist gemerkt")
    fun abbruchWirft() = runBlocking {
        val ablage = Ablage()
        val stand = ablage.stand(Modus.MUSIK)
        val gelesen = AtomicInteger()
        val lange = CompletableDeferred<Unit>()
        var ergebnis: Result<Any>? = null
        val aufgabe = launch(Dispatchers.Default) {
            // Nach drei Dateien meldet der Ordner sich und wartet auf den Abbruch.
            val ordner = object : Quellordner by Dateiordner(ablage.musik) {
                override fun oeffne(url: String): Datenquelle {
                    if (gelesen.incrementAndGet() > 3) {
                        lange.complete(Unit)
                        Thread.sleep(300)
                    }
                    return Dateiordner(ablage.musik).oeffne(url)
                }
            }
            ergebnis = runCatching { Bibliothek().musik(ordner, stand) }
        }
        lange.await()
        aufgabe.cancelAndJoin()

        wahr(ergebnis?.exceptionOrNull() is CancellationException)
        val gemerkt = gemerkteMusik(ablage.musik, stand)
        val alle = musik(ablage.musik).titel
        wahr(gemerkt != null && gemerkt.titel.isNotEmpty() && gemerkt.titel.size < alle.size)
        gleich(musik(ablage.musik, stand).gelesen.size, alle.size - gemerkt!!.titel.size)
    }
}
