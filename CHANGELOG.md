# Changelog

All notable changes to Old Brain Fix are documented in this file.
Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/); versioning: [SemVer](https://semver.org/).

## [1.0.1]

### Added
- Ask keeps the last 100 questions on the Device: Up and Down in the field step through them, and the phone lists them ([obf-1231](https://github.com/paxel/oldbrainfix/issues/558)).
- On the desktop a watchdog writes down where the window stood still for more than 10 seconds, and Send feedback offers the latest such hang ([obf-1218](https://github.com/paxel/oldbrainfix/issues/544)).
- Tips explain what 1.0.0 added on both apps, such as Favourites, Grooming, Select all, the Format bar and one-time codes ([obf-1214](https://github.com/paxel/oldbrainfix/issues/540)).
- The desktop's AI Task review offers "Keep the port open for the next task", so the next task starts on the same port and token ([obf-1212](https://github.com/paxel/oldbrainfix/issues/538)).
- Grooming offers to merge two Areas, or two Topics of one Area, that carry the same name, when both are shared with the same people ([obf-1221](https://github.com/paxel/oldbrainfix/issues/547)).
- Ask can list Notes by title, kind, place and time, without their text, for an Area or Topic, Unsorted or all ([obf-1224](https://github.com/paxel/oldbrainfix/issues/551)).
- Ask can read a Tally's entries, at most the latest 200, newest first, within a range of days when asked ([obf-1225](https://github.com/paxel/oldbrainfix/issues/552)).

### Changed
- The desktop's Ask panel shows its answers and its question field at the size of a Note's text, growing with Text size ([obf-1229](https://github.com/paxel/oldbrainfix/issues/556)).
- Ask shows each question at the right in a tinted bubble with its answer below at the left, as in a chat app ([obf-1230](https://github.com/paxel/oldbrainfix/issues/557)).
- Grooming no longer offers to merge Logins; only an exact copy, every field the same, is offered to delete ([obf-1216](https://github.com/paxel/oldbrainfix/issues/542)).
- The phone's Settings have one row, Passwords and passkeys, that says what is on and opens Android's list of providers ([obf-1215](https://github.com/paxel/oldbrainfix/issues/541)).
- Two Areas, or two Topics in one Area, can no longer get the same name; a name taken is refused, whatever its case ([obf-1220](https://github.com/paxel/oldbrainfix/issues/546)).

### Fixed
- On the desktop, each Note in Merge into… and Add to Note… shows on one line, cut with "…", instead of overlapping the others ([obf-1233](https://github.com/paxel/oldbrainfix/issues/564)).
- Ask keeps its questions and answers on the Device until Start over, through links, leaving and restarts, never synced and without Notes Hidden from AI ([obf-1228](https://github.com/paxel/oldbrainfix/issues/555)).
- The phone's Tally editor, which a link to a Tally opens, shows the Tally's chart per field shown and its latest entries above its setup ([obf-1226](https://github.com/paxel/oldbrainfix/issues/553)).
- Asked about the app itself, Ask answers from the bundled user guide with a link to its section instead of searching the Notes ([obf-1223](https://github.com/paxel/oldbrainfix/issues/550)).
- A Note an AI Task captures through the desktop's AI port is formatted text unless asked otherwise, so its links work ([obf-1227](https://github.com/paxel/oldbrainfix/issues/554)).
- After pairing two Devices with their own Profiles, the help Area "Old Brain Fix" shows once and a doubled What's new goes to the trash ([obf-1222](https://github.com/paxel/oldbrainfix/issues/548)).
- A version's What's new now also comes on a Device that ran a test build of it before its text was there ([obf-1213](https://github.com/paxel/oldbrainfix/issues/539)).
- "Another one" in a Session goes round the whole pool again instead of switching between two Tallies once every one was offered ([obf-1219](https://github.com/paxel/oldbrainfix/issues/545)).
- On the desktop a drag over a card's text selects the words instead of moving the card, which moves by a drag from beside them ([obf-1217](https://github.com/paxel/oldbrainfix/issues/543)).
- A tip follows its element and closes when it goes, and the Agenda's tips wait for its rows, so no tip lands on the calendar ([obf-1214](https://github.com/paxel/oldbrainfix/issues/540)).
- The desktop's AI port is back, with AI Tasks, their review and the changes the Ask panel's model drafts; the phone's Ask still only reads ([obf-1211](https://github.com/paxel/oldbrainfix/issues/537)).

---

Historical changes have been moved to [OLDER_CHANGES.md](OLDER_CHANGES.md).
