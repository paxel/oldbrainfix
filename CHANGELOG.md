# Changelog

All notable changes to Old Brain Fix are documented in this file.
Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/); versioning: [SemVer](https://semver.org/).

## [1.3.3]

### Added

- If you set up backups before forgetting the phone app's PIN, their passphrase or recovery key now lets you choose a new PIN. ([obf-1427](https://github.com/paxel/oldbrainfix/issues/773))
- You can now use any emoji as the symbol (small picture) of an Area or a Topic, on phone and desktop. ([obf-1426](https://github.com/paxel/oldbrainfix/issues/772))
- Switch on “Pictograms” in Settings ▸ Look: every button and menu entry then shows a large symbol, its text small underneath, on phone and desktop. ([obf-1422](https://github.com/paxel/oldbrainfix/issues/768))
- On the phone, a button at the top turns a PDF, or a Note with a table or code, sideways, however you hold the phone. ([obf-1420](https://github.com/paxel/oldbrainfix/issues/766))
- On phone and desktop, a “Side by side” button shows old next to new text, in a Note's History or when AI changes it. ([obf-1421](https://github.com/paxel/oldbrainfix/issues/767))

### Changed

- You can now pick from 36 colours for an Area instead of 18, on phone and desktop; all the old colours are still there. ([obf-1425](https://github.com/paxel/oldbrainfix/issues/771))
- Areas and Topics now have about 200 symbols (small pictures), not 60, grouped by theme; the one you picked stays until you change it. ([obf-1424](https://github.com/paxel/oldbrainfix/issues/770))
- Each symbol now means the same everywhere in the app, and Paste, Merge, Importance and some others have a new, clearer one. ([obf-1423](https://github.com/paxel/oldbrainfix/issues/769))
- Ask shows what it changed right under its answer, on phone and desktop: look at each change, then accept or reject one or all. ([obf-1418](https://github.com/paxel/oldbrainfix/issues/764))
- Ask now says whether it may change your Notes: pick “Read only” or “May change Notes” above the question field. ([obf-1419](https://github.com/paxel/oldbrainfix/issues/765))
- The website's guide now explains the app's own words: hold the mouse over one on a computer, or tap it on a phone. ([obf-1415](https://github.com/paxel/oldbrainfix/issues/758))
- The website's guide is rewritten for people new to the app: it says in plain words what each thing is before the steps. ([obf-1416](https://github.com/paxel/oldbrainfix/issues/759))

### Fixed

- On a phone held sideways, the page Ask now has enough room to read its answers. ([obf-1418](https://github.com/paxel/oldbrainfix/issues/764))

### Security

- If your phone app has a PIN, it now asks for it before all your Notes go to a new phone or computer. ([obf-1427](https://github.com/paxel/oldbrainfix/issues/773))
- With a PIN set, the phone app now asks for it before you name a Legacy Contact, who can open your backups after your death. ([obf-1427](https://github.com/paxel/oldbrainfix/issues/773))
- On a computer with Linux, another program can no longer cut off the app's notifications or make it use up the memory (RUSTSEC-2026-0740, RUSTSEC-2026-0752). ([obf-1428](https://github.com/paxel/oldbrainfix/issues/774))

---

Historical changes have been moved to [OLDER_CHANGES.md](OLDER_CHANGES.md).
