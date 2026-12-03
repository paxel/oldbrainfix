package io.github.paxel.oldbrainfix

import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * A passkey listed after the prompt signs without a second one through
 * its token (obf-1198): for its own credential id alone, once, and for
 * two minutes.
 */
class PasskeyTokensTest {
    private var now = 1_000L
    private var draw = 0
    private val tokens = PasskeyTokens(clock = { now }, random = { bytes -> bytes.fill((++draw).toByte()) })

    @Test
    fun `a token signs once for its own passkey`() {
        val token = tokens.give("AQ")
        assertTrue(tokens.take(token, "AQ"))
        assertFalse(tokens.take(token, "AQ"))
    }

    @Test
    fun `a token of another passkey is used up and signs nothing`() {
        val token = tokens.give("AQ")
        assertFalse(tokens.take(token, "Ag"))
        assertFalse(tokens.take(token, "AQ"))
    }

    @Test
    fun `a token is good for two minutes`() {
        val early = tokens.give("AQ")
        val late = tokens.give("AQ")
        assertNotEquals(early, late)
        now += PasskeyTokens.LIFE_MS - 1
        assertTrue(tokens.take(early, "AQ"))
        now += 1
        assertFalse(tokens.take(late, "AQ"))
    }

    @Test
    fun `no token, or one never given, means the prompt again`() {
        assertFalse(tokens.take(null, "AQ"))
        assertFalse(tokens.take("made-up", "AQ"))
        assertFalse(tokens.take(tokens.give("AQ"), null))
    }
}
