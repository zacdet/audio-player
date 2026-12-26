package io.github.zacdet.audioplayer.kern

import kotlin.math.roundToInt

/** Deine Wertung eines Albums oder Hörbuchs: 0,5 bis 5 Sterne in halben Schritten. Keine Wertung ist null, nicht 0. */
@ConsistentCopyVisibility
data class Sterne private constructor(
    /** Halbe Sterne, 1…10. */
    val halbe: Int,
) : Comparable<Sterne> {
    val wert: Double get() = halbe / 2.0

    /** „4,5“ bzw. „4“. */
    val text: String get() = if (halbe % 2 == 0) "${halbe / 2}" else "${halbe / 2},5"

    override fun compareTo(other: Sterne): Int = halbe.compareTo(other.halbe)

    companion object {
        fun ausHalben(halbe: Int): Sterne? = if (halbe in 1..10) Sterne(halbe) else null

        /** Gerundet auf halbe Sterne; unter 0,25 gibt es keine Wertung. */
        fun ausWert(wert: Double): Sterne? = ausHalben((wert * 2).roundToInt())

        /**
         * Wertung nach einem Tipp auf Stern [stern] (1…5): linke Hälfte ein halber, rechte ein ganzer. Ein Tipp
         * auf den Wert, der schon gilt, löscht die Wertung.
         */
        fun nachTipp(stern: Int, rechteHaelfte: Boolean, bisher: Sterne?): Sterne? {
            val neu = ausHalben(stern * 2 - if (rechteHaelfte) 0 else 1) ?: return bisher
            return if (neu == bisher) null else neu
        }
    }
}
