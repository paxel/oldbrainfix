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
        assertEquals(R.string.autofill_saved_unchanged, LoginSave.message("unchanged"))
        assertEquals(R.string.autofill_saved_none, LoginSave.message("none"))
        assertEquals(R.string.autofill_saved_none, LoginSave.message(null))
    }

    private fun page(domain: String?, username: String?, password: String?, app: String = "com.android.chrome") =
        LoginSave.Page(app, domain, username, password)

    @Test
    fun theLastPageGivesThePasswordItsPageAndItsUsername() {
        val form = LoginSave.formOf(
            listOf(page("bank.de", "old", null), page("bank.de", " emil ", "secret")),
            null,
        )
        assertEquals(LoginSave.Form("com.android.chrome", "bank.de", "emil", "secret", null), form)
    }

    @Test
    fun aSignInOverTwoPagesTakesTheUsernameOfTheFirst() {
        val form = LoginSave.formOf(listOf(page("bank.de", "emil", null), page("bank.de", null, "secret")), "Chrome")
        assertEquals(LoginSave.Form("com.android.chrome", "bank.de", "emil", "secret", "Chrome"), form)
    }

    @Test
    fun aUsernameOfAnotherSiteOrAppIsNotTaken() {
        val site = LoginSave.formOf(listOf(page("shop.de", "emil", null), page("bank.de", null, "secret")), null)
        assertEquals("bank.de", site?.webDomain)
        assertNull(site?.username)
        val app = LoginSave.formOf(
            listOf(page(null, "emil", null, app = "com.shop"), page(null, null, "secret", app = "de.bank.app")),
            null,
        )
        assertEquals("de.bank.app", app?.packageName)
        assertNull(app?.username)
    }

    @Test
    fun withoutAPasswordOnTheLastPageNothingIsSaved() {
        assertNull(LoginSave.formOf(listOf(page("bank.de", "emil", "secret"), page("bank.de", "emil", null)), null))
        assertNull(LoginSave.formOf(listOf(page("bank.de", "emil", "")), null))
        assertNull(LoginSave.formOf(emptyList(), null))
    }
}
