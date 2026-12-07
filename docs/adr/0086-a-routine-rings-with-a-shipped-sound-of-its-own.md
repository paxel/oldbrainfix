# A Routine rings with a shipped sound of its own

Amends ADR 0004 and 0008. Until now every Occurrence on a Device rang with that Device's sound, the app's own chime unless one was chosen (#102, ADR 0008), so the pills sounded like the bins. A Routine or Reminder now has a Ring (CONTEXT.md): how it rings. In this version a Ring holds only its sound (Re-nag and Escalation joined it with obf-1257, below), one of six that ship with Old Brain Fix, and every Device rings the Routine's Occurrences with it in place of its own (obf-1256, #302). Both cores do it alike (`Routines.setSound`, `set_sound`, the fixtures `rings` and `markers`).

## The shipped sounds

Six sounds, gentle to urgent, each stored by its name: `chime`, `bell`, `marimba`, `pulse`, `rising`, `urgent` (`shippedSounds`, `SHIPPED_SOUNDS`, in that order). `chime` is the app's own sound, `obf_alarm.wav`, byte for byte as before; the others are `ring_<name>.wav`. All six are synthesized by `tool/alarm_sound.py` with the standard library alone, deterministically, as mono 16-bit PCM at 44100 Hz, each between one and three seconds; `tool/test_alarm_sound.py` proves that every committed file is what the script writes. Nobody else made them, so there is no licence to keep or credit to show. The files lie in `android/app/src/main/res/raw/`, kept from resource shrinking by `keep.xml`, and the desktop builds them into its binary.

A name, not a file, is what travels: a Device of any later version knows the same six, a file never enters the log, and the name of a sound the user brings later (#304) can sit beside them.

## On the Routine

The Routine carries `sound`, the shipped name, synced as any field of the Routine; absent or null, each Device rings its own sound. `Routines.setSound` (`set_sound`) takes a shipped name or null, refuses any other name, and writes nothing for the value the Routine already has. In a Shared Area it is a field of the Routine like its Re-nag and Escalation: only the Owner and Managers change it, and what a Member's Device writes there is not applied (ADR 0013), so nobody without that right can make another person's Routine ring otherwise.

## The version marker

The Ring carries `ringVersion` by ADR 0034: version 1 holds `sound`, `renag` and `escalation` (obf-1257, below), is the default and is never written. The Ring is of a later version (`Routine.ringNewer`, `ring_newer`, `Routines.ringIsNewer`) when `ringVersion` is anything but absent or the string `1`, or when `sound` is there and none of the six names, an empty one included. This follows the Override's rule, not the schedule's: the Routine stays a Routine with its Agenda rows, alarms and everything else, reads its `sound` as none and rings with the Device's own sound; another sound is refused (a `StateError` in Dart, an `Error::Invalid` in Rust, as for an Override), and the same again, none, writes nothing. Its Re-nag and Escalation ring as they read, and another value of either is refused alike (obf-1257). The rest of the Routine changes as ever. The apps show "Saved by a newer version of Old Brain Fix. Update the app to change it." where the sound would be chosen. Sync, Backups and the vault carry both fields as they came.

## The plan names the sound

Each alarm of the plan names the sound it rings with (obf-1255, ADR 0004). For a Routine with a sound it is `shipped:<name>` (`shippedSoundPrefix`, `SHIPPED_SOUND_PREFIX`); for one without, or with a Ring of a later version, it is the Device's own as before, null for the app's own chime. `shippedSoundOf` (`shipped_sound_of`) gives the shipped name a planned sound names and null for anything else, a name not known here included. Each platform resolves the name, and never stays silent over one it does not know:

- **Android** rings it on a notification channel for that sound, `android.resource://<package>/raw/obf_alarm` for `chime` and `.../raw/ring_<name>` for the others, the channel named after the sound; a name it does not know rings the Device's own sound.
- **The desktop** plays the file built into it through its ring; an unknown name plays the own chime.
- **The iPhone** is handed the name as any other sound. Its notifications ring the system's notification sound today, whatever the plan names; ringing the shipped sounds there needs the Swift side and the files in its bundle, which this version does not have yet.

## What still wins

The Device's settings stay the Device's (ADR 0008): a Device with alerts off rings nothing, its Quiet Hours keep a firing silent unless the Routine escalates (obf-1045), and a quiet day silences everything (obf-1044). A Ring changes only which sound rings where one rings at all. An escalated firing keeps the system's alarm sound, so the one step meant to break through always sounds the same. Heads-ups and the Nudge keep their own sound.

## Elsewhere

The AI port (ADR 0026) reads the sound in every Routine it lists (`"sound"`, the name or null) and sets it with `set_sound`; `sound` is among the Routine fields an AI Task may write. The vault (ADR 0050) writes `sound` and `ringVersion` as properties of the Routine and a rebuild takes them back. Packs and Sent Items carry no Ring yet.

## Re-nag and Escalation in the Ring (obf-1257)

Amended by obf-1257 (#303). A Routine's own Re-nag interval (`renag`, whole minutes from 1) and its Escalation (`escalation`, ignored Re-nags from 1) are part of its Ring. Both were stored on the Routine long before the Ring, synced as any of its fields and read by every version, so they keep their keys and their reading: version 1 of the Ring is these two with `sound`, and no stored value reads differently. What changes:

- **Who rings with them.** Every Device rings the Routine's Occurrences with its own Re-nag interval in place of the Device's (`renagMinutes`, ADR 0008) and escalates them after its count, as before; the plan names each alarm's interval, and the fixture `rings` proves it against a Device of another interval. The Device's alerts off, its Quiet Hours (which an escalating Routine passes, obf-1045) and a quiet day still win.
- **A later Ring.** A Ring of a later version (`ringNewer`) keeps the Re-nag and Escalation it holds where they read as this version's, since a Device of the version before reads them so anyway and a pill that re-nags less is worse; `Routines.setRenag` and `setEscalation` (`set_renag`, `set_escalation`) refuse another value of either as `setSound` refuses another sound, and the same again writes nothing. The fixture `markers` holds one.
- **Where they are set.** The editor's Ring section holds them under the sound, in Advanced only (ADR 0041); Simple shows the sound alone and keeps what is set, which still rings. A Ring of a later version shows them without their choices. The editor writes all three only while the Ring is of this version, also when a later one came by sync while it was open.
- **Elsewhere, unchanged.** The AI port read them already (`renagMinutes`, `escalation`) and sets them with `set_renag` and `set_escalation`; the vault already writes and rebuilds `renag` and `escalation` beside `sound`.

## Later

- A sound file of one's own beside the shipped ones (#304).
- Packs and Sent Items carry the Ring (#305).

## Considered Options

- A sound file of one's own per Routine at once (rejected for now: a file has to reach every Device, by sync, Backup and Pack, and be kept and checked; the shipped set needs none of that and comes first, #304).
- Sounds from a sound library (rejected: each comes with a licence to keep and show, and some ask for credit in the app).
- The Ring as a setting of each Device or of the person, as Heads-ups are (rejected: the sound belongs to what the Routine is for, the same everywhere; the person who set up "pills" wants every Device to ring it so).
- A sound stored by file name, `ring_bell.wav` (rejected: the platforms name their files differently, and a name is what a later version can keep the same).
- An unknown name read as no sound and written over from here (rejected: the sound a later version chose would be lost on the next change, ADR 0034).
- Re-nag and Escalation under new keys or a version 2 of the Ring (rejected, obf-1257: every version reads `renag` and `escalation` already, and new keys would leave a Device of the version before ringing the Device's interval and never escalating).
- Re-nag and Escalation hidden for a Ring of a later version and the Device's used instead (rejected, obf-1257: the version before reads them anyway, and ringing less is the worse mistake).
- A Routine with a Ring of a later version read as no Routine, as a schedule of a later version is (rejected: its schedule is readable, and an Occurrence that does not ring at all is worse than one that rings with the Device's sound).
- The Ring's sound through Quiet Hours or for an escalated firing (rejected: the Device's quiet stays its own, and Escalation is the one alarm that must be heard the same way every time).

## Consequences

- No value stored before changes: a Routine without `sound` rings as before, every fixture before stayed as it was but `ask-tools`, whose Routines read `"sound": null`, and `markers`, which gained Rings of a later version.
- A Routine set to ring `chime` rings the app's own chime even on a Device whose own sound is another.
- On a Device of the version before this one, a Routine with a sound rings that Device's own sound; its `sound` is kept and passed on.
- The Android app grows by the five new files, about 780 KB.
- Each sound picked on Android makes one more notification channel the user sees in the system's settings.
