# A Routine rings with a shipped sound of its own

Amends ADR 0004 and 0008. Until now every Occurrence on a Device rang with that Device's sound, the app's own chime unless one was chosen (#102, ADR 0008), so the pills sounded like the bins. A Routine or Reminder now has a Ring (CONTEXT.md): how it rings. In this version a Ring holds only its sound (Re-nag and Escalation joined it with obf-1257, below), one of six that ship with Old Brain Fix, and every Device rings the Routine's Occurrences with it in place of its own (obf-1256, #302). Both cores do it alike (`Routines.setSound`, `set_sound`, the fixtures `rings` and `markers`).

## The shipped sounds

Six sounds, gentle to urgent, each stored by its name: `chime`, `bell`, `marimba`, `pulse`, `rising`, `urgent` (`shippedSounds`, `SHIPPED_SOUNDS`, in that order). `chime` is the app's own sound, `obf_alarm.wav`, byte for byte as before; the others are `ring_<name>.wav`. All six are synthesized by `tool/alarm_sound.py` with the standard library alone, deterministically, as mono 16-bit PCM at 44100 Hz, each between one and three seconds; `tool/test_alarm_sound.py` proves that every committed file is what the script writes. Nobody else made them, so there is no licence to keep or credit to show. The files lie in `android/app/src/main/res/raw/`, kept from resource shrinking by `keep.xml`, and the desktop builds them into its binary.

A name, not a file, is what travels: a Device of any later version knows the same six, a file never enters the log, and the name of a sound the user brings later can sit beside them (obf-1258, below: its bytes travel as a blob, as a photo's do, and the log only names them by their hash).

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

The AI port (ADR 0026) reads the sound in every Routine it lists (`"sound"`, the name or null) and sets it with `set_sound`; `sound` is among the Routine fields an AI Task may write. The vault (ADR 0050) writes `sound` and `ringVersion` as properties of the Routine and a rebuild takes them back. Packs and Sent Items carry the Ring since obf-1259 (below).

## Re-nag and Escalation in the Ring (obf-1257)

Amended by obf-1257 (#303). A Routine's own Re-nag interval (`renag`, whole minutes from 1) and its Escalation (`escalation`, ignored Re-nags from 1) are part of its Ring. Both were stored on the Routine long before the Ring, synced as any of its fields and read by every version, so they keep their keys and their reading: version 1 of the Ring is these two with `sound`, and no stored value reads differently. What changes:

- **Who rings with them.** Every Device rings the Routine's Occurrences with its own Re-nag interval in place of the Device's (`renagMinutes`, ADR 0008) and escalates them after its count, as before; the plan names each alarm's interval, and the fixture `rings` proves it against a Device of another interval. The Device's alerts off, its Quiet Hours (which an escalating Routine passes, obf-1045) and a quiet day still win.
- **A later Ring.** A Ring of a later version (`ringNewer`) keeps the Re-nag and Escalation it holds where they read as this version's, since a Device of the version before reads them so anyway and a pill that re-nags less is worse; `Routines.setRenag` and `setEscalation` (`set_renag`, `set_escalation`) refuse another value of either as `setSound` refuses another sound, and the same again writes nothing. The fixture `markers` holds one.
- **Where they are set.** The editor's Ring section holds them under the sound, in Advanced only (ADR 0041); Simple shows the sound alone and keeps what is set, which still rings. A Ring of a later version shows them without their choices. The editor writes all three only while the Ring is of this version, also when a later one came by sync while it was open.
- **Elsewhere, unchanged.** The AI port read them already (`renagMinutes`, `escalation`) and sets them with `set_renag` and `set_escalation`; the vault already writes and rebuilds `renag` and `escalation` beside `sound`.

## A sound of one's own (obf-1258)

Amended by obf-1258 (#304, Q700, Q702, Q707–Q710). A Ring's sound can be one of the person's own: a file picked or a recording made in the Ring section, on the phone and the desktop.

- **Under 30 seconds.** A picked file of 30 seconds or longer is refused when it is picked, with its length; a recording stops by itself at 29.5 seconds, so that the stored file, with the encoder's frame before and after, stays under 30. Apple's alert sounds must be under 30 seconds, so one rule holds on every Device, and no sound is cut.
- **AAC in `.m4a`, converted once.** The Device that picks or records it converts it once to AAC-LC, mono, 44.1 kHz, about 64 kbit/s, in `.m4a` (some 240 KB for 30 seconds), also a file that is AAC already, so no tag, cover or place it held goes along. Android converts with its own MediaCodec and MediaMuxer; the desktop with `oldbrainfix-gui`'s `aac.rs`, a plain AAC-LC encoder in pure Rust (long blocks, one scalefactor a frame, codebook 11), as no pure-Rust encoder was at hand without a new crate.
- **Stored as a blob of the Routine.** The bytes are a blob of the new kind `sound`, kept by their SHA-256 as photos are (ADR 0047). The Routine's field `sound:<hash>`, the carrier, holds what the Device that made it wrote, `{"ms":n,"name":…}` with sorted keys, `name` only for a picked file, read as data as an Attachment's field is; null lets the bytes go (ADR 0020). `sound` then reads `own:<hash>` (`ownSoundPrefix`, `OWN_SOUND_PREFIX`). `Routines.setOwnSound` (`set_own_sound`) takes the bytes, their length and the name: it refuses 30 seconds or more, more than 4 MiB and bytes that are no ISO media file, and a Ring of a later version as `setSound` does. Every change of the sound writes null to every other carrier of the Routine, so the bytes of the sound left behind go, also those a change on another Device left at the same time.
- **Synced as a photo is.** `sound` is a blob kind beside `photo`, `audio` and `file` (`Sync.blobKinds`, `BLOB_KINDS`), so the bytes go over the local network, the shared folder and bundles, into Backups and area offers, to the person's own Devices and to the others in the Shared Area the Routine lies in, and nowhere else, within the limits that hold for every blob. Only the Owner and Managers set it there: a Member's `sound` or carrier on another person's Routine is ignored (ADR 0013). A purged Routine lets its bytes go.
- **Ringing.** The plan names `own:<hash>` where the bytes are here, and `shipped:chime` (`ownSoundMissing`, `OWN_SOUND_MISSING`) until they are: where the file cannot play, a shipped sound rings instead. Android keeps a copy of each planned sound in its files under `ring_sounds/`, kept out of Android's own backup as the blobs are, and rings it through its FileProvider on a channel of its own; the desktop plays the blob through its ring. Either rings the app's own chime for a file that does not play. The iPhone has only the Dart side: it offers no picking or recording, rings its notification sound as before, and the IMA4 `.caf` copy in `Library/Sounds` that its alerts need is not made yet.
- **Ring version.** The Ring stays version 1 and nothing new is written as `ringVersion`. A Device of the version before reads `own:<hash>` as a sound it does not know, so as a Ring of a later version: it rings its own sound, keeps the value and passes it on, and refuses to change it. An `own:` value that is not 64 lower-case hex digits reads so here too (fixture `markers`).
- **AI port and vault.** The AI port reads a sound of one's own as `"sound": "own"`, never its hash, name or bytes; `set_sound` and an AI Task refuse to replace it, and no AI Task writes a carrier (ADR 0026). The vault writes the file as `sound-<12 hex>.m4a` beside the Note's attachments and the Routine's property `ownSound` with its hash, name, length and path; a rebuild takes the file back under the hash of what it holds (ADR 0050).
- **Proof.** The fixture `own-sounds` holds setting, switching, a concurrent change and its cleaning, a Member's write, the plan with and without the bytes, the carrier read as data, and the missing and removed blobs, replayed byte for byte by both cores.

## Packs and Sent Items (obf-1259)

Amended by obf-1259 (#305, Q699, Q701): a Pack and a Sent Item carry each Routine's Ring beside its schedule, as `ring` with its own version `v`, a sound of one's own with its bytes; the receiver's Routine gets it, and a Sent Item's update changes only the parts the receiver left as sent. ADR 0043 and ADR 0015 say how. The AI port gains nothing: no new field or kind is stored, and a Pack and a Sent Item have no tools (ADR 0043).

## Later

- The iPhone rings a sound of one's own from its `.caf` copy, and picks and records one.

## Considered Options

- A sound file of one's own per Routine at once (rejected for now: a file has to reach every Device, by sync, Backup and Pack, and be kept and checked; the shipped set needs none of that and comes first; added by obf-1258).
- A sound of one's own as a new Ring version 2 (rejected, obf-1258: the version before reads an unknown sound as a later Ring already, and a marker to write and clear on each change adds nothing).
- A sound of one's own kept as it was picked (rejected, obf-1258: the iPhone, Android and the desktop would each have to play every format, and a file's tags and place would reach everyone in a Shared Area).
- An AAC encoder from a crate (rejected, obf-1258: the pure-Rust ones were new and unproven, and each crate's licence joins the lists the release checks).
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
- A sound of one's own is a blob of the kind `sound` (obf-1258): a Device of the version before neither asks for nor passes on its bytes, and refuses a Backup holding one as damaged, as it refuses any blob kind it does not know (ADR 0047).
