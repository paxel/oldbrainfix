package io.github.paxel.oldbrainfix

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.Ringtone
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import java.io.File

/**
 * The channel an Occurrence's notification comes on, and the sound it
 * rings with (#102): the app's own chime unless another sound was
 * chosen. Android fixes a channel's sound once it exists, so a new
 * sound gets a new channel, which takes over what the user set on the
 * old one (importance, vibration, lights), and the old one is deleted.
 * Each channel gets an id never used before: a deleted channel comes
 * back with its old settings, and its old sound, when its id is reused.
 * A Routine's Ring names a sound shipped with the app (obf-1256), which
 * rings from the app's own resources on a channel named after it, or a
 * sound of one's own (obf-1258), which rings from its file in
 * [RingSounds.DIR] on a channel of its own, the chime where that is not
 * here.
 */
object SoundChannel {
    /** The channel of 0.1.1, made with the system's notification sound. */
    const val LEGACY = "occurrences"

    /** The channel made for [sound], numbered [version]. */
    data class Made(val version: Int, val sound: String) {
        val id: String get() = "$LEGACY-$version"
    }

    /**
     * The channel to make for [sound] when [made] is the one there is,
     * or null when it already rings with it. With none made yet, the
     * channel of 0.1.1 may still be there, so the first one is
     * numbered 1.
     */
    fun next(made: Made?, sound: String): Made? = when {
        made == null -> Made(1, sound)
        made.sound == sound -> null
        else -> Made(made.version + 1, sound)
    }

    /** The id of [made], or of 0.1.1's channel while none was made. */
    fun replaced(made: Made?): String = made?.id ?: LEGACY

    /** The app's own sound, as the system's sound picker names it. */
    fun ownSound(context: Context): String = "android.resource://${context.packageName}/raw/obf_alarm"

    /**
     * The answer to the sound picker, given the URI it [picked] (null
     * when it was left): null for nothing chosen, else the sound under
     * "sound", null there for the app's own.
     */
    fun picked(picked: String?, own: String): Map<String, String?>? = when (picked) {
        null -> null
        own -> mapOf("sound" to null)
        else -> mapOf("sound" to picked)
    }

    /** What a planned sound starts with when it names a shipped sound (obf-1256). */
    const val SHIPPED = "shipped:"

    /** The sounds shipped with the app, gentle to urgent, by name (ADR 0086). */
    val SHIPPED_SOUNDS = listOf("chime", "bell", "marimba", "pulse", "rising", "urgent")

    /** The shipped sound [named] names; null for none or a name not known here. */
    fun shippedName(named: String?): String? =
        if (named == null || !named.startsWith(SHIPPED)) {
            null
        } else {
            named.removePrefix(SHIPPED).takeIf { it in SHIPPED_SOUNDS }
        }

    /**
     * The resource of the shipped sound [name], one of [SHIPPED_SOUNDS]:
     * the app's own chime for "chime", `ring_<name>` for the others.
     */
    fun shippedUri(name: String, packageName: String): String =
        "android.resource://$packageName/raw/${if (name == "chime") "obf_alarm" else "ring_$name"}"

    /**
     * The sound an alarm naming [named] rings with (obf-1255): that one,
     * or the Device's [device] when it names none. A shipped sound
     * (obf-1256) rings from the resources of [packageName]; one not known
     * here rings the Device's, never a sound that is not there.
     */
    fun ringing(named: String?, device: String, packageName: String): String =
        rung(named, device, packageName) { null }.uri

    /**
     * A sound an alarm rings with: its [uri], and the key of the words
     * its channel is named after in the labels the app handed over, null
     * for none (obf-1256, obf-1258).
     */
    data class Rung(val uri: String, val words: String?)

    /** The key of the words for a sound of one's own (obf-1258). */
    const val OWN_WORDS = "ownSound"

    /**
     * What an alarm naming [named] rings with, as [ringing] says, and a
     * sound of one's own (obf-1258) from the URI [own] gives its hash,
     * null while its file is not here: then the app's own chime rings, as
     * where the file cannot play.
     */
    fun rung(named: String?, device: String, packageName: String, own: (String) -> String?): Rung = when {
        named == null -> Rung(device, null)
        named.startsWith(SHIPPED) ->
            shippedName(named)?.let { Rung(shippedUri(it, packageName), "sound:$it") } ?: Rung(device, null)
        named.startsWith(RingSounds.OWN) ->
            RingSounds.hashOf(named)?.let(own)?.let { Rung(it, OWN_WORDS) }
                ?: Rung(shippedUri("chime", packageName), "sound:chime")
        else -> Rung(named, null)
    }

    /** What an alarm naming [named] rings with on this phone, its sound of one's own read from its file. */
    fun rung(context: Context, named: String?): Rung =
        rung(named, sound(context), context.packageName) { RingSounds.uri(context, it) }

    /**
     * The name of the channel of an Occurrence's sound: the channel's
     * [label], followed by the words of the shipped sound [sound] for one
     * of those (obf-1256), or of a sound of one's own (obf-1258), as the
     * system's settings list it.
     */
    fun channelName(label: String, sound: String?): String = if (sound == null) label else "$label: $sound"

    /**
     * The words under [key] the app handed over; without them a shipped
     * sound's name itself, else none.
     */
    private fun soundWords(context: Context, key: String): String? =
        Scheduler.label(context, key).takeUnless { it == key } ?: wordsWithout(key)

    /** The words for [key] when the app handed none over: a shipped sound's name, else none. */
    fun wordsWithout(key: String): String? = key.takeIf { it.startsWith("sound:") }?.removePrefix("sound:")

    /**
     * The id of the channel of a sound other than the Device's, made
     * once for it and kept: the same sound always comes on the same one.
     */
    fun otherId(sound: String): String = "$LEGACY-sound-${Integer.toHexString(sound.hashCode())}"

    /** The sound chosen, as stored; the app's own when none is. */
    fun sound(context: Context): String = prefs(context).getString(KEY_SOUND, null) ?: ownSound(context)

    /** Keeps [sound], null for the app's own, and moves the channel to it. */
    @Synchronized
    fun choose(context: Context, sound: String?) {
        val edit = prefs(context).edit()
        if (sound == null) edit.remove(KEY_SOUND) else edit.putString(KEY_SOUND, sound)
        edit.commit()
        id(context)
    }

    /** How an Occurrence's sound plays: as a notification event. */
    val attributes: AudioAttributes
        get() = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_NOTIFICATION_EVENT)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()

    /**
     * The id of the channel ringing with the chosen sound, made first
     * where it is not yet; below Android O there are no channels and the
     * notification carries the sound itself.
     */
    @Synchronized
    fun id(context: Context): String {
        val prefs = prefs(context)
        val made = if (prefs.contains(KEY_VERSION)) {
            Made(prefs.getInt(KEY_VERSION, 1), prefs.getString(KEY_MADE, "") ?: "")
        } else {
            null
        }
        val sound = sound(context)
        val next = next(made, sound)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager = context.getSystemService(NotificationManager::class.java)
            // Unchanged, it is made again all the same: that only renames
            // it into the reader's language, or brings it back if it is gone.
            val id = next?.id ?: replaced(made)
            val old = next?.let { manager.getNotificationChannel(replaced(made)) }
            grant(context, sound)
            manager.createNotificationChannel(
                NotificationChannel(
                    id,
                    Scheduler.label(context, "channel"),
                    old?.importance ?: NotificationManager.IMPORTANCE_HIGH,
                ).apply {
                    setSound(Uri.parse(sound), attributes)
                    if (old != null) {
                        // The pattern first: setting it turns vibration on.
                        vibrationPattern = old.vibrationPattern
                        enableVibration(old.shouldVibrate())
                        enableLights(old.shouldShowLights())
                        lightColor = old.lightColor
                        lockscreenVisibility = old.lockscreenVisibility
                        setShowBadge(old.canShowBadge())
                    }
                },
            )
            if (old != null) manager.deleteNotificationChannel(old.id)
        }
        if (next == null) return replaced(made)
        prefs.edit().putInt(KEY_VERSION, next.version).putString(KEY_MADE, next.sound).commit()
        return next.id
    }

    /**
     * The id of the channel ringing with [ring] (obf-1255): the Device's
     * channel ([id]) for the Device's sound, else one of its own
     * ([otherId]), made where it is not yet and named after the words
     * under [words], a shipped sound's (obf-1256) or a sound of one's
     * own's (obf-1258). Below Android O the notification carries the
     * sound itself.
     */
    fun id(context: Context, ring: String, words: String? = null): String {
        if (ring == sound(context)) return id(context)
        val other = otherId(ring)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            grant(context, ring)
            val name = channelName(Scheduler.label(context, "channel"), words?.let { soundWords(context, it) })
            context.getSystemService(NotificationManager::class.java).createNotificationChannel(
                NotificationChannel(other, name, NotificationManager.IMPORTANCE_HIGH)
                    .apply { setSound(Uri.parse(ring), attributes) },
            )
        }
        return other
    }

    /** The sound Listen plays now, stopped by the next one. */
    private var previewing: Ringtone? = null

    /** The sound of one's own Listen plays now (obf-1258), stopped by the next one. */
    private var previewingOwn: MediaPlayer? = null

    /** Stops what Listen plays. */
    private fun stopPreview() {
        previewing?.stop()
        previewing = null
        previewingOwn?.release()
        previewingOwn = null
    }

    /**
     * Plays the shipped sound [name] once, or the Device's own for null
     * (obf-1256), as an Occurrence rings with it; one still playing
     * stops first. A sound the system cannot play plays nothing.
     */
    @Synchronized
    fun preview(context: Context, name: String?) {
        stopPreview()
        val app = context.applicationContext
        val sound = ringing(name?.let { SHIPPED + it }, sound(app), app.packageName)
        val ringtone = RingtoneManager.getRingtone(app, Uri.parse(sound)) ?: return
        ringtone.audioAttributes = attributes
        ringtone.play()
        previewing = ringtone
    }

    /**
     * Plays the sound of one's own [bytes] once (obf-1258), picked,
     * recorded or kept, as an Occurrence rings with it; one still playing
     * stops first. Bytes the phone cannot play play nothing.
     */
    @Synchronized
    fun previewOwn(context: Context, bytes: ByteArray) {
        stopPreview()
        val app = context.applicationContext
        val player = MediaPlayer()
        try {
            val file = File(File(app.cacheDir, RingSounds.DIR).apply { mkdirs() }, "listen.m4a")
            file.writeBytes(bytes)
            player.setAudioAttributes(attributes)
            player.setDataSource(file.path)
            player.setOnCompletionListener { done ->
                synchronized(this) {
                    if (previewingOwn === done) previewingOwn = null
                }
                done.release()
            }
            player.prepare()
            player.start()
            previewingOwn = player
        } catch (_: Exception) {
            player.release()
        }
    }

    /**
     * Lets the system UI, which plays a notification's sound, read a
     * sound another app provides.
     */
    fun grant(context: Context, sound: String) {
        val uri = Uri.parse(sound)
        if (uri.scheme != "content") return
        try {
            context.grantUriPermission("com.android.systemui", uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
        } catch (_: SecurityException) {
            // The provider allows no grant; most sounds need none.
        } catch (_: IllegalArgumentException) {
            // No such provider: the system plays its default instead.
        }
    }

    private const val PREFS = "oldbrainfix_sound"
    private const val KEY_SOUND = "sound"
    private const val KEY_VERSION = "version"
    private const val KEY_MADE = "made"

    private fun prefs(context: Context) = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
}
