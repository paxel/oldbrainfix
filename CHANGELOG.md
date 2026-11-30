# Changelog

All notable changes to Old Brain Fix are documented in this file.
Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/); versioning: [SemVer](https://semver.org/).

## [0.11.0]

### Added
- A month calendar on the phone and the desktop: days with something planned are marked, a day shows its list, and "+" plans on it ([obf-1167](https://github.com/paxel/oldbrainfix/issues/489)).

### Changed
- A folder Backup restores the App Lock, Area Locks, folders and paired Devices, which take the new Device as the old one ([obf-1169](https://github.com/paxel/oldbrainfix/issues/491)).
- The phone's Agenda bar has no ⋮ any more: Running and Quiet today are icons of their own, the Profile picture is last ([obf-1172](https://github.com/paxel/oldbrainfix/issues/494)).
- Desktop: the AI review shows a text's changes as a line diff, removed lines red, added green, changed words marked ([obf-1166](https://github.com/paxel/oldbrainfix/issues/488)).

### Fixed
- Desktop: the AI review offers Accept all and Reject all while the port is still open; both close it first ([obf-1168](https://github.com/paxel/oldbrainfix/issues/490)).
- A pairing sync that breaks off tries again twice, then says "The sync stopped before it finished" and what to do ([obf-1170](https://github.com/paxel/oldbrainfix/issues/492)).
- Desktop: "Do you trust …?" and an invite's Profile check come as a dialog over everything; the joining Device waits for the answer ([obf-1171](https://github.com/paxel/oldbrainfix/issues/493)).
- With many Notes linking to others, a change no longer holds the app up for seconds, on the desktop at every Enter in a Line ([obf-1173](https://github.com/paxel/oldbrainfix/issues/495)).
- Desktop: going to All Notes while an Area is being deleted no longer holds the window up for seconds ([obf-1093](https://github.com/paxel/oldbrainfix/issues/406)).

---

Historical changes have been moved to [OLDER_CHANGES.md](OLDER_CHANGES.md).
