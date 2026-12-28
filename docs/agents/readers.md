# Readers

Who reads the texts people outside the project see, and which files those texts are. The `agent-skills:plain-docs` skill reads this file: it writes every paragraph from a teaching line and tests it on cold readers who play the readers named here.

## Readers

- A person who uses apps on a phone and has no technical background. Reads quickly and stops at the first thing they do not understand. Has never heard of Old Brain Fix.
- Changelog, What's new and store texts: the same person after some weeks with the app. Knows what a user has seen on the phone: Notes, Areas, the plus button, a Reminder ringing. Does not know the desktop app or any name from the settings.

## Outside texts

- README.md
- CHANGELOG.md
- site/changelog.de.md
- site/en/**/*.html
- site/de/**/*.html
- assets/help/whats_new.json
- fastlane/metadata/ios/*/release_notes.txt
- the store blocks of the newest docs/release-notes-*.md

## This project's additions

- The app's own names (Note, Area, Topic, Routine, Agenda, Frog, Session, Ask …) stay, capitalised as the app shows them, and every title, link card and paragraph that uses one says in plain words what it is, right there. German uses the names of `lib/l10n/app_de.arb` and `site/glossary.de.md`.
- A changelog entry says what a person can now do, the most important first. The control that does it (a menu, a button, a setting) belongs in the guide.
- English and German are each tested on their own; a German paragraph can fail while its English twin passes.
- Boxes, tabs, word limits, glossary links and frames of the guide are in `docs/agents/guide-writing.md` and apply on top.
