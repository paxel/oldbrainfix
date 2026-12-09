package io.github.paxel.oldbrainfix

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * A sound of one's own (obf-1258): its limits and refusals, the files the
 * planned ones lie in, and the mixing and resampling before it is
 * encoded.
 */
class RingSoundsTest {
    private val a = "a".repeat(64)
    private val b = "0123456789abcdef".repeat(4)

    @Test
    fun aPlannedSoundNamesItsHashOnlyWhenWellFormed() {
        assertEquals(a, RingSounds.hashOf("own:$a"))
        assertNull(RingSounds.hashOf("own:"))
        assertNull(RingSounds.hashOf("own:${a.uppercase()}"))
        assertNull(RingSounds.hashOf("own:${a}0"))
        assertNull(RingSounds.hashOf("own:../${a.drop(3)}"))
        assertNull(RingSounds.hashOf("shipped:bell"))
        assertNull(RingSounds.hashOf(a))
        assertNull(RingSounds.hashOf(null))
    }

    @Test
    fun eachSoundLiesInAFileNamedByItsHash() {
        assertEquals("$a.m4a", RingSounds.fileName(a))
        assertEquals(a, RingSounds.hashOfFile("$a.m4a"))
        assertNull(RingSounds.hashOfFile("$a.m4a.part"))
        assertNull(RingSounds.hashOfFile("listen.m4a"))
        assertNull(RingSounds.hashOfFile(a))
    }

    @Test
    fun theSoundsNoLongerPlannedGoAndTheLackingAreAskedFor() {
        val names = listOf("$a.m4a", "$b.m4a", "$a.m4a.part", "stray.txt")
        assertEquals(listOf("$a.m4a", "$a.m4a.part", "stray.txt").sorted(), RingSounds.stale(names, setOf(b)))
        assertEquals(listOf("$b.m4a", "$a.m4a.part", "stray.txt").sorted(), RingSounds.stale(names, setOf(a)))
        assertEquals(emptyList<String>(), RingSounds.lacking(names, listOf(a, b)))
        assertEquals(listOf(a), RingSounds.lacking(listOf("$b.m4a", "$a.m4a.part"), listOf(a, b, a, "nope")))
    }

    @Test
    fun aSoundMustBeUnder30Seconds() {
        assertFalse(RingSounds.tooLong(29_999))
        assertTrue(RingSounds.tooLong(30_000))
        assertTrue(RingSounds.RECORD_MS < RingSounds.MAX_MS)
        // By the file's own length before converting.
        assertEquals(42_400L, RingSounds.refusedBefore(42_400_000))
        assertEquals(30_000L, RingSounds.refusedBefore(30_000_000))
        assertNull(RingSounds.refusedBefore(29_999_999))
        assertNull(RingSounds.refusedBefore(null))
        assertNull(RingSounds.refusedBefore(-1))
        assertEquals(1000L, RingSounds.lengthMs(44_100, 44_100))
        assertEquals(29_999L, RingSounds.lengthMs(1_322_956, 44_100))
        assertEquals(0L, RingSounds.lengthMs(100, 0))
    }

    @Test
    fun theAnswerSaysWhatConvertingCameTo() {
        val made = RingSounds.answer(RingSounds.Converted.Made(byteArrayOf(1, 2), 4100), "Pills.m4a")
        assertArrayEquals(byteArrayOf(1, 2), made["bytes"] as ByteArray)
        assertEquals(4100L, made["ms"])
        assertEquals("Pills.m4a", made["name"])
        // A recording has no name.
        assertFalse(RingSounds.answer(RingSounds.Converted.Made(byteArrayOf(1), 900), null).containsKey("name"))
        assertEquals(
            mapOf("refused" to "long", "ms" to 42_000L),
            RingSounds.answer(RingSounds.Converted.TooLong(42_000), "Long.mp3"),
        )
        assertEquals(mapOf("refused" to "sound"), RingSounds.answer(RingSounds.Converted.NoSound, "x.txt"))
    }

    @Test
    fun framesAreMixedToOne() {
        assertArrayEquals(floatArrayOf(0.5f, -0.25f), RingSounds.mono(floatArrayOf(1f, 0f, -0.5f, 0f), 2), 1e-6f)
        val one = floatArrayOf(0.1f, 0.2f)
        assertArrayEquals(one, RingSounds.mono(one, 1), 0f)
        // A frame cut off at the end is left out.
        assertEquals(1, RingSounds.mono(floatArrayOf(1f, 1f, 1f), 2).size)
    }

    @Test
    fun samplesAreResampledTo44100() {
        val same = floatArrayOf(0.1f, 0.2f)
        assertArrayEquals(same, RingSounds.resample(same, 44_100), 0f)
        // 22.05 kHz doubles, each new sample halfway between.
        val up = RingSounds.resample(floatArrayOf(0f, 1f), 22_050)
        assertEquals(4, up.size)
        assertArrayEquals(floatArrayOf(0f, 0.5f, 1f, 1f), up, 1e-6f)
        // A second at 48 kHz stays a second.
        assertEquals(44_100, RingSounds.resample(FloatArray(48_000), 48_000).size)
        assertEquals(44_100, RingSounds.resampledLength(16_000, 16_000))
        assertEquals(0, RingSounds.resample(FloatArray(0), 8_000).size)
    }

    @Test
    fun samplesBecomeLittleEndian16BitPcm() {
        assertArrayEquals(
            byteArrayOf(0, 0, 0xFF.toByte(), 0x7F, 0x01, 0x80.toByte()),
            RingSounds.pcm16(floatArrayOf(0f, 1f, -1f)),
        )
        // Louder than the loudest is held there.
        assertArrayEquals(RingSounds.pcm16(floatArrayOf(1f)), RingSounds.pcm16(floatArrayOf(3f)))
        assertTrue(RingSounds.silent(floatArrayOf(0f, 0f)))
        assertFalse(RingSounds.silent(floatArrayOf(0f, 0.01f)))
    }
}
