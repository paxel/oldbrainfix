# A Pack is a file of copies

Someone built a big set of Tallies, Sessions and other Notes, and a friend asks "can you send me these?" (#164, Q453–Q474). Not to do them together, which is a Shared Area, only so the friend does not have to type them all. A Pack is that: an unencrypted `.obfpack` file (`application/vnd.oldbrainfix.pack`) holding copies of Notes picked from an Area, a Topic or a Note, handed over through any messenger. The receiver keeps the copies as their own. Nothing links them back: no update, no cancellation, no sync. Both cores write and read the same bytes (`packs.dart`, `packs.rs`, the fixture `pack`).

A Pack is no Sent Item (one Note, encrypted when the receiver's keys are known, owned by the sender, who may update or cancel it, ADR 0009), no Share to an app (a Note handed to another app as text and files) and no Import (Notes made from another app's files, ADR 0036). The terms stay apart in the code too: the Pack reuses the Sent Item's way of writing Lines, Sections and Routines, and the Profile card's signature and blocked check (ADR 0017, #144), under names of its own.

## What a Note brings

A Note brings what it is (Q455): its text, each Box in its state now as a Sent Item carries it (ADR 0035), its Sections' texts with their formats, its kind with what makes it one (a Checklist's Lines unticked, a Shopping List's Lines open with their reappear times, a Tally's fields with their units, targets, rules, hidden flags and what each multiplies, a Session's pool, counts and rule), its Routines and Reminders as their schedules, and an open Frog (Q473). It never brings a Tally's entries, ticks of Lines, check-offs of Occurrences or Frogs, its Capture Context, its Importance or its history. A Section carries no date: the copies are captured when they are added, the Sections a microsecond apart after the Note in their order. A Section made by merging a Note brings its text, not that Note's photos or recordings.

- **Photos and recordings** (Q456) are items of their own, unticked at the start, each with its size. Only files on the Device can go.
- **Photo Texts and Transcripts** (Q457) are items of their own, ticked at the start, and go without their file too. A text without its file arrives as one whose file was removed (ADR 0025): `photo:<hash>` or `audio:<hash>` null, the text beside it, so it shows and the file can never be asked for.
- **Reminders** (Q465) are unticked at the start. A ticked one keeps its day and time; one already past when it is added, a day before or today at an earlier minute, by the receiver's wall clock, is left out, so the Note arrives without that due time.
- **Notes by other people** of a Shared Area (Q466) are offered as the user's own are.
- **Areas** (Q469) give only their names and the names of the Topics the Notes are filed into. A locked Area is unlocked before its menu offers anything, as for its other actions, and a Tally a Session picks from a locked Area that is closed now stays out, as the app shows it nowhere then (`packOf` takes the closed Areas).

## The tree

"Export as Pack…" sits in the menu of an Area and of a Topic, in a Note card's ⋮ and on the Note editor's bar (Q467). The tree shows only what it was started from (Q468): from a Note, that Note; from a Topic, its Notes; from an Area, its own Notes and then its Topics with theirs, newest capture first. Under each Note lie its photos, each with its Photo Text, its recordings, each with its Transcript, its Routines and Reminders and its Frog. A Session pulls in the Tallies of its pool that lie elsewhere; they show under the Session, keep their own Area and Topic, and land in a new Area of that name (Q461). One Pack Area stands for each source Area, so a Tally of another Topic of the same Area lands in the same new Area, in a Topic of its own.

The tree is the same on both sides (Q459): the core builds it from the Pack itself (`PackTree.tree`), the exporter's from the Pack of everything the tree may offer (`packOf`), the receiver's from the file. Its items are ticked by keys that name the Pack's Notes by their place in it (`n3`, `n3.p0`, `n3.pt0`, `n3.r1`, `n3.f`), never by the sender's ids. Everything starts ticked but Reminders and files on export, everything on import; "Tick all" and "Untick all" set them all.

**The Session rule** (Q458) holds on both sides: ticking a Session ticks the Tallies of its pool; unticking a Tally takes it out of the pool of every Session in the Pack, and a Session left with none of its pool ticked is unticked too. A Session ticked by hand with no Tally of its pool ticked still stays out: the core needs at least one Tally in a pool.

**The size** (Q470) has no limit and follows the ticks: each ticked Note counts the length of its own JSON, a ticked file its base64, a ticked text its UTF-8 bytes, a Routine its JSON; the items under a Note not ticked count nothing.

## The file

The file is one JSON object, keys sorted and no spaces: `{"pack":<payload>,"sig":<signature>,"type":"oldbrainfix-pack"}`. The payload is a string, so the signature covers exactly the bytes sent: `{"areas":[{"name":…,"topics":[…]}],"notes":[…],"profile":<card>}`. A Note says its Area and Topic by their index in `areas`, a Session its pool by the indices of its Tallies in `notes`, a multiplying field the index of the field it multiplies; a Tally pulled in from outside says `"outside":true`. Files go inline as standard base64 under `bytes`, beside their `hash` and their `text`; the bytes are what the sender's store keeps, so a photo arrives as it was kept, without its metadata.

A Pack is JSON as a Sent Item and a Profile card file are, so the phone asks for a Pack first and reads it whole: unlike them it has no size limit. Every other file is read only as far as its first byte when that opens no JSON object.

**Later formats** say `format`, which this version never writes. Only an absent `format` or the whole number 1 is this version's; `2`, `"1"`, `1.5` or `null` need an update (ADR 0034), and the app says so as for a Sent Item.

## Who it is from

**"Add my Profile"** (Q462), off at the start, puts the own Profile card into the payload, `<payload>.<signature>` as a `.obfcard` holds it, picture and all, and signs the whole payload with the Device that made the card, over `oldbrainfix:pack:<payload>`. Opening checks the card as a card file's is checked (its key record, its signature, its key bound to the Profile), then the Pack's signature with that key, before reading anything else: a Pack changed after it was signed, one with a card and no signature, or a signature and no card, is no Pack. One carrying the Profile of a blocked person, or made by a Device of theirs, is not opened (Q471). Without a Profile nothing can be checked and nothing is asked: the Pack is as anybody's file is.

With a Profile the page says "From <name>" with the picture, the user's Override applied when the person is kept here, and offers "Add <name> to People" while they are not, which opens the card as a `.obfcard` would. A Pack the user made shows as one without a Profile.

**"Claim as mine"** (Q463), ticked at the start beside "Add", is only asked with a Profile. Ticked, the Notes are simply the receiver's. Unticked, each Note gets the field `packFrom` = `{"id":<Profile id>,"name":<name>}`: the "From <name>" line of its card and a badge in the Note editor, removed from the card's ⋮ or the badge, which writes the field null. It is a field of the Note, so it syncs and travels with it like any other; it shows the name the Profile has here when the person is kept, else the name the Pack carried.

Amended (Q554 (a)): `packFrom` counts only when one of the person's own Devices wrote it, read as the person's settings are (ADR 0040): the newest value their own Devices wrote (`currentByOwn`, `own_current`). What another person's Device in a Shared Area writes there is ignored, as if absent, so it can neither set, change nor hide the line. Removing it works as before, writing the field null when the own read holds one. The `pack` fixture holds such a write (`foreign.jsonl`).

## Where it lands

"Add" (Q460, Q461) writes everything in one batch, by this Device, captured now: each Area of the Pack a new private Area of its name, not locked, not shared, with default settings, its Topics new Topics in it. A name an Area has already gets a suffix the app hands in, "Health (Pack)", then "Health (Pack 2)", "(Pack 3)" and on; the Areas made in the same Add count as taken. Notes of no Area land in a new Area the app names ("From a Pack"), by the same rule. Nothing lands in an existing or a Shared Area, so nothing is Unsorted and no Nudge comes.

- Every entity gets a new id, so a help Note (ADR 0042) arrives as an ordinary Note.
- Routines (Q464) start on the day of Add by the receiver's wall clock, their times and rules as they are, so "ends after 3 times" counts from that day. A Reminder keeps its day (above). They are written, not spawned, as a Sent Item's are, and alarms follow as for any new Routine. Amended (obf-1396): a rule that takes its day from its start, weekly naming no weekday (no BYDAY), monthly or yearly naming no day (neither BYMONTHDAY nor BYDAY, with or without BYMONTH), would ring on another day from the day of Add, so such a Routine starts on the first day from the day of Add on that it fell on: 14 February stays 14 February, the 3rd the 3rd, a Tuesday a Tuesday. The core reads its old start with its rule every period, without COUNT and UNTIL, as the Schedule reads it (`_from`, `from_day`), and takes the day of the first Occurrence; a start still to come is that start, a 29 February starts on the next one, a 31st on the next month that has one, and a rule that falls on no day within the Schedule's 50 years ahead starts on the day of Add. Its rule, times, COUNT and UNTIL are written as they are, so a COUNT counts from the new start; an INTERVAL keeps the day, not the years or weeks it fell in. Every other Routine starts on the day of Add as before, and a birthday Routine of a Backup or a Legacy space on its birthday (obf-1390, ADR 0092). A Backup's Notes taken back start their Routines the same way.
- A Frog arrives open; a Checklist's Lines unticked; a Shopping List's open with their reappear times, one week when a later version's time is not known here; a Tally's fields with new ids, the multiplied ones after all of them; a Session's setup last, its pool naming the new Notes.
- Opening the same Pack twice adds the copies twice (Q453): they are copies only.

## The AI port

A Pack has no AI port tool to make or open one (ADR 0026): like an Import (ADR 0036) it is a person's own act with the system's share sheet and a file they opened, not something to set up, and the Notes it makes are read and changed through the tools Notes already have. The one new field, `packFrom`, is read there with the Note it is on and is never set or removed by the AI port. `read_note` shows it as `from` through the same read as the app (`pack_from`), so a line another person's Device wrote does not show there either.

## The desktop

The desktop core reads and writes the same bytes (`packs.rs`), and the desktop shows the same tree as a dialog (#165): "Export as Pack…" in the menu of an Area, a Topic and a card, in the Note menu and the Note dialog, "Save…" saving the file where the user says in place of the share sheet; "File ▸ Open Pack…" and a Pack dropped onto the window open one. It has no Area Locks, so no Area is closed to `packOf` there.

## Considered

- A zip with the files beside a JSON (rejected: the two cores' zip writers lay out their headers apart, as for bundles, so the file could not be the same bytes; base64 inline is a third larger).
- Encrypting the Pack (rejected, Q453: it is a file of copies for anyone the sender hands it to; a Sent Item is the encrypted way).
- The payload as a JSON object signed over its canonical form (rejected: both cores would have to re-encode a parsed object byte for byte; a string is signed as it lies in the file, as a Sent Item's item is).
- Keeping the sender's ids (rejected: a help Note's fixed id, or a Note the receiver had from a Shared Area, would mix with the copy).
- Landing in an Area of the same name (rejected, Q460: the copies could no longer be told from the receiver's own, nor deleted with their Area).
- One new Area for each Tally pulled in from another Topic of the same Area (rejected: the Tally belongs to that Area; a second "Health (Pack 2)" beside "Health (Pack)" would split what was one).
- Dating the copies and their Sections as the sender's (rejected, Q455: the dates are Capture Context).
- Bringing a merged Note's files with its Section (rejected for now: the tree offers the Note's own files; the merged text arrives).

## Consequences

- The `pack` fixture holds a Health with every kind, a Session picking a Tally of another Area, Routines ending after three times, a yearly one that keeps its 14 February (obf-1396), a Reminder to come and one past, an open and an eaten Frog, a photo and a recording with their texts; the tree with its keys, kinds, sizes and ticks; a Pack as the tree starts with both files, one of everything signed with Ada's Profile, each added by Ben, claimed and not, beside a Health of his own; and a changed Pack, one of a later format and one from a person blocked, all refused. Both cores write the same files and the same logs, byte for byte.
- A Pack can be large: photos travel in it base64. The tree says the size before anything is written.

## Sets and Check fields (#264)

Amended by #264 (ADR 0028): a Tally's field carries `"check":true` when it is a Check field, and the Note its Tally's `"bar"` when it is not a day and `"sets":true` when it counts in sets; an unknown bar is no Pack. What a field multiplied still travels as before, so a former multiplier Tally arrives counting in sets.

## A Backup's Notes (#285)

Amended by #285 (Q682 (a), ADR 0016): a Backup opened to take Notes back from it shows the same tree, made by the same core from the Pack of what the Backup's Device held (`packOfEverything`, `pack_of_everything`): every Note but those merged into another, each where it was filed, the Areas in the person's own order as `packOfAll` lists them, then the Notes filed into no Area, newest capture first; the Notes that lay in its trash among them, filed where they were, the core saying which (`trashed`). Their kinds, photos with Photo Texts, recordings with Transcripts, Routines, Reminders and Frogs are a Pack's; a file's size is the Pack's, in base64, while the file itself keeps its size beside it.

Nothing of a Note starts ticked, but everything under each does (`backupTicks`, `backup_ticks`), so a Note ticked comes back whole, files included; the Session rule holds as everywhere. "Add" is a Pack's "Add", claimed and without a Profile, so no "From …" badge: new private Areas named after the Backup's, with the suffix the app hands in where the name is taken ("Health (Backup)"), the Notes of no Area in a new Area of the app's name, Routines starting on the day of "Add", a Reminder already past left out, every entity under a new id. A Note that lay in the trash arrives out of it. A Backup's Notes have no AI port tool either: opening one is a person's own act with their own file and their own key, as a Pack's.

A locked Area closed on this Device keeps its Notes out of the tree, as it keeps them out of a Pack exported and of the Notes sent with feedback: `openBackupNotes` and `backup::open_notes` take the closed Areas (`closed`), as `packOf` and `packOfAll` do, and the Pack holds none of their Notes and Topics, in the trash or not, nor a Tally of theirs a Session picks. The Area Locks are this Device's settings and no Backup carries them (ADR 0016), so the lock is the one here: an Area of the Backup that is an Area here under the same id, locked and not open now, stays out; one that is no Area here, deleted since or another person's, has no lock here and shows. The core says which closed Areas held Notes (`leftOut`, `left_out`); the phone says that their Notes are left out and offers to unlock them, the PIN or biometrics as for opening a locked Area, and reads the Backup again with their Notes. They are open on that page only: elsewhere the Areas stay closed, as nothing closes them again on the way back to the Agenda. The desktop has no Area Locks and hands in none.

### Considered (#285)

- Only the Notes outside the trash, as Feedback's Pack of everything (rejected: the trash keeps a Note 30 days and the folder the last four weekly Backups, so a Note purged from the trash mostly lies in the trash of every Backup still kept).
- Everything ticked at the start, as when a Pack is opened (rejected: a Backup holds the whole log; "Add" would copy all of it beside itself).
- Showing a closed locked Area's Notes, since a Backup is opened with the passphrase or the recovery key anyway (rejected: the Area stays closed even while the app is open, and whoever holds the phone unlocked may know the passphrase without the PIN).
- Leaving the Notes of a locked Area out by the lock the Backup's Device had (rejected: no Backup carries the Area Locks, and the lock that counts is the one on the Device the person holds now).

### Consequences (#285)

- The `backup-notes` fixture holds a Backup with every kind of Note, a photo and a recording longer than a chunk, a Note in the trash and one of no Area; its tree, the tree with its Health closed, the ticks at the start, the Notes added back into the log of the Device that made it, their files read from the Backup, and its refusals. Both cores read the same trees and write the same entries, byte for byte.
- Unlocking on the page reads the whole file again, as long as opening took, and the ticks start over.

## The Ring (obf-1259)

Amended by obf-1259 (#305, Q699, ADR 0086): a Routine or Reminder brings its Ring, its sound, Re-nag interval and Escalation, beside its schedule, so the pills ring at the receiver's as the sender set them up. Each Routine of a Note is a `PackRoutine` in both cores, its schedule and its Ring, a `RingCopy` that the Sent Item uses too (`routines.dart`, `routines.rs`).

- **In the file.** The Routine says `ring`, before `rule`, keys sorted: `escalation` and `renag` whole numbers from 1, `sound` a shipped name or `own:<hash>`, and with that `own`, `{"bytes":…,"ms":…,"name":…}`, the bytes base64 as a photo's. A part the Ring does not have is not written, and a Routine without any writes no `ring`, so every Pack without a Ring is the same bytes as before (the fixture `pack` did not change).
- **The version marker.** The Ring says `v` for its version (ADR 0034), 1 when absent and never written. A `v` other than the whole number 1, or a sound that is none of the shipped and no well-formed `own:`, is a Ring of a later version: the Routine is added without any of it, and rings with the Device's sound, Re-nag and Escalation, as a Device of the version before reads a later Ring. The Pack's own `format` stays 1: a version before this one reads the Routine and leaves the `ring` it does not know, so its Routines ring as that Device rings, which is how ADR 0086 has an unknown Ring ring anyway, and refusing the whole Pack for it would be worse.
- **A damaged Ring is no Pack.** A Pack is anybody's file, so the Ring is checked as `setOwnSound` checks a sound picked here: a Re-nag or Escalation that is no whole number from 1, a sound that is no string, `own` without bytes or beside another sound, bytes over 4 MiB, no ISO media file or not of the hash `sound` names, or a length of 30 seconds or more make the file no Pack, in both cores alike.
- **A sound of one's own** goes only with its bytes (Q456: only files on the Device can go): a Routine whose sound's bytes are not here goes without its sound, with its Re-nag and Escalation. It is no item of the tree of its own: it goes when its Routine is ticked, and the Routine's size counts the base64 of its bytes. A Ring of a later version here goes as it rings here: its Re-nag and Escalation. The Pack's writer reads the bytes as it reads the photos (`PackWrite`, `blobs` with the sounds).
- **Add** writes the Ring after the schedule, as the Routine's fields, the bytes kept as the blob `sound` first, then the field `sound:<hash>` with the name and length, `sound`, `renag` and `escalation`. A Backup's Notes taken back bring the Ring the same way, the sound's bytes read from the Backup with the other files.
- **Proof.** The fixture `pack-ring` holds a Pack with a shipped sound, a sound of one's own, a Reminder's Re-nag and a sound whose bytes are missing; its tree and sizes, Ben's Add and the Rings he reads, a Ring of a later version added without it, and a damaged one refused. Both cores write and read the same bytes and entries.

## Accounts and the Relation holds (obf-1363)

Amended by obf-1363 (#699, ADR 0092): a bank account a Person holds travels with the Pack, as a Login does under `login` (ADR 0064).

- **An Account** says `account` in its Note, before `area`: `{"bic":…,"currency":…,"holder":…,"iban":…}`, keys sorted, each left out where it has none, `{}` with none of them, so the Note is told an Account by `account` being there and every other Note's bytes stay as they were, as does every Pack without an Account or a Relation `oldbrainfix.holds`. Never Mine, the card, the Transactions, the balance, the payee rules or the categories. The details are no secret to ask about; a Note that does not travel takes them with it. An `account` that is no object of such texts, or beside `login`, a list's Lines, a Tally's fields or a Session, makes the file no Pack. "Add" writes it after the Note's files and a Login's fields, as "Add bank account…" makes one: not Mine, not spawned.
- **The Relation holds** goes as the payload's `relations`, after `profile`: `[{"from":0,"kind":"oldbrainfix.holds","to":1}]`, indices into `notes`, by `from` then `to`, each once, written only while there is one. No other kind goes (ADR 0072). It goes only with both of its Notes ticked, renumbered as a Session's pool is; an entry of another kind is skipped, one of `oldbrainfix.holds` naming no Note of the Pack, or one Note twice, makes the file no Pack. "Add" relates the new Notes after the Sessions' pools.
- **The size** of a Note counts its `account` with its JSON; the Relations count nothing, as the Areas do not.
- **The format** stays 1: a version before reads both keys as unknown, skips them and adds the Notes as Plain Notes. The fixture `pack-accounts` holds such a Pack, Ben's Add of it and an Add without the Person.

## Accounts taken back whole (obf-1383)

Amended by obf-1383 (#719, ADR 0092): a Backup's Notes taken back (#285) and a Legacy space's Area taken over (ADR 0066) bring an Account back whole, though they are added as a Pack is. Its Note in the Pack read from the Backup or the space holds, beside `account`, what no Pack's file holds (`PackNote.whole`, `AccountWhole`): whether it is Mine, its card and its Transactions not removed, and since obf-1391 its removed Transactions and its import columns too (ADR 0092). "Add" writes Mine as it was from the person's own Backup and not Mine from a Legacy space, the card after the bank details, then the Transactions as new ones of the new Account, dated when each was first written. The Pack's writer never writes it and its reader never reads it: a Pack's file stays as above, and no file can make an Account Mine or give it a card or Transactions. The tree, the ticks and the sizes stay as they are; the card and the Transactions go with their Account's Note.

## Persons taken back whole (obf-1382)

Amended by obf-1382 (#718, ADR 0092): a Backup's Notes taken back (#285) and a Legacy space's Area taken over (ADR 0066) bring a Person back as a Person with its fields, though they are added as a Pack is. Its Note in the Pack read from the Backup or the space holds, beside its text and files, what no Pack's file holds (`PackNote.person`, `PersonWhole`): every `person:*` field that holds a value, as it lies there. "Add" writes, after an Account's fields, the kind of a new making and each field as it was, not spawned, the picture only where the new Note holds its photo. The Pack's writer never writes it and its reader never reads it: a Pack's file still carries a Person as a Plain Note of its text, and no file makes a Note a Person. `PackNote.kind` says Person for such a Note; the ticks and the sizes stay as they are. An Account a Pack brings with the Note of its holder names that Note on its card whatever its kind, so "Held by Anna Weber" shows on the receiver's copy too.
