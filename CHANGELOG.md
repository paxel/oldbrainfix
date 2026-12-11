# Changelog

All notable changes to Old Brain Fix are documented in this file.
Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/); versioning: [SemVer](https://semver.org/).

## [1.1.1]

### Changed

- Importing a contact that is already a Person adds its new numbers, addresses and details to that Person instead of making it again ([obf-1270](https://github.com/paxel/oldbrainfix/issues/598)).
- Grooming looks only for the kinds ticked at its top, kept on each Device; at first only Same content is ticked ([obf-1271](https://github.com/paxel/oldbrainfix/issues/599)).

### Fixed

- Importing many contacts with pictures on Android no longer stalls the app: the cards are read beside it ([obf-1266](https://github.com/paxel/oldbrainfix/issues/593)).
- One import no longer makes a Person of a contact more than once, and a second tap on Import contacts while one runs starts none ([obf-1268](https://github.com/paxel/oldbrainfix/issues/596)).
- Imported People go into the Area "People", no longer into any Area of yours that has the people icon ([obf-1269](https://github.com/paxel/oldbrainfix/issues/597)).
- Grooming offers Persons with every field the same, to keep one and delete the others ([obf-1274](https://github.com/paxel/oldbrainfix/issues/602)).
- Grooming no longer joins hundreds of Notes into one subject: rare words in common join none, and a group holds at most 10 Notes ([obf-1272](https://github.com/paxel/oldbrainfix/issues/600)).
- After Do it or Later, Grooming shows the next group at the top instead of jumping to a random spot ([obf-1273](https://github.com/paxel/oldbrainfix/issues/601)).
- A locked Area that locks again while its page or one of its Notes is open covers it with Unlock, keeping the typed text ([obf-1275](https://github.com/paxel/oldbrainfix/issues/603)).

---

Historical changes have been moved to [OLDER_CHANGES.md](OLDER_CHANGES.md).
