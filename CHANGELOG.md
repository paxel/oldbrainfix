# Changelog

All notable changes to Old Brain Fix are documented in this file.
Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/); versioning: [SemVer](https://semver.org/).

## [1.2.0]

### Added

- The app opens on a Dashboard: a button for every place, with counts of what waits; Ask and Profile moved there from the Agenda's bar. ([obf-1276](https://github.com/paxel/oldbrainfix/issues/604))
- Make a Login… under This Note makes a Login of a Note's lines, each field picked from them or typed. ([obf-1287](https://github.com/paxel/oldbrainfix/issues/615))
- A People page from the Dashboard: search Persons, list All, make or import them, and select their compact cards as Notes. ([obf-1280](https://github.com/paxel/oldbrainfix/issues/608))
- A Finances page from the Dashboard: This month's In, Out and Left, your Accounts, Import statement, and Categories and Payee rules from Settings. ([obf-1283](https://github.com/paxel/oldbrainfix/issues/611))
- Join two Persons on the People page: pick Left, Right or Both where they differ; phones and addresses combine, the other goes to the trash. ([obf-1281](https://github.com/paxel/oldbrainfix/issues/609))
- Grooming's Same Person finds Persons of one name sharing a phone number or email address, as an import matches them; Do it joins them. ([obf-1282](https://github.com/paxel/oldbrainfix/issues/610))
- The phone's Ask may change your Notes once allowed under its ⚙; each change waits on the Ask page for your review. ([obf-1288](https://github.com/paxel/oldbrainfix/issues/616))
- Each paired Device in Sync says whether it is Reachable or Not found and when it last synced, and has its own Sync now. ([obf-1298](https://github.com/paxel/oldbrainfix/issues/628))
- The search filters by Kind: "kind:login bank" finds the Logins holding "bank"; the Dashboard's Logins, Tallies, Shopping Lists and Checklists open it filtered. ([obf-1299](https://github.com/paxel/oldbrainfix/issues/629))

### Changed

- Capture moved from the Agenda's "+" to the Dashboard's Quick section: one tap for Text, Voice, Photo, Gallery, Paste, File, Editor or a new Reminder. ([obf-1277](https://github.com/paxel/oldbrainfix/issues/605))
- Favourites moved to the Dashboard, listed under Quick; the Areas list and the sidebar no longer have rows for Favourites and Grooming. ([obf-1278](https://github.com/paxel/oldbrainfix/issues/606))
- On the phone, the Dashboard's Favourites count those in closed locked Areas in one row, whose Unlock shows them all after one fingerprint or PIN. ([obf-1295](https://github.com/paxel/oldbrainfix/issues/624))
- The Note editor's groups are tabs: one shows its buttons, a tap on it folds it, and each Device keeps the last one. ([obf-1286](https://github.com/paxel/oldbrainfix/issues/614))
- On the desktop the Note's groups are tabs along the bottom; Save sits at their end while something typed is unsaved, and Ctrl+S saves. ([obf-1300](https://github.com/paxel/oldbrainfix/issues/630))
- Settings open on a short page: the search and one row per group, each with its own page; a search hit opens that page. ([obf-1284](https://github.com/paxel/oldbrainfix/issues/612))
- The Agenda starts with buttons: New Reminder, New Routine, New Session, Quiet today; its bar keeps only All Routines, Month calendar and Running. ([obf-1279](https://github.com/paxel/oldbrainfix/issues/607))
- Feature settings moved to their features: Ask's provider behind Ask's ⚙, Code languages under Text format's Language, the Calendar page under Month calendar. ([obf-1285](https://github.com/paxel/oldbrainfix/issues/613))
- Linked records of an AXT file, such as a cat's weights and vet visits, become parts of the cat's Note, below it as one document. ([obf-1289](https://github.com/paxel/oldbrainfix/issues/617))
- AXT records of other types become Notes described with their app's icons and texts; a pet's weights become a Tally below its Note. ([obf-1290](https://github.com/paxel/oldbrainfix/issues/618))
- A Login's one-time code has no Copy button any more: a tap or click on the code copies it, also on its detailed card. ([obf-1296](https://github.com/paxel/oldbrainfix/issues/625))
- The website uses the window's width; text keeps a readable line length, and a wide table scrolls sideways instead of squeezing its rows. ([obf-1293](https://github.com/paxel/oldbrainfix/issues/622))

### Fixed

- A Login's detailed card shows its one-time code with the seconds left, not only the opened Login. ([obf-1294](https://github.com/paxel/oldbrainfix/issues/623))
- Two paired desktops now keep each other up to date on their own, not only after a sync with a typed code. ([obf-1297](https://github.com/paxel/oldbrainfix/issues/627))

---

Historical changes have been moved to [OLDER_CHANGES.md](OLDER_CHANGES.md).
