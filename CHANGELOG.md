# Changelog

All notable changes to Old Brain Fix are documented in this file.
Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/); versioning: [SemVer](https://semver.org/).

## [0.10.0]

### Fixed
- Opening a list after an edit or a sync no longer freezes the phone; a card's "Linked from" rows follow a moment later ([obf-1161](https://github.com/paxel/oldbrainfix/issues/482)).
- Opening an Area, a search and the Note editor are faster on the phone ([obf-1162](https://github.com/paxel/oldbrainfix/issues/483)).
- The first sync after pairing two Devices no longer makes the phone stop answering ("wait or close the app") ([obf-1163](https://github.com/paxel/oldbrainfix/issues/484)).
- Every page opens faster after an edit or a sync, on the phone and the desktop ([obf-1165](https://github.com/paxel/oldbrainfix/issues/486)).

### Internal
- Flutter 3.47.9 → 3.50.1 with material_ui 1.11.1 and cupertino_ui 1.1.7 in the tests, and the newest compatible packages ([obf-1164](https://github.com/paxel/oldbrainfix/issues/485)).
- Desktop: egui and eframe 0.37, rusqlite 0.43, ed25519-dalek 3, zbus 6, rusto-rs 0.4, rten 0.28 and every other crate at its newest release ([obf-1164](https://github.com/paxel/oldbrainfix/issues/485)).
- Android OCR library: rusto-rs 0.3.2 → 0.4.1, rten 0.27 → 0.28.0, jni 0.21 → 0.22.4 ([obf-1164](https://github.com/paxel/oldbrainfix/issues/485)).
- Workflow actions: actions/checkout v5.1.0 → v7.0.1, github/codeql-action v4.39.3 → v4.39.5, sonarqube-scan-action v8.4.1 → v8.5.1 ([obf-1164](https://github.com/paxel/oldbrainfix/issues/485)).

---

Historical changes have been moved to [OLDER_CHANGES.md](OLDER_CHANGES.md).
