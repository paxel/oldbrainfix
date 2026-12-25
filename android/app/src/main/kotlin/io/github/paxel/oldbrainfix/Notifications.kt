package io.github.paxel.oldbrainfix

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.drawable.Icon
import android.media.AudioAttributes
import android.media.AudioManager
import android.net.Uri
import android.os.Build

/**
 * The notification of a due Occurrence with Done, Snooze and Not today,
 * and the one a full-screen alarm rings under. Android shows at most
 * three actions, so Snooze turns the same notification into the three
 * snooze choices (10 min, 30 min, 1 h), and Not today into Skip and
 * Tomorrow (#269). Every action is a broadcast, so it works from the
 * lock screen without opening the app; a tap on the notification
 * itself shows its Occurrence on the Agenda, marked (obf-1039).
 */
object Notifications {
    private const val ESCALATED_CHANNEL = "escalated"
    private const val QUIET_CHANNEL = "quiet"
    private const val HEADS_UP_CHANNEL = "headsUps"
    private const val RING_CHANNEL = "ringing"
    private const val NUDGE_CHANNEL = "nudges"
    private val CATCH_UP_ID = "catch-up".hashCode()

    /** The one notification of the Nudge, and the request code opening the Nudge screen. */
    private val NUDGE_ID = "nudge".hashCode()

    /** The one notification of the Changes Nudge, and the request code sending the changes. */
    private val CHANGES_ID = "changes".hashCode()

    /** The notification of the full-screen alarm ringing. */
    val RING_ID = "ringing".hashCode()

    /** Minutes of each of the Nudge's snooze choices, with the label naming it. */
    val snoozes = listOf(10 to "snooze10", 30 to "snooze30", 60 to "snooze60")

    /**
     * An Occurrence's snooze choices as the app handed them over in
     * [labels] (obf-1339): the Device's level's minutes, each with the
     * label naming it; the Nudge's without them.
     */
    internal fun occurrenceSnoozes(labels: String?): List<Pair<Int, String>> {
        val minutes = Scheduler.labelOf(labels, "snoozeMinutes").split(',').mapNotNull { it.trim().toIntOrNull() }
        if (minutes.size != 3 || minutes.any { it !in KNOWN_SNOOZES }) return snoozes
        return minutes.mapIndexed { i, m -> m to "snoozeChoice$i" }
    }

    /** Every choice a level offers (obf-1339). */
    private val KNOWN_SNOOZES = setOf(10, 30, 60, 120, 180, 240, 480)

    /**
     * The notification of a due Occurrence. An [urgent] one escalated but
     * cannot ring full screen: it comes on its own channel, with the
     * phone's alarm sound. A [silent] one fires in the Quiet Hours
     * (obf-1045): it comes on its own channel, without sound or vibration.
     */
    fun show(context: Context, alarm: Alarm, urgent: Boolean = false, silent: Boolean = false) {
        post(context, alarm, alarm.body, doneAndSnooze(context, alarm), alertOnce = false, urgent = urgent, silent = silent)
    }

    /**
     * A Heads-up (obf-1046): one plain notification before its
     * Occurrence, its Note's title and "in 20 min", without actions or a
     * full screen. It is the Occurrence's own notification, so its ring
     * replaces it and Done takes it away; tapping it shows the Occurrence
     * on the Agenda, as the ring's does (obf-1039). A [silent] one fires in the Quiet Hours: on their
     * channel, without sound or vibration.
     */
    fun showHeadsUp(context: Context, headsUp: Alarm, silent: Boolean = false) {
        val notification = (if (silent) quietBuilder(context) else headsUpBuilder(context))
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle(headsUp.title)
            .setContentText(headsUp.body)
            .setCategory(Notification.CATEGORY_REMINDER)
            // As its ring shows.
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setAutoCancel(true)
            .setContentIntent(openOccurrence(context, headsUp, headsUp = true))
            .build()
        context.getSystemService(NotificationManager::class.java)
            .notify(AlarmPlan.notificationId(headsUp.routine, headsUp.occurrence), notification)
    }

    /**
     * The notification the full-screen alarm rings under. It opens the
     * full-screen alarm over the lock screen, and offers Done, Snooze and
     * Not today where Android shows it only on top of the screen (the
     * phone in use).
     */
    fun ringing(context: Context, alarm: Alarm): Notification {
        val manager = context.getSystemService(NotificationManager::class.java)
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(
                NotificationChannel(RING_CHANNEL, Scheduler.label(context, "ringChannel"), NotificationManager.IMPORTANCE_HIGH)
                    .apply {
                        // The ringing plays the sound itself.
                        setSound(null, null)
                    },
            )
            Notification.Builder(context, RING_CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context).setPriority(Notification.PRIORITY_MAX)
        }
        val screen = PendingIntent.getActivity(
            context, RING_ID,
            Intent(context, MainActivity::class.java)
                .putExtra(MainActivity.EXTRA_RING, true)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        return builder
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle(alarm.title)
            .setContentText(alarm.body)
            .setCategory(Notification.CATEGORY_ALARM)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setOngoing(true)
            .setContentIntent(screen)
            .setFullScreenIntent(screen, true)
            .setActions(*doneAndSnooze(context, alarm).toTypedArray())
            .build()
    }

    private fun doneAndSnooze(context: Context, alarm: Alarm) = buttons().map { (kind, label) ->
        action(context, alarm, kind, Scheduler.label(context, label))
    }

    /** The first buttons of an Occurrence's notification, with the label naming each. */
    internal fun buttons() = listOf(
        AlarmReceiver.ACTION_DONE to "done",
        AlarmReceiver.ACTION_SNOOZE to "snooze",
        AlarmReceiver.ACTION_NOT_TODAY to "notToday",
    )

    /**
     * Not today's choices for [occurrence] on [today] ("2026-10-24"),
     * with the label naming each: Skip, and Tomorrow only for an
     * Occurrence of today or later.
     */
    internal fun notTodayChoices(occurrence: String, today: String) = listOfNotNull(
        AlarmReceiver.ACTION_SKIP to "skip",
        (AlarmReceiver.ACTION_TOMORROW to "tomorrow").takeIf { AlarmPlan.offersTomorrow(occurrence, today) },
    )

    /** The same notification, now offering how long to snooze, quietly. */
    fun showSnoozeChoices(context: Context, alarm: Alarm) {
        val actions = occurrenceSnoozes(Scheduler.labels(context)).map { (minutes, label) ->
            action(context, alarm, AlarmReceiver.ACTION_SNOOZE_FOR, Scheduler.label(context, label), minutes)
        }
        post(context, alarm, Scheduler.label(context, "snoozeQuestion"), actions, alertOnce = true)
    }

    /** The same notification, now offering Skip and Tomorrow, quietly (#269). */
    fun showNotTodayChoices(context: Context, alarm: Alarm) {
        val today = java.text.SimpleDateFormat("yyyy-MM-dd", java.util.Locale.ROOT).format(java.util.Date())
        val actions = notTodayChoices(alarm.occurrence, today).map { (kind, label) ->
            action(context, alarm, kind, Scheduler.label(context, label))
        }
        post(context, alarm, Scheduler.label(context, "notTodayQuestion"), actions, alertOnce = true)
    }

    /**
     * The one Catch-up Notification after the phone was off: how many
     * Occurrences were Missed meanwhile. Tapping it opens the Agenda with
     * the Missed Summary; a later one replaces it.
     */
    fun showCatchUp(context: Context, missed: Int) {
        val text = if (missed == 1) {
            Scheduler.label(context, "catchUpOne")
        } else {
            Scheduler.label(context, "catchUpMany").replace("{count}", missed.toString())
        }
        context.getSystemService(NotificationManager::class.java).notify(
            CATCH_UP_ID,
            builder(context)
                .setSmallIcon(R.drawable.ic_notification)
                .setContentTitle(Scheduler.label(context, "catchUpTitle"))
                .setContentText(text)
                .setCategory(Notification.CATEGORY_REMINDER)
                .setAutoCancel(true)
                .setContentIntent(openCatchUp(context))
                .build(),
        )
    }

    /**
     * The Nudge: a normal notification saying how many Notes are
     * Unsorted, without their texts. Tapping it opens the Nudge screen;
     * having no Done, it offers the three snoozes right away. A later one
     * replaces it.
     */
    fun showNudge(context: Context, nudge: Nudge) {
        val manager = context.getSystemService(NotificationManager::class.java)
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(
                NotificationChannel(NUDGE_CHANNEL, Scheduler.label(context, "nudgeChannel"), NotificationManager.IMPORTANCE_DEFAULT),
            )
            Notification.Builder(context, NUDGE_CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context).setDefaults(Notification.DEFAULT_ALL)
        }
        val screen = PendingIntent.getActivity(
            context, NUDGE_ID,
            Intent(context, MainActivity::class.java)
                .putExtra(MainActivity.EXTRA_NUDGE, true)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val actions = snoozes.map { (minutes, label) ->
            val intent = Intent(context, AlarmReceiver::class.java)
                .setAction(AlarmReceiver.ACTION_NUDGE_SNOOZE)
                .setData(Uri.parse("oldbrainfix://nudge/$minutes"))
                .putExtra(AlarmReceiver.EXTRA_MINUTES, minutes)
            val pending = PendingIntent.getBroadcast(
                context, NUDGE_ID, intent,
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
            Notification.Action.Builder(
                Icon.createWithResource(context, R.drawable.ic_notification),
                Scheduler.label(context, label),
                pending,
            ).build()
        }
        manager.notify(
            NUDGE_ID,
            builder
                .setSmallIcon(R.drawable.ic_notification)
                .setContentTitle(nudge.title)
                .setContentText(nudge.body)
                .setCategory(Notification.CATEGORY_REMINDER)
                // Only the count shows, so the snoozes can work on the lock screen.
                .setVisibility(Notification.VISIBILITY_PUBLIC)
                .setAutoCancel(true)
                .setContentIntent(screen)
                .setActions(*actions.toTypedArray())
                .build(),
        )
    }

    fun cancelNudge(context: Context) =
        context.getSystemService(NotificationManager::class.java).cancel(NUDGE_ID)

    /**
     * The Changes Nudge (#109): "Changes for Bob and Carol", on the
     * Nudge's channel. Tapping it opens the app, which offers each of them
     * their bundle; it has no snooze. The lock screen shows [public],
     * without the names. A later one replaces it.
     */
    fun showChangesNudge(context: Context, nudge: Nudge, public: String) {
        val manager = context.getSystemService(NotificationManager::class.java)
        fun builder(): Notification.Builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(
                NotificationChannel(NUDGE_CHANNEL, Scheduler.label(context, "nudgeChannel"), NotificationManager.IMPORTANCE_DEFAULT),
            )
            Notification.Builder(context, NUDGE_CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context).setDefaults(Notification.DEFAULT_ALL)
        }
        val send = PendingIntent.getActivity(
            context, CHANGES_ID,
            Intent(context, MainActivity::class.java)
                .putExtra(MainActivity.EXTRA_CHANGES, true)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        manager.notify(
            CHANGES_ID,
            builder()
                .setSmallIcon(R.drawable.ic_notification)
                .setContentTitle(nudge.title)
                .setContentText(nudge.body)
                .setCategory(Notification.CATEGORY_REMINDER)
                // The names stay off the lock screen.
                .setVisibility(Notification.VISIBILITY_PRIVATE)
                .setPublicVersion(
                    builder()
                        .setSmallIcon(R.drawable.ic_notification)
                        .setContentTitle(public)
                        .build(),
                )
                .setAutoCancel(true)
                .setContentIntent(send)
                .build(),
        )
    }

    fun cancelChangesNudge(context: Context) =
        context.getSystemService(NotificationManager::class.java).cancel(CHANGES_ID)

    fun cancel(context: Context, alarm: Alarm) =
        context.getSystemService(NotificationManager::class.java)
            .cancel(AlarmPlan.notificationId(alarm.routine, alarm.occurrence))

    private fun post(
        context: Context,
        alarm: Alarm,
        text: String,
        actions: List<Notification.Action>,
        alertOnce: Boolean,
        urgent: Boolean = false,
        silent: Boolean = false,
    ) {
        val manager = context.getSystemService(NotificationManager::class.java)
        val notification = when {
            urgent -> escalatedBuilder(context)
            silent -> quietBuilder(context)
            else -> builder(context, alarm.sound)
        }
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle(alarm.title)
            .setContentText(text)
            .setCategory(if (urgent) Notification.CATEGORY_ALARM else Notification.CATEGORY_REMINDER)
            // Shown in full on the lock screen, so its actions work there.
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setOnlyAlertOnce(alertOnce)
            .setAutoCancel(true)
            .setContentIntent(openOccurrence(context, alarm))
            .setActions(*actions.toTypedArray())
            .build()
        manager.notify(AlarmPlan.notificationId(alarm.routine, alarm.occurrence), notification)
    }

    /**
     * An Occurrence's notification, ringing with the sound its alarm
     * [named] (obf-1255), a shipped one by its name (obf-1256) or a sound
     * of one's own from its file (obf-1258), else with the chosen one
     * (#102).
     */
    private fun builder(context: Context, named: String? = null): Notification.Builder {
        val (sound, words) = SoundChannel.rung(context, named)
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(context, SoundChannel.id(context, sound, words))
        } else {
            SoundChannel.grant(context, sound)
            @Suppress("DEPRECATION")
            Notification.Builder(context)
                .setPriority(Notification.PRIORITY_HIGH)
                .setSound(Uri.parse(sound), SoundChannel.attributes)
                .setDefaults(Notification.DEFAULT_VIBRATE or Notification.DEFAULT_LIGHTS)
        }
    }

    /**
     * The channel of an Occurrence firing in the Quiet Hours (obf-1045):
     * shown as any other, on the lock screen too, but without sound or
     * vibration.
     */
    private fun quietBuilder(context: Context): Notification.Builder =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            context.getSystemService(NotificationManager::class.java).createNotificationChannel(
                NotificationChannel(
                    QUIET_CHANNEL,
                    Scheduler.label(context, "quietChannel"),
                    NotificationManager.IMPORTANCE_DEFAULT,
                ).apply {
                    setSound(null, null)
                    enableVibration(false)
                },
            )
            Notification.Builder(context, QUIET_CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
                .setPriority(Notification.PRIORITY_DEFAULT)
                .setSound(null)
                .setVibrate(null)
        }

    /** The channel of the Heads-ups (obf-1046), with the phone's notification sound. */
    private fun headsUpBuilder(context: Context): Notification.Builder =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            context.getSystemService(NotificationManager::class.java).createNotificationChannel(
                NotificationChannel(
                    HEADS_UP_CHANNEL,
                    Scheduler.label(context, "headsUpChannel"),
                    NotificationManager.IMPORTANCE_DEFAULT,
                ),
            )
            Notification.Builder(context, HEADS_UP_CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context).setDefaults(Notification.DEFAULT_ALL)
        }

    /** The high-priority channel an escalated alarm falls back to, with the alarm sound. */
    private fun escalatedBuilder(context: Context): Notification.Builder =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            context.getSystemService(NotificationManager::class.java).createNotificationChannel(
                NotificationChannel(
                    ESCALATED_CHANNEL,
                    Scheduler.label(context, "escalatedChannel"),
                    NotificationManager.IMPORTANCE_HIGH,
                ).apply {
                    setSound(
                        RingService.alarmSound(),
                        AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).build(),
                    )
                },
            )
            Notification.Builder(context, ESCALATED_CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
                .setPriority(Notification.PRIORITY_MAX)
                .setSound(RingService.alarmSound(), AudioManager.STREAM_ALARM)
        }

    /** Opens the app on the Agenda with the Missed Summary (obf-1039), from whatever it showed. */
    private fun openCatchUp(context: Context): PendingIntent = PendingIntent.getActivity(
        context, CATCH_UP_ID,
        Intent(context, MainActivity::class.java)
            .putExtra(MainActivity.EXTRA_CATCH_UP, true)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )

    /**
     * Opens the app on the Agenda with [alarm]'s Occurrence marked
     * (obf-1039), for its ring or its Heads-up ([headsUp]). Its own
     * request code per Occurrence, as extras alone do not tell two
     * PendingIntents apart.
     */
    private fun openOccurrence(context: Context, alarm: Alarm, headsUp: Boolean = false): PendingIntent {
        val intent = Intent(context, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        OccurrenceOpen.extras(alarm, headsUp).forEach { (key, value) -> intent.putExtra(key, value) }
        return PendingIntent.getActivity(
            context, AlarmPlan.notificationId(alarm.routine, alarm.occurrence), intent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
    }

    private fun action(
        context: Context,
        alarm: Alarm,
        kind: String,
        label: String,
        minutes: Int = 0,
    ): Notification.Action {
        val intent = Intent(context, AlarmReceiver::class.java)
            .setAction(kind)
            // Makes each action of each Occurrence its own PendingIntent.
            .setData(Uri.parse("oldbrainfix://alarm/${Uri.encode(alarm.id)}/$kind/$minutes"))
            .putExtra(AlarmReceiver.EXTRA_MINUTES, minutes)
        // The alarm's sound too (obf-1256): the snooze choices and Not
        // today's, posted again from these extras, stay on its channel.
        AlarmReceiver.extras(alarm).forEach { (key, value) -> intent.putExtra(key, value) }
        val pending = PendingIntent.getBroadcast(
            context, 0, intent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        return Notification.Action.Builder(Icon.createWithResource(context, R.drawable.ic_notification), label, pending).build()
    }
}
