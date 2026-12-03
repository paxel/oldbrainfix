# Changelog

All notable changes to Old Brain Fix are documented in this file.
Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/); versioning: [SemVer](https://semver.org/).

## [1.0.0]

### Added
- One-time codes in a Login: scan or paste the otpauth link, the code shows with its time left, on the phone and the desktop ([obf-1196](https://github.com/paxel/oldbrainfix/issues/520)).
- Logins: a kind for passwords with addresses, username, a covered password and a generator, on the phone and the desktop ([obf-1195](https://github.com/paxel/oldbrainfix/issues/519)).
- Report answer under each answer of Ask opens a mail with the question, the answer, the provider and the model, on the phone and the desktop ([obf-1193](https://github.com/paxel/oldbrainfix/issues/517)).
- Covered text, hidden on the screen until tapped or clicked, as `||secret||`, on the phone and the desktop ([obf-1190](https://github.com/paxel/oldbrainfix/issues/514)).
- Enter in a list item starts the next item; Enter in an empty item ends the list ([obf-1186](https://github.com/paxel/oldbrainfix/issues/510)).
- Doodles: rings around words and arrows from word to word, which move with their words, on the phone and the desktop ([obf-1184](https://github.com/paxel/oldbrainfix/issues/508)).
- Photos placed in the text as images between paragraphs, on the phone and the desktop ([obf-1183](https://github.com/paxel/oldbrainfix/issues/507)).
- Coloured highlights in formatted text, on the phone and the desktop ([obf-1182](https://github.com/paxel/oldbrainfix/issues/506)).
- Underline, six text colours and four sizes in formatted text, on the phone and the desktop ([obf-1181](https://github.com/paxel/oldbrainfix/issues/505)).
- Desktop: a Note's text selects by dragging the mouse in the Note dialog as it reads and in the reading view of its own window, and Ctrl+C or Copy puts the words on the clipboard with their formats beside them, so a word processor, a chat or a mail keeps bold, lists and links ([obf-1175](https://github.com/paxel/oldbrainfix/issues/499)).
- Desktop: text typed into a Note in the Note dialog or its own window and not saved yet is copied on this computer, outside the log, once typing rests, and after a crash the next start offers to restore it ([obf-1178](https://github.com/paxel/oldbrainfix/issues/502)).
- Desktop: the Note dialog and a Note's own window replace words through the find bar (Ctrl+H), one place or all at once as one step of Undo, count the words and characters of the Note's text, and list a formatted text's headings under Outline, which goes to the one clicked ([obf-1180](https://github.com/paxel/oldbrainfix/issues/504)).

### Changed
- The privacy policy and the store texts say what Ask sends to the provider you enter ([obf-1194](https://github.com/paxel/oldbrainfix/issues/518)).
- The phone's Ask asks the provider you enter on the phone, no longer through the desktop ([obf-1192](https://github.com/paxel/oldbrainfix/issues/516)).
- One picker for a line's kind in the Format bar replaces five buttons, on the phone and the desktop ([obf-1189](https://github.com/paxel/oldbrainfix/issues/513)).
- Desktop: Ctrl+K in a Note's text asks for a link's address on the selection or the word at the cursor, or edits the link there, and Ask… moved to Ctrl+J ([obf-1188](https://github.com/paxel/oldbrainfix/issues/512)).
- Lists behave as in usual editors and nest three levels: Backspace takes the mark off, Tab and Shift+Tab indent on the desktop ([obf-1187](https://github.com/paxel/oldbrainfix/issues/511)).
- The phone's Agenda bar fits a phone 360 points wide without ⋮: New Routine and New Session moved to All Routines and Reminders, and with Fat fingers All Routines and Running go into ⋮ first ([obf-1185](https://github.com/paxel/oldbrainfix/issues/509)).
- Desktop: the reading view of a Note's own window lies on a card from the window's left edge to its right edge, so the text reads as wide as the window is sized ([obf-1176](https://github.com/paxel/oldbrainfix/issues/500)).
- Desktop: on a long text in the Note dialog and in a Note's own window, the format bar and Save stay in view while the text scrolls under them ([obf-1177](https://github.com/paxel/oldbrainfix/issues/501)).
- Desktop: typing stays immediate in Notes of up to 500,000 characters, in the Note dialog and in a Note's own window, also while an Import writes to the database at the same time ([obf-1179](https://github.com/paxel/oldbrainfix/issues/503)).

### Removed
- Desktop: the AI port and AI Tasks are gone, and Ask only reads your Notes; an AI Task left waiting is rejected on the first start, your Notes as they were ([obf-1191](https://github.com/paxel/oldbrainfix/issues/515)).

---

Historical changes have been moved to [OLDER_CHANGES.md](OLDER_CHANGES.md).
