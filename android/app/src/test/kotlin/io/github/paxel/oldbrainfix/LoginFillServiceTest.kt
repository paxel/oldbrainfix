package io.github.paxel.oldbrainfix

import android.app.Activity
import android.app.Application
import android.app.KeyguardManager
import android.app.assist.AssistStructure
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.IntentSender
import android.content.pm.ApplicationInfo
import android.content.pm.PackageInfo
import android.hardware.biometrics.BiometricManager
import android.os.CancellationSignal
import android.service.autofill.Dataset
import android.service.autofill.FillCallback
import android.service.autofill.FillContext
import android.service.autofill.FillRequest
import android.service.autofill.FillResponse
import android.service.autofill.SaveCallback
import android.service.autofill.SaveRequest
import android.text.InputType
import android.view.View
import android.view.ViewStructure
import android.view.autofill.AutofillId
import android.view.autofill.AutofillManager
import android.view.autofill.AutofillValue
import android.widget.ArrayAdapter
import android.widget.DatePicker
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.Spinner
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
import org.robolectric.fakes.RoboIntentSender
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
        val activity = activity()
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
        return structure(activity, form, app)
    }

    private fun activity(): Activity = Robolectric.buildActivity(Activity::class.java).setup().get()

    /** What Android's Autofill reads of [activity] showing [form], as a screen of [app]. */
    private fun structure(activity: Activity, form: View, app: String): AssistStructure {
        activity.setContentView(form)
        shadowOf(android.os.Looper.getMainLooper()).idle()
        val structure = AssistStructure::class.java
            .getConstructor(Activity::class.java, Boolean::class.javaPrimitiveType, Int::class.javaPrimitiveType)
            .newInstance(activity, true, 0)
        AssistStructure::class.java.getDeclaredField("mActivityComponent").apply { isAccessible = true }
            .set(structure, ComponentName(app, "$app.Main"))
        return structure
    }

    /** A screen of [app] on [activity] holding [views], one under the other. */
    private fun screen(activity: Activity, app: String, vararg views: View): AssistStructure {
        val form = LinearLayout(activity).apply { orientation = LinearLayout.VERTICAL }
        views.forEach(form::addView)
        return structure(activity, form, app)
    }

    /** The card number field of a payment form (obf-1379). */
    private fun cardNumber(activity: Activity) = EditText(activity).apply {
        setAutofillHints(View.AUTOFILL_HINT_CREDIT_CARD_NUMBER)
        inputType = InputType.TYPE_CLASS_NUMBER
        importantForAutofill = View.IMPORTANT_FOR_AUTOFILL_YES
    }

    /**
     * A Spinner of another app with the autofill hint [hint], where there
     * is one, showing [options]; with [offered], its adapter offers them
     * to Autofill as an app does, else, built in code, it offers none.
     */
    private fun list(activity: Activity, hint: String?, options: List<String>, offered: Boolean = true) =
        Spinner(activity).apply {
            adapter = ArrayAdapter(activity, android.R.layout.simple_spinner_item, options).apply {
                if (offered) setAutofillOptions(*options.toTypedArray<CharSequence>())
            }
            if (hint != null) setAutofillHints(hint)
            importantForAutofill = View.IMPORTANT_FOR_AUTOFILL_YES
        }

    /** A date picker of another app with the autofill hint [hint]. */
    private fun date(activity: Activity, hint: String) = DatePicker(activity).apply {
        setAutofillHints(hint)
        importantForAutofill = View.IMPORTANT_FOR_AUTOFILL_YES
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

    /** What the service answers a fill of [structure] with, on a Device with a fingerprint; null for nothing to fill. */
    private fun fill(structure: AssistStructure): FillResponse? {
        shadowOf(service.getSystemService(KeyguardManager::class.java)).setIsDeviceSecure(true)
        Shadow.extract<ShadowBiometricManager>(service.getSystemService(BiometricManager::class.java)).setCanAuthenticate(true)
        var response: FillResponse? = null
        val type = Class.forName("android.service.autofill.IFillCallback")
        val answered = Proxy.newProxyInstance(type.classLoader, arrayOf(type)) { _, method, args ->
            if (method.name == "onSuccess") response = args?.firstOrNull() as? FillResponse
            null
        }
        val callback = FillCallback::class.java.getConstructor(type, Int::class.javaPrimitiveType)
            .newInstance(answered, 1)
        val request = FillRequest::class.java.constructors.first { it.parameterCount == 7 }
            .newInstance(1, listOf(context(structure)), emptyList<String>(), null, 0, null, null) as FillRequest
        service.onFillRequest(request, CancellationSignal(), callback)
        return response
    }

    /** The Intent the row "unlock to fill" of [response] opens [LoginFillActivity] with: the form as the service walked it. */
    private fun unlock(response: FillResponse): Intent {
        val sender = FillResponse::class.java.getMethod("getAuthentication").invoke(response) as RoboIntentSender
        return shadowOf(sender.pendingIntent).savedIntent
    }

    /** The fields of [part] in the walked form [unlock], each with its shape and its options. */
    private fun cardFields(unlock: Intent, part: AutofillFields.Card): List<Triple<AutofillId, String, List<String>>> {
        val ids = unlock.getParcelableArrayListExtra(LoginFill.cardExtra(part), AutofillId::class.java).orEmpty()
        if (part !in AutofillFields.expiryParts) return ids.map { Triple(it, "TEXT", emptyList<String>()) }
        val shapes = unlock.getStringArrayListExtra(LoginFill.shapeExtra(part)).orEmpty()
        val options = unlock.getStringArrayListExtra(LoginFill.optionsExtra(part)).orEmpty()
        assertEquals(ids.size, shapes.size)
        assertEquals(ids.size, options.size)
        return ids.indices.map { at ->
            Triple(ids[at], shapes[at], options[at].takeIf(String::isNotEmpty)?.split(LoginFill.OPTION_BREAK).orEmpty<String>())
        }
    }

    /**
     * What [LoginFillActivity], opened with [unlock], puts into each field
     * when Old Brain Fix hands it the one card [card]: its row's
     * values by field. The fingerprint and the Flutter engine are left
     * out; the card is handed over as `autofillMain` does.
     */
    private fun filled(unlock: Intent, card: Map<String, String>): Map<AutofillId, AutofillValue> {
        val activity = Robolectric.buildActivity(LoginFillActivity::class.java, unlock).get()
        LoginFillActivity::class.java.getDeclaredField("cards").apply { isAccessible = true }.set(activity, listOf(card))
        LoginFillActivity::class.java.getDeclaredMethod("answer", List::class.java).apply { isAccessible = true }
            .invoke(activity, emptyList<Map<*, *>>())
        assertEquals(Activity.RESULT_OK, shadowOf(activity).resultCode)
        val response = shadowOf(activity).resultIntent
            .getParcelableExtra(AutofillManager.EXTRA_AUTHENTICATION_RESULT, FillResponse::class.java)
        assertNotNull(response)
        val datasets = FillResponse::class.java.getMethod("getDatasets").invoke(response) as List<*>
        val dataset = datasets.single() as Dataset
        val ids = Dataset::class.java.getMethod("getFieldIds").invoke(dataset) as List<*>
        val values = Dataset::class.java.getMethod("getFieldValues").invoke(dataset) as List<*>
        return ids.zip(values).associate { (id, value) -> id as AutofillId to value as AutofillValue }
    }

    /** A card expiring in March 2029, as `autofillMain` hands it over. */
    private val march2029 = mapOf(
        "title" to "Visa",
        "detail" to "•••• 1111",
        "number" to "4111111111111111",
        "expiry" to "03/29",
        "month" to "03",
        "year" to "2029",
    )

    @Test
    fun aFillAsksAndroidToOfferSavingTheForm() {
        /** The SaveInfo of the service's answer to a fill of [structure]. */
        fun saveInfo(structure: AssistStructure): Any? {
            val answer = fill(structure)
            assertNotNull(answer)
            return FillResponse::class.java.getMethod("getSaveInfo").invoke(answer)
        }
        assertNotNull(saveInfo(screen("de.bank.app", null, null)))
        assertNull(saveInfo(screen("de.bank.app", null, null, onlyCode = true)))
        // A payment form is answered, its security code never offered to be saved (obf-1379).
        assertNull(saveInfo(screen("de.shop.app", null, null, payment = true)))
    }

    @Test
    fun theSpinnersOfACardsExpiryAreListsOfTheirOptionsAndTakeTheOptionOfTheCard() {
        val activity = activity()
        val months = listOf("Month") + (1..12).map { "%02d".format(it) }
        val years = listOf("Year", "2027", "2028", "2029", "2030")
        val expiries = listOf("Expiry", "02/29", "03/29", "04/29")
        val number = cardNumber(activity)
        val month = list(activity, View.AUTOFILL_HINT_CREDIT_CARD_EXPIRATION_MONTH, months)
        val year = list(activity, View.AUTOFILL_HINT_CREDIT_CARD_EXPIRATION_YEAR, years)
        val expiry = list(activity, View.AUTOFILL_HINT_CREDIT_CARD_EXPIRATION_DATE, expiries)
        val response = fill(screen(activity, "de.shop.app", number, month, year, expiry))
        assertNotNull(response)
        val unlock = unlock(response!!)
        assertEquals(
            listOf(Triple(month.autofillId, "LIST", months)),
            cardFields(unlock, AutofillFields.Card.EXPIRY_MONTH),
        )
        assertEquals(listOf(Triple(year.autofillId, "LIST", years)), cardFields(unlock, AutofillFields.Card.EXPIRY_YEAR))
        assertEquals(listOf(Triple(expiry.autofillId, "LIST", expiries)), cardFields(unlock, AutofillFields.Card.EXPIRY))
        val ids = (FillResponse::class.java.getMethod("getAuthenticationIds").invoke(response) as Array<*>).toSet()
        assertEquals(setOf(number.autofillId, month.autofillId, year.autofillId, expiry.autofillId), ids)

        val values = filled(unlock, march2029)
        assertEquals(AutofillValue.forText("4111111111111111"), values[number.autofillId])
        assertEquals(AutofillValue.forList(3), values[month.autofillId])
        assertEquals(AutofillValue.forList(3), values[year.autofillId])
        assertEquals(AutofillValue.forList(2), values[expiry.autofillId])
    }

    @Test
    fun aSpinnerWhoseAppOffersNoOptionsIsAListLeftAlone() {
        val activity = activity()
        val number = cardNumber(activity)
        val year = list(activity, View.AUTOFILL_HINT_CREDIT_CARD_EXPIRATION_YEAR, listOf("2028", "2029"), offered = false)
        val unlock = unlock(fill(screen(activity, "de.shop.app", number, year))!!)
        assertEquals(listOf(Triple(year.autofillId, "LIST", emptyList<String>())), cardFields(unlock, AutofillFields.Card.EXPIRY_YEAR))
        val values = filled(unlock, march2029)
        assertEquals(setOf(number.autofillId), values.keys)
    }

    @Test
    fun aDatePickerOfACardsExpiryIsADateAndTakesTheCardsMonth() {
        val activity = activity()
        val number = cardNumber(activity)
        val expiry = date(activity, View.AUTOFILL_HINT_CREDIT_CARD_EXPIRATION_DATE)
        val response = fill(screen(activity, "de.shop.app", number, expiry))
        assertNotNull(response)
        val unlock = unlock(response!!)
        assertEquals(listOf(Triple(expiry.autofillId, "DATE", emptyList<String>())), cardFields(unlock, AutofillFields.Card.EXPIRY))
        val values = filled(unlock, march2029)
        assertEquals(AutofillValue.forDate(AutofillFields.expiryMillis(3, 2029)), values[expiry.autofillId])
    }

    @Test
    fun anOwnDateViewOfACardsExpiryIsADate() {
        val activity = activity()
        val number = cardNumber(activity)
        val expiry = ExpiryDate(activity)
        val unlock = unlock(fill(screen(activity, "de.shop.app", number, expiry))!!)
        assertEquals(listOf(Triple(expiry.autofillId, "DATE", emptyList<String>())), cardFields(unlock, AutofillFields.Card.EXPIRY))
        assertEquals(AutofillValue.forDate(AutofillFields.expiryMillis(3, 2029)), filled(unlock, march2029)[expiry.autofillId])
    }

    @Test
    fun aWebPagesSelectOfTheExpiryMonthIsAListOfItsOptions() {
        val activity = activity()
        val number = cardNumber(activity)
        val months = listOf("MM") + (1..12).map { "%02d".format(it) }
        val select = WebSelect(activity, "cc-exp-month", months)
        val unlock = unlock(fill(screen(activity, "com.browser", number, select))!!)
        assertEquals(listOf(Triple(select.autofillId, "LIST", months)), cardFields(unlock, AutofillFields.Card.EXPIRY_MONTH))
        assertEquals(AutofillValue.forList(3), filled(unlock, march2029)[select.autofillId])
    }

    @Test
    fun aListOrDateThatIsNoCardsExpiryIsNotInTheForm() {
        val activity = activity()
        val number = cardNumber(activity)
        val others = listOf(
            list(activity, null, listOf("Red", "Blue")),
            list(activity, View.AUTOFILL_HINT_POSTAL_CODE, listOf("10115", "80331")),
            // A card's part, but no expiry: a list never takes a card's number or security code.
            list(activity, View.AUTOFILL_HINT_CREDIT_CARD_NUMBER, listOf("4111111111111111")),
            list(activity, View.AUTOFILL_HINT_CREDIT_CARD_SECURITY_CODE, listOf("123")),
            date(activity, "birthDateFull"),
        )
        val response = fill(screen(activity, "de.shop.app", number, *others.toTypedArray()))
        assertNotNull(response)
        val ids = (FillResponse::class.java.getMethod("getAuthenticationIds").invoke(response) as Array<*>).toList()
        assertEquals(listOf(number.autofillId), ids)
        val unlock = unlock(response!!)
        for ((part, _) in LoginFill.cardValues) {
            val held = cardFields(unlock, part).map { it.first }
            assertEquals(if (part == AutofillFields.Card.NUMBER) listOf(number.autofillId) else emptyList<AutofillId>(), held)
        }
        // Without a field to fill, the form is not answered at all.
        val alone = activity()
        assertNull(fill(screen(alone, "de.shop.app", list(alone, View.AUTOFILL_HINT_POSTAL_CODE, listOf("10115")))))
    }

    @Test
    fun aPageOfTheFormIsNamedWithoutItsSecrets() {
        assertEquals("Page(de.bank.app, bank.de)", LoginSave.Page("de.bank.app", "bank.de", "emil", "secret").toString())
        assertNull(LoginSave.formOf(listOf(LoginSave.Page(null, null, null, "secret")), null))
    }
}

/**
 * A web page's `<select>` as a browser reports it to Autofill: a list
 * with the page's [autocomplete] attribute and its [options], no hints.
 */
private class WebSelect(context: Context, private val autocomplete: String, private val options: List<String>) : View(context) {
    init {
        importantForAutofill = IMPORTANT_FOR_AUTOFILL_YES
    }

    override fun getAutofillType(): Int = AUTOFILL_TYPE_LIST

    override fun onProvideAutofillStructure(structure: ViewStructure, flags: Int) {
        super.onProvideAutofillStructure(structure, flags)
        structure.setHtmlInfo(structure.newHtmlInfoBuilder("select").addAttribute("autocomplete", autocomplete).build())
        structure.setAutofillOptions(options.toTypedArray<CharSequence>())
    }
}

/** An app's own view of a card's expiry that Autofill fills with a date. */
private class ExpiryDate(context: Context) : View(context) {
    init {
        setAutofillHints(AUTOFILL_HINT_CREDIT_CARD_EXPIRATION_DATE)
        importantForAutofill = IMPORTANT_FOR_AUTOFILL_YES
    }

    override fun getAutofillType(): Int = AUTOFILL_TYPE_DATE
}
