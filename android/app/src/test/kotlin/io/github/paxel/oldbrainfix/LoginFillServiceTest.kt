package io.github.paxel.oldbrainfix

import android.app.Activity
import android.app.Application
import android.app.KeyguardManager
import android.app.assist.AssistStructure
import android.content.ComponentName
import android.content.IntentSender
import android.content.pm.ApplicationInfo
import android.content.pm.PackageInfo
import android.hardware.biometrics.BiometricManager
import android.os.CancellationSignal
import android.service.autofill.FillCallback
import android.service.autofill.FillContext
import android.service.autofill.FillRequest
import android.service.autofill.FillResponse
import android.service.autofill.SaveCallback
import android.service.autofill.SaveRequest
import android.text.InputType
import android.view.View
import android.view.autofill.AutofillId
import android.widget.EditText
import android.widget.LinearLayout
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.shadow.api.Shadow
import org.robolectric.shadows.ShadowBiometricManager
import java.lang.reflect.Proxy

/**
 * The Autofill service on Android's own classes (obf-1263): what Android's
 * Save hands it, read from a real screen of fields, and what it answers.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], application = Application::class)
class LoginFillServiceTest {
    private val service = Robolectric.setupService(LoginFillService::class.java)

    /** The one form held for the save screen, taken; tokens count up from 1. */
    private fun held(): LoginSave.Form? = (1..100_000).firstNotNullOfOrNull(LoginSave::take)

    /**
     * A screen of [app] with a username field holding [username], a password
     * field holding [password] and a comment field of no kind; with [onlyCode],
     * a one-time code field and the comment field alone; with [payment], a
     * card number field holding [username] and a security code field holding
     * [password], whose input type is a password's (obf-1379).
     */
    private fun screen(
        app: String,
        username: String?,
        password: String?,
        onlyCode: Boolean = false,
        payment: Boolean = false,
    ): AssistStructure {
        val activity = Robolectric.buildActivity(Activity::class.java).setup().get()
        val form = LinearLayout(activity)
        fun field(hint: String, text: String?, type: Int) = EditText(activity).apply {
            setAutofillHints(hint)
            inputType = type
            importantForAutofill = View.IMPORTANT_FOR_AUTOFILL_YES
            if (text != null) setText(text)
            form.addView(this)
        }
        if (onlyCode) {
            field("smsOTPCode", null, InputType.TYPE_CLASS_NUMBER)
        } else if (payment) {
            field(View.AUTOFILL_HINT_CREDIT_CARD_NUMBER, username, InputType.TYPE_CLASS_NUMBER)
            field(
                View.AUTOFILL_HINT_CREDIT_CARD_SECURITY_CODE,
                password,
                InputType.TYPE_CLASS_NUMBER or InputType.TYPE_NUMBER_VARIATION_PASSWORD,
            )
        } else {
            field(View.AUTOFILL_HINT_USERNAME, username, InputType.TYPE_CLASS_TEXT)
            field(
                View.AUTOFILL_HINT_PASSWORD,
                password,
                InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_PASSWORD,
            )
        }
        EditText(activity).apply {
            importantForAutofill = View.IMPORTANT_FOR_AUTOFILL_YES
            setText("a comment")
            form.addView(this)
        }
        activity.setContentView(form)
        shadowOf(android.os.Looper.getMainLooper()).idle()
        val structure = AssistStructure::class.java
            .getConstructor(Activity::class.java, Boolean::class.javaPrimitiveType, Int::class.javaPrimitiveType)
            .newInstance(activity, true, 0)
        AssistStructure::class.java.getDeclaredField("mActivityComponent").apply { isAccessible = true }
            .set(structure, ComponentName(app, "$app.Main"))
        return structure
    }

    private fun context(structure: AssistStructure): FillContext = FillContext::class.java
        .getConstructor(Int::class.javaPrimitiveType, AssistStructure::class.java, AutofillId::class.java)
        .newInstance(1, structure, View(service).autofillId)

    /** What the service answered a Save with: the IntentSender, or null for a plain success. */
    private fun save(vararg structures: AssistStructure): Pair<Boolean, IntentSender?> {
        var answered = false
        var sender: IntentSender? = null
        val type = Class.forName("android.service.autofill.ISaveCallback")
        val callback = Proxy.newProxyInstance(type.classLoader, arrayOf(type)) { _, method, args ->
            if (method.name == "onSuccess") {
                answered = true
                sender = args?.firstOrNull() as? IntentSender
            }
            null
        }
        val save = SaveCallback::class.java.getDeclaredConstructor(type).apply { isAccessible = true }
            .newInstance(callback)
        val request = SaveRequest::class.java
            .getConstructor(ArrayList::class.java, android.os.Bundle::class.java, ArrayList::class.java)
            .newInstance(ArrayList(structures.map(::context)), null, ArrayList<String>())
        service.onSaveRequest(request, save)
        return answered to sender
    }

    private fun installed(app: String, label: String) {
        val info = PackageInfo().apply {
            packageName = app
            applicationInfo = ApplicationInfo().apply {
                packageName = app
                nonLocalizedLabel = label
            }
        }
        shadowOf(RuntimeEnvironment.getApplication().packageManager).installPackage(info)
    }

    @Test
    fun aSaveHoldsTheFormsPasswordWithTheAppsNameAndLeadsToTheSaveScreen() {
        installed("de.bank.app", "Bank")
        val (answered, sender) = save(screen("de.bank.app", "emil", "secret"))
        assertTrue(answered)
        assertNotNull(sender)
        assertEquals(LoginSave.Form("de.bank.app", null, "emil", "secret", "Bank"), held())
    }

    @Test
    fun anAppThisAppMayNotSeeIsSavedWithoutAName() {
        val (_, sender) = save(screen("de.shop.app", "emil", "secret"))
        assertNotNull(sender)
        assertEquals(LoginSave.Form("de.shop.app", null, "emil", "secret", null), held())
    }

    @Test
    fun aSignInOverTwoScreensTakesTheUsernameOfTheFirst() {
        installed("de.bank.app", "Bank")
        val (_, sender) = save(screen("de.bank.app", "emil", null), screen("de.bank.app", null, "secret"))
        assertNotNull(sender)
        assertEquals(LoginSave.Form("de.bank.app", null, "emil", "secret", "Bank"), held())
    }

    @Test
    fun aFormWithoutAPasswordOrOfThisAppSavesNothing() {
        assertEquals(true to null, save(screen("de.bank.app", "emil", null)))
        assertEquals(true to null, save(screen(service.packageName, "emil", "secret")))
        assertEquals(true to null, save())
    }

    @Test
    fun aPaymentFormSavesNoCardAsALogin() {
        assertEquals(true to null, save(screen("de.shop.app", "4111111111111111", "123", payment = true)))
    }

    @Test
    fun aFillAsksAndroidToOfferSavingTheForm() {
        shadowOf(service.getSystemService(KeyguardManager::class.java)).setIsDeviceSecure(true)
        Shadow.extract<ShadowBiometricManager>(service.getSystemService(BiometricManager::class.java)).setCanAuthenticate(true)
        var response: FillResponse? = null
        val type = Class.forName("android.service.autofill.IFillCallback")
        val callback = Proxy.newProxyInstance(type.classLoader, arrayOf(type)) { _, method, args ->
            if (method.name == "onSuccess") response = args?.firstOrNull() as? FillResponse
            null
        }
        /** The SaveInfo of the service's answer to a fill of [structure]. */
        fun fill(structure: AssistStructure): Any? {
            response = null
            val callback = FillCallback::class.java.getConstructor(type, Int::class.javaPrimitiveType)
                .newInstance(callback, 1)
            val request = FillRequest::class.java.constructors.first { it.parameterCount == 7 }
                .newInstance(1, listOf(context(structure)), emptyList<String>(), null, 0, null, null) as FillRequest
            service.onFillRequest(request, CancellationSignal(), callback)
            val answer = response
            assertNotNull(answer)
            return FillResponse::class.java.getMethod("getSaveInfo").invoke(answer)
        }
        assertNotNull(fill(screen("de.bank.app", null, null)))
        assertNull(fill(screen("de.bank.app", null, null, onlyCode = true)))
        // A payment form is answered, its security code never offered to be saved (obf-1379).
        assertNull(fill(screen("de.shop.app", null, null, payment = true)))
    }

    @Test
    fun aPageOfTheFormIsNamedWithoutItsSecrets() {
        assertEquals("Page(de.bank.app, bank.de)", LoginSave.Page("de.bank.app", "bank.de", "emil", "secret").toString())
        assertNull(LoginSave.formOf(listOf(LoginSave.Page(null, null, null, "secret")), null))
    }
}
