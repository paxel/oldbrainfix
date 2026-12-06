package io.github.paxel.oldbrainfix

import android.annotation.SuppressLint
import android.annotation.TargetApi
import android.app.Activity
import android.app.PendingIntent
import android.content.ActivityNotFoundException
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.credentials.CredentialManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.CancellationSignal
import android.os.Handler
import android.os.Looper
import android.os.OutcomeReceiver
import android.provider.Settings
import android.widget.Toast
import androidx.credentials.CreatePublicKeyCredentialRequest
import androidx.credentials.CreatePublicKeyCredentialResponse
import androidx.credentials.GetCredentialResponse
import androidx.credentials.GetPublicKeyCredentialOption
import androidx.credentials.PublicKeyCredential
import androidx.credentials.exceptions.ClearCredentialException
import androidx.credentials.exceptions.CreateCredentialCancellationException
import androidx.credentials.exceptions.CreateCredentialException
import androidx.credentials.exceptions.CreateCredentialUnknownException
import androidx.credentials.exceptions.GetCredentialCancellationException
import androidx.credentials.exceptions.GetCredentialException
import androidx.credentials.exceptions.GetCredentialUnknownException
import androidx.credentials.exceptions.domerrors.InvalidStateError
import androidx.credentials.exceptions.publickeycredential.CreatePublicKeyCredentialDomException
import androidx.credentials.provider.AuthenticationAction
import androidx.credentials.provider.BeginCreateCredentialRequest
import androidx.credentials.provider.BeginCreateCredentialResponse
import androidx.credentials.provider.BeginCreatePublicKeyCredentialRequest
import androidx.credentials.provider.BeginGetCredentialRequest
import androidx.credentials.provider.BeginGetCredentialResponse
import androidx.credentials.provider.BeginGetPublicKeyCredentialOption
import androidx.credentials.provider.CallingAppInfo
import androidx.credentials.provider.CreateEntry
import androidx.credentials.provider.CredentialProviderService
import androidx.credentials.provider.PendingIntentHandler
import androidx.credentials.provider.ProviderClearCredentialStateRequest
import androidx.credentials.provider.PublicKeyCredentialEntry
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import java.security.SecureRandom
import java.util.concurrent.atomic.AtomicInteger

/**
 * The phone as a passkey provider (obf-1198, ADR 0068), from Android 14
 * on: Settings' row opens Android's screen that turns it on, and a
 * passkey lives in its Login, which the Dart core makes, finds and signs
 * with (`passkeyMain`, lib/main.dart). Only a browser on [ALLOWLIST]'s
 * list is served: the site's origin comes from it alone, and checking a
 * native app would need a request to the site's assetlinks.json.
 */
object PasskeyProvider {
    /** The channel of Settings' row in the app, and of the passkey's engine. */
    const val CHANNEL = "io.github.paxel.oldbrainfix/passkeys"

    /** The passkey's own engine runs this (lib/main.dart). */
    const val ENTRYPOINT = "passkeyMain"

    const val EXTRA_STEP = "io.github.paxel.oldbrainfix.passkey.STEP"
    const val EXTRA_CREDENTIAL = "io.github.paxel.oldbrainfix.passkey.CREDENTIAL"
    const val EXTRA_TOKEN = "io.github.paxel.oldbrainfix.passkey.TOKEN"

    /** The steps of [PasskeyActivity]: list the passkeys, sign with one, make one. */
    const val STEP_UNLOCK = "unlock"
    const val STEP_SIGN = "sign"
    const val STEP_CREATE = "create"

    /** The browsers whose origin is believed (res/raw/passkey_browsers.json). */
    val ALLOWLIST = R.raw.passkey_browsers

    /** The single-use tokens of the passkeys listed after the prompt. */
    val tokens = PasskeyTokens()

    /** Request codes, one per PendingIntent, so no two stand for each other. */
    private val requests = AtomicInteger()

    /** Whether Android [sdk] has Credential Manager's providers: Android 14 on. */
    fun usable(sdk: Int): Boolean = sdk >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE

    /**
     * "on" while Android has the app's provider turned on, "off" while not,
     * "unavailable" before Android 14 or without Credential Manager
     * (obf-1215).
     */
    @SuppressLint("NewApi")
    fun state(context: Context): String {
        if (!usable(Build.VERSION.SDK_INT)) return "unavailable"
        val manager = context.getSystemService(CredentialManager::class.java) ?: return "unavailable"
        val service = ComponentName(context, PasskeyProviderService::class.java)
        return if (manager.isEnabledCredentialProviderService(service)) "on" else "off"
    }

    /**
     * Opens Android's screen of passkey and password providers, else
     * Android's settings; false where neither opens.
     */
    fun openSettings(context: Context): Boolean {
        if (!usable(Build.VERSION.SDK_INT)) return false
        val screens = listOf(
            Intent(SETTINGS_PROVIDERS).setData(Uri.parse("package:${context.packageName}")),
            Intent(Settings.ACTION_SETTINGS),
        )
        for (screen in screens) {
            try {
                context.startActivity(screen.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                return true
            } catch (_: ActivityNotFoundException) {
                // The next one.
            }
        }
        return false
    }

    /**
     * The origin of the site [app] asks for when it is a browser on the
     * list of privileged browsers (res/raw/passkey_browsers.json: Google's
     * list of apps.json at
     * https://www.gstatic.com/gpm-passkeys-privileged-apps/apps.json,
     * fetched 2026-12-03, its release signatures alone); null for any other
     * app or without an origin.
     */
    fun originOf(context: Context, app: CallingAppInfo?): String? {
        if (app == null) return null
        return try {
            val list = context.resources.openRawResource(ALLOWLIST).bufferedReader().use { it.readText() }
            app.getOrigin(list)?.takeIf(String::isNotBlank)
        } catch (_: RuntimeException) {
            // Not on the list, or a signature that does not match it.
            null
        }
    }

    /** A request code no PendingIntent of the process had. */
    fun nextRequest(): Int = requests.incrementAndGet()

    /** Mutable: Android adds its request to the intent before the Activity starts. */
    fun pending(context: Context, intent: Intent): PendingIntent =
        PendingIntent.getActivity(
            context,
            nextRequest(),
            intent.setClass(context, PasskeyActivity::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE,
        )

    /** Android's screen of the providers of passkeys and passwords. */
    private const val SETTINGS_PROVIDERS = "android.settings.CREDENTIAL_PROVIDER"
}

/**
 * The tokens that let a passkey listed after the prompt sign without a
 * second one: each for one credential id, used once, for [LIFE_MS] after
 * it was given out. A token the process lost, used or too old means the
 * prompt again.
 */
class PasskeyTokens(
    private val clock: () -> Long = System::currentTimeMillis,
    private val random: (ByteArray) -> Unit = SecureRandom()::nextBytes,
) {
    private val held = mutableMapOf<String, Pair<String, Long>>()

    /** A new token for the passkey [credentialId]. */
    @Synchronized
    fun give(credentialId: String): String {
        val now = clock()
        held.entries.removeAll { it.value.second <= now }
        val bytes = ByteArray(32).also(random)
        val token = bytes.joinToString("") { "%02x".format(it) }
        held[token] = credentialId to now + LIFE_MS
        return token
    }

    /** Whether [token] was given out for [credentialId] and is still good; it is gone either way. */
    @Synchronized
    fun take(token: String?, credentialId: String?): Boolean {
        if (token == null || credentialId == null) return false
        val (id, until) = held.remove(token) ?: return false
        return id == credentialId && clock() < until
    }

    companion object {
        /** How long a token is good. */
        const val LIFE_MS = 120_000L
    }
}

/**
 * Credential Manager's provider: asked whether it has passkeys for a
 * site, it answers with one action, "Old Brain Fix: unlock for
 * passkeys", that holds none; asked to make one, with one place, "Old
 * Brain Fix". Both open [PasskeyActivity], which asks for the
 * fingerprint, face or device PIN first. Passwords are left to Autofill.
 */
@TargetApi(Build.VERSION_CODES.UPSIDE_DOWN_CAKE)
class PasskeyProviderService : CredentialProviderService() {
    override fun onBeginGetCredentialRequest(
        request: BeginGetCredentialRequest,
        cancellationSignal: CancellationSignal,
        callback: OutcomeReceiver<BeginGetCredentialResponse, GetCredentialException>,
    ) {
        val asked = request.beginGetCredentialOptions.any { it is BeginGetPublicKeyCredentialOption }
        if (!asked || !Biometrics.available(this)) return callback.onResult(BeginGetCredentialResponse())
        val intent = Intent().putExtra(PasskeyProvider.EXTRA_STEP, PasskeyProvider.STEP_UNLOCK)
        val action = AuthenticationAction(getString(R.string.passkey_unlock), PasskeyProvider.pending(this, intent))
        callback.onResult(BeginGetCredentialResponse.Builder().addAuthenticationAction(action).build())
    }

    override fun onBeginCreateCredentialRequest(
        request: BeginCreateCredentialRequest,
        cancellationSignal: CancellationSignal,
        callback: OutcomeReceiver<BeginCreateCredentialResponse, CreateCredentialException>,
    ) {
        if (request !is BeginCreatePublicKeyCredentialRequest || !Biometrics.available(this)) {
            return callback.onResult(BeginCreateCredentialResponse())
        }
        val intent = Intent().putExtra(PasskeyProvider.EXTRA_STEP, PasskeyProvider.STEP_CREATE)
        val entry = CreateEntry.Builder(getString(R.string.passkey_provider), PasskeyProvider.pending(this, intent))
            .build()
        callback.onResult(BeginCreateCredentialResponse.Builder().addCreateEntry(entry).build())
    }

    override fun onClearCredentialStateRequest(
        request: ProviderClearCredentialStateRequest,
        cancellationSignal: CancellationSignal,
        callback: OutcomeReceiver<Void?, ClearCredentialException>,
    ) {
        // Nothing is kept of a sign-in.
        callback.onResult(null)
    }
}

/**
 * Where the action and the entries of [PasskeyProviderService] lead, one
 * step each ([PasskeyProvider.EXTRA_STEP]):
 *
 * - unlock: asks for the fingerprint, face or device PIN, then lists the
 *   passkeys of the site, each with its username and its Login's name,
 *   each with a token ([PasskeyTokens]) so picking it signs at once;
 * - sign: signs in with the passkey picked, asking again without a good
 *   token;
 * - create: asks, then makes the passkey into a Login.
 *
 * Each step that signs or makes takes the origin from the request
 * Android hands over, from a listed browser alone; the browser's
 * clientDataHash is signed. Dart (`passkeyMain`, lib/main.dart) runs in
 * an engine of its own without any screen, gone on every way out, and
 * after [LIMIT_MS] at the latest the step gives up.
 */
@TargetApi(Build.VERSION_CODES.UPSIDE_DOWN_CAKE)
class PasskeyActivity : Activity() {
    private val main = Handler(Looper.getMainLooper())
    private var engine: FlutterEngine? = null
    private var done = false

    /** What the engine is asked; null until the request was read. */
    private var ask: Map<String, Any?>? = null

    /** The option of the unlock step the entries are listed for. */
    private var option: BeginGetPublicKeyCredentialOption? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (!PasskeyProvider.usable(Build.VERSION.SDK_INT)) return refuse()
        when (intent.getStringExtra(PasskeyProvider.EXTRA_STEP)) {
            PasskeyProvider.STEP_UNLOCK -> unlock()
            PasskeyProvider.STEP_SIGN -> sign()
            PasskeyProvider.STEP_CREATE -> create()
            else -> refuse()
        }
    }

    override fun onDestroy() {
        main.removeCallbacksAndMessages(null)
        engine?.destroy()
        engine = null
        super.onDestroy()
    }

    private val step get() = intent.getStringExtra(PasskeyProvider.EXTRA_STEP)

    private fun unlock() {
        val request = PendingIntentHandler.retrieveBeginGetCredentialRequest(intent) ?: return refuse()
        val found = request.beginGetCredentialOptions.filterIsInstance<BeginGetPublicKeyCredentialOption>()
            .firstOrNull() ?: return refuse()
        // Android may leave out who asks here; signing checks it again.
        val app = request.callingAppInfo
        val origin = PasskeyProvider.originOf(this, app)
        if (app != null && origin == null) return browserOnly()
        option = found
        ask = mapOf("step" to "offers", "json" to found.requestJson, "origin" to origin)
        prompt(R.string.passkey_prompt_sign)
    }

    private fun sign() {
        val request = PendingIntentHandler.retrieveProviderGetCredentialRequest(intent) ?: return refuse()
        val found = request.credentialOptions.filterIsInstance<GetPublicKeyCredentialOption>().firstOrNull()
            ?: return refuse()
        val origin = PasskeyProvider.originOf(this, request.callingAppInfo) ?: return browserOnly()
        val hash = found.clientDataHash ?: return refuse()
        val credential = intent.getStringExtra(PasskeyProvider.EXTRA_CREDENTIAL) ?: return refuse()
        ask = mapOf(
            "step" to "sign",
            "json" to found.requestJson,
            "origin" to origin,
            "clientDataHash" to hash,
            "credentialId" to credential,
        )
        if (PasskeyProvider.tokens.take(intent.getStringExtra(PasskeyProvider.EXTRA_TOKEN), credential)) {
            start()
        } else {
            prompt(R.string.passkey_prompt_sign)
        }
    }

    private fun create() {
        val request = PendingIntentHandler.retrieveProviderCreateCredentialRequest(intent) ?: return refuse()
        val asked = request.callingRequest as? CreatePublicKeyCredentialRequest ?: return refuse()
        val origin = PasskeyProvider.originOf(this, request.callingAppInfo) ?: return browserOnly()
        val hash = asked.clientDataHash ?: return refuse()
        ask = mapOf("step" to "create", "json" to asked.requestJson, "origin" to origin, "clientDataHash" to hash)
        prompt(R.string.passkey_prompt_create)
    }

    private fun prompt(title: Int) {
        if (!Biometrics.available(this)) return refuse()
        Biometrics.authenticate(this, getString(title)) { granted ->
            if (granted) start() else refuse(cancelled = true)
        }
    }

    private fun start() {
        if (done) return
        val asked = ask ?: return refuse()
        val started = try {
            FlutterEngine(applicationContext)
        } catch (_: RuntimeException) {
            return refuse()
        }
        engine = started
        main.postDelayed({ refuse() }, LIMIT_MS)
        MethodChannel(started.dartExecutor.binaryMessenger, PasskeyProvider.CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "request" -> result.success(asked)
                "answer" -> {
                    result.success(null)
                    answer(call.arguments as? Map<*, *>)
                }
                else -> result.notImplemented()
            }
        }
        val bundle = FlutterInjector.instance().flutterLoader().findAppBundlePath()
        started.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint(bundle, PasskeyProvider.ENTRYPOINT))
    }

    /** Hands Dart's [answer] to Android: the passkeys listed, the sign-in, the passkey made, or a refusal. */
    private fun answer(answer: Map<*, *>?) {
        if (done) return
        val refused = answer?.get("refused") as? String
        val response = answer?.get("response") as? String
        when {
            step == PasskeyProvider.STEP_UNLOCK -> {
                val offers = answer?.get("offers") as? List<*> ?: return refuse()
                offers(offers)
            }
            refused == "excluded" -> refuse(excluded = true)
            refused == "readOnly" -> {
                Toast.makeText(applicationContext, R.string.passkey_read_only, Toast.LENGTH_LONG).show()
                refuse()
            }
            response == null -> refuse()
            step == PasskeyProvider.STEP_SIGN -> {
                val data = Intent()
                PendingIntentHandler.setGetCredentialResponse(data, GetCredentialResponse(PublicKeyCredential(response)))
                finish(RESULT_OK, data)
            }
            else -> {
                val data = Intent()
                PendingIntentHandler.setCreateCredentialResponse(data, CreatePublicKeyCredentialResponse(response))
                finish(RESULT_OK, data)
            }
        }
    }

    /** Each of [offers] an entry that signs without a second prompt; none: says so. */
    private fun offers(offers: List<*>) {
        val listed = option ?: return refuse()
        val builder = BeginGetCredentialResponse.Builder()
        var any = false
        for (offer in offers.mapNotNull { it as? Map<*, *> }) {
            val credential = offer["credentialId"] as? String ?: continue
            val user = offer["userName"] as? String
            val name = offer["name"] as? String
            val intent = Intent()
                .putExtra(PasskeyProvider.EXTRA_STEP, PasskeyProvider.STEP_SIGN)
                .putExtra(PasskeyProvider.EXTRA_CREDENTIAL, credential)
                .putExtra(PasskeyProvider.EXTRA_TOKEN, PasskeyProvider.tokens.give(credential))
            val title = user?.takeIf(String::isNotBlank) ?: name?.takeIf(String::isNotBlank) ?: continue
            try {
                val entry = PublicKeyCredentialEntry.Builder(this, title, PasskeyProvider.pending(this, intent), listed)
                    .apply { name?.takeIf { it.isNotBlank() && it != title }?.let(::setDisplayName) }
                    .build()
                builder.addCredentialEntry(entry)
                any = true
            } catch (_: RuntimeException) {
                // A passkey Android cannot show is left out.
            }
        }
        if (!any) {
            Toast.makeText(applicationContext, R.string.passkey_none, Toast.LENGTH_SHORT).show()
            return refuse()
        }
        val data = Intent()
        PendingIntentHandler.setBeginGetCredentialResponse(data, builder.build())
        finish(RESULT_OK, data)
    }

    /** Neither a native app nor a browser off the list is served. */
    private fun browserOnly() {
        Toast.makeText(applicationContext, R.string.passkey_browser_only, Toast.LENGTH_LONG).show()
        refuse()
    }

    /** Ends the step without a passkey: the site hears an error; the list goes back to Android's sheet. */
    private fun refuse(cancelled: Boolean = false, excluded: Boolean = false) {
        if (done) return
        val data = Intent()
        when (step) {
            PasskeyProvider.STEP_SIGN -> PendingIntentHandler.setGetCredentialException(
                data,
                if (cancelled) GetCredentialCancellationException() else GetCredentialUnknownException(),
            )
            PasskeyProvider.STEP_CREATE -> PendingIntentHandler.setCreateCredentialException(
                data,
                when {
                    excluded -> CreatePublicKeyCredentialDomException(InvalidStateError())
                    cancelled -> CreateCredentialCancellationException()
                    else -> CreateCredentialUnknownException()
                },
            )
            else -> return finish(RESULT_CANCELED, null)
        }
        finish(RESULT_OK, data)
    }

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
        /** How long a step waits for Dart before it gives up. */
        const val LIMIT_MS = 20_000L
    }
}
