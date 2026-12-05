# Changelog

All notable changes to Old Brain Fix are documented in this file.
Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/); versioning: [SemVer](https://semver.org/).

## [1.0.1]

### Added
- Ask keeps the last 100 questions asked on the Device, which Up and Down in the question field step through and the phone's Earlier questions beside the field lists to pick from ([obf-1231](https://github.com/paxel/oldbrainfix/issues/558)).
- On the desktop a watchdog writes down where the window stood still for more than 10 seconds, and Send feedback offers the latest such hang ([obf-1218](https://github.com/paxel/oldbrainfix/issues/544)).
- On the phone and the desktop, tips explain what 1.0.0 added: Favourites, Grooming, Select all, the Format bar and one-time codes, on the phone also the row Passwords and passkeys, on the desktop also Find and replace and Outline ([obf-1214](https://github.com/paxel/oldbrainfix/issues/540)).
- On the desktop the AI Task's review offers "Keep the port open for the next task", remembered on this computer, so that after Accept all or Reject all the next task starts on the same port with the same token ([obf-1212](https://github.com/paxel/oldbrainfix/issues/538)).
- Grooming offers to merge two Areas, or two Topics of one Area, that carry the same name, when both are shared with the same people ([obf-1221](https://github.com/paxel/oldbrainfix/issues/547)).
- On the phone's Ask page and in the desktop's Ask panel the model can list the Notes of an Area or Topic, the Unsorted ones or all by title, kind, place and when they were captured and changed, without their text ([obf-1224](https://github.com/paxel/oldbrainfix/issues/551)).
- On the phone's Ask page and in the desktop's Ask panel the model can read the entries of a Tally, the latest 200 at most, newest first, within a range of days when asked ([obf-1225](https://github.com/paxel/oldbrainfix/issues/552)).

### Changed
- The desktop's Ask panel shows its answers and what is typed in its question field at the size of a Note's text, growing with Text size ([obf-1229](https://github.com/paxel/oldbrainfix/issues/556)).
- On the phone's Ask page and in the desktop's Ask panel each question stands at the right in a tinted bubble, its answer under it at the left, as in a chat app ([obf-1230](https://github.com/paxel/oldbrainfix/issues/557)).
- Grooming no longer offers to merge Logins; only an exact copy, every field the same, is offered to delete ([obf-1216](https://github.com/paxel/oldbrainfix/issues/542)).
- The phone's Settings have one row, Passwords and passkeys, that says what is on; from Android 14 it opens Android's list of providers, before it turns passwords on and off ([obf-1215](https://github.com/paxel/oldbrainfix/issues/541)).
- Two Areas, or two Topics in one Area, can no longer get the same name; a name taken is refused, whatever its case ([obf-1220](https://github.com/paxel/oldbrainfix/issues/546)).

### Fixed
- The phone's Ask page and the desktop's Ask panel keep their questions and answers on the Device, through leaving them, following a link from an answer and a restart, until Start over; they are never synced, and a Note Hidden from AI since is left out of them ([obf-1228](https://github.com/paxel/oldbrainfix/issues/555)).
- The phone's Tally editor, which a link to a Tally opens, shows the Tally's chart per field shown and its latest entries above its setup ([obf-1226](https://github.com/paxel/oldbrainfix/issues/553)).
- Asked about the app itself, such as what it can do or how something works, the phone's Ask page and the desktop's Ask panel answer from the user guide, bundled with both apps in English and German, with a link to its section, instead of searching the Notes ([obf-1223](https://github.com/paxel/oldbrainfix/issues/550)).
- A Note an AI Task captures through the desktop's AI port is formatted text unless the task asks for plain text, so its links to other Notes work ([obf-1227](https://github.com/paxel/oldbrainfix/issues/554)).
- After two Devices that each had a Profile were paired, the help Area "Old Brain Fix" shows once: at the next start the help Notes of the replaced Profile move into the kept one's, and of a What's new held twice one copy goes to the trash ([obf-1222](https://github.com/paxel/oldbrainfix/issues/548)).
- A version's What's new now also comes on a Device that ran a test build of it before its text was there ([obf-1213](https://github.com/paxel/oldbrainfix/issues/539)).
- "Another one" in a Session goes round the whole pool again instead of switching between two Tallies once every one was offered ([obf-1219](https://github.com/paxel/oldbrainfix/issues/545)).
- On the desktop a drag over a card's text selects the words instead of moving the card, which moves by a drag from beside them ([obf-1217](https://github.com/paxel/oldbrainfix/issues/543)).
- On the phone and the desktop a tip follows its element when the page moves it and closes when the element goes, and the Agenda's tips wait for its rows, so the tip of Quiet today no longer lands on the calendar on a quiet day ([obf-1214](https://github.com/paxel/oldbrainfix/issues/540)).
- The desktop's AI port is back, with AI Tasks, their review and the changes the Ask panel's model drafts; the phone's Ask still only reads ([obf-1211](https://github.com/paxel/oldbrainfix/issues/537)).

---

Historical changes have been moved to [OLDER_CHANGES.md](OLDER_CHANGES.md).
