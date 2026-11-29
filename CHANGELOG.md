# Changelog

All notable changes to Old Brain Fix are documented in this file.
Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/); versioning: [SemVer](https://semver.org/).

## [0.10.0]

### Fixed
- Opening a list after an edit or a sync no longer freezes the phone for a second or more; the "Linked from" rows of a card show a moment later ([obf-1161](https://github.com/paxel/oldbrainfix/issues/482)).
- Opening an Area, a search and the Note editor are faster on the phone ([obf-1162](https://github.com/paxel/oldbrainfix/issues/483)).
- The first sync after pairing two Devices no longer makes the phone stop answering ("wait or close the app") ([obf-1163](https://github.com/paxel/oldbrainfix/issues/484)).
- Every page opens faster after an edit or a sync, on the phone and the desktop ([obf-1165](https://github.com/paxel/oldbrainfix/issues/486)).

### Internal
- Flutter 3.47.9 → 3.50.1, with Material from the new material_ui 1.11.1 and cupertino_ui 1.1.7 in the tests; qr 4.0.0 → 4.0.1 and the other packages to their newest compatible releases ([obf-1164](https://github.com/paxel/oldbrainfix/issues/485)).
- Desktop: egui, eframe and egui_kittest 0.35 → 0.37.0, rusqlite 0.42 → 0.43.0, sha2 0.10 → 0.11.2, getrandom 0.3 → 0.4.3, ed25519-dalek 2.2 → 3.0.0, curve25519-dalek 4.1 → 5.1.0, base64 0.22 → 0.23.1, parking_lot 0.12 → 0.13.0, rcgen 0.13.2 → 0.14.10, mdns-sd 0.21 → 0.22.0, chacha20poly1305 0.10 → 0.11.0, hmac 0.12 → 0.13.0, argon2 0.5 → 0.6.0, qrcode 0.14 → 0.15.0, zip 9.1.2 → 9.9.0, global-hotkey 0.9 → 0.10.0, rodio 0.22 → 0.23.0, symphonia 0.5 → 0.6.1, rusto-rs 0.3.2 → 0.4.1, rten 0.27 → 0.28.0, rfd 0.17 → 0.18.0, ashpd 0.13 → 0.14.3, tray-icon 0.26 → 0.27.0, zbus 5 → 6.5.0, and the indirect crates to their newest compatible releases ([obf-1164](https://github.com/paxel/oldbrainfix/issues/485)).
- Android OCR library: rusto-rs 0.3.2 → 0.4.1, rten 0.27 → 0.28.0, jni 0.21 → 0.22.4 ([obf-1164](https://github.com/paxel/oldbrainfix/issues/485)).
- Workflow actions: actions/checkout v5.1.0 → v7.0.1, github/codeql-action v4.39.3 → v4.39.5, sonarqube-scan-action v8.4.1 → v8.5.1 ([obf-1164](https://github.com/paxel/oldbrainfix/issues/485)).

---

Historical changes have been moved to [OLDER_CHANGES.md](OLDER_CHANGES.md).
