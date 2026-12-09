package io.github.paxel.oldbrainfix

import android.annotation.TargetApi
import android.app.Activity
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.widget.Toast
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

/**
 * A password another app or a web page sent, waiting for the fingerprint
 * or PIN in [LoginSaveActivity] (obf-1263). It stays in this process: the
 * Intent that starts the Activity carries only a token, so no password
 * ever lies in an Intent Android keeps.
 */
object LoginSave {
    const val EXTRA_TOKEN = "io.github.paxel.oldbrainfix.autofill.SAVE_TOKEN"

    /** What the form sent, and whose it is. */
    data class Form(
        val packageName: String,
        val webDomain: String?,
        val username: String?,
        val password: String,
        val appName: String?,
    ) {
        /** What the save's engine is asked for (lib/src/autofill_platform.dart). */
        fun toMap(): Map<String, String?> = mapOf(
            "package" to packageName,
            "webDomain" to webDomain,
            "username" to username,
            "password" to password,
            "appName" to appName,
        )

        override fun toString(): String = "Form($packageName, $webDomain)"
    }

    /** What one page of a sign-in held: its app, the web page it showed, and its last username and password. */
    data class Page(
        val packageName: String?,
        val webDomain: String?,
        val username: String?,
        val password: String?,
    ) {
        override fun toString(): String = "Page($packageName, $webDomain)"
    }

    /**
     * What to save of the [pages] of one sign-in, oldest first: the
     * password of the last page, for its app and web page, with its
     * username, or else the username of the newest page before it of the
     * same app and web page, a sign-in over two pages. [appName] names
     * the app. Null when the last page holds no password.
     */
    fun formOf(pages: List<Page>, appName: String?): Form? {
        val last = pages.lastOrNull() ?: return null
        val app = last.packageName ?: return null
        val password = last.password?.takeIf(String::isNotEmpty) ?: return null
        fun named(page: Page) = page.username?.trim()?.takeIf(String::isNotEmpty)
        val username = named(last) ?: pages.dropLast(1).asReversed()
            .filter { it.packageName == app && it.webDomain == last.webDomain }
            .firstNotNullOfOrNull(::named)
        return Form(app, last.webDomain, username, password, appName)
    }

    private val held = mutableMapOf<Int, Form>()
    private var next = 0

    /** Keeps [form] until [take]; a newer form replaces every older one. */
    @Synchronized
    fun hold(form: Form): Int {
        held.clear()
        next += 1
        held[next] = form
        return next
    }

    /** The form of [token], once; null when it is gone. */
    @Synchronized
    fun take(token: Int): Form? = held.remove(token)

    /** The message that says what a save did, by the name the engine answers. */
    fun message(saved: String?): Int? = when (saved) {
        "made" -> R.string.autofill_saved_made
        "updated" -> R.string.autofill_saved_updated
        "refused" -> R.string.autofill_saved_refused
        "unchanged" -> R.string.autofill_saved_unchanged
        else -> R.string.autofill_saved_none
    }
}

/**
 * Where Android's Save leads (obf-1263): asks for the fingerprint, face
 * or device PIN; given, it starts a Flutter engine of its own without any
 * screen and runs `autofillSaveMain` (lib/main.dart), which saves the
 * password into the Login of that app or page, or a new one in Unsorted,
 * and says what it did. Refused, or without the form, nothing is saved.
 * The engine is gone on every way out, and after [LIMIT_MS] at the latest
 * the save gives up.
 */
@TargetApi(Build.VERSION_CODES.P)
class LoginSaveActivity : Activity() {
    private val main = Handler(Looper.getMainLooper())
    private var engine: FlutterEngine? = null
    private var form: LoginSave.Form? = null
    private var done = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        form = LoginSave.take(intent.getIntExtra(LoginSave.EXTRA_TOKEN, 0))
        if (form == null || !LoginFill.usable(Build.VERSION.SDK_INT)) return end(null)
        Biometrics.authenticate(this, getString(R.string.autofill_save_prompt)) { granted ->
            if (granted) start() else end(null)
        }
    }

    override fun onDestroy() {
        main.removeCallbacksAndMessages(null)
        engine?.destroy()
        engine = null
        form = null
        super.onDestroy()
    }

    private fun start() {
        if (done) return
        val started = try {
            FlutterEngine(applicationContext)
        } catch (_: RuntimeException) {
            return end("none")
        }
        engine = started
        main.postDelayed({ end("none") }, LIMIT_MS)
        MethodChannel(started.dartExecutor.binaryMessenger, LoginFill.CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "saveRequest" -> result.success(form?.toMap())
                "saved" -> {
                    result.success(null)
                    end(call.arguments as? String)
                }
                else -> result.notImplemented()
            }
        }
        val bundle = FlutterInjector.instance().flutterLoader().findAppBundlePath()
        started.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint(bundle, LoginFill.SAVE_ENTRYPOINT))
    }

    /** Says what the save did, [saved] as the engine named it, unless it was refused at the prompt; then ends. */
    private fun end(saved: String?) {
        if (done) return
        done = true
        main.removeCallbacksAndMessages(null)
        if (saved != null) {
            LoginSave.message(saved)?.let { Toast.makeText(applicationContext, it, Toast.LENGTH_SHORT).show() }
        }
        form = null
        engine?.destroy()
        engine = null
        finish()
    }

    companion object {
        /** How long the save waits for the engine before it gives up. */
        const val LIMIT_MS = 20_000L
    }
}
