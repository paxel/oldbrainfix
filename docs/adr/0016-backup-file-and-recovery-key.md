# Backup files: one backup key per Profile, wrapped by the passphrase, shown as the recovery key

A Backup (ADR 0010) is a `.obfbackup` file: one plain header line, then the payload sealed in chunks. Setting Backups up makes a random 256-bit backup key; the Recovery Sheet shows it as the recovery key, 52 Crockford base32 characters in groups of four (the key's 256 bits and 4 check bits from its SHA-256, so a typo is told apart from a wrong key), and as a QR of the same text. The passphrase, without the blanks around it, derives a key with Argon2id (m = 64 MiB, t = 3, p = 1, a random 16-byte salt; `cryptography`'s pure-Dart Argon2id and RustCrypto's `argon2` give the same bytes) that seals the backup key once (`pass`, bound to `oldbrainfix:backup-pass`). The Device keeps the backup key and that sealed copy as local settings, never the passphrase, so a scheduled Backup needs nobody to type anything, and the Recovery Sheet can be shown again at any time. The key belongs to the person's Profile (ADR 0017), not to the Device: one passphrase, one recovery key and one Recovery Sheet for all of a person's Devices, each of which writes Backup files of its own with it (#49, below).

Every file gets a random content key, sealed with the backup key (`key`, bound to `oldbrainfix:backup-key`). The header, keys sorted and no spaces in both cores, says `{"chunk":65536,"created":…,"format":1,"kdf":{"m":…,"p":…,"salt":…,"t":…},"key":…,"pass":…,"type":"oldbrainfix-backup"}`; restoring with the passphrase goes passphrase → backup key → content key, with the recovery key it starts at the backup key. The payload is cut into chunks of `chunk` bytes, each sealed with the content key (XChaCha20-Poly1305 as ADR 0012) bound to `oldbrainfix:backup:<SHA-256 of the header line>:<index>`, the last one, shorter than the others and empty when the payload ends on a chunk, with `:last` added: a changed header, a chunk moved, dropped or cut off, and a changed byte anywhere all fail.

The payload is a run of JSON lines, keys sorted: `about` (the format, the Device id and its signing seed), the own Profile as it goes to one's own Devices with the backup key's version (`{"backupVersion":n,"profile":…}`, ADR 0017), the playback speed chosen on the Device (`{"playbackSpeed":"1.5"}`, #86, below), the Device settings carried (`{"settings":{…}}`, obf-1098, below), every `entry` of the log as the folder writes it, in log order, every `moment` with its place in that order instead of its local `seq`, the Area `key`s, the `pinned` keys of other Devices, and every `blob` the log names as `{"blob":"photo/<hash>","size":n}` followed by its n raw bytes. Nothing is ever whole in memory but one blob; a record of a kind not known yet is skipped.

A Backup is restored only into an empty log, on the first start: on the phone before the Starter Set, on the desktop in a view of its own until it is answered once. The Device keeps the new identity it was installed with: a restored Device with the old one would write under the same device id and counters as the old Device if that still runs, and every Device would keep only one of each pair for good. It takes in the entries, Moments, blobs, Area keys and pinned keys, pins the old Device's key as verified, takes the Profile back, and keeps the backup key with its sealed copy and version, so the Recovery Sheet stays good. In every Shared Area where the old Device held a role, it signs, once and as the old Device, the same role for the new one, dated after every grant there, as a Device hands its role to one of its own group (ADR 0013); a lone Manager would otherwise lose the Area. Of the Device settings (ADR 0008) those that make sense on a new Device come along (#86 and obf-1098, below); the App Lock and its PIN, the Area Locks, the paired Devices, the shared folder and the Backup folder stay behind: the new Device asks for its PIN anew, pairs again and picks its folders anew. Amended by obf-1169 (below): a Backup from a folder brings them back, and the new Device takes the old one's place with its paired Devices as its successor.

Backups go into a folder the user picks (a document tree on the phone, a directory on the desktop) as `oldbrainfix-<UTC time>-<first 8 digits of the device id>.obfbackup`, by hand or weekly by default, from the background work that also syncs; the last four of this Device are kept, those of other Devices in the same folder are left alone.

## Considered Options

- Restoring the old identity (rejected: two Devices writing under one id lose entries for good; the old phone may still be in a drawer, switched on).
- A new content key wrapped twice per file, by the passphrase and by the recovery key (rejected: a scheduled Backup would need the passphrase, or a key it unlocks kept on the Device, which comes to the same as keeping the backup key).
- The Device name in the plain header (rejected: the file may lie in a cloud folder, and with #41 at Google).
- Android Keystore for the backup key (rejected for now: the Area keys and the signing seed lie in the same database unwrapped; whoever reads it reads everything a Backup holds anyway).

## Consequences

- One Recovery Sheet per person; every Device of the person holds the backup key (below), so whoever reaches one of them reads the Backups of all of them.
- A changed passphrase would still open the Backups made before; changing it is left out for now.
- Sent Items sent before the restore can no longer be updated or cancelled; sending the Note again sends a new one (ADR 0015). Files encrypted to the old Device's X25519 key, updates and cancellations included, do not open on the new one until their senders met its key record in a sync.
- The other people of a Shared Area take the new Device's entries once they met it, or a Device of its group, in a sync (ADR 0013).
- The one role entry the restored Device signs as the old one collides with the old Device's next entry if that Device still runs; restoring is meant for a Device that is gone.
- Restoring writes the blobs before the log is committed: a file found damaged half-way leaves blobs nobody refers to, never a half log.

## Google's copy (#41)

On Android the app's backup agent (`AutoBackup.kt`) takes part in Auto Backup (`fullBackupOnly`) and backs up nothing until the user opts in on the Backups page, a Device setting (`backup:auto`, ADR 0008) mirrored to a flag the agent reads without Flutter. Opted in, the weekly Backup, or one written by hand, also goes into the app's own `files/google-backup/`, with nothing else kept there, and the agent hands Google that one file and nothing else, never the database; with it on, no folder is needed for weekly Backups. A file larger than the quota Google takes (25 MiB) is left out and the page says so. Restoring takes back only a Backup file into that directory. On the first start of a new phone, a Backup found there opens at once, asking for the passphrase or the recovery key; it is removed once restored, kept when the user starts without it. The opt-in does not come back with it.

### Considered Options (#41)

- The opt-in kept only as a file the agent looks for (rejected: the agent must not need Flutter, and a Backup file restored from Google must not count as opting in on the new phone).

### Consequences (#41)

- Google's copy is at most a week old, and only the newest one: Android keeps no history of it.
- A Backup larger than 25 MiB, photos and recordings counting, never reaches Google.

## One backup key per Profile (#49)

#40 and #41 made one backup key per Device and had each Device send its own to the Devices of its group, which kept it under the sender's id and showed it, after their own unlock, as that Device's recovery key. No release shipped that; it is replaced, without a migration, by one backup key per Profile (ADR 0017).

A Device sends the backup key where it sends the own Profile, and only there: as `backupKey` in the `POST /sync` body and the answer of a LAN session that is not with another person's Device, automatic sync included, and in its keys file in the shared folder, sealed with the personal key only, which bundles carry likewise; never in plain text, never to a Device paired by invite, nor while inviting or invited (ADR 0013). It is one JSON object, keys sorted: `{"key":…,"pass":{"m":…,"p":…,"salt":…,"sealed":…,"t":…},"profile":…,"version":n}`, the key in base64, its copy sealed by the passphrase, the Profile id it belongs to and its version. The sealed copy goes along so the receiver's Backup files open with the passphrase as well as with the recovery key. The receiver takes the Profile first, then the key: only one made for its own Profile as it stands after that take, and only one newer than its own, by a higher version, or at the same version by the larger key in base64, so Devices that set Backups up apart end with the same key. It keeps it as its own (`backup:key`, `backup:pass`, `backup:version`), and is then set up for Backups as if the user had set them up there; the Backups page shows the same Recovery Sheet. Setting Backups up makes version 1, setting them up again one more.

Pairing two Devices that each set up Backups before: the kept Profile's key wins. A Device that takes another Profile over ("Which one is you?", or its own still had the defaults, ADR 0017) sets the version of the key it held to 0. Any key the kept Profile has then replaces it on the next sync; when the kept Profile has none, the yielded key, still better than none, goes to the other Devices. While "Which one is you?" waits, no key moves, as the two Devices hold different Profiles.

A Backup carries the Profile as above. Restoring one takes the Profile back whole: record, signature, first key, binding, aliases and whether the user chose name and picture; a Profile the new Device made at its first start is replaced. The new Device's own key joins the binding, signed by the old Device's key, whose seed the Backup carries, as the Device hands its roles on (ADR 0013); without that, every change the new Device made to the Profile would be refused by the user's other Devices. The short code stays, as the first key does. The backup key keeps its version.

### Considered Options (#49)

- The key inside the Profile record or its signed parts (rejected: the Profile goes to other people from #50 on; the key must never).
- The newest key by clock time (rejected: two Devices' clocks need not agree; a version counted up and the bytes as the tie-break give the same answer everywhere).
- Dropping the key of a Device that takes another Profile over (rejected: when the kept Profile has no Backups, that Device's would stop without a word).
- Only the key, without the passphrase's sealed copy (rejected: the receiver's files would open with the recovery key only).

### Consequences (#49)

- A Device whose key gave way writes its next Backups with the kept key. Its older files, the last four of them until they are replaced, still open only with its own former passphrase or Recovery Sheet; that sheet opens nothing newer. Google's copy follows with the next Backup.
- The restored Device's key is bound to the Profile even when the old Device still runs.
- A Device that was not bound to the Profile when its Backup was written cannot bind the new one; the user's other Devices bind it when they next sync with it, as with any Device of their own.

## The playback speed (#86)

The playback speed of voice recordings (#78) is a Device setting of both cores (`playbackSpeed`, one of 0.5, 0.75, 1, 1.5 and 2), kept as text as the phone and the desktop have kept it since 0.1.1 ("1.0", "1.5"), so a speed chosen before carries over without a step. It was the first Device setting a Backup carried (the others followed with obf-1098, below): a speed chosen here is written as its own record after the Profile, `{"playbackSpeed":"1.5"}`, the speed as text since the cores need not write fractions alike (ADR 0019); none is written while none is chosen. Restoring takes it only when it is text and one of the speeds offered; anything else is passed over and the new Device plays at normal speed. A version that does not know the record skips it as a record of a later kind, so the Backup format stays 1.

### Considered Options (#86)

- A general record of settings, a map of keys and values (rejected for the speed alone: restoring it would need a list of the keys it may set, so that a crafted file cannot plant a signing seed, a PIN or the backup key; one record per setting carried says what it may set by its name). Amended by obf-1098: with every setting that makes sense on a new Device to carry, one record with that list, the same in both cores, is the plainer way; the speed keeps its own record so that versions before keep reading it.
- The speed as a JSON number (rejected: the two cores would have to write each fraction alike for the file to stay the same byte for byte).
- Carrying every Device setting (rejected: alerts, Quiet Hours, locks and folders belong to the Device the user sets up, as above; the playback speed is a habit of the person listening). Amended by obf-1098: it became the decision, but for the settings bound to the old Device, below.

### Consequences (#86)

- A Backup made before #86 restores at normal speed.

## The Device's settings (obf-1098)

Amended by obf-1098: after restoring a Backup on a reinstalled phone, none of the settings came back and every one had to be set again by hand. A Backup now carries every Device setting that makes sense on a new Device, in one record after the Profile and the playback speed, `{"settings":{…}}`, keys sorted, each value as text as the setting keeps it; none is written while none is held. A version that does not know the record skips it as a record of a later kind, so the Backup format stays 1, and a Backup without it restores as before.

Both cores keep the same list of the settings carried, each with the values a Device offers for it and the apps that have it (`backup_settings.dart`, `backup_settings.rs`): the theme, the text size and "Fat fingers" ("Bigger text and icons"), the Re-nag interval and the Nudge's repeat (whole minutes from 1 to 1440, as a value set elsewhere stays offered beside the choices), Quiet Hours and whether they are on, from when all-day items remind, whether the Agenda hides what is checked, whether Streaks show, the quick note's Nudge buttons, the units of Tallies, how Shopping Lists showed on the Agenda before each list had its own choice, "Show tips", the pause after which a recording ends, the speech model chosen, the alerts switch ("Notifications on this computer", on the phone "Notifications on this phone" since obf-1261) and the phone's two-row editor. Writing puts in each one held with a value offered; restoring takes each one the restoring app has, written as text with a value offered, and passes over everything else: a key not on the list, a value not offered or not text, and a setting only the other app has, so a phone's Backup restored on the desktop brings what both have. A crafted file can set nothing but these settings to one of their values. The playback speed keeps its own record (#86). Simple or Advanced and the other settings of the person lie in the log (ADR 0040) and come back with it.

The Backup carries which speech model was chosen and whether it was downloaded or taken from a file (`speechModel`, `base:download`, ADR 0007), never the model's file. The app keeps that choice once a model is checked and in use. Restoring makes it an offer (`speechModelOffer`), not the model in use: on the first start after the restore, the app offers to download exactly that model with one tap, or to pick the file again when it was taken from one, and forgets the offer once the user took it or turned it down. An offer not yet answered goes into the next Backup as the model chosen.

Not carried, and asked for again: the App Lock with its PIN, biometrics and relock time, and the Area Locks, as a PIN set on one Device should not open another; the paired Devices, the shared folder and the Backup folder, and the opt-in to Google's copy (#41), as above; the alarm sound and the calendars picked for the Agenda, which only the old Device names so; the Capture Context switches, which need a permission granted on the Device; the AI with its provider, keys, its main switch and the questions the user allowed (#267, #334), as switching it on sends Notes away and is done knowingly; the desktop's autostart and capture key chord, which belong to the computer's login and keyboard; the window's geometry and the folds of views; and what a Device only notes for itself, such as the Spotlights seen, the last Shopping List, the places filed into last and the steps done once.

### Considered Options (obf-1098)

- One record per setting, as the playback speed (rejected: some twenty records, and a list of keys in the reader all the same).
- Restoring the speech model as the model in use (rejected: its file is not there; the Device would say it can transcribe and could not).
- Downloading the model on the first start without asking (rejected: it is 148 MB or more, perhaps over a metered connection; one tap is little).
- Carrying the AI's switch and provider without the keys (rejected: a local provider needs no key, and Notes would go to it again without the user choosing so on the new Device).

### Consequences (obf-1098)

- A Backup made before obf-1098 restores as before: the playback speed alone comes back.
- A setting a later version adds is carried only once both cores list it; until then it stays behind.
- The speech model comes back only on a Device whose app keeps the choice; until then nothing is offered.

## Taking Notes back from a Backup (#285)

Amended by #285 (Q682 (a)): a Backup also opens without being restored, into a log that holds anything, so a Note deleted for good or yesterday's version of a list can come back without wiping the app. "Open a Backup…" on the Backups page asks for the passphrase or the recovery key as restoring does and shows the Backup's Notes as a Pack's tree (ADR 0043); the ticked ones come in as copies, as a Pack's do, and the log is not touched otherwise.

Opening reads the file with the same reader as restoring (`openBackupNotes`, `backup::open_notes`), so it refuses the same files: no Backup, a later format in the header or the first record, a wrong passphrase or recovery key, and a damaged one, changed, moved or cut off anywhere; a blob whose bytes are not its hash is damaged too. Only "the log is not empty" does not apply. The entries go into a store in memory of their own, never written anywhere, that is the Device the Backup was made on: its signing key from the `about` record, the own Profile as the Backup carries it and the keys it pinned. What that Device read as the person's own (their settings, such as the order of the Areas, ADR 0040) and what the roles of the Shared Areas allowed (ADR 0013) read the same there, and what another person's Device wrote counts as little as it did. That store signs nothing, hands on no role and is closed once the tree is made; the Area keys, the Moments, the backup key, the playback speed and the settings record are read and checked, and nothing more. The Device opening it keeps its identity, its keys, its Profile and its settings as they were. Its Area Locks count, as the Backup carries none: the Notes of an Area locked and closed on it stay out of the tree until it is unlocked (ADR 0043).

Blobs are read one at a time, as restoring reads them: on opening, each is checked against its hash and only its size kept for the tree. "Add" (`addBackupNotes`, `backup::add_notes`) reads the file a second time and keeps only the photos and recordings ticked, each checked against its hash again, before the log names them; a header line other than the one opened, or a chunk that no longer opens, is a damaged file, and nothing goes into the log. The file has to stay where it was until then.

### Considered Options (#285)

- Restoring the Backup into a second store on disk (rejected: decrypted copies of everything, files included, would lie beside the app's own until removed, also after a crash).
- Keeping where each blob lies in the file and reading it alone on "Add" (rejected for now: a second, seeking reader in both cores; the second pass costs time, never memory).
- A store of a fresh identity for reading (rejected: the person's settings and everything read by their own Devices would read as another person's, and the Areas would come in another order than the app showed them).
- Taking the Notes back under their own ids, into their own Areas (rejected: the Note may still be in the log, perhaps changed since, and a Shared Area's Notes belong to its members; copies in new Areas, as a Pack's, mix with nothing).

### Consequences (#285)

- "Add" takes as long as opening did: the whole file is opened a second time.
- What comes back is a copy, as from a Pack: without its Tally entries, ticks, check-offs, Capture Context or history. The Note it was copied from stays where it is, if it is still there.
- As for restoring, only the passphrase or the recovery key a Backup was written with opens it; one written before the Device's key gave way (#49) opens with that key's.

## Amended by obf-1169 (#491)

"The backup does not back up the config, the syncs. Everyone expects a backup to completely put the phone in the old state." A Backup restored from a file the user picked now restores the Device completely: the log and the settings as before, and the App Lock with its PIN, the Area Locks, the shared folder, the Backup folder and the paired Devices (Q4). Google's copy (#41) is not part of it and restores as before. Both apps alike (Q11).

**The payload.** One record after the settings record, `{"local":{"app":…,"settings":{…}}}`, keys sorted, each value as the Device keeps it, written only while it holds any of them; `app` is `phone` or `desktop`. Both cores keep the same list (`backup_local.dart`, `backup_local.rs`), and each value is checked before it is written and again before it is taken:

- the locks: `appLock`, `lockPin` (the PIN's PBKDF2 hash as the phone keeps it, `pbkdf2-sha256$<rounds>$<salt>$<hash>`, rounds 1 to 1 000 000, never the PIN), `lockBiometrics`, `relockMinutes` (0 to 1440) and the Area Locks `lockedAreas` and `lockedAreasFull` (Area ids joined by commas);
- the folders: `folder` (the shared folder) and `backup:folder` (a path or URI of one line, at most 4096 characters), `backup:weekly` (`off`), and the paired host's port `lan:port` (1 to 65535);
- the paired Devices: `paired:<id>` (the record as it is kept, keys sorted, its id the key's and its fingerprint empty or whole), with `autosync:<id>` (`off`) and `address:<id>` (an address by hand that `HandAddress.parse` takes) only beside a pairing taken.

Restoring takes the pairings in both apps; the locks only on the phone, the desktop has none; the folders and the port only from a Backup of the same app, as a phone keeps a tree URI and the desktop a path; the App Lock only with a PIN taken. Anything else is passed over: a key not on the list, a value not offered, so a crafted file plants no signing seed, no backup key and no certificate. Never carried: the TLS certificate and its key (ADR 0003), the old Device's identity beyond what `about` carries already, what the old Device was last told another one holds (`held:`), how far it read the shared folder (`folderRead:`, `folder:last`): the restored log may be older than those marks, and the folder and the bundles would skip what it lacks. A version before obf-1169 skips the record as one of a later kind, so the format stays 1; a Backup before it restores as before. Opening a Backup to take Notes back (#285) reads the record and takes none of it; the Area Locks of the Device opening it count, as before. The pinned keys already came back with the Backup, so the paired Devices' keys are pinned as they were, verified ones as verified.

**The successor (Q9).** The restored Device keeps its new identity; the old device id is never taken back, for ADR 0016's reason. With any pairing taken, the restore makes the Device's certificate and signs, as the old Device whose seed the Backup carries, once, the statement that it succeeds it, kept as the local setting `successor` (never in a Backup, never synced): `{"fingerprint":…,"key":…,"old":…,"sig":…}`, keys sorted, the successor's key record (`key`, with its X25519 key), the fingerprint of the certificate it hosts with, the old device id, and the old Device's signature over `["successor",<old id>,<new id>,<new public key in base64>,<fingerprint>]` (`successor.dart`, `successor.rs`, fixture `successor/expected.json`). It travels two ways, both over the paired connection (ADR 0003):

- **As the joiner**, the restored Device sends it base64 in `x-oldbrainfix-successor` on every request of an automatic sync and of the phone's questions, beside the device id, the nonce and the proof. A paired host that does not know the device id named takes it before it checks the proof (`pairedJoiner`, `paired_joiner`).
- **As the host**, it answers `GET /successor` with the statement, to a request that carries a nonce from `/challenge` and nothing else, 404 when it has none. A joiner whose pinned certificate is not the one shown (`wrongHost`) asks for it on a connection of its own that sends nothing but the nonce, no device id and no proof, since the certificate is not known yet; it takes the statement only when it names the very certificate shown and the Device paired, then syncs again with the successor's certificate pinned. The desktop advertises its paired host also under the old Device's id while it keeps a statement, so a phone that looks for the old Device by mDNS finds it on a new address too; the phone, which joins its paired Devices on its own, needs none.

A Device takes a statement only when the old Device is paired with it, its key pinned as verified signed it, and neither Device named is this one. It then pairs the successor in the old one's place: the same name, address, address by hand, switch for automatic sync and whether it is another person's Device (paired by invite, ADR 0013), the fingerprint from the statement; it pins the successor's key as verified and forgets the old pairing; the old key stays pinned. So the restored Device's automatic sync with each pairing goes through without a code.

**The old Device writing again.** Its key stays pinned everywhere, so what it writes is checked against it and nothing of it is lost: its entries land through the shared folder, through a bundle, or through any Device it still syncs with, and show as a second Device's. Its pairings passed to the successor: a Device that took the statement declines it as a paired joiner, and it pairs again by code to sync over the network. The one role entry the restore signs as the old Device stays the only collision (above); the statement is no entry of the log, which would make a second one.

**The phone's folders (Q10).** Android does not bring back the folder grants of a restored app. A restore that brought a folder back ends with one step: "Choose the folders" opens the system's folder picker at the shared folder (`EXTRA_INITIAL_URI`, the tree's own document, Android 8 and later), then at the Backup folder when it is another; each one chosen is kept, each one backed out of is forgotten, as is each one after "Later" or Back, and chosen anew on its page. The desktop needs no step: its folders are paths.

**A Device of 0.10.0** reads a new Backup as before, the record skipped. As a host it ignores the header: the restored Device is declined until that Device is updated, or paired again by code. As a joiner it does not ask for a statement: a restored host with a new certificate stays `wrongHost` there.

### Considered Options (obf-1169)

- Carrying the TLS certificate and its key, so the paired Devices find the old certificate (rejected: no more of the old Device's identity than ADR 0016 carries; a statement signed by the old key binds the new certificate as firmly).
- Taking the old device id back (rejected, ADR 0016: two Devices writing under one id lose entries for good).
- The statement as a signed entry of the log, so Devices met later learn it (rejected: a second entry signed as the old Device collides with that Device's next one; only paired Devices need it, and they hear it on the paired connection).
- Keeping the old pairing beside the successor's (rejected: the old Device would be tried at every sync, and "in its place" means it is replaced).
- Keeping a folder not chosen again (rejected: the phone would show a folder it cannot reach and fail at every sync).
- Restoring Google's copy completely as well (rejected for now: out of scope of #491).

### Consequences (obf-1169)

- A paired Device takes the successor once it meets it on the network, whichever of the two joins. On the phone that is the restored Device's next background sync.
- A restore of a restored Device is not followed as a chain: a Device that never took the first successor does not take the second.
- A statement once made is kept: a Device that took it already ignores it.
- The old Device's Area Locks and App Lock come back with the same PIN, so a PIN set on one Device now opens its successor.

## Amended by obf-1201 (#525)

A Device with Legacy Contacts seals each Backup it writes once more into its Legacy copy, for those contacts' Legacy Sheets and Devices (ADR 0066). The Backup file, its key, the passphrase and the Recovery Sheet stay as they are: none of them opens a Legacy copy, and no Legacy Sheet opens a Backup.

## Amended by obf-1258

A Backup carries a Routine's sound of one's own as a blob of the kind `sound`, beside photos, recordings and files, sealed and restored alike (ADR 0086). A version before refuses such a Backup as damaged, as it refused the first Backups holding files (ADR 0047).
