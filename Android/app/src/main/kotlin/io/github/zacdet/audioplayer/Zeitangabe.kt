package io.github.zacdet.audioplayer

import io.github.zacdet.audioplayer.kern.Buch
import io.github.zacdet.audioplayer.kern.Bibliotheksdaten
import io.github.zacdet.audioplayer.kern.Buchstatus
import java.text.DecimalFormat
import java.text.DecimalFormatSymbols
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.roundToLong

/** Zeiten, Tempo und Tage, wie die App sie schreibt. */
object Zeitangabe {
    /** `1:02:03` bzw. `2:03`. */
    fun uhr(sekunden: Double): String {
        val s = floor(max(sekunden, 0.0)).toLong()
        val rest = "%02d".format(s % 60)
        return if (s >= 3600) "${s / 3600}:${"%02d".format(s / 60 % 60)}:$rest" else "${s / 60}:$rest"
    }

    /** `2 h 05 min`, `5 min` bzw. `12 s`. */
    fun dauer(sekunden: Double): String {
        val s = max(sekunden, 0.0).roundToLong()
        return when {
            s >= 3600 -> "${s / 3600} h ${"%02d".format(s / 60 % 60)} min"
            s >= 60 -> "${s / 60} min"
            else -> "$s s"
        }
    }

    /** `1×`, `1,25×`. */
    fun tempo(tempo: Double): String = DecimalFormat("0.##", DecimalFormatSymbols(Locale.GERMANY)).format(tempo) + "×"

    /** `Kapitel 3 · 2:10`; ohne Kapitelmarken die Zeit im Buch. */
    fun stelle(position: Double, buch: Buch): String {
        val kapitel = buch.kapitelBei(position)
        if (!buch.hatKapitelmarken || kapitel == null) return uhr(position)
        return "Kapitel ${buch.kapitelnummer(position)} · ${uhr(position - kapitel.beginn)}"
    }

    fun tag(zeitpunkt: Long, heute: LocalDate = LocalDate.now()): String {
        val tag = Instant.ofEpochMilli(zeitpunkt).atZone(ZoneId.systemDefault()).toLocalDate()
        return when (tag) {
            heute -> "heute"
            heute.minusDays(1) -> "gestern"
            else -> tag.format(DateTimeFormatter.ofPattern(if (tag.year == heute.year) "d. MMM" else "d. MMM yyyy", Locale.GERMANY))
        }
    }

    /** `Kapitel 3 von 12`; null ohne Kapitelmarken. */
    fun kapitelangabe(position: Double, buch: Buch): String? =
        if (buch.hatKapitelmarken) buch.kapitelnummer(position)?.let { "Kapitel $it von ${buch.kapitel.size}" } else null

    fun prozent(anteil: Double): Int = floor(anteil * 100).toInt()
}

val Buchstatus.bezeichnung: String
    get() = when (this) {
        Buchstatus.NEU -> "Neu"
        Buchstatus.ANGEFANGEN -> "Angefangen"
        Buchstatus.GEHOERT -> "Gehört"
    }

fun Bibliotheksdaten.anteilGehoert(buch: Buch): Double =
    if (buch.dauer > 0) ((position(buch) ?: 0.0) / buch.dauer).coerceIn(0.0, 1.0) else 0.0

fun Bibliotheksdaten.statusangabe(buch: Buch): String = when (val status = status(buch)) {
    Buchstatus.ANGEFANGEN -> "${Zeitangabe.prozent(anteilGehoert(buch))} %"
    else -> status.bezeichnung
}
