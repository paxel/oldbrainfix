# Changelog

All notable changes to Old Brain Fix are documented in this file.
Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/); versioning: [SemVer](https://semver.org/).

## [1.1.1]

### Changed

- Importing a contact that is already a Person adds its new phone numbers, email addresses and details to that Person instead of making it again, and the end message counts them ([obf-1270](https://github.com/paxel/oldbrainfix/issues/598)).

### Fixed

- Importing many contacts with pictures on Android no longer stalls the app: the cards are read beside it ([obf-1266](https://github.com/paxel/oldbrainfix/issues/593)).
- Imported People go into the Area "People", no longer into any Area of yours that has the people icon ([obf-1269](https://github.com/paxel/oldbrainfix/issues/597)).

---

Historical changes have been moved to [OLDER_CHANGES.md](OLDER_CHANGES.md).
