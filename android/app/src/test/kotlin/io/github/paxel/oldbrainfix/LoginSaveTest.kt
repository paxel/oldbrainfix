package io.github.paxel.oldbrainfix

import android.os.Build
import android.service.autofill.SaveInfo
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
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

    @Test
    fun aSaveIsLetGoWithoutAnAppForThisAppAndBeforeAndroid9() {
        val p = Build.VERSION_CODES.P
        assertTrue(LoginSave.skips(null, "io.github.paxel.oldbrainfix", p))
        assertTrue(LoginSave.skips("io.github.paxel.oldbrainfix", "io.github.paxel.oldbrainfix", p))
        assertTrue(LoginSave.skips("de.bank.app", "io.github.paxel.oldbrainfix", p - 1))
        assertFalse(LoginSave.skips("de.bank.app", "io.github.paxel.oldbrainfix", p))
    }

    @Test
    fun aFormWithAPasswordIsSavedWithItsUsernameWhereItHasOne() {
        val visible = SaveInfo.FLAG_SAVE_ON_ALL_VIEWS_INVISIBLE
        assertEquals(
            LoginFill.SaveKind(SaveInfo.SAVE_DATA_TYPE_PASSWORD or SaveInfo.SAVE_DATA_TYPE_USERNAME, visible, false),
            LoginFill.saveKind(username = true, password = true, sdk = Build.VERSION_CODES.O),
        )
        assertEquals(
            LoginFill.SaveKind(SaveInfo.SAVE_DATA_TYPE_PASSWORD, visible, false),
            LoginFill.saveKind(username = false, password = true, sdk = Build.VERSION_CODES.P),
        )
    }

    @Test
    fun aPageOfAUsernameAloneWaitsForTheNextFromAndroid9() {
        assertEquals(
            LoginFill.SaveKind(
                SaveInfo.SAVE_DATA_TYPE_USERNAME,
                SaveInfo.FLAG_SAVE_ON_ALL_VIEWS_INVISIBLE or SaveInfo.FLAG_DELAY_SAVE,
                true,
            ),
            LoginFill.saveKind(username = true, password = false, sdk = Build.VERSION_CODES.P),
        )
        assertNull(LoginFill.saveKind(username = true, password = false, sdk = Build.VERSION_CODES.O_MR1))
        assertNull(LoginFill.saveKind(username = false, password = false, sdk = Build.VERSION_CODES.P))
    }

    @Test
    fun theEngineIsAnsweredTheFormThenItsSaveEndsTheSessionOnce() {
        val session = LoginSave.Session(form())
        assertEquals(LoginSave.Session.Answer.Reply(form().toMap()), session.answer("saveRequest", null))
        assertEquals(LoginSave.Session.Answer.Saved("made"), session.answer("saved", "made"))
        assertEquals(LoginSave.Session.Answer.Saved(null), session.answer("saved", 3))
        assertEquals(LoginSave.Session.Answer.Unknown, session.answer("fill", null))
        assertFalse(session.over)
        assertTrue(session.end())
        assertTrue(session.over)
        assertNull(session.form)
        assertFalse(session.end())
        assertEquals(LoginSave.Session.Answer.Reply(null), session.answer("saveRequest", null))
    }

    @Test
    fun aRequestHoldsWhatToSaveAndReadsThePagesOnlyWhenItSaves() {
        var read = 0
        val pages = { read++; listOf(page("bank.de", "emil", "secret")) }
        val p = Build.VERSION_CODES.P
        val token = LoginSave.request("com.android.chrome", "own", p, pages) { "Chrome" }
        assertEquals(LoginSave.Form("com.android.chrome", "bank.de", "emil", "secret", "Chrome"), token?.let(LoginSave::take))
        assertEquals(1, read)
        assertNull(LoginSave.request(null, "own", p, pages) { null })
        assertNull(LoginSave.request("own", "own", p, pages) { null })
        assertNull(LoginSave.request("com.android.chrome", "own", p - 1, pages) { null })
        assertEquals(1, read)
        assertNull(LoginSave.request("com.android.chrome", "own", p, { listOf(page("bank.de", "emil", null)) }) { null })
    }

    @Test
    fun aFormKeepsTheLastTextOfEachRoleAndNoEmptyOne() {
        val texts = LoginSave.Texts()
        texts.add(AutofillFields.Role.PASSWORD, "old")
        texts.add(AutofillFields.Role.PASSWORD, StringBuilder("new"))
        texts.add(AutofillFields.Role.PASSWORD, "")
        texts.add(AutofillFields.Role.USERNAME, null)
        assertEquals("new", texts.last(AutofillFields.Role.PASSWORD))
        assertNull(texts.last(AutofillFields.Role.USERNAME))
    }

    /** A Device for the save's flow that writes down what it is asked to do. */
    private class Host(
        val granted: Boolean = true,
        val starts: Boolean = true,
        val answers: Boolean = true,
    ) : LoginSave.Flow.Host {
        val did = mutableListOf<String>()
        var timer: (() -> Unit)? = null
        var pending: ((Boolean) -> Unit)? = null

        override fun prompt(answer: (Boolean) -> Unit) {
            did += "prompt"
            if (answers) answer(granted) else pending = answer
        }

        override fun startEngine(): Boolean {
            did += "start"
            return starts
        }

        override fun later(ms: Long, run: () -> Unit) {
            did += "later $ms"
            timer = run
        }

        override fun cancelLater() {
            did += "cancel"
        }

        override fun say(message: Int) {
            did += "say $message"
        }

        override fun stopEngine() {
            did += "stop"
        }

        override fun close() {
            did += "close"
        }
    }

    @Test
    fun aGrantedSaveStartsTheEngineAnswersItAndEndsWithItsMessage() {
        val host = Host()
        val flow = LoginSave.Flow(form(), true, host)
        flow.begin()
        assertEquals(listOf("prompt", "start", "later ${LoginSave.LIMIT_MS}"), host.did)
        val replies = mutableListOf<Any?>()
        var unknown = 0
        flow.call("saveRequest", null, { replies += it }) { unknown++ }
        flow.call("fill", null, { replies += it }) { unknown++ }
        flow.call("saved", "made", { replies += it }) { unknown++ }
        assertEquals(listOf(form().toMap(), null), replies)
        assertEquals(1, unknown)
        assertEquals(
            listOf("prompt", "start", "later ${LoginSave.LIMIT_MS}", "cancel", "say ${R.string.autofill_saved_made}", "stop", "close"),
            host.did,
        )
        host.timer?.invoke()
        flow.destroyed()
        assertEquals(listOf("cancel", "stop"), host.did.takeLast(2))
        assertEquals(9, host.did.size)
        flow.call("saveRequest", null, { replies += it }) {}
        assertNull(replies.last())
    }

    @Test
    fun anEngineThatTakesTooLongEndsTheSaveAsNotSaved() {
        val host = Host()
        LoginSave.Flow(form(), true, host).begin()
        host.timer?.invoke()
        assertEquals(listOf("cancel", "say ${R.string.autofill_saved_none}", "stop", "close"), host.did.drop(3))
    }

    @Test
    fun aRefusedPromptOrNoFormOrNoPromptEndsWithoutAMessage() {
        for ((form, usable, host) in listOf(
            Triple(form(), true, Host(granted = false)),
            Triple(null, true, Host()),
            Triple(form(), false, Host()),
        )) {
            LoginSave.Flow(form, usable, host).begin()
            assertFalse(host.did.contains("start"))
            assertFalse(host.did.any { it.startsWith("say") })
            assertEquals(listOf("cancel", "stop", "close"), host.did.takeLast(3))
        }
    }

    @Test
    fun anEngineThatCannotStartEndsTheSaveAsNotSaved() {
        val host = Host(starts = false)
        LoginSave.Flow(form(), true, host).begin()
        assertEquals(listOf("prompt", "start", "cancel", "say ${R.string.autofill_saved_none}", "stop", "close"), host.did)
    }

    @Test
    fun aBlankUsernameIsNoUsernameAndAnEarlierPageWithoutOneIsPassedOver() {
        val form = LoginSave.formOf(
            listOf(page("bank.de", "emil", null), page("bank.de", null, null), page("bank.de", "  ", "secret")),
            null,
        )
        assertEquals("emil", form?.username)
        assertNull(LoginSave.formOf(listOf(page("bank.de", " ", null), page("bank.de", null, "secret")), null)?.username)
    }

    @Test
    fun aPromptAnsweredAfterTheScreenWentAwayStartsNothing() {
        val host = Host(answers = false)
        val flow = LoginSave.Flow(form(), true, host)
        flow.begin()
        flow.destroyed()
        host.pending?.invoke(true)
        assertEquals(listOf("prompt", "cancel", "stop"), host.did)
    }
}
