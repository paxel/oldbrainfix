# A Profile goes as an AXT record, and two phones exchange theirs nearby

Amends ADR 0017 and 0085. A Profile card went as an `.obfcard` file through a messenger, or as a QR code without its picture that the other person scanned and then had to answer with their own (ADR 0017). In person that is two scans and no pictures; and the QR grows with the name and the Devices, which a long name pushes past what a phone camera reads well (obf-1330). With AXT in both cores (ADR 0056, 0084, 0085), a Profile becomes an AXT record: one file format for everything Old Brain Fix sends from afar, and a live connection nearby that carries both Profiles, pictures included, in one step (obf-1332, #663).

## The type

`oldbrainfix.v1.ProfileCard`, version 1, Old Brain Fix's own type, with one field `card`: the bytes of a Profile card as a card file holds it, `<payload>.<signature>` in ASCII (ADR 0017), the own record picture and all, re-signed by the Device that makes the card. Its label is "Old Brain Fix Profile" (German "Old-Brain-Fix-Profil"), its help says to open it in Old Brain Fix. `card` is bytes, so an app that shows the fields of a type it does not know, an older Old Brain Fix among them (ADR 0085), shows the label and help and leaves the card out. The description is the same text in both cores (`axtProfileCardDescription` in `axt_types.dart`, `axt::profile::DESCRIPTION`); the fixture `cards/axt-profile.json` pins its fingerprint and the record's bytes.

It is not mapped onto AXT's `Person`: a Person becomes a Note (ADR 0085), and a Profile is no Note. The AXT signature proves nothing of the Profile: every card that comes goes through the card reader (`openProfileCardText`, `open_profile_card_text`) with all its checks and refusals, the signature of the Device, the key its Profile binds, a copied id, one's own card and a blocked person's (ADR 0017). The reader of a record's card is not cut at the 16 KiB of a pasted text but at the 1 MiB of a card file.

The record's id is the Profile's id as a `ProfileCard` (`axtRecordId`, `record_id`). It is never in the main manifest (`axtManifest`, `manifest`) or among the types a file of Notes carries: those of the `axt` fixtures keep their bytes.

## The file

"Send my Profile" writes an AXT file of one `ProfileCard` record holding the card `profileCardText(back:)` (`profile_card_text_with`) makes, with `back` when it answers a card the user opened, signed with the Profile's AXT key, made when none counts (ADR 0084): `AxtFiles.writeProfile`, `Store::axt_write_profile`. It is named as a card file is, with `.axt` (`profileAxtFileName`, `cards::axt_file_name`). The library runs on a store in memory: writing a Profile leaves the library's state (`AxtState`) as it is.

Reading a file lists its cards apart (`AxtFile.profileCards`, `profile_cards`), never among its records: a file holding a Profile card always asks, as a first file does, and the apps open the cards (`openProfiles`, `axt_open_profiles`) as a card file opens: never in person, so the person stays not verified until the codes are compared. A `ProfileCard` never becomes a Note: not from a file, whatever ids are chosen, not taken with "Always take from this sender" (the library's path is not used for such a file, so no sender is remembered and the state stays as it was), and not from an app nearby, whose answer leaves the type out and whose taking skips it (`AxtNearbyTake`, `NearbyTake`).

Old `.obfcard` files, links and the QR card keep reading as before; their writers stay.

## The exchange nearby

One phone shows a small QR code, the other scans it, and both Profiles go both ways over the local network in one step (`ProfileExchange` in `axt_profile.dart`; `Store::profile_exchange`, `Store::profile_scan` in `axt/profile.rs`).

- **The code.** The showing phone listens on a port of the system's choice and shows its AXT key and the address (`QrPayload`, `join` off, no encryption key, no relay). Nothing of the Profile is in the code, so its length does not change with the name or the number of Devices (obf-1330).
- **The manifest.** Both sides open the library with a manifest that takes and sends `ProfileCard` alone (`axtProfileManifest`, `axt::profile::manifest`), on a store in memory, with the Profile's AXT key and the store's now as the clock. Each side accepts the other's key without asking, as scanning the code is the person's act, offers its own card once the other is ready, accepts only a `ProfileCard`, sends its card once accepted, and closes once it took the other's card and its own was acknowledged or declined. The own card goes with its picture.
- **Verified.** The scanning side takes the card in person, verified, when it came from the key the code named; the library closes a connection whose other end does not prove that key. The showing side takes it not verified, as it cannot prove who scanned its code. A code taken as text, pasted on the desktop, verifies nobody either: it may have come through a messenger, as a pasted card link may (`profile_scan` with `in_person` off). "Send yours back" is never offered: the own card went in the same step.
- **The user's own key.** A code of the user's own is not connected to (`ownDevice`), and a connection signed with a key of the user's own, the AXT key or one of the own Devices' keys, is closed without anything taken or sent.
- **Outcome.** Each connection ends as `exchanged` with what the other card did and whether the own was acknowledged, `ownDevice`, `notConnected`, `noCode` for a text that is no code of a Device on the local network, or `noCard` when this Device makes no card. The Dart core streams the showing side's outcomes and gives the scan's as a future that ends after 30 seconds at the latest; the desktop core runs each connection on the library's thread and the app polls.
- **What it keeps.** Nothing but the Profiles taken: no remembered sender, no row of the library's state, no Note. Closing the screen ends listening and every connection; the certificate of each listening is new and never stored.
- **No fixture.** As with apps nearby (ADR 0085), a live connection's bytes differ every time: each core's tests run both ends on the loopback in one process.

## The AI port

Nothing new: no tool sends, reads or exchanges a Profile.

## Considered options

- The Profile mapped onto AXT's `Person` (rejected: a Person becomes a Note in every AXT app, and a Profile is someone's own signed record, not a contact to edit).
- The Profile's fields as fields of the type, each readable (rejected: the card is signed over its exact bytes, and the receiver must check that signature; another app would show fields it cannot trust).
- The card as a text field (rejected: older Old Brain Fix and other apps would show a long base64 line as a Note's text).
- Taking a `ProfileCard` from an app nearby or from a remembered sender's file without asking (rejected: a Profile added to People is the person's decision, and a card must never become a Note).
- The listening side marking the other person verified too (rejected: anyone on the network who sees the code can connect; only the scanner proves whom it reached).
- The whole Profile in the QR as before, smaller (rejected: a picture never fits, and the name and Devices still grow it).
- The exchange on the Device's library state (rejected: it would remember the other phone as a sender of Notes, which it is not).

## Consequences

- One file kind from afar for Notes and Profiles; the `.obfcard` file stays readable.
- In person, one scan instead of two, and both pictures come across.
- A phone holding a card someone passed on can present it in person and be taken as verified, as a passed-on QR card could before: the card reader's checks of the Device signature and the bound key are what make a card the person's.
- The cross-core fixture `cards/axt-profile.json` and the file `tests/axt/profile.axt`, written by the generator when it is missing or with `UPDATE_AXT=1`, pin the type, the record and the reading of a file.
- New dependencies: none.
