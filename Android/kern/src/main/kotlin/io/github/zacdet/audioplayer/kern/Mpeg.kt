package io.github.zacdet.audioplayer.kern

/** MP3 (und MP2) sowie AAC ohne Container (ADTS): Länge aus den Rahmen, Tags aus ID3. */
internal object Mpeg {
    private class Kopf(val laenge: Int, val proben: Int, val rate: Int, val bitrate: Int, val xing: Int)

    private val raten = intArrayOf(44100, 48000, 32000)
    private val bitraten1 = mapOf(
        1 to intArrayOf(0, 32, 64, 96, 128, 160, 192, 224, 256, 288, 320, 352, 384, 416, 448),
        2 to intArrayOf(0, 32, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320, 384),
        3 to intArrayOf(0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320),
    )
    private val bitraten2 = mapOf(
        1 to intArrayOf(0, 32, 48, 56, 64, 80, 96, 112, 128, 144, 160, 176, 192, 224, 256),
        2 to intArrayOf(0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160),
        3 to intArrayOf(0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160),
    )
    private val adtsRaten =
        intArrayOf(96000, 88200, 64000, 48000, 44100, 32000, 24000, 22050, 16000, 12000, 11025, 8000, 7350)

    fun lies(leser: Leser, anfang: Long, id3: Id3?): Dateiangaben? {
        val dauer = mp3Dauer(leser, anfang) ?: adtsDauer(leser, anfang) ?: return null
        if (id3 != null) return id3.angaben(dauer)
        val texte = Id3.liesAlt(leser) ?: Texte()
        return Id3(texte, false, null, emptyList(), 0).angaben(dauer)
    }

    private fun kopf(leser: Leser, stelle: Long): Kopf? {
        if (stelle + 4 > leser.laenge) return null
        val b1 = leser.u8(stelle + 1)
        if (leser.u8(stelle) != 0xFF || b1 and 0xE0 != 0xE0) return null
        val version = b1 shr 3 and 3 // 0: 2.5, 2: 2, 3: 1
        val schicht = 4 - (b1 shr 1 and 3) // 1…3
        if (version == 1 || schicht == 4) return null
        val b2 = leser.u8(stelle + 2)
        val bitindex = b2 shr 4
        val ratenindex = b2 shr 2 and 3
        if (bitindex == 0 || bitindex == 15 || ratenindex == 3) return null
        val bitrate = (if (version == 3) bitraten1 else bitraten2).getValue(schicht)[bitindex] * 1000
        val rate = raten[ratenindex] shr when (version) { 3 -> 0; 2 -> 1; else -> 2 }
        val fuellung = b2 shr 1 and 1
        val proben = if (schicht == 1) 384 else if (schicht == 3 && version != 3) 576 else 1152
        val laenge = if (schicht == 1) (12 * bitrate / rate + fuellung) * 4 else proben / 8 * bitrate / rate + fuellung
        val mono = leser.u8(stelle + 3) shr 6 == 3
        val xing = 4 + if (version == 3) (if (mono) 17 else 32) else if (mono) 9 else 17
        return if (laenge > 4) Kopf(laenge, proben, rate, bitrate, xing) else null
    }

    private fun mp3Dauer(leser: Leser, anfang: Long): Double? {
        // Der erste Rahmen, auf den zwei weitere folgen (oder das Ende der Datei).
        var start = anfang
        val grenze = minOf(anfang + (1 shl 20), leser.laenge - 4)
        var erster: Kopf? = null
        while (start <= grenze) {
            val kopf = kopf(leser, start)
            if (kopf != null && folgt(leser, start + kopf.laenge, 2)) {
                erster = kopf
                break
            }
            start++
        }
        val kopf = erster ?: return null
        rahmenzahl(leser, start, kopf)?.let { return it.toDouble() * kopf.proben / kopf.rate }

        val ende = if (leser.laenge >= 128 && leser.ascii(leser.laenge - 128, 3) == "TAG") leser.laenge - 128 else leser.laenge
        // Feste Bitrate? Dann genügt die Dateigröße. Sonst alle Rahmen zählen.
        var stelle = start
        var gleich = true
        for (nummer in 0 until 200) {
            val naechster = kopf(leser, stelle) ?: break
            if (naechster.bitrate != kopf.bitrate) {
                gleich = false
                break
            }
            stelle += naechster.laenge
        }
        if (gleich) return (ende - start) * 8.0 / kopf.bitrate
        var sekunden = 0.0
        stelle = start
        while (stelle < ende) {
            val naechster = kopf(leser, stelle)
            if (naechster == null) {
                stelle++
            } else {
                sekunden += naechster.proben.toDouble() / naechster.rate
                stelle += naechster.laenge
            }
        }
        return sekunden
    }

    private fun folgt(leser: Leser, ab: Long, anzahl: Int): Boolean {
        var stelle = ab
        repeat(anzahl) { nummer ->
            // Ein einzelner Treffer kurz vor dem Ende ist sonst oft Zufall.
            if (stelle >= leser.laenge - 4) return nummer > 0 || stelle == leser.laenge
            stelle += (kopf(leser, stelle) ?: return leser.ascii(stelle, 3) == "TAG").laenge
        }
        return true
    }

    /** Aus dem Xing-, Info- oder VBRI-Kopf im ersten Rahmen. */
    private fun rahmenzahl(leser: Leser, start: Long, kopf: Kopf): Long? {
        if (start + kopf.xing + 12 <= leser.laenge) {
            val marke = leser.ascii(start + kopf.xing, 4)
            if ((marke == "Xing" || marke == "Info") && leser.u32(start + kopf.xing + 4) and 1L != 0L) {
                return leser.u32(start + kopf.xing + 8).takeIf { it > 0 }
            }
        }
        if (leser.ascii(start + 36, 4) == "VBRI") return leser.u32(start + 36 + 14).takeIf { it > 0 }
        return null
    }

    private fun adtsDauer(leser: Leser, anfang: Long): Double? {
        var stelle = anfang
        var rahmen = 0L
        var rate = 0
        while (stelle + 7 <= leser.laenge) {
            if (leser.u16(stelle) and 0xFFF6 != 0xFFF0) break
            val index = leser.u8(stelle + 2) shr 2 and 15
            if (index >= adtsRaten.size) break
            val laenge = (leser.u8(stelle + 3) and 3 shl 11) or (leser.u8(stelle + 4) shl 3) or (leser.u8(stelle + 5) shr 5)
            if (laenge < 7) break
            if (rahmen == 0L) rate = adtsRaten[index]
            rahmen += (leser.u8(stelle + 6) and 3) + 1
            stelle += laenge
        }
        return if (rahmen < 2) null else rahmen * 1024.0 / rate
    }
}
