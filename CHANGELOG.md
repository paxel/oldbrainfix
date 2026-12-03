# Changelog

All notable changes to Old Brain Fix are documented in this file.
Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/); versioning: [SemVer](https://semver.org/).

## [1.0.0]

### Added
- On Android 14 and later, websites in the browser save passkeys in Logins and sign you in with them after the fingerprint or screen lock ([obf-1198](https://github.com/paxel/oldbrainfix/issues/522)).
- On Android, the phone fills Logins into other apps and the browser after the fingerprint or screen lock, as the Autofill service ([obf-1197](https://github.com/paxel/oldbrainfix/issues/521)).
- Grooming also offers to merge older versions, conflict copies and Notes about one subject into one Note ([obf-1210](https://github.com/paxel/oldbrainfix/issues/534)).
- Grooming finds exact duplicates, empty Notes, done Checklists and Notes left in an import Area, and tidies each group on request ([obf-1209](https://github.com/paxel/oldbrainfix/issues/533)).
- Favourites: star Areas, Topics and Notes; a Favourites place at the top lists them, each person's own ([obf-1208](https://github.com/paxel/oldbrainfix/issues/532)).
- On the phone, Select all in the selection bar ticks every card the list shows after filter and search ([obf-1206](https://github.com/paxel/oldbrainfix/issues/530)).
- Desktop: two or more selected cards show a bar with Select all and what can be done to all of them ([obf-1205](https://github.com/paxel/oldbrainfix/issues/529)).
- A Tally with a Check field shows when it was last ticked and counts per week, month and year; Met with makes one ([obf-1203](https://github.com/paxel/oldbrainfix/issues/527)).
- Legacy contacts: another person's Device receives your Backups sealed for them and opens them only with their printed Legacy Sheet ([obf-1201](https://github.com/paxel/oldbrainfix/issues/525)).
- A legacy contact opens a held legacy with its Sheet into a space of its own and takes Areas over into their Notes ([obf-1202](https://github.com/paxel/oldbrainfix/issues/526)).
- Exports of Logins ask whether their passwords and one-time codes go along; No is picked ([obf-1200](https://github.com/paxel/oldbrainfix/issues/524)).
- Import takes the password CSV exports of Chrome, Google, Apple, Firefox, Bitwarden and KeePass, each row a Login in a new Area ([obf-1199](https://github.com/paxel/oldbrainfix/issues/523)).
- One-time codes in a Login: scan or paste the otpauth link, the code shows with its time left, on the phone and the desktop ([obf-1196](https://github.com/paxel/oldbrainfix/issues/520)).
- Logins: a kind for passwords with addresses, username, a covered password and a generator, on the phone and the desktop ([obf-1195](https://github.com/paxel/oldbrainfix/issues/519)).
- Report answer under each answer of Ask opens a mail with the question, answer, provider and model, on the phone and the desktop ([obf-1193](https://github.com/paxel/oldbrainfix/issues/517)).
- Covered text, hidden on the screen until tapped or clicked, as `||secret||`, on the phone and the desktop ([obf-1190](https://github.com/paxel/oldbrainfix/issues/514)).
- Enter in a list item starts the next item; Enter in an empty item ends the list ([obf-1186](https://github.com/paxel/oldbrainfix/issues/510)).
- Doodles: rings around words and arrows from word to word, which move with their words, on the phone and the desktop ([obf-1184](https://github.com/paxel/oldbrainfix/issues/508)).
- Photos placed in the text as images between paragraphs, on the phone and the desktop ([obf-1183](https://github.com/paxel/oldbrainfix/issues/507)).
- Coloured highlights in formatted text, on the phone and the desktop ([obf-1182](https://github.com/paxel/oldbrainfix/issues/506)).
- Underline, six text colours and four sizes in formatted text, on the phone and the desktop ([obf-1181](https://github.com/paxel/oldbrainfix/issues/505)).
- Desktop: a Note's text selects with the mouse, and Copy keeps its bold, lists and links when pasted into a word processor, chat or mail ([obf-1175](https://github.com/paxel/oldbrainfix/issues/499)).
- Desktop: text typed but not saved yet is kept on this computer, and after a crash the next start offers to restore it ([obf-1178](https://github.com/paxel/oldbrainfix/issues/502)).
- Desktop: the editor replaces words (Ctrl+H), counts words and characters, and lists a text's headings under Outline to jump to one ([obf-1180](https://github.com/paxel/oldbrainfix/issues/504)).

### Changed
- A recording and its Transcript are removed each on its own; removing the recording keeps the Transcript ([obf-1207](https://github.com/paxel/oldbrainfix/issues/531)).
- The green ! shows on every tap that does something, and a second green or red ! when a slow action ends ([obf-1204](https://github.com/paxel/oldbrainfix/issues/528)).
- The privacy policy and the store texts say what Ask sends to the provider you enter ([obf-1194](https://github.com/paxel/oldbrainfix/issues/518)).
- The phone's Ask asks the provider you enter on the phone, no longer through the desktop ([obf-1192](https://github.com/paxel/oldbrainfix/issues/516)).
- One picker for a line's kind in the Format bar replaces five buttons, on the phone and the desktop ([obf-1189](https://github.com/paxel/oldbrainfix/issues/513)).
- Desktop: Ctrl+K in a Note's text makes or edits a link, and Ask… moved to Ctrl+J ([obf-1188](https://github.com/paxel/oldbrainfix/issues/512)).
- Lists behave as in usual editors and nest three levels: Backspace takes the mark off, Tab and Shift+Tab indent on the desktop ([obf-1187](https://github.com/paxel/oldbrainfix/issues/511)).
- The Agenda's bar fits a narrow phone without ⋮, as New Routine and New Session moved to All Routines and Reminders ([obf-1185](https://github.com/paxel/oldbrainfix/issues/509)).
- Desktop: the reading view of a Note's own window lies on a card as wide as the window ([obf-1176](https://github.com/paxel/oldbrainfix/issues/500)).
- Desktop: on a long text the format bar and Save stay in view while the text scrolls under them ([obf-1177](https://github.com/paxel/oldbrainfix/issues/501)).
- Desktop: typing stays immediate in Notes of up to 500,000 characters, also while an Import writes ([obf-1179](https://github.com/paxel/oldbrainfix/issues/503)).

### Removed
- Desktop: the AI port and AI Tasks are gone, Ask only reads your Notes, and an AI Task still waiting is rejected ([obf-1191](https://github.com/paxel/oldbrainfix/issues/515)).

---

Historical changes have been moved to [OLDER_CHANGES.md](OLDER_CHANGES.md).
