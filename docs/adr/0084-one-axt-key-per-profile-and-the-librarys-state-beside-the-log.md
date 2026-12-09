# One AXT key per Profile, and the library's state beside the log

Amends ADR 0056. Old Brain Fix exchanges records with other apps through AXT files with the AXT libraries (obf-1254, #370). The libraries came in with obf-1144 (ADR 0056); two things were left: each Device signed with its own key, so another app met the phone and the desktop as two senders, and the library kept its state in memory for one file only. Now all of a person's Devices sign with one key, the Profile's AXT key (Q4 c of 2026-12-06), and the library keeps its state in the Device's own database. Which types go and come, and how, stays as ADR 0056 says; [obf-1033](https://github.com/paxel/oldbrainfix/issues/340) maps more of them on top.

## The AXT key

The AXT key is a random Ed25519 seed of 32 bytes that belongs to the own Profile. A Device keeps it as the local setting `axt:key`, one JSON object, keys sorted and no spaces, the same bytes from both cores: `{"key":…,"profile":…}`, the seed in base64 and the id of the Profile it was made for. It counts only while that id is the own Profile's: a Device that takes another Profile over (ADR 0017) holds a key that no longer counts and takes the kept Profile's key when it comes.

- **Made.** A Device makes it the first time it writes an AXT file and holds none that counts, so Devices paired before either wrote a file never make two. A Device without an own Profile makes none and signs with its Device's key, as before; a Legacy space makes none either.
- **Travelling.** It goes only where the backup key goes (ADR 0017): as `axtKey` in the `POST /sync` body and answer of a LAN session that is not with another person's Device, automatic sync included, and in the keys file of the shared folder, sealed with the personal key, which bundles carry likewise. It never goes to another person's Device, into a Shared Area's files, a Sent Item, a Pack or an AXT file; only a Legacy copy holds it, sealed inside the Backup as that holds the Device's seed. An older build skips the field.
- **Taken.** A Device takes a sent key only for its own Profile, after the Profile was taken in: where it holds none that counts, or where the sent key's base64 sorts after the one held, so two Devices that made one apart end with the same.
- **Backups.** A Backup carries it as `axtKey` in its record of the own Profile, and restoring one takes it as a key sent by another own Device is taken, so the restored Device stays the same sender. A Legacy space never takes or makes it: a Legacy contact reads the person's Notes and does not write AXT files in their name.
- **Signing.** Every AXT file is signed with it. The desktop core hands the library the X25519 seed it derives from the AXT key as it derived it from the Device's seed before; the library does not use it for files.

A file is one of the user's own (`fromOwnDevice`, `from_own_device`) when its sender is the AXT key that counts here, or, for a file written before, one of the user's own Devices' keys as ADR 0056 says.

## The library's state

The library's state lies in the table `axt_state` of the Device's database, key and bytes, beside the log as the search index and the Pending Changes are (ADR 0022, 0048). It is the Device's own: never synced, not in a Backup, not in a Legacy copy. A Device whose state is lost, as after a restore, starts again with what its clock gives, which ADR 0056 already relied on.

Writing a file opens the library on the rows of the table read into memory and writes back what it changed, in one transaction of the database, together with whatever the app writes in the same step (`AxtState`, `axt_state.dart`, `axt/state.rs`). The desktop core reads, writes and commits in one batch; the Dart library works asynchronously, so two files written at once on the phone may each keep their own stamp, the versions still coming from the clock. So the versions a Device gives a record keep rising even when its clock is set back, and the library knows what it sent before: a record that did not change since the last file keeps its version, which a receiver takes as the same record again (AXT's `DUPLICATE`, ADR 0056's stale). Reading a file stays as ADR 0056 says: a store in memory and a key of its own, nothing kept, the sender a first contact again next time. Taking a file through the library's `apply` with the senders the user accepted, in the same transaction as the Notes it makes, is obf-1033's.

## Considered

- One AXT sender per Device, joined by AXT's device set (rejected, Q4: the libraries pinned here write no `DEVICE_ADD` chain, the newer ones join a Device only over a live connection on the local network, and another app would still have to learn each new Device).
- The Profile's first key, or a key derived from the personal key (rejected: the first key signs the first Device's entries, and a Device may hold several personal keys, so the sender would change when a lower one arrives).
- Taking the newer libraries, `axt_protocol` 0.3.0 and `axt-protocol` 0.2.0 (left for later: they add live connections and QR codes, which obf-1033 needs, and the Rust one pulls `rustls`, `rcgen` and `ring` in whatever an app uses; ADR 0056's versions cover the file transport).
- The library's state in the log, synced (rejected: it is the library's bookkeeping of one Device's files, and two Devices writing it apart would conflict on every stamp).
- Carrying the state in a Backup (rejected: the versions come from the clock and still rise without it).

## Consequences

- Another app, and another person's Old Brain Fix, meets the user as one sender, whichever Device wrote the file.
- A Note another Old Brain Fix took from a file signed with a Device's key before is from another sender for a file signed with the AXT key: the later file's records are refused for it, as ADR 0056 refuses a record of another sender under an id taken, and taking them again makes new Notes. Builds since 0.9.0 wrote such files.
- Two Devices still keep their own state: each gives a record versions from its own clock, and a receiver keeps the version of the file written last.
- The fixtures draw the AXT key from the generator's counter, carry `axtKey` where the backup key goes, and pin the key's bytes, its taking and the files signed with it in both cores. The files under `tests/axt/` are written again with `UPDATE_AXT=1`.
- No new dependency.

## Amended by obf-1033 (#340)

Taking a file of a sender the user accepted for good, and every record of a live connection with an app nearby, goes through the library's `apply` on this state, in the same transaction as the Notes, so the state now also holds the senders accepted, a copy of each record taken from them and the descriptions of their types. Reading a file still keeps nothing. See ADR 0085.
