package io.github.zacdet.audioplayer.kern

import java.io.EOFException

/** Gepufferter Zugriff auf eine [Datenquelle]: Tags liegen in vielen kleinen Stücken. */
internal class Leser(private val quelle: Datenquelle) {
    val laenge: Long = quelle.laenge
    private val puffer = ByteArray(32 * 1024)
    private var pufferstelle = 0L
    private var gefuellt = 0

    private fun fuelle(stelle: Long) {
        pufferstelle = stelle
        gefuellt = quelle.lies(stelle, puffer, puffer.size)
    }

    /** Das Byte an [stelle]; wirft am Dateiende. */
    fun u8(stelle: Long): Int {
        if (stelle < pufferstelle || stelle >= pufferstelle + gefuellt) {
            if (stelle < 0 || stelle >= laenge) throw EOFException()
            fuelle(stelle)
            if (gefuellt <= 0) throw EOFException()
        }
        return puffer[(stelle - pufferstelle).toInt()].toInt() and 0xFF
    }

    fun u16(stelle: Long): Int = u8(stelle) shl 8 or u8(stelle + 1)
    fun u24(stelle: Long): Int = u16(stelle) shl 8 or u8(stelle + 2)
    fun u32(stelle: Long): Long = u16(stelle).toLong() shl 16 or u16(stelle + 2).toLong()
    fun u64(stelle: Long): Long = u32(stelle) shl 32 or u32(stelle + 4)
    fun u16le(stelle: Long): Int = u8(stelle) or (u8(stelle + 1) shl 8)
    fun u32le(stelle: Long): Long = u16le(stelle).toLong() or (u16le(stelle + 2).toLong() shl 16)
    fun u64le(stelle: Long): Long = u32le(stelle) or (u32le(stelle + 4) shl 32)

    fun ascii(stelle: Long, anzahl: Int): String =
        if (stelle < 0 || stelle + anzahl > laenge) "" else String(bytes(stelle, anzahl), Charsets.ISO_8859_1)

    /** Genau [anzahl] Bytes; wirft, wenn die Datei vorher endet oder das Stück unsinnig groß wäre. */
    fun bytes(stelle: Long, anzahl: Int): ByteArray {
        if (anzahl < 0 || stelle < 0 || stelle + anzahl > laenge) throw EOFException()
        if (anzahl > GRENZE) throw EOFException("Stück zu groß: $anzahl")
        val ziel = ByteArray(anzahl)
        if (stelle >= pufferstelle && stelle + anzahl <= pufferstelle + gefuellt) {
            puffer.copyInto(ziel, 0, (stelle - pufferstelle).toInt(), (stelle - pufferstelle).toInt() + anzahl)
        } else if (anzahl <= puffer.size / 2) {
            fuelle(stelle)
            if (gefuellt < anzahl) throw EOFException()
            puffer.copyInto(ziel, 0, 0, anzahl)
        } else if (quelle.lies(stelle, ziel, anzahl) < anzahl) {
            throw EOFException()
        }
        return ziel
    }

    companion object {
        /** Größtes Stück am Block: Cover darüber gelten als kaputt. */
        const val GRENZE = 24 shl 20

        /** Größtes Stück, wenn kein Cover verlangt ist: Beim Einlesen sind mehrere Dateien gleichzeitig offen. */
        const val TEXTGRENZE = 4 shl 20
    }
}
