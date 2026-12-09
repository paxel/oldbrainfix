package io.github.paxel.oldbrainfix

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Test

/** The password a form sent, waiting for the fingerprint or PIN (obf-1263). */
class LoginSaveTest {
    private fun form(password: String = "secret") =
        LoginSave.Form("de.bank.app", null, "emil", password, "Bank")

    @Test
    fun aHeldFormIsTakenOnceByItsToken() {
        val token = LoginSave.hold(form())
        assertEquals(form(), LoginSave.take(token))
        assertNull(LoginSave.take(token))
        assertNull(LoginSave.take(token + 1))
    }

    @Test
    fun aNewerFormReplacesTheOlder() {
        val older = LoginSave.hold(form("old"))
        val newer = LoginSave.hold(form("new"))
        assertNull(LoginSave.take(older))
        assertEquals("new", LoginSave.take(newer)?.password)
    }

    @Test
    fun theEngineIsAskedForEveryFieldOfTheForm() {
        assertEquals(
            mapOf(
                "package" to "de.bank.app",
                "webDomain" to null,
                "username" to "emil",
                "password" to "secret",
                "appName" to "Bank",
            ),
            form().toMap(),
        )
    }

    @Test
    fun aFormNeverPrintsItsPasswordOrUsername() {
        val text = form().toString()
        assertFalse(text.contains("secret"))
        assertFalse(text.contains("emil"))
    }

    @Test
    fun eachAnswerOfTheEngineHasItsMessage() {
        assertEquals(R.string.autofill_saved_made, LoginSave.message("made"))
        assertEquals(R.string.autofill_saved_updated, LoginSave.message("updated"))
        assertEquals(R.string.autofill_saved_refused, LoginSave.message("refused"))
        assertNull(LoginSave.message("unchanged"))
        assertEquals(R.string.autofill_saved_none, LoginSave.message("none"))
        assertEquals(R.string.autofill_saved_none, LoginSave.message(null))
    }
}
