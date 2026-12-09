package io.github.paxel.oldbrainfix

import android.app.Application
import android.content.Intent
import android.view.View
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.shadows.ShadowLooper
import org.robolectric.shadows.ShadowToast
import java.util.concurrent.TimeUnit

/** The password save's Activity and its SaveInfo on Android's own classes (obf-1263). */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], application = Application::class)
class LoginSaveActivityTest {
    private fun activity(intent: Intent = Intent()) =
        Robolectric.buildActivity(LoginSaveActivity::class.java, intent).create()

    @Test
    fun withoutAFormTheSaveEndsAtOnceAndSaysNothing() {
        val controller = activity(Intent().putExtra(LoginSave.EXTRA_TOKEN, 0))
        assertTrue(controller.get().isFinishing)
        assertNull(ShadowToast.getTextOfLatestToast())
        controller.destroy()
    }

    @Test
    fun whatTheSaveDidIsShownBriefly() {
        val save = activity().get()
        save.say(R.string.autofill_saved_made)
        assertEquals("Saved as a new Login in Unsorted", ShadowToast.getTextOfLatestToast())
    }

    @Test
    fun whatRunsLaterRunsOnlyUntilItIsDropped() {
        val save = activity().get()
        var ran = 0
        save.later(1_000) { ran++ }
        save.cancelLater()
        ShadowLooper.idleMainLooper(2, TimeUnit.SECONDS)
        assertEquals(0, ran)
        save.later(1_000) { ran++ }
        ShadowLooper.idleMainLooper(2, TimeUnit.SECONDS)
        assertEquals(1, ran)
    }

    @Test
    fun anEngineThatCannotLoadIsNoStartAndStoppingNoneIsNoTrouble() {
        val save = activity().get()
        assertFalse(save.startEngine())
        save.stopEngine()
        save.close()
        assertTrue(save.isFinishing)
    }

    @Test
    fun androidIsAskedToSaveThePasswordsAndAUsernameAlone() {
        val context = RuntimeEnvironment.getApplication()
        val username = View(context).autofillId
        val password = View(context).autofillId
        assertNotNull(LoginFill.saveInfo(listOf(username), listOf(password)))
        assertNotNull(LoginFill.saveInfo(emptyList(), listOf(password)))
        assertNotNull(LoginFill.saveInfo(listOf(username), emptyList()))
        assertNull(LoginFill.saveInfo(emptyList(), emptyList()))
    }
}
