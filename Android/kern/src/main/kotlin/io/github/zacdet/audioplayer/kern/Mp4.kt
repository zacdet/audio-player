package io.github.zacdet.audioplayer.kern

import java.io.EOFException

/** M4A und M4B: iTunes-Tags, Freiform-Tags, Kapitelspur bzw. Nero-Kapitel, Länge. */
internal object Mp4 {
    private class Kasten(val typ: String, val inhalt: Long, val ende: Long)

    private class Spur(
        val nummer: Long, val art: String, val zeitskala: Long, val dauer: Long, val kapitelspuren: List<Long>,
        val tabelle: Kasten?, val codec: String?,
    )

    fun lies(leser: Leser, mitCover: Boolean): Dateiangaben? {
        val oben = kaesten(leser, 0, leser.laenge)
        val moov = oben.firstOrNull { it.typ == "moov" } ?: return null
        val innen = kaesten(leser, moov.inhalt, moov.ende)
        val spuren = innen.filter { it.typ == "trak" }.mapNotNull { spur(leser, it) }
        val ton = spuren.firstOrNull { it.art == "soun" } ?: return null

        val dauer = innen.firstOrNull { it.typ == "mvhd" }?.let { zeit(leser, it) }?.takeIf { it > 0 }
            ?: ton.dauer.toDouble().div(maxOf(ton.zeitskala, 1)).takeIf { it > 0 }
            ?: stueckweiseDauer(leser, oben, innen, ton)
            ?: return null

        val texte = Texte()
        var hatCover = false
        var cover: ByteArray? = null
        val udta = innen.firstOrNull { it.typ == "udta" }
        val liste = listOfNotNull(udta, moov).firstNotNullOfOrNull { ilst(leser, it) }
        for (eintrag in liste?.let { kaesten(leser, it.inhalt, it.ende) }.orEmpty()) {
            val teile = kaesten(leser, eintrag.inhalt, eintrag.ende)
            val daten = teile.firstOrNull { it.typ == "data" && it.ende - it.inhalt > 8 } ?: continue
            val ab = daten.inhalt + 8
            val laenge = daten.ende - ab
            when (eintrag.typ) {
                "covr" -> {
                    hatCover = true
                    if (mitCover && cover == null) cover = leser.bytes(ab, laenge.toInt())
                }
                "trkn", "disk" -> if (laenge >= 4) texte.merke(eintrag.typ, leser.u16(ab + 2).toString())
                "----" -> teile.firstOrNull { it.typ == "name" }?.let { name ->
                    val schluessel = text(leser, name.inhalt + 4, name.ende).substringAfterLast('.')
                    texte.merke("----:$schluessel", text(leser, ab, daten.ende))
                }
                else -> if (laenge < 1 shl 20) texte.merke(eintrag.typ, text(leser, ab, daten.ende))
            }
        }
        return Dateiangaben(
            dauer = dauer,
            titel = texte["©nam"],
            album = texte["©alb"],
            kuenstler = texte["©ART"],
            albumkuenstler = texte["aART"],
            autor = texte["©aut"],
            komponist = texte["©wrt"],
            sprecher = texte["©nrt", "----:NARRATOR"],
            titelnummer = texte.nummer("trkn"),
            cdNummer = texte.nummer("disk"),
            datum = texte["©day"],
            veroeffentlichungstyp = texte["----:MusicBrainz Album Type"],
            serie = texte["----:SERIES"],
            teil = texte["----:PART"],
            hatCover = hatCover,
            cover = cover,
            kapitel = kapitel(leser, spuren, ton, udta, dauer),
            istAlac = ton.codec == "alac",
        )
    }

    private fun text(leser: Leser, von: Long, bis: Long): String =
        if (bis <= von) "" else String(leser.bytes(von, (bis - von).toInt()), Charsets.UTF_8).trimEnd('\u0000')

    private fun kaesten(leser: Leser, von: Long, bis: Long): List<Kasten> {
        val ergebnis = mutableListOf<Kasten>()
        var stelle = von
        while (stelle + 8 <= bis) {
            var groesse = leser.u32(stelle)
            val typ = leser.ascii(stelle + 4, 4)
            var kopf = 8
            if (groesse == 1L) {
                if (stelle + 16 > bis) break
                groesse = leser.u64(stelle + 8)
                kopf = 16
            } else if (groesse == 0L) {
                groesse = bis - stelle
            }
            if (groesse < kopf || stelle + groesse > bis) {
                // Abgeschnittene Datei: Der letzte Kasten endet mit ihr.
                if (typ == "mdat") ergebnis.add(Kasten(typ, stelle + kopf, bis))
                break
            }
            ergebnis.add(Kasten(typ, stelle + kopf, stelle + groesse))
            stelle += groesse
        }
        return ergebnis
    }

    private fun Leser.kind(kasten: Kasten?, typ: String): Kasten? =
        kasten?.let { eltern -> kaesten(this, eltern.inhalt, eltern.ende).firstOrNull { it.typ == typ } }

    /** `meta` hat bei iTunes vier Bytes Version vor den Kindern, bei QuickTime nicht. */
    private fun ilst(leser: Leser, eltern: Kasten): Kasten? {
        val meta = leser.kind(eltern, "meta") ?: return null
        val ab = if (leser.ascii(meta.inhalt + 4, 4) == "hdlr") meta.inhalt else meta.inhalt + 4
        return kaesten(leser, ab, meta.ende).firstOrNull { it.typ == "ilst" }
    }

    /** Sekunden aus `mvhd` (gleicher Aufbau wie `mdhd`). */
    private fun zeit(leser: Leser, kasten: Kasten): Double {
        val (skala, dauer) = skalaUndDauer(leser, kasten)
        return if (skala > 0) dauer.toDouble() / skala else 0.0
    }

    private fun skalaUndDauer(leser: Leser, kasten: Kasten): Pair<Long, Long> =
        if (leser.u8(kasten.inhalt) == 1) {
            leser.u32(kasten.inhalt + 20) to leser.u64(kasten.inhalt + 24)
        } else {
            leser.u32(kasten.inhalt + 12) to leser.u32(kasten.inhalt + 16).let { if (it == 0xFFFFFFFFL) 0 else it }
        }

    private fun spur(leser: Leser, trak: Kasten): Spur? {
        val tkhd = leser.kind(trak, "tkhd") ?: return null
        val mdia = leser.kind(trak, "mdia") ?: return null
        val mdhd = leser.kind(mdia, "mdhd") ?: return null
        val hdlr = leser.kind(mdia, "hdlr") ?: return null
        val nummer = leser.u32(tkhd.inhalt + if (leser.u8(tkhd.inhalt) == 1) 20 else 12)
        val (skala, dauer) = skalaUndDauer(leser, mdhd)
        val chap = leser.kind(leser.kind(trak, "tref"), "chap")?.takeIf { it.ende - it.inhalt >= 4 }
        // Neben den Namen kann eine Spur mit Kapitelbildern stehen, auch zuerst.
        val kapitelspuren = chap?.let { List(minOf((it.ende - it.inhalt) / 4, 16).toInt()) { nr -> leser.u32(it.inhalt + nr * 4L) } }.orEmpty()
        val stbl = leser.kind(leser.kind(mdia, "minf"), "stbl")
        val stsd = leser.kind(stbl, "stsd")
        val codec = stsd?.let { leser.ascii(it.inhalt + 12, 4) }
        return Spur(nummer, leser.ascii(hdlr.inhalt + 8, 4), skala, dauer, kapitelspuren, stbl, codec)
    }

    /** Länge einer in Stücken gespeicherten Datei (wie von Streams): `mehd`, sonst die Summe aus `sidx`. */
    private fun stueckweiseDauer(leser: Leser, oben: List<Kasten>, innen: List<Kasten>, ton: Spur): Double? {
        leser.kind(innen.firstOrNull { it.typ == "mvex" }, "mehd")?.let { mehd ->
            val dauer = if (leser.u8(mehd.inhalt) == 1) leser.u64(mehd.inhalt + 4) else leser.u32(mehd.inhalt + 4)
            val skala = innen.firstOrNull { it.typ == "mvhd" }?.let { skalaUndDauer(leser, it).first } ?: ton.zeitskala
            if (dauer > 0 && skala > 0) return dauer.toDouble() / skala
        }
        val sidx = oben.firstOrNull { it.typ == "sidx" } ?: return null
        val skala = leser.u32(sidx.inhalt + 8)
        val ab = sidx.inhalt + if (leser.u8(sidx.inhalt) == 0) 20 else 28
        var summe = 0L
        for (nummer in 0 until leser.u16(ab + 2)) summe += leser.u32(ab + 4 + nummer * 12L + 4)
        return if (skala > 0 && summe > 0) summe.toDouble() / skala else null
    }

    // Kapitel

    private fun kapitel(leser: Leser, spuren: List<Spur>, ton: Spur, udta: Kasten?, dauer: Double): List<Kapitel> {
        val marken = try {
            ton.kapitelspuren.firstNotNullOfOrNull { nummer ->
                spuren.firstOrNull { it.nummer == nummer }?.let { spurmarken(leser, it) }?.ifEmpty { null }
            }
        } catch (_: EOFException) {
            null
        }.orEmpty().ifEmpty {
            try {
                leser.kind(udta, "chpl")?.let { neromarken(leser, it) }
            } catch (_: EOFException) {
                null
            }.orEmpty()
        }
        return marken.mapIndexed { nummer, (beginn, name) ->
            val ende = marken.getOrNull(nummer + 1)?.first ?: dauer
            Kapitel(name.oderNull() ?: "Kapitel ${nummer + 1}", beginn, minOf(ende, dauer))
        }
    }

    /** Die Textspur, auf die die Tonspur als Kapitelspur zeigt: je Kapitel ein Eintrag mit Namen. */
    private fun spurmarken(leser: Leser, spur: Spur): List<Pair<Double, String>> {
        val stbl = spur.tabelle ?: return emptyList()
        if (spur.art != "text" && spur.art != "sbtl" && spur.art != "subt" || spur.zeitskala <= 0) return emptyList()
        val stts = leser.kind(stbl, "stts") ?: return emptyList()
        val stsz = leser.kind(stbl, "stsz") ?: return emptyList()
        val stsc = leser.kind(stbl, "stsc") ?: return emptyList()
        val stco = leser.kind(stbl, "stco")
        val co64 = leser.kind(stbl, "co64")

        val anzahl = leser.u32(stsz.inhalt + 8).coerceAtMost(HOECHSTENS).toInt()
        val feste = leser.u32(stsz.inhalt + 4)
        val groessen = LongArray(anzahl) { if (feste > 0) feste else leser.u32(stsz.inhalt + 12 + it * 4L) }

        val zeiten = ArrayList<Double>(anzahl)
        var zeit = 0L
        for (lauf in 0 until leser.u32(stts.inhalt + 4)) {
            val zahl = leser.u32(stts.inhalt + 8 + lauf * 8)
            val schritt = leser.u32(stts.inhalt + 12 + lauf * 8)
            var i = 0L
            while (i < zahl && zeiten.size < anzahl) {
                zeiten.add(zeit.toDouble() / spur.zeitskala)
                zeit += schritt
                i++
            }
            if (zeiten.size >= anzahl) break
        }

        val bloecke = leser.u32((stco ?: co64 ?: return emptyList()).inhalt + 4).coerceAtMost(HOECHSTENS)
        val gruppen = leser.u32(stsc.inhalt + 4).coerceAtMost(HOECHSTENS)
        val ergebnis = mutableListOf<Pair<Double, String>>()
        var probe = 0
        var gruppe = 0L
        for (block in 1..bloecke) {
            while (gruppe + 1 < gruppen && leser.u32(stsc.inhalt + 8 + (gruppe + 1) * 12) <= block) gruppe++
            var ort = if (stco != null) leser.u32(stco.inhalt + 8 + (block - 1) * 4) else leser.u64(co64!!.inhalt + 8 + (block - 1) * 8)
            var rest = leser.u32(stsc.inhalt + 12 + gruppe * 12)
            while (rest-- > 0 && probe < anzahl && probe < zeiten.size) {
                ergebnis.add(zeiten[probe] to kapiteltext(leser, ort, groessen[probe]))
                ort += groessen[probe]
                probe++
            }
        }
        return ergebnis
    }

    private fun kapiteltext(leser: Leser, ort: Long, groesse: Long): String {
        if (groesse < 2) return ""
        val laenge = minOf(leser.u16(ort).toLong(), groesse - 2).toInt()
        val daten = leser.bytes(ort + 2, laenge)
        val marke = if (laenge >= 2) (daten[0].toInt() and 0xFF shl 8) or (daten[1].toInt() and 0xFF) else 0
        return String(daten, if (marke == 0xFEFF || marke == 0xFFFE) Charsets.UTF_16 else Charsets.UTF_8)
    }

    /** Nero-Kapitel: Zeiten in 100 Nanosekunden. */
    private fun neromarken(leser: Leser, chpl: Kasten): List<Pair<Double, String>> {
        val version = leser.u8(chpl.inhalt)
        var stelle = chpl.inhalt + if (version == 1) 9 else 5
        val anzahl = leser.u8(stelle - 1)
        return List(anzahl) {
            val beginn = leser.u64(stelle) / 10_000_000.0
            val laenge = leser.u8(stelle + 8)
            val name = String(leser.bytes(stelle + 9, laenge), Charsets.UTF_8)
            stelle += 9 + laenge
            beginn to name
        }
    }

    private const val HOECHSTENS = 100_000L
}
