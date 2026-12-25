package io.github.paxel.oldbrainfix

import android.annotation.SuppressLint
import android.annotation.TargetApi
import android.app.Activity
import android.app.PendingIntent
import android.app.assist.AssistStructure
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.CancellationSignal
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.service.autofill.AutofillService
import android.service.autofill.Dataset
import android.service.autofill.FillCallback
import android.service.autofill.FillRequest
import android.service.autofill.FillResponse
import android.service.autofill.SaveCallback
import android.service.autofill.SaveInfo
import android.service.autofill.SaveRequest
import android.view.View
import android.view.autofill.AutofillId
import android.view.autofill.AutofillManager
import android.view.autofill.AutofillValue
import android.widget.RemoteViews
import android.widget.Toast
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

/**
 * Filling Logins into other apps and web pages (obf-1197): Settings'
 * row asks whether Old Brain Fix is Android's Autofill service and opens
 * Android's screen to make it so. Before Android 10 the fingerprint or
 * device PIN cannot be asked for, so there is no fill and no row. A
 * password a form sent is offered to Android's save prompt, and saved
 * into a Login by [LoginSaveActivity] (obf-1263).
 */
object LoginFill {
    /** The channel of Settings' row in the app, and of the fill's engine. */
    const val CHANNEL = "io.github.paxel.oldbrainfix/autofill"

    /** The fill's own engine runs this (lib/main.dart). */
    const val ENTRYPOINT = "autofillMain"

    /** The save's own engine runs this (lib/main.dart). */
    const val SAVE_ENTRYPOINT = "autofillSaveMain"

    const val EXTRA_USERNAME = "io.github.paxel.oldbrainfix.autofill.USERNAME"
    const val EXTRA_PASSWORD = "io.github.paxel.oldbrainfix.autofill.PASSWORD"
    const val EXTRA_CODE = "io.github.paxel.oldbrainfix.autofill.CODE"
    const val EXTRA_PACKAGE = "io.github.paxel.oldbrainfix.autofill.PACKAGE"
    const val EXTRA_WEB_DOMAIN = "io.github.paxel.oldbrainfix.autofill.WEB_DOMAIN"

    /** The fields of a payment card ([AutofillFields.Card], obf-1379), by [cardExtra]. */
    private const val EXTRA_CARD = "io.github.paxel.oldbrainfix.autofill.CARD_"

    /** The extra holding the fields a card's [part] goes into. */
    fun cardExtra(part: AutofillFields.Card) = EXTRA_CARD + part.name

    /**
     * The extra holding how each field of [cardExtra] takes its value,
     * the names of its [AutofillFields.Shape] in the fields' order.
     */
    fun shapeExtra(part: AutofillFields.Card) = EXTRA_CARD + "SHAPE_" + part.name

    /**
     * The extra holding the options of each field of [cardExtra] that is
     * a list, in the fields' order, a field's options joined by
     * [OPTION_BREAK]; empty for a field that is none.
     */
    fun optionsExtra(part: AutofillFields.Card) = EXTRA_CARD + "OPTIONS_" + part.name

    /** Between the options of one list in [optionsExtra]: the unit separator, which no option holds. */
    const val OPTION_BREAK = "\u001f"

    /** The parts of a card a form's fields take, each with the key of its value from `autofillMain`. */
    val cardValues = listOf(
        AutofillFields.Card.NUMBER to "number",
        AutofillFields.Card.EXPIRY to "expiry",
        AutofillFields.Card.EXPIRY_MONTH to "month",
        AutofillFields.Card.EXPIRY_YEAR to "year",
        AutofillFields.Card.NAME to "nameOnCard",
        AutofillFields.Card.CODE to "code",
    )

    /** Whether this Device can fill at all: Autofill and the fingerprint or PIN prompt. */
    fun usable(sdk: Int): Boolean = sdk >= Build.VERSION_CODES.O && Biometrics.mode(sdk) != Biometrics.Mode.NONE

    /** "on", "off", or "unavailable" where this Device cannot fill. */
    @SuppressLint("NewApi")
    fun state(context: Context): String {
        if (!usable(Build.VERSION.SDK_INT)) return "unavailable"
        val manager = context.getSystemService(AutofillManager::class.java) ?: return "unavailable"
        if (!manager.isAutofillSupported) return "unavailable"
        return if (manager.hasEnabledAutofillServices()) "on" else "off"
    }

    /**
     * Stops the app being Android's Autofill service (obf-1215), for a
     * Device before Android 14, which has no list of providers to open;
     * false where it is not the service.
     */
    @SuppressLint("NewApi")
    fun turnOff(context: Context): Boolean {
        if (!usable(Build.VERSION.SDK_INT)) return false
        val manager = context.getSystemService(AutofillManager::class.java) ?: return false
        if (!manager.hasEnabledAutofillServices()) return false
        manager.disableAutofillServices()
        return true
    }

    /** Opens Android's screen that makes the app the Autofill service; false where there is none. */
    @SuppressLint("NewApi")
    fun openSettings(context: Context): Boolean {
        if (!usable(Build.VERSION.SDK_INT)) return false
        return try {
            context.startActivity(
                Intent(Settings.ACTION_REQUEST_SET_AUTOFILL_SERVICE)
                    .setData(Uri.parse("package:${context.packageName}"))
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            )
            true
        } catch (_: ActivityNotFoundException) {
            false
        }
    }

    /**
     * What Android is asked to offer to save of a form: its password
     * fields, with its username fields where it has them; a form of
     * username fields alone, the first page of a sign-in over two, is
     * kept for the next page from Android 9 on. Null when there is
     * nothing to save.
     */
    @SuppressLint("NewApi")
    fun saveInfo(username: List<AutofillId>, password: List<AutofillId>): SaveInfo? {
        val kind = saveKind(username.isNotEmpty(), password.isNotEmpty(), Build.VERSION.SDK_INT) ?: return null
        val required = if (kind.delayed) username else password
        return SaveInfo.Builder(kind.types, required.toTypedArray()).apply {
            if (!kind.delayed && username.isNotEmpty()) setOptionalIds(username.toTypedArray())
        }.setFlags(kind.flags).build()
    }

    /**
     * What [saveInfo] asks Android for: the data [types], the [flags],
     * and whether the save waits for the next page ([delayed]).
     */
    data class SaveKind(val types: Int, val flags: Int, val delayed: Boolean)

    /**
     * The [SaveKind] of a form with username fields ([username]) and
     * password fields ([password]) on Android [sdk]; null when there is
     * nothing to save.
     */
    fun saveKind(username: Boolean, password: Boolean, sdk: Int): SaveKind? {
        val visible = SaveInfo.FLAG_SAVE_ON_ALL_VIEWS_INVISIBLE
        return when {
            password -> SaveKind(
                SaveInfo.SAVE_DATA_TYPE_PASSWORD or if (username) SaveInfo.SAVE_DATA_TYPE_USERNAME else 0,
                visible,
                delayed = false,
            )
            username && sdk >= Build.VERSION_CODES.P ->
                SaveKind(SaveInfo.SAVE_DATA_TYPE_USERNAME, visible or SaveInfo.FLAG_DELAY_SAVE, delayed = true)
            else -> null
        }
    }

    /** A row of the fill's list: [title], and [detail] under it where there is one. */
    fun row(context: Context, title: String, detail: String?): RemoteViews =
        RemoteViews(context.packageName, R.layout.autofill_row).apply {
            setTextViewText(R.id.autofill_title, title)
            if (detail.isNullOrEmpty()) {
                setViewVisibility(R.id.autofill_detail, View.GONE)
            } else {
                setTextViewText(R.id.autofill_detail, detail)
            }
        }
}

/**
 * The Autofill service: finds the username, password and one-time code
 * fields of a form, and those of a payment card (obf-1379)
 * ([AutofillFields]), and offers one row, "Old Brain
 * Fix: unlock to fill", which opens [LoginFillActivity]. Nothing of a
 * Login is in this first answer; only that Activity, after the
 * fingerprint or PIN, hands Logins over. Both answers ask Android to
 * offer saving what the form sends ([LoginFill.saveInfo]); a save asks
 * for the fingerprint or PIN in [LoginSaveActivity] before anything is
 * written (obf-1263).
 */
@TargetApi(Build.VERSION_CODES.O)
class LoginFillService : AutofillService() {
    override fun onFillRequest(request: FillRequest, cancellationSignal: CancellationSignal, callback: FillCallback) {
        val structure = request.fillContexts.lastOrNull()?.structure ?: return callback.onSuccess(null)
        val app = structure.activityComponent?.packageName
        if (app == null || app == packageName || !Biometrics.available(this)) return callback.onSuccess(null)
        val form = Form()
        for (i in 0 until structure.windowNodeCount) form.walk(structure.getWindowNodeAt(i).rootViewNode)
        if (form.empty) return callback.onSuccess(null)
        val intent = Intent(this, LoginFillActivity::class.java)
            .putParcelableArrayListExtra(LoginFill.EXTRA_USERNAME, form.ids(AutofillFields.Role.USERNAME))
            .putParcelableArrayListExtra(LoginFill.EXTRA_PASSWORD, form.ids(AutofillFields.Role.PASSWORD))
            .putParcelableArrayListExtra(LoginFill.EXTRA_CODE, form.ids(AutofillFields.Role.CODE))
            .putExtra(LoginFill.EXTRA_PACKAGE, app)
            .putExtra(LoginFill.EXTRA_WEB_DOMAIN, form.webDomain)
        for ((part, _) in LoginFill.cardValues) {
            val fields = form.cardIds(part)
            intent.putParcelableArrayListExtra(LoginFill.cardExtra(part), fields)
            if (part in AutofillFields.expiryParts) {
                intent.putStringArrayListExtra(LoginFill.shapeExtra(part), ArrayList(fields.map { form.shape(it).name }))
                intent.putStringArrayListExtra(
                    LoginFill.optionsExtra(part),
                    ArrayList(fields.map { form.options(it).joinToString(LoginFill.OPTION_BREAK) }),
                )
            }
        }
        // Mutable: Android adds the form's structure to it before the Activity starts.
        val flags = PendingIntent.FLAG_CANCEL_CURRENT or
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0
        val pending = PendingIntent.getActivity(this, request.id, intent, flags)
        val row = LoginFill.row(this, getString(R.string.autofill_unlock), null)
        val response = try {
            @Suppress("DEPRECATION")
            FillResponse.Builder()
                .setAuthentication(form.all().toTypedArray(), pending.intentSender, row)
                .apply { form.saveInfo()?.let(::setSaveInfo) }
                .build()
        } catch (_: RuntimeException) {
            null
        }
        callback.onSuccess(response)
    }

    /**
     * Android's Save was tapped: the username and password the form sent,
     * the username of the page before when the sign-in took two, go to
     * [LoginSaveActivity], which asks for the fingerprint or PIN first.
     * They are held in this process alone ([LoginSave]), never in an
     * Intent. Before Android 9 no Activity can follow, so nothing is
     * saved.
     */
    override fun onSaveRequest(request: SaveRequest, callback: SaveCallback) {
        val structures = request.fillContexts.map { it.structure }
        val app = structures.lastOrNull()?.activityComponent?.packageName
        val pages = { structures.map { Form.of(it).page(it.activityComponent?.packageName) } }
        val token = LoginSave.request(app, packageName, Build.VERSION.SDK_INT, pages, ::appName)
            ?: return callback.onSuccess()
        val intent = Intent(this, LoginSaveActivity::class.java).putExtra(LoginSave.EXTRA_TOKEN, token)
        val flags = PendingIntent.FLAG_CANCEL_CURRENT or PendingIntent.FLAG_IMMUTABLE
        callback.onSuccess(PendingIntent.getActivity(this, token, intent, flags).intentSender)
    }

    /** The name the app [app] shows; null where this app may not see it. */
    private fun appName(app: String): String? = try {
        packageManager.getApplicationLabel(packageManager.getApplicationInfo(app, 0)).toString()
    } catch (_: Exception) {
        null
    }

    /**
     * The fields of a form by their [AutofillFields.Role], those of a
     * payment card by their [AutofillFields.Card], and the first web
     * domain shown. A card's fields are never saved as a Login's.
     */
    private class Form {
        private val byRole = linkedMapOf<AutofillFields.Role, ArrayList<AutofillId>>()
        private val byCard = linkedMapOf<AutofillFields.Card, ArrayList<AutofillId>>()

        /** Fields asking for a person's name: the card's while the form has a card number. */
        private val maybeName = arrayListOf<AutofillId>()

        /** How a field of a card's expiry takes its value, where not as typed text, and a list's options. */
        private val shapes = hashMapOf<AutofillId, AutofillFields.Shape>()
        private val lists = hashMapOf<AutofillId, List<String>>()

        fun shape(id: AutofillId) = shapes[id] ?: AutofillFields.Shape.TEXT

        fun options(id: AutofillId) = lists[id].orEmpty()
        private val texts = LoginSave.Texts()
        var webDomain: String? = null
            private set

        val empty get() = byRole.isEmpty() && byCard.isEmpty()

        fun ids(role: AutofillFields.Role): ArrayList<AutofillId> = byRole[role] ?: arrayListOf()

        /** The fields of a card's [part]; a person's name counts as the name on it beside a card number. */
        fun cardIds(part: AutofillFields.Card): ArrayList<AutofillId> {
            val held = ArrayList(byCard[part].orEmpty())
            if (part == AutofillFields.Card.NAME && byCard.containsKey(AutofillFields.Card.NUMBER)) {
                held.addAll(maybeName.filter { it !in held })
            }
            return held
        }

        fun all(): List<AutofillId> =
            (byRole.values.flatten() + LoginFill.cardValues.flatMap { cardIds(it.first) }).distinct()

        /** What to save of this form, a page of [app]'s sign-in. */
        fun page(app: String?) = LoginSave.Page(
            app,
            webDomain,
            texts.last(AutofillFields.Role.USERNAME),
            texts.last(AutofillFields.Role.PASSWORD),
        )

        /** What Android is asked to offer to save of this form. */
        fun saveInfo() = LoginFill.saveInfo(ids(AutofillFields.Role.USERNAME), ids(AutofillFields.Role.PASSWORD))

        companion object {
            /** The form of every window of [structure]. */
            fun of(structure: AssistStructure) = Form().apply {
                for (i in 0 until structure.windowNodeCount) walk(structure.getWindowNodeAt(i).rootViewNode)
            }
        }

        fun walk(node: AssistStructure.ViewNode) {
            if (webDomain == null) webDomain = node.webDomain?.takeIf(String::isNotBlank)
            val id = node.autofillId
            val type = node.autofillType
            if (id != null && (type == View.AUTOFILL_TYPE_LIST || type == View.AUTOFILL_TYPE_DATE)) {
                // A list to pick from or a date is filled only as a card's expiry (obf-1379).
                val field = AutofillFields.Field(
                    hints = node.autofillHints?.toList().orEmpty(),
                    html = node.htmlInfo?.takeIf { it.tag.equals("select", ignoreCase = true) }
                        ?.attributes.orEmpty()
                        .mapNotNull { pair -> pair.first?.let { it to pair.second.orEmpty() } }
                        .toMap(),
                )
                val card = AutofillFields.cardOf(field)
                if (card != null && card in AutofillFields.expiryParts) {
                    byCard.getOrPut(card) { arrayListOf() }.add(id)
                    if (type == View.AUTOFILL_TYPE_LIST) {
                        shapes[id] = AutofillFields.Shape.LIST
                        lists[id] = node.autofillOptions?.map(CharSequence::toString).orEmpty()
                    } else {
                        shapes[id] = AutofillFields.Shape.DATE
                    }
                }
            }
            if (id != null && type == View.AUTOFILL_TYPE_TEXT) {
                val field = AutofillFields.Field(
                    hints = node.autofillHints?.toList().orEmpty(),
                    inputType = node.inputType,
                    html = node.htmlInfo?.takeIf { it.tag.equals("input", ignoreCase = true) }
                        ?.attributes.orEmpty()
                        .mapNotNull { pair -> pair.first?.let { it to pair.second.orEmpty() } }
                        .toMap(),
                    idEntry = node.idEntry,
                    hint = node.hint,
                )
                val card = AutofillFields.cardOf(field)
                if (card == AutofillFields.Card.NAME_MAYBE) maybeName.add(id)
                if (card != null && card != AutofillFields.Card.NAME_MAYBE) {
                    // A card's field, never a Login's, nor saved (obf-1379).
                    byCard.getOrPut(card) { arrayListOf() }.add(id)
                    // A web page's month input takes the year first.
                    if (field.html.any { it.key.trim().equals("type", true) && it.value.trim().equals("month", true) }) {
                        shapes[id] = AutofillFields.Shape.MONTH
                    }
                } else {
                    AutofillFields.roleOf(field)?.let { role ->
                        byRole.getOrPut(role) { arrayListOf() }.add(id)
                        texts.add(role, node.autofillValue?.takeIf { it.isText }?.textValue)
                    }
                }
            }
            for (i in 0 until node.childCount) walk(node.getChildAt(i))
        }
    }
}

/**
 * Where "Old Brain Fix: unlock to fill" leads: asks for the fingerprint,
 * face or device PIN every time ([Biometrics]); given, it starts a Flutter
 * engine of its own without any screen and runs `autofillMain`
 * (lib/main.dart), which asks for the form's app and web page and answers
 * with the Logins for them. Each becomes a row of name and username that
 * fills its username, password and one-time code. On a payment form it
 * answers with the cards first (obf-1379), each a row of its name and its
 * number masked that fills its number, expiry, name and security code. Refused, without a
 * device lock, or without a Login, nothing is filled. The engine is gone
 * on every way out, and after [LIMIT_MS] at the latest the fill gives up.
 */
@TargetApi(Build.VERSION_CODES.O)
class LoginFillActivity : Activity() {
    private val main = Handler(Looper.getMainLooper())
    private var engine: FlutterEngine? = null
    private var done = false

    /** The payment cards `autofillMain` sent before the Logins (obf-1379). */
    private var cards: List<Map<*, *>> = emptyList()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (!LoginFill.usable(Build.VERSION.SDK_INT)) return cancel()
        val prompt = when (offer()) {
            AutofillFields.Offer.LOGIN -> R.string.autofill_prompt
            AutofillFields.Offer.CARD -> R.string.autofill_prompt_card
            AutofillFields.Offer.BOTH -> R.string.autofill_prompt_both
        }
        Biometrics.authenticate(this, getString(prompt)) { granted ->
            if (granted) start() else cancel()
        }
    }

    override fun onDestroy() {
        main.removeCallbacksAndMessages(null)
        engine?.destroy()
        engine = null
        super.onDestroy()
    }

    private fun start() {
        if (done) return
        val started = try {
            FlutterEngine(applicationContext)
        } catch (_: RuntimeException) {
            return cancel()
        }
        engine = started
        main.postDelayed({ cancel() }, LIMIT_MS)
        MethodChannel(started.dartExecutor.binaryMessenger, LoginFill.CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "request" -> result.success(
                    mapOf(
                        "package" to intent.getStringExtra(LoginFill.EXTRA_PACKAGE),
                        "webDomain" to intent.getStringExtra(LoginFill.EXTRA_WEB_DOMAIN),
                        "cards" to LoginFill.cardValues.any { ids(LoginFill.cardExtra(it.first)).isNotEmpty() },
                    ),
                )
                "cards" -> {
                    result.success(null)
                    cards = (call.arguments as? List<*>).orEmpty().mapNotNull { it as? Map<*, *> }
                }
                "matches" -> {
                    result.success(null)
                    answer((call.arguments as? List<*>).orEmpty().mapNotNull { it as? Map<*, *> })
                }
                else -> result.notImplemented()
            }
        }
        val bundle = FlutterInjector.instance().flutterLoader().findAppBundlePath()
        started.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint(bundle, LoginFill.ENTRYPOINT))
    }

    /** Hands the [logins] over as rows to fill; without one, says so and fills nothing. */
    private fun answer(logins: List<Map<*, *>>) {
        if (done) return
        val username = ids(LoginFill.EXTRA_USERNAME)
        val password = ids(LoginFill.EXTRA_PASSWORD)
        val code = ids(LoginFill.EXTRA_CODE)
        val builder = FillResponse.Builder()
        var any = false
        for (login in logins) {
            val name = login["name"] as? String
            val user = login["username"] as? String
            val title = name?.takeIf(String::isNotBlank) ?: user.orEmpty()
            val row = LoginFill.row(this, title, user?.takeIf { it != title })
            @Suppress("DEPRECATION")
            val dataset = Dataset.Builder(row)
            var values = 0
            for ((fields, value) in listOf(username to user, password to login["password"], code to login["code"])) {
                val text = (value as? String)?.takeIf(String::isNotEmpty) ?: continue
                for (field in fields) {
                    @Suppress("DEPRECATION")
                    dataset.setValue(field, AutofillValue.forText(text))
                    values++
                }
            }
            if (values == 0) continue
            try {
                builder.addDataset(dataset.build())
                any = true
            } catch (_: RuntimeException) {
                // A Login the form cannot take is left out.
            }
        }
        // Each card a row of its name and its number masked, filling the
        // card's fields of the form (obf-1379); those not expired first.
        val cardFields = LoginFill.cardValues.map { (part, key) -> Triple(part, ids(LoginFill.cardExtra(part)), key) }
        for (card in cards) {
            val title = (card["title"] as? String).orEmpty()
            val row = LoginFill.row(this, title, (card["detail"] as? String)?.takeIf { it != title })
            @Suppress("DEPRECATION")
            val dataset = Dataset.Builder(row)
            var values = 0
            val month = (card["month"] as? String)?.toIntOrNull()
            val year = (card["year"] as? String)?.toIntOrNull()
            for ((part, fields, key) in cardFields) {
                val text = card[key] as? String
                val shapes = intent.getStringArrayListExtra(LoginFill.shapeExtra(part)).orEmpty()
                val lists = intent.getStringArrayListExtra(LoginFill.optionsExtra(part)).orEmpty()
                for ((at, field) in fields.withIndex()) {
                    val shape = shapes.getOrNull(at)
                        ?.let { name -> AutofillFields.Shape.entries.firstOrNull { it.name == name } }
                        ?: AutofillFields.Shape.TEXT
                    val options = lists.getOrNull(at)?.takeIf(String::isNotEmpty)?.split(LoginFill.OPTION_BREAK).orEmpty()
                    val value = when (val filled = AutofillFields.expiryFill(part, shape, month, year, text, options)) {
                        is AutofillFields.Filled.Text -> AutofillValue.forText(filled.text)
                        is AutofillFields.Filled.Pick -> AutofillValue.forList(filled.index)
                        is AutofillFields.Filled.Date -> AutofillValue.forDate(filled.millis)
                        null -> continue
                    }
                    @Suppress("DEPRECATION")
                    dataset.setValue(field, value)
                    values++
                }
            }
            if (values == 0) continue
            try {
                builder.addDataset(dataset.build())
                any = true
            } catch (_: RuntimeException) {
                // A card the form cannot take is left out.
            }
        }
        if (any) LoginFill.saveInfo(username, password)?.let(builder::setSaveInfo)
        val response = if (any) runCatching { builder.build() }.getOrNull() else null
        if (response == null) {
            val none = when (offer()) {
                AutofillFields.Offer.LOGIN -> R.string.autofill_no_match
                AutofillFields.Offer.CARD -> R.string.autofill_no_card
                AutofillFields.Offer.BOTH -> R.string.autofill_no_match_both
            }
            Toast.makeText(applicationContext, none, Toast.LENGTH_SHORT).show()
            return cancel()
        }
        finish(RESULT_OK, Intent().putExtra(AutofillManager.EXTRA_AUTHENTICATION_RESULT, response))
    }

    /** What the form asks for, by the fields the service found in it (obf-1379). */
    private fun offer() = AutofillFields.offerOf(
        login = listOf(LoginFill.EXTRA_USERNAME, LoginFill.EXTRA_PASSWORD, LoginFill.EXTRA_CODE).any { ids(it).isNotEmpty() },
        card = LoginFill.cardValues.any { ids(LoginFill.cardExtra(it.first)).isNotEmpty() },
    )

    @Suppress("DEPRECATION")
    private fun ids(extra: String): List<AutofillId> = intent.getParcelableArrayListExtra<AutofillId>(extra).orEmpty()

    private fun cancel() = finish(RESULT_CANCELED, null)

    private fun finish(code: Int, data: Intent?) {
        if (done) return
        done = true
        main.removeCallbacksAndMessages(null)
        setResult(code, data)
        engine?.destroy()
        engine = null
        finish()
    }

    companion object {
        /** How long the fill waits for the Logins before it gives up. */
        const val LIMIT_MS = 20_000L
    }
}
