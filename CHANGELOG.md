# Changelog

All notable changes to Old Brain Fix are documented in this file.
Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/); versioning: [SemVer](https://semver.org/).

## [1.1.0]

### Added

- The phone's Calendar page and the desktop's Export explain themselves with a tip, and What's new links each new feature to its guide section ([obf-1248](https://github.com/paxel/oldbrainfix/issues/560)).
- Text read out of Word, OpenDocument and PDF files keeps its headings, bold, italic and lists, Word and OpenDocument tables and links too ([obf-1235](https://github.com/paxel/oldbrainfix/issues/569)).
- Text pasted from Word, Teams or a web page keeps its headings, bold, italic, lists, tables, links and code ([obf-1174](https://github.com/paxel/oldbrainfix/issues/497)).
- Split to own Note makes the marked text of a Note or Section a Note of its own, in the same Area or Topic ([obf-1236](https://github.com/paxel/oldbrainfix/issues/566)).
- Relate to… links a Note to another as related, part of, about, met or follows, with a note; both Notes show it ([obf-1237](https://github.com/paxel/oldbrainfix/issues/570)).
- A Note shows the Notes that are part of it below itself as one document, each with its own buttons, in an order you drag ([obf-1238](https://github.com/paxel/oldbrainfix/issues/571)).
- A long Note reads in pages of about 25 lines with Back and Next, or whole with one switch ([obf-1240](https://github.com/paxel/oldbrainfix/issues/573)).
- A Note can be a Person with names, birthday, phone numbers, emails and addresses; Search finds it, and the first offers an Area People ([obf-1241](https://github.com/paxel/oldbrainfix/issues/561)).
- A Person's birthday reminds you every year by an all-day Routine on the Person, moved with the birthday and deletable ([obf-1243](https://github.com/paxel/oldbrainfix/issues/575)).
- People come in from the phone's contacts, a shared contact or a vCard file, and go out as vCard or into the phone's contacts ([obf-1242](https://github.com/paxel/oldbrainfix/issues/574)).
- A Note can be an Account in one currency that keeps transactions and shows its balance and sums per category and month ([obf-1245](https://github.com/paxel/oldbrainfix/issues/562)).
- Your own list of categories, starting with Food, Rent and more, can be renamed, and a payee's category fills in its next transactions ([obf-1246](https://github.com/paxel/oldbrainfix/issues/577)).
- An Account imports bank statements from CAMT or CSV files, remembers a CSV file's columns and skips transactions already there ([obf-1247](https://github.com/paxel/oldbrainfix/issues/578)).
- Ask picks the model for each question from the models your provider offers, and the model picked stays until you pick another ([obf-1249](https://github.com/paxel/oldbrainfix/issues/563)).
- Ask keeps several chats: New chat starts an empty one, and Chats opens an earlier one again, on this Device only ([obf-1232](https://github.com/paxel/oldbrainfix/issues/559)).
- Grooming offers to delete empty Areas and Topics, never the Area Old Brain Fix or a Shared Area you do not manage ([obf-1250](https://github.com/paxel/oldbrainfix/issues/565)).
- Every record of an AXT file becomes a Note: a Person a Person, another type a Note of its fields, links Relations ([obf-1033](https://github.com/paxel/oldbrainfix/issues/340)).
- An app you accept with Always take from this sender has its later AXT files taken on opening, without asking again ([obf-1033](https://github.com/paxel/oldbrainfix/issues/340)).
- Take from an app nearby and Send to an app nearby… exchange records with another app on your local network through a QR code ([obf-1033](https://github.com/paxel/oldbrainfix/issues/340)).
- A Routine or Reminder can ring with a sound of its own from six that ship with the app, on Android phones and the desktop ([obf-1256](https://github.com/paxel/oldbrainfix/issues/302)).
- A Routine can also ring with a sound file you pick or a recording you make, under 30 seconds, on Android phones and the desktop ([obf-1258](https://github.com/paxel/oldbrainfix/issues/304)).
- A password you send in another app or the browser on Android can be saved to Old Brain Fix: it updates the Login of that app or site, or makes a new one ([obf-1263](https://github.com/paxel/oldbrainfix/issues/586)).

### Changed

- The editor's button groups sit folded on a bar at the bottom, on the desktop a rail at the right, each opening in place ([obf-1239](https://github.com/paxel/oldbrainfix/issues/572)).
- Met with someone… picks a Person or makes one and links its Tally to it; the Person shows when you last met and how often ([obf-1244](https://github.com/paxel/oldbrainfix/issues/576)).
- AXT files from all your Devices carry one key, so other apps see you as one sender, whichever Device wrote them ([obf-1254](https://github.com/paxel/oldbrainfix/issues/370)).
- In Advanced, a Routine's Ring also holds its Re-nag and Escalation; Simple shows only its sound and keeps both ringing as set ([obf-1257](https://github.com/paxel/oldbrainfix/issues/303)).
- Packs and sent Notes carry each Routine's Ring, a sound of your own with its file; an update keeps the Ring parts you changed ([obf-1259](https://github.com/paxel/oldbrainfix/issues/305)).
- On the phone, File into… shows the Areas folded, the Note's own Area open; an Area's arrow shows its Topics ([obf-1262](https://github.com/paxel/oldbrainfix/issues/582)).
- Transcripts use whisper.cpp v1.9.6 ([obf-1253](https://github.com/paxel/oldbrainfix/issues/568)).

### Fixed

- Text read out of a PDF, photo or recording goes straight into the Note, also an empty one, and removing the file keeps it ([obf-1234](https://github.com/paxel/oldbrainfix/issues/567)).
- The desktop's AI port makes Logins with username, password, addresses and one-time code, changes them and stars Favourites, each waiting for review ([obf-1260](https://github.com/paxel/oldbrainfix/issues/580)).
- Each Section has its own format button; Merge into… joins only Plain Notes, lists of one kind, or Logins of the same username and address ([obf-1236](https://github.com/paxel/oldbrainfix/issues/566)).
- On Linux, closing the desktop window while a Note window or the capture popup is open no longer leaves it frozen as "Not Responding" ([obf-1251](https://github.com/paxel/oldbrainfix/issues/481)).
- The phone and the iPhone can stay silent while your other Devices ring, with Notifications on this phone in Settings, as on the desktop ([obf-1261](https://github.com/paxel/oldbrainfix/issues/581)).

### Security

- The desktop ships serde_json 1.0.157, which fixes RUSTSEC-2026-0649, RUSTSEC-2026-0650 and RUSTSEC-2026-0659 in the serde_json of earlier versions.

---

Historical changes have been moved to [OLDER_CHANGES.md](OLDER_CHANGES.md).
