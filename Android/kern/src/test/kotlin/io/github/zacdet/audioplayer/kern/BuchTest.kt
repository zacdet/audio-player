package io.github.zacdet.audioplayer.kern

import kotlin.test.Test
import org.junit.jupiter.api.DisplayName

// Kapitel eines Buchs: Fortschritt je Kapitel und Stand in der Kapitelliste.

@DisplayName("Buch: Kapitel")
class BuchTest {
    // Drei Kapitel: 0–100, 100–300, 300–400.
    private val buch = Buch(
        url = "/tmp/drei.m4b", pfad = "drei.m4b", originalname = "Drei", dauer = 400.0,
        kapitel = listOf(
            Kapitel(name = "Eins", beginn = 0.0, ende = 100.0),
            Kapitel(name = "Zwei", beginn = 100.0, ende = 300.0),
            Kapitel(name = "Drei", beginn = 300.0, ende = 400.0),
        )
    )

    @Test
    @DisplayName("Gehörte Kapitel sind ganz gefüllt, das aktuelle anteilig, spätere nicht")
    fun anteilJeKapitel() {
        gleich(buch.kapitel.map { it.anteilGehoert(150.0) }, listOf(1, 0.25, 0))
        gleich(buch.kapitel.map { it.anteilGehoert(0.0) }, listOf(0, 0, 0))
        gleich(buch.kapitel.map { it.anteilGehoert(400.0) }, listOf(1, 1, 1))
    }

    @Test
    @DisplayName("In der Kapitelliste: davor gehört, das an der Position aktuell, danach später")
    fun standJeKapitel() {
        gleich(buch.kapitelstaende(150.0), listOf(Kapitelstand.GEHOERT, Kapitelstand.AKTUELL, Kapitelstand.SPAETER))
        gleich(buch.kapitelstaende(0.0), listOf(Kapitelstand.AKTUELL, Kapitelstand.SPAETER, Kapitelstand.SPAETER))
        gleich(buch.kapitelstaende(400.0), listOf(Kapitelstand.GEHOERT, Kapitelstand.GEHOERT, Kapitelstand.AKTUELL))
    }
}
