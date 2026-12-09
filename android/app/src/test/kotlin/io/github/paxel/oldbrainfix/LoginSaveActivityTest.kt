package io.github.paxel.oldbrainfix

import android.app.Application
import android.content.Context
import android.content.Intent
import android.content.res.AssetManager
import android.view.View
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterJNI
import io.flutter.embedding.engine.loader.FlutterLoader
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.StandardMethodCodec
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.shadows.ShadowLooper
import org.robolectric.shadows.ShadowToast
import java.nio.ByteBuffer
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

    /** Flutter's native side, faked: it runs nothing and writes down what Java asks of it. */
    private class Jni : FlutterJNI() {
        var entrypoint: String? = null
        val replies = mutableListOf<Any?>()

        private var attached = false

        override fun isAttached() = attached

        override fun attachToNative() {
            attached = true
        }

        override fun detachFromNativeAndReleaseResources() {
            attached = false
        }

        override fun runBundleAndSnapshotFromLibrary(
            bundlePath: String,
            entrypointFunctionName: String?,
            pathToEntrypointFunction: String?,
            assetManager: AssetManager,
            entrypointArgs: List<String>?,
            engineId: Long,
        ) {
            entrypoint = entrypointFunctionName
        }

        override fun invokePlatformMessageResponseCallback(responseId: Int, message: ByteBuffer, position: Int) {
            message.rewind()
            replies += StandardMethodCodec.INSTANCE.decodeEnvelope(message)
        }

        override fun dispatchPlatformMessage(channel: String, message: ByteBuffer?, position: Int, responseId: Int) = Unit

        override fun dispatchEmptyPlatformMessage(channel: String, responseId: Int) = Unit

        override fun cleanupMessageData(messageData: Long) = Unit

        override fun invokePlatformMessageEmptyResponseCallback(responseId: Int) {
            replies += "empty"
        }
    }

    /** Flutter's loader, faked: the app's code is there at once. Given [jni], it reads no injector. */
    private class Loader(jni: FlutterJNI) : FlutterLoader(jni) {
        override fun startInitialization(applicationContext: Context) = Unit

        override fun ensureInitializationComplete(applicationContext: Context, args: Array<String>?) = Unit

        override fun initialized() = true

        override fun findAppBundlePath() = "flutter_assets"

        override fun automaticallyRegisterPlugins() = false
    }

    @Test
    fun theEngineRunsTheSaveAndItsCallsReachTheFlow() {
        val jni = Jni()
        val injector = FlutterInjector.Builder()
            .setFlutterLoader(Loader(jni))
            .setFlutterJNIFactory(object : FlutterJNI.Factory() { override fun provideFlutterJNI() = jni })
            .build()
        FlutterInjector.reset()
        FlutterInjector.setInstance(injector)
        try {
            val form = LoginSave.Form("de.bank.app", null, "emil", "secret", "Bank")
            val token = LoginSave.hold(form)
            val controller = activity(Intent().putExtra(LoginSave.EXTRA_TOKEN, token))
            val save = controller.get()
            assertTrue(save.startEngine())
            assertEquals(LoginFill.SAVE_ENTRYPOINT, jni.entrypoint)
            fun send(method: String, arguments: Any? = null) {
                val message = StandardMethodCodec.INSTANCE.encodeMethodCall(MethodCall(method, arguments)).apply { rewind() }
                jni.handlePlatformMessage(LoginFill.CHANNEL, message, jni.replies.size + 1, 0)
                ShadowLooper.idleMainLooper()
            }
            send("fill")
            send("saveRequest")
            assertEquals(listOf("empty", form.toMap()), jni.replies)
            assertFalse(save.isFinishing)
            send("saved", "updated")
            assertEquals(null, jni.replies.last())
            assertEquals("Password of the Login updated", ShadowToast.getTextOfLatestToast())
            assertTrue(save.isFinishing)
            controller.destroy()
        } finally {
            FlutterInjector.reset()
        }
    }
}
