package io.github.paxel.oldbrainfix

import javax.crypto.KeyGenerator
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class SecretsTest {
    private fun key() = KeyGenerator.getInstance("AES").apply { init(256) }.generateKey()

    @Test
    fun `a sealed text opens with its key`() {
        val key = key()
        val plain = "sk-ant-test".toByteArray()
        val sealed = Secrets.seal(key, plain)
        assertFalse(String(sealed).contains("sk-ant-test"))
        assertArrayEquals(plain, Secrets.open(key, sealed))
    }

    @Test
    fun `each seal takes a new IV`() {
        val key = key()
        val plain = "same".toByteArray()
        assertNotEquals(Secrets.seal(key, plain).toList(), Secrets.seal(key, plain).toList())
    }

    @Test(expected = Exception::class)
    fun `a changed text does not open`() {
        val key = key()
        val sealed = Secrets.seal(key, "sk-ant-test".toByteArray())
        sealed[sealed.size - 1] = (sealed[sealed.size - 1] + 1).toByte()
        Secrets.open(key, sealed)
    }

    @Test(expected = Exception::class)
    fun `another key does not open it`() {
        Secrets.open(key(), Secrets.seal(key(), "sk-ant-test".toByteArray()))
    }

    @Test
    fun `names are plain words`() {
        assertTrue(Secrets.validName("ask-bot"))
        assertTrue(Secrets.validName("ask_bot2"))
        assertFalse(Secrets.validName(""))
        assertFalse(Secrets.validName("../prefs"))
        assertFalse(Secrets.validName("a/b"))
    }
}
