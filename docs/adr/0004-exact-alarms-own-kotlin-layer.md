# Exact alarms through our own Kotlin layer, user-granted permissions

Routines and Reminders fire on the minute through Chaos Alert's own Kotlin alarm layer, not through `flutter_local_notifications` with inexact timing as in cat(a)log: a nudge that comes 15 minutes late is a missed nudge for forgetful people. Because the app ships on Google Play, which reserves `USE_EXACT_ALARM` and `USE_FULL_SCREEN_INTENT` for alarm-clock and calendar apps, we request `SCHEDULE_EXACT_ALARM` and the full-screen permission as special access the user grants in a step-by-step setup. If the user declines, alarms fall back to inexact timing and plain notifications, and a red banner stays until it is fixed.

## Each alarm names its sound

Each alarm of the plan names the sound it rings with (obf-1255), in both cores, and the platforms ring the sound the alarm names: Android on a notification channel for that sound (the Device's channel for the Device's own sound), the desktop through its ring, the iPhone is handed the name. For now every alarm names this Device's own sound (`alarmSound`, null for the app's own), so a Routine's own sound only has to put another name in. An alarm that names none, as in a plan stored before, rings the Device's sound. An escalated firing keeps the system's alarm sound.

A Routine with a Ring of its own names its shipped sound, `shipped:<name>`, in place of the Device's (obf-1256, ADR 0086).

## Considered Options

- Inexact alarms as in cat(a)log (rejected: late alarms).
- `USE_EXACT_ALARM` (rejected: Play may reject the app).
- Separate builds with `USE_EXACT_ALARM` for F-Droid and GitHub (rejected: two behaviours to test and explain).
